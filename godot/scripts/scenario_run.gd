class_name ScenarioRun
extends RefCounted
## PICO-45 (docs/GAME-DESIGN.md sections 2, 3 and 4): the scenario run state
## machine, the frame-rate-independent finish time, the run limit and the
## ranking (ties and DNF). Pure state: no nodes, no scene tree, no input.
##
## States: idle (Free sail, no run), prestart (Regatta or Staged legs, stopped
## at the start line), running (after cast off), finished (the player crossed
## the finish line) and dnf (the player reached the run limit). Abandoning a
## run (Restart, or leaving the scenario) is a DNF too.
##
## Time is voyage time (main.gd sim time: real seconds × voyage clock), so a
## pause, the menu or a slow frame does not change a result.
##
## Basis labels, same style as boat_physics.gd:
##   ASSUMED (An)  a design choice listed in the docs/GAME-DESIGN.md register

const MODE_FREE := "free"
const MODE_REGATTA := "regatta"
const MODE_STAGED := "staged"

const ST_IDLE := "idle"
const ST_PRESTART := "prestart"
const ST_RUNNING := "running"
const ST_FINISHED := "finished"
const ST_DNF := "dnf"

const ID_YOU := "you"
const ID_GHOST_A := "ghost_a"
const ID_GHOST_B := "ghost_b"

## ASSUMED (A3). Run limit after cast off, in voyage hours.
const RUN_LIMIT_H := 24.0
## ASSUMED (A2). Regatta and Staged legs default voyage speed.
const RUN_DEFAULT_SCALE := 240.0
## Voyage speed choices of the menu: the existing doubling and halving steps
## of the voyage clock around its default of 120 (main.gd, docs/CONTROLS.md).
const SCALE_CHOICES: Array[float] = [60.0, 120.0, 240.0, 480.0]
## ASSUMED (A8). Two finish times equal at this resolution share the rank.
const TIE_RESOLUTION_S := 1.0
## ASSUMED (A8, section 4). Two DNF progresses equal at this resolution share the rank.
const DNF_TIE_NM := 0.1

var mode := MODE_FREE
var state := ST_IDLE
var leg_nm := 60.0
var run_s := 0.0
## One entry per competitor: id, progress_nm, distance_nm, finish_s (NaN until
## finished), dnf.
var entries: Array[Dictionary] = []
## True once the player used the helm in this run (results helm tag).
var manual_helm := false
## Staged legs: best finish time of the session, in memory only (save and
## resume belong to PICO-46). NaN until a finish.
var best_staged_s := NAN

func limit_s() -> float:
	return RUN_LIMIT_H * 3600.0

## Free sail: no run. Regatta: the player and the two ghosts. Staged legs:
## the player alone.
func prepare(new_mode: String, leg_length_nm: float) -> void:
	mode = new_mode
	leg_nm = leg_length_nm
	run_s = 0.0
	manual_helm = false
	entries.clear()
	if mode == MODE_FREE:
		state = ST_IDLE
		return
	state = ST_PRESTART
	var ids: PackedStringArray = [ID_YOU]
	if mode == MODE_REGATTA:
		ids.append(ID_GHOST_A)
		ids.append(ID_GHOST_B)
	for id in ids:
		entries.append({"id": id, "progress_nm": 0.0, "distance_nm": 0.0, "finish_s": NAN, "dnf": false})

func cast_off() -> bool:
	if state != ST_PRESTART:
		return false
	state = ST_RUNNING
	run_s = 0.0
	return true

func is_scenario() -> bool:
	return mode != MODE_FREE

func running() -> bool:
	return state == ST_RUNNING

func ended() -> bool:
	return state == ST_FINISHED or state == ST_DNF

## Date change, restart-by-date, voyage speed and stop/cast-off are locked
## from cast off until the results (section 2.1, Locks during a run).
func locks_active() -> bool:
	return state == ST_RUNNING

## The port diagnostics panel stays hidden in running, finished and dnf.
func blocks_port() -> bool:
	return state == ST_RUNNING or state == ST_FINISHED or state == ST_DNF

func entry(id: String) -> Dictionary:
	for e in entries:
		if str(e["id"]) == id:
			return e
	return {}

func is_done(e: Dictionary) -> bool:
	return is_finite(float(e["finish_s"])) or bool(e["dnf"])

## Finish time inside the frame that crosses the line, linear in progress, so
## it does not depend on the frame rate (section 4).
static func interp_finish(t_prev: float, p_prev: float, t_now: float, p_now: float, line_nm: float) -> float:
	if p_now <= p_prev:
		return t_now
	var f := clampf((line_nm - p_prev) / (p_now - p_prev), 0.0, 1.0)
	return t_prev + f * (t_now - t_prev)

## One competitor's step from voyage time t_prev to t_now (run clock).
## distance_nm is the water distance of the step (information only).
func advance(id: String, p_prev: float, p_now: float, distance_nm: float, t_prev: float, t_now: float) -> void:
	var e := entry(id)
	if e.is_empty() or is_done(e):
		return
	if is_finite(distance_nm) and distance_nm > 0.0:
		e["distance_nm"] = float(e["distance_nm"]) + distance_nm
	var lim := limit_s()
	if p_now >= leg_nm:
		var tf := interp_finish(t_prev, p_prev, t_now, p_now, leg_nm)
		if tf <= lim:
			e["finish_s"] = tf
			e["progress_nm"] = leg_nm
			return
	if t_now >= lim:
		# Progress at the limit, inside this step (linear, as the finish time).
		var p_lim := p_now
		if t_now > t_prev:
			p_lim = p_prev + (p_now - p_prev) * clampf((lim - t_prev) / (t_now - t_prev), 0.0, 1.0)
		e["progress_nm"] = minf(p_lim, leg_nm)
		e["dnf"] = true
		return
	e["progress_nm"] = p_now

## After every competitor advanced: the player's finish or the limit ends the run.
func update_state() -> void:
	if state != ST_RUNNING:
		return
	var you := entry(ID_YOU)
	if you.is_empty():
		return
	if is_finite(float(you["finish_s"])):
		state = ST_FINISHED
		if mode == MODE_STAGED and (is_nan(best_staged_s) or float(you["finish_s"]) < best_staged_s):
			best_staged_s = float(you["finish_s"])
	elif bool(you["dnf"]) or run_s >= limit_s():
		for e in entries:
			if not is_done(e):
				e["dnf"] = true
		state = ST_DNF

## Menu → Restart or leaving the scenario during a run: the player is a DNF.
func abandon() -> void:
	if state != ST_RUNNING:
		return
	var you := entry(ID_YOU)
	if not you.is_empty():
		you["dnf"] = true
	state = ST_DNF

## Ranking (section 4): finishers by finish time, then DNFs by progress
## reached. Equal at TIE_RESOLUTION_S (finishers) or DNF_TIE_NM (DNFs): the
## rank is shared ("1=") and the next rank is skipped (competition ranking).
## Returns [{id, rank, shared, finished, time_s, progress_nm, distance_nm}].
static func ranking(list: Array[Dictionary]) -> Array[Dictionary]:
	var fin: Array[Dictionary] = []
	var dnf: Array[Dictionary] = []
	for e in list:
		if is_finite(float(e["finish_s"])):
			fin.append(e)
		else:
			dnf.append(e)
	fin.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["finish_s"]) < float(b["finish_s"]))
	dnf.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["progress_nm"]) > float(b["progress_nm"]))
	var out: Array[Dictionary] = []
	var prev_key := 0
	var prev_rank := 0
	for i in fin.size():
		var e: Dictionary = fin[i]
		var key := roundi(float(e["finish_s"]) / TIE_RESOLUTION_S)
		var rank := i + 1
		var shared := false
		if i > 0 and key == prev_key:
			rank = prev_rank
			shared = true
			out[i - 1]["shared"] = true
		out.append({"id": str(e["id"]), "rank": rank, "shared": shared, "finished": true,
			"time_s": float(e["finish_s"]), "progress_nm": float(e["progress_nm"]), "distance_nm": float(e["distance_nm"])})
		prev_key = key
		prev_rank = rank
	var base := fin.size()
	for i in dnf.size():
		var e: Dictionary = dnf[i]
		var key := roundi(float(e["progress_nm"]) / DNF_TIE_NM)
		var rank := base + i + 1
		var shared := false
		if i > 0 and key == prev_key:
			rank = prev_rank
			shared = true
			out[base + i - 1]["shared"] = true
		out.append({"id": str(e["id"]), "rank": rank, "shared": shared, "finished": false,
			"time_s": NAN, "progress_nm": float(e["progress_nm"]), "distance_nm": float(e["distance_nm"])})
		prev_key = key
		prev_rank = rank
	return out

static func rank_label(r: Dictionary) -> String:
	return str(int(r["rank"])) + ("=" if bool(r["shared"]) else "")

## Voyage time as h:mm:ss (whole seconds, the A8 resolution). NaN is n/a.
static func fmt_time(s: float) -> String:
	if not is_finite(s) or s < 0.0:
		return "n/a"
	var t := roundi(s)
	return "%d:%02d:%02d" % [floori(t / 3600.0), floori(t / 60.0) % 60, t % 60]
