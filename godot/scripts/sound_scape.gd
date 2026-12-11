class_name SoundScape
extends Node
## PICO-26: generated soundscape. No audio file: every sample is synthesised here
## (home-made, CC0, see ASSETS.md and docs/AUDIO.md).
##
## Three layers, three players (the cap is 3):
##   wind   AudioStreamPlayer     2D, low-passed noise, gain and cutoff from the baked TWS
##   water  AudioStreamPlayer3D   on the "Bridgedeck" anchor (between the two hulls),
##                                noise from the computed boat speed, brightness from the baked Hs
##   creaks AudioStreamPlayer3D   on "Hull_Port" or "Hull_Starboard", one short groan per wave
##                                cycle of the same phase that pitches and rolls the boat
## Missing data never makes sound from a default: a NaN, infinite or negative input
## gives a layer gain of exactly 0. There is no default wind, speed or Hs.
##
## Every constant below is a DESIGN VALUE chosen by ear on the desktop mix. None is
## a measurement of a real boat, wind or sea. Nothing is presented as measured.
## Pure functions are static so the headless self-test can call them. Headset
## audibility and comfort are [EMU], not verified here.

const MIX_RATE := 22050.0            # Hz, the cap in the brief
const BUFFER_S := 0.2                # s per generator, cap 0.25
const MAX_PLAYERS := 3
const DEFAULT_SEED := 26             # arbitrary, only makes the creaks repeatable

# Wind (design values).
const WIND_GAIN_PER_KN := 0.02       # gain = TWS / 50, as in the pre-PICO-26 mix
const WIND_GAIN_MAX := 0.6
const WIND_CUTOFF_MIN := 0.02        # one-pole coefficient per sample
const WIND_CUTOFF_BASE := 0.02
const WIND_CUTOFF_PER_KN := 1.0 / 60.0
const WIND_CUTOFF_MAX := 0.5

# Water on the hulls (design values).
const WATER_GAIN_PER_KN := 0.03
const WATER_GAIN_MAX := 0.35
const WATER_CUTOFF_BASE := 0.04
const WATER_CUTOFF_PER_KN := 0.012
const WATER_CUTOFF_MAX := 0.4
const WATER_HS_BRIGHT_PER_M := 0.15  # extra brightness per metre of Hs, only with a usable Hs
const WATER_HS_FACTOR_MAX := 1.6

# Creaks (design values).
const CREAK_PHASE_RAD := 1.5707963267948966  # the pitch peak: sin(phase) = 1 in main.gd
const CREAK_HS_FULL_M := 2.0         # Hs that gives a creak of full level
const CREAK_GAIN := 0.5
const CREAK_F_MIN_HZ := 70.0
const CREAK_F_MAX_HZ := 170.0
const CREAK_DURATION_S := 0.35
const CREAK_ATTACK_S := 0.015
const CREAK_DECAY_S := 0.12

# Level changes slew linearly (no click), and reach the target exactly.
const GAIN_SLEW_S := 0.1             # s for a full-scale change of a layer gain
const MUTE_FADE_S := 0.15            # s to go from full to 0, under the 0.2 s limit

enum Layer { WIND, WATER, CREAK }

var muted := false
var seed_value := DEFAULT_SEED
var wind_player: AudioStreamPlayer
var water_player: AudioStreamPlayer3D
var creak_player: AudioStreamPlayer3D
var _wind_pb: AudioStreamGeneratorPlayback
var _water_pb: AudioStreamGeneratorPlayback
var _creak_pb: AudioStreamGeneratorPlayback
var _rng := RandomNumberGenerator.new()
var _wind_lp := 0.0
var _water_lp1 := 0.0
var _water_lp2 := 0.0
var _wind_target := 0.0
var _wind_cutoff := WIND_CUTOFF_MIN
var _water_target := 0.0
var _water_cutoff := WATER_CUTOFF_BASE
var _wind_g := 0.0
var _water_g := 0.0
var _master: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0])
var _have_cycle := false
var _last_cycle := 0
var _voice: Dictionary = {}          # {amp, f0, left, total, saw, lp}
var _hull_ports: Array[Node3D] = []

# ------------------------------------------------------------- pure maths --

## Wind layer gain from the baked true wind speed (kn). NaN, infinite or
## negative is missing: exactly 0. Monotonic non-decreasing in TWS.
static func wind_gain(tws_kn: float) -> float:
	if not is_finite(tws_kn) or tws_kn < 0.0:
		return 0.0
	return clampf(tws_kn * WIND_GAIN_PER_KN, 0.0, WIND_GAIN_MAX)

static func wind_cutoff(tws_kn: float) -> float:
	if not is_finite(tws_kn) or tws_kn < 0.0:
		return WIND_CUTOFF_MIN
	return clampf(WIND_CUTOFF_BASE + tws_kn * WIND_CUTOFF_PER_KN, WIND_CUTOFF_MIN, WIND_CUTOFF_MAX)

## Water layer gain from the computed boat speed (kn). 0 kn, NaN, infinite or
## negative: exactly 0.
static func water_gain(speed_kn: float) -> float:
	if not is_finite(speed_kn) or speed_kn <= 0.0:
		return 0.0
	return clampf(speed_kn * WATER_GAIN_PER_KN, 0.0, WATER_GAIN_MAX)

## Brightness factor from the baked Hs. A missing Hs (NaN, infinite, negative)
## is exactly 1.0: no modulation, no default Hs.
static func water_hs_factor(hs_m: float) -> float:
	if not is_finite(hs_m) or hs_m < 0.0:
		return 1.0
	return clampf(1.0 + hs_m * WATER_HS_BRIGHT_PER_M, 1.0, WATER_HS_FACTOR_MAX)

static func water_cutoff(speed_kn: float, hs_m: float) -> float:
	var sp := 0.0 if (not is_finite(speed_kn) or speed_kn < 0.0) else speed_kn
	var base := WATER_CUTOFF_BASE + sp * WATER_CUTOFF_PER_KN
	return clampf(base * water_hs_factor(hs_m), WATER_CUTOFF_BASE, WATER_CUTOFF_MAX)

## Wave cycle number of a phase: one cycle per full turn, counted from the pitch
## peak. The same phase main.gd uses for the boat pitch and roll.
static func creak_cycle(phase: float) -> int:
	return int(floor((phase - CREAK_PHASE_RAD) / TAU))

## One creak, from the seed and the cycle number only. Empty without a usable Hs
## (missing, or 0 m: a flat sea has no wave motion to creak on).
static func creak_for_cycle(seed_v: int, cycle: int, hs_m: float) -> Dictionary:
	if not is_finite(hs_m) or hs_m <= 0.0:
		return {}
	var amp := clampf(hs_m / CREAK_HS_FULL_M, 0.0, 1.0)
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_v, cycle])
	return {
		"cycle": cycle,
		"amp": amp,
		"f0": lerpf(CREAK_F_MIN_HZ, CREAK_F_MAX_HZ, r.randf()),
		"starboard": r.randi() % 2 == 1,
	}

## Creaks that fall in the scene-time window [t0, t1) for a sea with period per_s
## and height hs_m. `sea` is a SeaState.resolve dictionary: an absent sea gives [].
## Event time t = (CREAK_PHASE_RAD + TAU * cycle) * per / TAU, the same phase as
## main.gd (ph = TAU * scene_t / per).
static func creak_schedule(seed_v: int, sea: Dictionary, t0: float, t1: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if bool(sea.get("absent", true)):
		return out
	var per := float(sea.get("per", NAN))
	var hs := float(sea.get("hs", NAN))
	if not is_finite(per) or per <= 0.0 or not is_finite(t0) or not is_finite(t1) or t1 <= t0:
		return out
	var c := int(ceil((t0 * TAU / per - CREAK_PHASE_RAD) / TAU))
	while true:
		var t := (CREAK_PHASE_RAD + TAU * float(c)) * per / TAU
		if t >= t1 or out.size() > 10000:
			break
		var ev := creak_for_cycle(seed_v, c, hs)
		if not ev.is_empty():
			ev["t"] = t
			out.append(ev)
		c += 1
	return out

# ------------------------------------------------------------------ nodes --

## Build the three players. Anchors are the named Marker3D nodes of the cockpit
## scene (cockpit_layout.gd): Bridgedeck, Hull_Port, Hull_Starboard.
func attach(boat: Node3D) -> void:
	wind_player = AudioStreamPlayer.new()
	wind_player.name = "WindPlayer"
	wind_player.stream = _generator()
	add_child(wind_player)
	var bridge := _anchor(boat, "Bridgedeck")
	var port := _anchor(boat, "Hull_Port")
	var star := _anchor(boat, "Hull_Starboard")
	_hull_ports = [port, star]
	water_player = _player3d("WaterPlayer", bridge)
	creak_player = _player3d("CreakPlayer", port)
	wind_player.play()
	water_player.play()
	creak_player.play()
	_wind_pb = wind_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_water_pb = water_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_creak_pb = creak_player.get_stream_playback() as AudioStreamGeneratorPlayback

func player_count() -> int:
	var n := 0
	for p in [wind_player, water_player, creak_player]:
		if p != null:
			n += 1
	return n

static func _generator() -> AudioStreamGenerator:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = BUFFER_S
	return gen

func _anchor(boat: Node3D, anchor_name: String) -> Node3D:
	var n := boat.find_child(anchor_name, true, false) as Node3D
	if n == null:
		push_error("soundscape anchor missing: " + anchor_name)
		return boat
	return n

func _player3d(player_name: String, parent: Node3D) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = player_name
	p.stream = _generator()
	p.unit_size = 10.0   # design value: the hulls are 3 to 4 m from the head, keep them audible
	parent.add_child(p)
	return p

# ----------------------------------------------------------------- inputs --

func set_muted(value: bool) -> void:
	muted = value

func toggle_muted() -> void:
	muted = not muted

func is_muted() -> bool:
	return muted

## Per frame, from main.gd. tws_kn and hs_m are the baked values (NaN when
## missing), speed_kn is the BoatPhysics output, sea is SeaState.resolve, phase is
## the wave phase main.gd uses for pitch and roll (NaN when the sea is absent).
func update(tws_kn: float, speed_kn: float, hs_m: float, sea: Dictionary, phase: float) -> void:
	set_targets(tws_kn, speed_kn, hs_m)
	feed_creaks(sea, phase, hs_m)
	if _wind_pb != null:
		_wind_pb.push_buffer(render_wind(_wind_pb.get_frames_available()))
	if _water_pb != null:
		_water_pb.push_buffer(render_water(_water_pb.get_frames_available()))
	if _creak_pb != null:
		_creak_pb.push_buffer(render_creak(_creak_pb.get_frames_available()))

func set_targets(tws_kn: float, speed_kn: float, hs_m: float) -> void:
	_wind_target = wind_gain(tws_kn)
	_wind_cutoff = wind_cutoff(tws_kn)
	_water_target = water_gain(speed_kn)
	_water_cutoff = water_cutoff(speed_kn, hs_m)

## Start a creak when the wave phase passes a new cycle. An absent sea (NaN
## phase, or an absent SeaState) starts none and forgets the cycle count.
func feed_creaks(sea: Dictionary, phase: float, hs_m: float) -> void:
	var usable := not bool(sea.get("absent", true)) and is_finite(phase)
	if not usable:
		_have_cycle = false
		return
	var cyc := creak_cycle(phase)
	if not _have_cycle or cyc < _last_cycle:
		_have_cycle = true
		_last_cycle = cyc
		return
	if cyc == _last_cycle:
		return
	_last_cycle = cyc
	if not _voice.is_empty():
		return
	var ev := creak_for_cycle(seed_value, cyc, float(sea.get("hs", hs_m)))
	if ev.is_empty():
		return
	start_creak(ev)

func start_creak(ev: Dictionary) -> void:
	var total := int(CREAK_DURATION_S * MIX_RATE)
	_voice = {"amp": float(ev["amp"]), "f0": float(ev["f0"]), "left": total, "total": total, "saw": 0.0, "lp": 0.0}
	if creak_player != null and _hull_ports.size() == 2:
		var side := _hull_ports[1] if bool(ev["starboard"]) else _hull_ports[0]
		if side != null and creak_player.get_parent() != side:
			creak_player.reparent(side, false)

# ----------------------------------------------------------------- render --

func render_wind(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	var step := 1.0 / (GAIN_SLEW_S * MIX_RATE)
	var m := _master[Layer.WIND]
	for i in n:
		_wind_g = move_toward(_wind_g, _wind_target, step)
		m = move_toward(m, 0.0 if muted else 1.0, 1.0 / (MUTE_FADE_S * MIX_RATE))
		_wind_lp += (_rng.randf_range(-1.0, 1.0) - _wind_lp) * _wind_cutoff
		var s := _wind_lp * _wind_g * m
		out[i] = Vector2(s, s)
	_master[Layer.WIND] = m
	return out

func render_water(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	var step := 1.0 / (GAIN_SLEW_S * MIX_RATE)
	var m := _master[Layer.WATER]
	for i in n:
		_water_g = move_toward(_water_g, _water_target, step)
		m = move_toward(m, 0.0 if muted else 1.0, 1.0 / (MUTE_FADE_S * MIX_RATE))
		var white := _rng.randf_range(-1.0, 1.0)
		_water_lp1 += (white - _water_lp1) * _water_cutoff
		_water_lp2 += (_water_lp1 - _water_lp2) * _water_cutoff
		var s := _water_lp2 * _water_g * m * 2.0
		out[i] = Vector2(s, s)
	_master[Layer.WATER] = m
	return out

## Stick-slip groan: a falling sawtooth, softened by a one-pole filter, under an
## attack and an exponential decay. No random number in the render, so a given
## creak is the same samples every time.
func render_creak(n: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	var m := _master[Layer.CREAK]
	for i in n:
		m = move_toward(m, 0.0 if muted else 1.0, 1.0 / (MUTE_FADE_S * MIX_RATE))
		var s := 0.0
		if not _voice.is_empty():
			var left := int(_voice["left"])
			var total := int(_voice["total"])
			var t := float(total - left) / MIX_RATE
			var f := float(_voice["f0"]) * (1.0 - 0.25 * t / CREAK_DURATION_S)
			var saw := fposmod(float(_voice["saw"]) + f / MIX_RATE, 1.0)
			_voice["saw"] = saw
			var lp := float(_voice["lp"])
			lp += ((2.0 * saw - 1.0) - lp) * 0.15
			_voice["lp"] = lp
			var env := minf(t / CREAK_ATTACK_S, 1.0) * exp(-t / CREAK_DECAY_S)
			s = lp * env * float(_voice["amp"]) * CREAK_GAIN * m
			left -= 1
			if left <= 0:
				_voice = {}
			else:
				_voice["left"] = left
		out[i] = Vector2(s, s)
	_master[Layer.CREAK] = m
	return out
