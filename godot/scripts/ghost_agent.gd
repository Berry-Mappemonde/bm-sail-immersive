class_name GhostAgent
extends RefCounted
## PICO-45 (docs/GAME-DESIGN.md 2.1): a deterministic ghost competitor.
##
## A ghost runs the same code path as the player's boat in main.gd, in the
## same order: the baked wind and sea at its own leg progress and the common
## voyage hour (WeatherStore.at), the leg course (LegProgress.course_at), the
## helm through its own HelmInput (10°/s helm, 6°/s yaw cap, ±60° offset), the
## true wind angle (HelmInput.twa_deg), BoatPhysics.step with the same
## estimated polar and wave factor, and the leg progress credit
## distance × cos(offset) (LegProgress.credit_nm). It gets no data the player
## does not have. No random number generator is used anywhere in this file:
## the same baked file and the same frame steps give the same track.
##
## Policies:
##   course  offset 0 for the whole run (autopilot on, controls untouched).
##   vmg     every DECISION_TICK_S of voyage time, the offset with the best
##           polar VMG = speed × cos(offset) among the candidates from −60° to
##           +60° in CANDIDATE_STEP_DEG steps; exact ties pick the smaller
##           |offset|, then the negative one; a change of side (tack or gybe)
##           only when it beats the best offset on the current side by
##           TACK_HYSTERESIS. The helm is moved by a synthetic axis (±1 until
##           the offset is reached), so the helm and yaw rates apply.
##
## Basis labels, same style as boat_physics.gd:
##   ASSUMED (An)  a design choice listed in the docs/GAME-DESIGN.md register

const POLICY_COURSE := "course"
const POLICY_VMG := "vmg"

## ASSUMED (A5). Voyage seconds between two decisions of the vmg policy.
const DECISION_TICK_S := 300.0
## ASSUMED (A5). Candidate offset step; the range is HelmInput.HELM_MAX_OFFSET_DEG.
const CANDIDATE_STEP_DEG := 5.0
## ASSUMED (A5). A tack or gybe needs a VMG at least 5 % above the best VMG on
## the current side.
const TACK_HYSTERESIS := 0.05

var id := ""
var policy := POLICY_COURSE
var polar: Polar
var physics := BoatPhysics.new()
var helm := HelmInput.new()
var phys_state := BoatPhysics.start_state()
var progress_nm := 0.0
var distance_nm := 0.0
var target_offset_deg := 0.0
var next_decision_s := 0.0
var heading_deg := 0.0
var speed_kn := NAN

func setup(ghost_id: String, ghost_policy: String, shared_polar: Polar) -> void:
	id = ghost_id
	policy = ghost_policy
	polar = shared_polar
	physics.polar = shared_polar
	reset()

func reset() -> void:
	phys_state = BoatPhysics.start_state()
	helm.reset()
	progress_nm = 0.0
	distance_nm = 0.0
	target_offset_deg = 0.0
	next_decision_s = 0.0
	heading_deg = 0.0
	speed_kn = NAN

## One frame. run_s is the voyage time since cast off at the start of the
## frame; dt_s is the real frame time and time_scale the voyage clock, as in
## main.gd. Returns {sim_dt_s, distance_nm, credit_nm, progress_prev_nm}.
func step(store: WeatherStore, leg: Dictionary, run_s: float, dt_s: float, time_scale: float) -> Dictionary:
	var hour := run_s / 3600.0
	var tws := NAN
	var wdir := NAN
	var hs := NAN
	if store != null and not store.data.is_empty():
		tws = store.at(progress_nm, hour, "wind_speed_10m")
		wdir = store.at(progress_nm, hour, "wind_direction_10m")
		hs = store.at(progress_nm, hour, "wave_height")
	var course := LegProgress.course_at(leg, progress_nm)
	var axis := 0.0
	if policy == POLICY_VMG:
		if run_s >= next_decision_s:
			var pick := best_offset(polar, physics, tws, wdir, hs, course, helm.offset_deg)
			if bool(pick["ok"]):
				target_offset_deg = float(pick["offset_deg"])
			while next_decision_s <= run_s:
				next_decision_s += DECISION_TICK_S
		axis = synthetic_axis(target_offset_deg, helm.offset_deg, dt_s)
	var helmed := helm.update_helm(course, axis, dt_s)
	if is_finite(helmed):
		heading_deg = helmed
	var twa := NAN
	if not is_nan(tws):
		twa = HelmInput.twa_deg(wdir, heading_deg)
	var st := physics.step(phys_state, twa, tws, hs, dt_s, time_scale)
	speed_kn = float(st["speed_kn"])
	var d := float(st["distance_nm"])
	var prev := progress_nm
	var credit := LegProgress.credit_nm(d, helm.offset_deg)
	if is_finite(d) and d > 0.0:
		distance_nm += d
	progress_nm += credit
	return {"sim_dt_s": float(st["sim_dt_s"]), "distance_nm": d, "credit_nm": credit, "progress_prev_nm": prev}

## ±1 until the target offset is reached; the last frame uses the fraction
## that lands on it, so the helm rate (HelmInput.HELM_RATE_DEG_S) still applies.
static func synthetic_axis(target_deg: float, offset_deg: float, dt_s: float) -> float:
	var diff := target_deg - offset_deg
	if diff == 0.0 or not is_finite(dt_s) or dt_s <= 0.0:
		return 0.0
	return clampf(diff / (HelmInput.HELM_RATE_DEG_S * dt_s), -1.0, 1.0)

## Candidate offsets from −HELM_MAX_OFFSET_DEG to +HELM_MAX_OFFSET_DEG.
static func candidates() -> Array[float]:
	var out: Array[float] = []
	var n := int(round(HelmInput.HELM_MAX_OFFSET_DEG / CANDIDATE_STEP_DEG))
	for k in range(-n, n + 1):
		out.append(float(k) * CANDIDATE_STEP_DEG)
	return out

## Polar VMG along the leg for one offset: polar speed × wave factor ×
## cos(offset), as BoatPhysics.step targets it. NaN when the wind is missing.
static func vmg_of(p: Polar, phys: BoatPhysics, tws: float, wdir: float, hs: float, course: float, offset_deg: float) -> float:
	if p == null or not is_finite(tws) or not is_finite(wdir) or not is_finite(course):
		return NAN
	var twa := HelmInput.twa_deg(wdir, course + offset_deg)
	var sp := p.speed(twa, tws)
	if not is_finite(sp):
		return NAN
	var wave := 1.0
	if phys != null:
		wave = phys._wave_factor(hs)
	return sp * wave * cos(deg_to_rad(offset_deg))

static func _better(o: float, v: float, best_o: float, best_v: float) -> bool:
	if is_nan(best_v):
		return true
	if v > best_v:
		return true
	if v < best_v:
		return false
	if absf(o) < absf(best_o):
		return true
	return absf(o) == absf(best_o) and o < best_o

## The vmg policy decision. Returns {ok, offset_deg, vmg, best_any_deg}.
static func best_offset(p: Polar, phys: BoatPhysics, tws: float, wdir: float, hs: float, course: float, current_deg: float) -> Dictionary:
	var best_o := 0.0
	var best_v := NAN
	var side_o := 0.0
	var side_v := NAN
	for o in candidates():
		var v := vmg_of(p, phys, tws, wdir, hs, course, o)
		if is_nan(v):
			continue
		if _better(o, v, best_o, best_v):
			best_o = o
			best_v = v
		var same_side := (current_deg > 0.0 and o >= 0.0) or (current_deg < 0.0 and o <= 0.0)
		if same_side and _better(o, v, side_o, side_v):
			side_o = o
			side_v = v
	if is_nan(best_v):
		return {"ok": false, "offset_deg": current_deg, "vmg": NAN, "best_any_deg": NAN}
	var change_side := (current_deg > 0.0 and best_o < 0.0) or (current_deg < 0.0 and best_o > 0.0)
	if change_side and not is_nan(side_v) and best_v < side_v * (1.0 + TACK_HYSTERESIS):
		return {"ok": true, "offset_deg": side_o, "vmg": side_v, "best_any_deg": best_o}
	return {"ok": true, "offset_deg": best_o, "vmg": best_v, "best_any_deg": best_o}
