class_name SoundScape
extends Node
## PICO-26: generated soundscape. No audio file: every sample is synthesised here
## (home-made, CC0, see ASSETS.md and docs/AUDIO.md).
##
## Six layers. PICO-26 kept the first three; swell, current and MPA boundaries
## are three more AudioStreamPlayer3D nodes (the cap is 6):
##   wind    AudioStreamPlayer     2D, low-passed noise, gain and cutoff from the baked TWS
##   water   AudioStreamPlayer3D   on the "Bridgedeck" anchor (between the two hulls),
##                                 noise from the computed boat speed, brightness from the baked Hs
##   creaks  AudioStreamPlayer3D   on "Hull_Port" or "Hull_Starboard", one short groan per wave
##                                 cycle of the same phase that pitches and rolls the boat
##   swell   AudioStreamPlayer3D   on "Bridgedeck", a tone pulsed once per baked swell period
##   current AudioStreamPlayer3D   on "Bridgedeck", a tone from the baked current speed,
##                                 offset along the baked towards-bearing when that bearing exists
##   mpa     AudioStreamPlayer3D   on "Bridgedeck", a tone near a catalogue boundary and a
##                                 short ping when the track crosses one
## Missing data never makes sound from a default: a NaN, infinite or negative input
## gives a layer gain of exactly 0. There is no default wind, speed, Hs, swell, current
## or protected-area polygon.
##
## Every constant below is a DESIGN VALUE chosen by ear on the desktop mix. None is
## a measurement of a real boat, wind or sea. Nothing is presented as measured.
## Pure functions are static so the headless self-test can call them. Headset
## audibility and comfort are [EMU], not verified here.

const MIX_RATE := 22050.0            # Hz, the cap in the brief
const BUFFER_S := 0.2                # s per generator, cap 0.25
const MAX_PLAYERS := 6               # PICO-26 used 3; swell, current and MPA each add one 3D player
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

# Swell rhythm (design values). The period and the height come from the bake.
# The carrier is not a measured frequency: it only makes the rhythm audible.
const SWELL_GAIN_PER_M := 0.25
const SWELL_GAIN_MAX := 0.4
const SWELL_CARRIER_HZ := 90.0

# Ocean current (design values). Velocity is knots towards, as baked.
# The tone frequency is not a measurement of the water.
const CURRENT_GAIN_PER_KN := 0.12
const CURRENT_GAIN_MAX := 0.35
const CURRENT_F_BASE_HZ := 160.0
const CURRENT_F_PER_KN := 12.0
const CURRENT_F_MAX_HZ := 420.0

# Where a 3D source sits relative to the bridgedeck when a bearing exists.
const SOURCE_DISTANCE_M := 8.0

# MPA boundary (design values). Distance uses a local metre approximation
# (not a chart datum). No polygon is invented when the catalogue is empty.
const MPA_NEAR_M := 400.0
const MPA_GAIN_MAX := 0.4
const MPA_TONE_HZ := 520.0
const MPA_PING_HZ := 880.0
const MPA_PING_S := 0.2
const M_PER_DEG_LAT := 110540.0
const M_PER_DEG_LON_AT_EQUATOR := 111320.0

# MPA catalogue provenance (review fix on PR #31). A boundary sound must never
# stand in for an official limit without a cited source, so the catalogue file
# must carry all four keys at the top level, as non-empty strings. A file without
# them is refused as a whole: no polygon is loaded and the layer stays silent
# (n/a). source_url must be an https:// URL of the official publisher;
# retrieved_at must start with an ISO-8601 date (YYYY-MM-DD).
const MPA_REQUIRED_KEYS: PackedStringArray = ["source_url", "publisher", "licence", "retrieved_at"]

# On-screen equivalent of the new cues (review fix on PR #31): the HUD writes
# what the swell, current and boundary sounds say, muted or not, so a player who
# cannot hear them (or pressed M) still gets the information. Long names are cut
# to these lengths so the line stays inside the view.
const CUE_NAME_MAX := 30
const CUE_PUBLISHER_MAX := 30

# Level changes slew linearly (no click), and reach the target exactly.
const GAIN_SLEW_S := 0.1             # s for a full-scale change of a layer gain
const MUTE_FADE_S := 0.15            # s to go from full to 0, under the 0.2 s limit

enum Layer { WIND, WATER, CREAK, SWELL, CURRENT, MPA }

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
var _master: PackedFloat32Array = PackedFloat32Array([1.0, 1.0, 1.0, 1.0, 1.0, 1.0])
var _have_cycle := false
var _last_cycle := 0
var _voice: Dictionary = {}          # {amp, f0, left, total, saw, lp}
var _hull_ports: Array[Node3D] = []
var swell_player: AudioStreamPlayer3D
var current_player: AudioStreamPlayer3D
var mpa_player: AudioStreamPlayer3D
var _swell_pb: AudioStreamGeneratorPlayback
var _current_pb: AudioStreamGeneratorPlayback
var _mpa_pb: AudioStreamGeneratorPlayback
var _swell_period := NAN
var _swell_height := NAN
var _current_kn := NAN
var _mpa_name := ""
var _swell_target := 0.0
var _swell_from := NAN
var _swell_g := 0.0
var _swell_audio_t := 0.0
var _swell_synced := false
var _current_target := 0.0
var _current_towards := NAN
var _current_hz := 0.0
var _current_g := 0.0
var _current_phase := 0.0
var _mpa_target := 0.0
var _mpa_bearing := NAN
var _mpa_g := 0.0
var _mpa_phase := 0.0
var _mpa_voice: Dictionary = {}
var _mpa_known := false
var _mpa_inside := false
var _areas: Array = []
var _mpa_source: Dictionary = {}
## Last refusal of a catalogue file ("" when nothing was refused). Also pushed
## as a warning, so it shows in the log of a desktop or headset run.
var mpa_refusal := ""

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

## Swell is audible only when both the baked period and the baked height are
## usable. A missing period is not replaced by the sea period. Height 0 is a
## real flat swell: no pulse.
static func swell_gain(period_s: float, height_m: float) -> float:
	if not is_finite(period_s) or period_s <= 0.0 or not is_finite(height_m) or height_m <= 0.0:
		return 0.0
	return clampf(height_m * SWELL_GAIN_PER_M, 0.0, SWELL_GAIN_MAX)

## One hump per baked period. 1 at the peak, exactly 0 on the quiet half.
static func swell_envelope(t_s: float, period_s: float) -> float:
	if not is_finite(t_s) or not is_finite(period_s) or period_s <= 0.0:
		return 0.0
	return maxf(sin(TAU * t_s / period_s), 0.0)

## Current tone gain. 0 kn, NaN, infinite or negative: exactly 0.
static func current_gain(velocity_kn: float) -> float:
	if not is_finite(velocity_kn) or velocity_kn <= 0.0:
		return 0.0
	return clampf(velocity_kn * CURRENT_GAIN_PER_KN, 0.0, CURRENT_GAIN_MAX)

static func current_hz(velocity_kn: float) -> float:
	if not is_finite(velocity_kn) or velocity_kn <= 0.0:
		return 0.0
	return clampf(CURRENT_F_BASE_HZ + velocity_kn * CURRENT_F_PER_KN, CURRENT_F_BASE_HZ, CURRENT_F_MAX_HZ)

## Local offset of a source heard from bearing_deg (0 = north, clockwise),
## on a boat whose heading is heading_deg. Missing bearing or heading: the
## source stays on the anchor (no invented direction).
static func source_local_offset(bearing_deg: float, heading_deg: float, distance_m: float) -> Vector3:
	if not is_finite(bearing_deg) or not is_finite(heading_deg) or not is_finite(distance_m) or distance_m < 0.0:
		return Vector3.ZERO
	var b := deg_to_rad(bearing_deg)
	var yaw := -deg_to_rad(heading_deg)
	var wx := sin(b)
	var wz := -cos(b)
	var local_x := wx * cos(yaw) - wz * sin(yaw)
	var local_z := wx * sin(yaw) + wz * cos(yaw)
	return Vector3(local_x, 0.0, local_z) * distance_m

## Bearing from (lat0, lon0) to (lat1, lon1), degrees clockwise from north.
## The same point returns NaN: there is no direction to invent.
static func bearing_to_deg(lat0: float, lon0: float, lat1: float, lon1: float) -> float:
	if not is_finite(lat0) or not is_finite(lon0) or not is_finite(lat1) or not is_finite(lon1):
		return NAN
	var north := (lat1 - lat0) * M_PER_DEG_LAT
	var east := (lon1 - lon0) * M_PER_DEG_LON_AT_EQUATOR * cos(deg_to_rad(lat0))
	if absf(north) < 0.05 and absf(east) < 0.05:
		return NAN
	return fposmod(rad_to_deg(atan2(east, north)), 360.0)

static func ring_contains(lon: float, lat: float, ring: PackedVector2Array) -> bool:
	var n := ring.size()
	if n < 3 or not is_finite(lon) or not is_finite(lat):
		return false
	var count := n
	if ring[0].is_equal_approx(ring[n - 1]):
		count = n - 1
	if count < 3:
		return false
	var inside := false
	var j := count - 1
	for i in count:
		var yi := ring[i].y
		var xi := ring[i].x
		var yj := ring[j].y
		var xj := ring[j].x
		if (yi > lat) != (yj > lat):
			var x_cross := (xj - xi) * (lat - yi) / (yj - yi) + xi
			if lon < x_cross:
				inside = not inside
		j = i
	return inside

## rings[0] is the exterior. Later rings are holes. Inside a hole is outside.
static func polygon_contains(lon: float, lat: float, rings: Array) -> bool:
	if rings.is_empty() or not ring_contains(lon, lat, rings[0]):
		return false
	for i in range(1, rings.size()):
		if ring_contains(lon, lat, rings[i]):
			return false
	return true

static func areas_contain(lon: float, lat: float, areas: Array) -> bool:
	for area in areas:
		var polys: Array = area.get("polygons", [])
		for poly in polys:
			if polygon_contains(lon, lat, poly):
				return true
	return false

static func mpa_gain(dist_m: float) -> float:
	if not is_finite(dist_m) or dist_m < 0.0 or dist_m > MPA_NEAR_M:
		return 0.0
	return clampf((1.0 - dist_m / MPA_NEAR_M) * MPA_GAIN_MAX, 0.0, MPA_GAIN_MAX)

## Nearest point on any ring. dist_m is NaN when there is no ring.
## inside is the point-in-polygon result (holes count as outside).
static func nearest_boundary(lon: float, lat: float, areas: Array) -> Dictionary:
	var empty := {"inside": false, "dist_m": NAN, "lon": NAN, "lat": NAN, "id": "", "name": ""}
	if areas.is_empty() or not is_finite(lon) or not is_finite(lat) or absf(lat) > 90.0:
		return empty
	var best := INF
	var best_lon := NAN
	var best_lat := NAN
	var best_id := ""
	var best_name := ""
	for area in areas:
		var polys: Array = area.get("polygons", [])
		for poly in polys:
			for ring in poly:
				var hit := _nearest_on_ring(lon, lat, ring)
				if is_nan(hit.z) or hit.z >= best:
					continue
				best = hit.z
				best_lon = hit.x
				best_lat = hit.y
				best_id = str(area.get("id", ""))
				best_name = str(area.get("name", ""))
	if best == INF:
		return empty
	return {
		"inside": areas_contain(lon, lat, areas),
		"dist_m": best,
		"lon": best_lon,
		"lat": best_lat,
		"id": best_id,
		"name": best_name,
	}

static func _nearest_on_ring(lon: float, lat: float, ring: PackedVector2Array) -> Vector3:
	var n := ring.size()
	if n < 2 or not is_finite(lat) or absf(lat) > 90.0:
		return Vector3(NAN, NAN, NAN)
	var lon_m := M_PER_DEG_LON_AT_EQUATOR * cos(deg_to_rad(lat))
	if absf(lon_m) < 1.0:
		return Vector3(NAN, NAN, NAN)
	var count := n
	if ring[0].is_equal_approx(ring[n - 1]):
		count = n - 1
	if count < 2:
		return Vector3(NAN, NAN, NAN)
	var best_d := INF
	var best := Vector2(NAN, NAN)
	for i in count:
		var a := ring[i]
		var b := ring[(i + 1) % count]
		var ax := (a.x - lon) * lon_m
		var ay := (a.y - lat) * M_PER_DEG_LAT
		var bx := (b.x - lon) * lon_m
		var by := (b.y - lat) * M_PER_DEG_LAT
		var vx := bx - ax
		var vy := by - ay
		var l2 := vx * vx + vy * vy
		var t := 0.0 if l2 <= 0.0 else clampf(-(ax * vx + ay * vy) / l2, 0.0, 1.0)
		var cx := ax + t * vx
		var cy := ay + t * vy
		var d := sqrt(cx * cx + cy * cy)
		if d < best_d:
			best_d = d
			best = Vector2(lon + cx / lon_m, lat + cy / M_PER_DEG_LAT)
	return Vector3(best.x, best.y, best_d)

## GeoJSON FeatureCollection. Coordinates are [lon, lat], the order used by
## the AMP polygon reader in Berry-Mappemonde/Blue-Intelligence. A broken
## feature is skipped. Nothing is filled in when a name or an id is absent.
## Geometry only: this does not check the provenance. load_boundaries goes
## through catalogue_from_text, which refuses a file without a cited source.
static func areas_from_text(text: String) -> Array:
	if text.strip_edges().is_empty():
		return []
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return []
	return areas_from_doc(parsed)

static func areas_from_doc(parsed: Dictionary) -> Array:
	var out: Array = []
	var features = parsed.get("features", [])
	if typeof(features) != TYPE_ARRAY:
		return out
	for feat in features:
		if typeof(feat) != TYPE_DICTIONARY:
			continue
		var geom = feat.get("geometry", {})
		if typeof(geom) != TYPE_DICTIONARY:
			continue
		var props = feat.get("properties", {})
		if typeof(props) != TYPE_DICTIONARY:
			props = {}
		var id := ""
		if props.has("site_id") and props["site_id"] != null:
			id = str(props["site_id"])
		elif props.has("SITE_ID") and props["SITE_ID"] != null:
			id = str(props["SITE_ID"])
		var area_name := ""
		if props.has("site_name") and props["site_name"] != null:
			area_name = str(props["site_name"])
		elif props.has("name") and props["name"] != null:
			area_name = str(props["name"])
		var polygons := _polygons_of(geom)
		if polygons.is_empty():
			continue
		out.append({"id": id, "name": area_name, "polygons": polygons})
	return out

## The provenance of a catalogue: {"ok", "reason", "source"}. ok is true only
## when every MPA_REQUIRED_KEYS entry is a non-empty string, source_url is an
## https:// URL with a real host (https_host_ok) and retrieved_at is a real
## ISO-8601 date or UTC date-time (iso_date_ok). reason names the field, for
## the refusal message.
static func catalogue_source(doc) -> Dictionary:
	if typeof(doc) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "not a JSON object", "source": {}}
	var missing: PackedStringArray = []
	var src := {}
	for k in MPA_REQUIRED_KEYS:
		var v = doc.get(k, null)
		if typeof(v) != TYPE_STRING or str(v).strip_edges().is_empty():
			missing.append(k)
		else:
			src[k] = str(v).strip_edges()
	if not missing.is_empty():
		return {"ok": false, "reason": "missing " + ", ".join(missing), "source": {}}
	if not str(src["source_url"]).to_lower().begins_with("https://"):
		return {"ok": false, "reason": "source_url is not an https:// URL", "source": {}}
	if not https_host_ok(str(src["source_url"])):
		return {"ok": false, "reason": "source_url has no valid host", "source": {}}
	if not iso_date_ok(str(src["retrieved_at"])):
		return {"ok": false, "reason": "retrieved_at is not a real ISO-8601 date", "source": {}}
	return {"ok": true, "reason": "", "source": src}

## True when url is https:// followed by a host name with at least one dot
## (letters, digits and hyphens per label), an optional numeric port, then
## nothing or a path, query or fragment. Rejects "https://", "https:///x",
## "https://?q=1" and a host made only of user info.
static func https_host_ok(url: String) -> bool:
	var u := url.strip_edges()
	if not u.to_lower().begins_with("https://"):
		return false
	var rest := u.substr(8)
	var end := rest.length()
	for ch in ["/", "?", "#"]:
		var i := rest.find(ch)
		if i != -1 and i < end:
			end = i
	var authority := rest.substr(0, end)
	var at := authority.rfind("@")
	if at != -1:
		authority = authority.substr(at + 1)
	var host := authority
	var colon := authority.rfind(":")
	if colon != -1:
		host = authority.substr(0, colon)
		var port := authority.substr(colon + 1)
		if not port.is_valid_int() or int(port) < 1 or int(port) > 65535:
			return false
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$")
	return re.search(host) != null

## True for a real calendar date YYYY-MM-DD, or that date followed by
## THH:MM[:SS[.fraction]] and Z or +00:00 (the UTC form tools/data_guard.py
## accepts). Rejects 2026-02-31, 2026-02-28junk and 2026/02/28.
static func iso_date_ok(text: String) -> bool:
	var re := RegEx.new()
	re.compile("^([0-9]{4})-([0-9]{2})-([0-9]{2})(T([0-9]{2}):([0-9]{2})(:([0-9]{2})(\\.[0-9]+)?)?(Z|\\+00:00))?$")
	var m := re.search(text.strip_edges())
	if m == null:
		return false
	var y := int(m.get_string(1))
	var mo := int(m.get_string(2))
	var d := int(m.get_string(3))
	if mo < 1 or mo > 12 or d < 1:
		return false
	var days := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	var leap := (y % 4 == 0 and y % 100 != 0) or y % 400 == 0
	var max_day: int = 29 if (mo == 2 and leap) else int(days[mo - 1])
	if d > max_day:
		return false
	if m.get_string(4) != "":
		if int(m.get_string(5)) > 23 or int(m.get_string(6)) > 59:
			return false
		if m.get_string(8) != "" and int(m.get_string(8)) > 59:
			return false
	return true

## A source dictionary is usable when it passes catalogue_source.
static func source_ok(src: Dictionary) -> bool:
	return bool(catalogue_source(src)["ok"])

## Fail closed: {"ok", "reason", "areas", "source"}. A file that is not a
## JSON object, or that lacks a cited source, gives ok false and no areas.
static func catalogue_from_text(text: String) -> Dictionary:
	if text.strip_edges().is_empty():
		return {"ok": false, "reason": "empty file", "areas": [], "source": {}}
	var parsed = JSON.parse_string(text)
	var prov := catalogue_source(parsed)
	if not bool(prov["ok"]):
		return {"ok": false, "reason": str(prov["reason"]), "areas": [], "source": {}}
	return {"ok": true, "reason": "", "areas": areas_from_doc(parsed), "source": prov["source"]}

## The log line of a refused catalogue.
static func refusal_line(file_name: String, reason: String) -> String:
	return "bmsail: MPA boundaries refused (%s: %s). Boundary sound off (n/a). A catalogue needs source_url, publisher, licence and retrieved_at." % [file_name, reason]

static func _polygons_of(geom: Dictionary) -> Array:
	var kind := str(geom.get("type", ""))
	var coords = geom.get("coordinates", [])
	var out: Array = []
	if kind == "Polygon":
		var rings := _rings_of(coords)
		if not rings.is_empty():
			out.append(rings)
	elif kind == "MultiPolygon" and typeof(coords) == TYPE_ARRAY:
		for poly in coords:
			var rings := _rings_of(poly)
			if not rings.is_empty():
				out.append(rings)
	return out

static func _rings_of(coords) -> Array:
	var rings: Array = []
	if typeof(coords) != TYPE_ARRAY:
		return rings
	for ring in coords:
		if typeof(ring) != TYPE_ARRAY or ring.size() < 4:
			continue
		var pts := PackedVector2Array()
		var ok := true
		for pt in ring:
			if typeof(pt) != TYPE_ARRAY or pt.size() < 2:
				ok = false
				break
			if not _is_number(pt[0]) or not _is_number(pt[1]):
				ok = false
				break
			var lon := float(pt[0])
			var lat := float(pt[1])
			if not is_finite(lon) or not is_finite(lat) or absf(lat) > 90.0:
				ok = false
				break
			pts.append(Vector2(lon, lat))
		if ok and pts.size() >= 4:
			rings.append(pts)
	return rings

static func _is_number(v) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT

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
	swell_player = _player3d("SwellPlayer", bridge)
	current_player = _player3d("CurrentPlayer", bridge)
	mpa_player = _player3d("MpaPlayer", bridge)
	wind_player.play()
	water_player.play()
	creak_player.play()
	swell_player.play()
	current_player.play()
	mpa_player.play()
	_wind_pb = wind_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_water_pb = water_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_creak_pb = creak_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_swell_pb = swell_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_current_pb = current_player.get_stream_playback() as AudioStreamGeneratorPlayback
	_mpa_pb = mpa_player.get_stream_playback() as AudioStreamGeneratorPlayback

func player_count() -> int:
	var n := 0
	for p in [wind_player, water_player, creak_player, swell_player, current_player, mpa_player]:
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
## scene_t_s is the same scene clock as that phase. Swell period and height, the
## current velocity (kn) and its towards-bearing, and the leg lat/lon are NaN
## when the bake or the catalogue does not have them.
func update(tws_kn: float, speed_kn: float, hs_m: float, sea: Dictionary, phase: float, scene_t_s: float = NAN, swell_period_s: float = NAN, swell_height_m: float = NAN, swell_from_deg: float = NAN, current_kn: float = NAN, current_towards_deg: float = NAN, lat_deg: float = NAN, lon_deg: float = NAN, heading_deg: float = NAN) -> void:
	set_targets(tws_kn, speed_kn, hs_m)
	set_swell(swell_period_s, swell_height_m, swell_from_deg)
	set_current(current_kn, current_towards_deg)
	_place_player(swell_player, _swell_from, heading_deg)
	_place_player(current_player, _current_towards, heading_deg)
	observe_position(lat_deg, lon_deg, heading_deg)
	feed_creaks(sea, phase, hs_m)
	if _wind_pb != null:
		_wind_pb.push_buffer(render_wind(_wind_pb.get_frames_available()))
	if _water_pb != null:
		_water_pb.push_buffer(render_water(_water_pb.get_frames_available()))
	if _creak_pb != null:
		_creak_pb.push_buffer(render_creak(_creak_pb.get_frames_available()))
	if _swell_pb != null:
		var n := _swell_pb.get_frames_available()
		var t0 := _take_swell_t0(scene_t_s)
		_swell_pb.push_buffer(render_swell(n, t0))
		_swell_audio_t = t0 + float(n) / MIX_RATE
	if _current_pb != null:
		_current_pb.push_buffer(render_current(_current_pb.get_frames_available()))
	if _mpa_pb != null:
		_mpa_pb.push_buffer(render_mpa(_mpa_pb.get_frames_available()))

func set_swell(period_s: float, height_m: float, from_deg: float) -> void:
	_swell_period = period_s if (is_finite(period_s) and period_s > 0.0) else NAN
	_swell_target = swell_gain(period_s, height_m)
	_swell_height = height_m if (is_finite(height_m) and height_m >= 0.0) else NAN
	_swell_from = from_deg if is_finite(from_deg) else NAN

func set_current(velocity_kn: float, towards_deg: float) -> void:
	_current_target = current_gain(velocity_kn)
	_current_kn = velocity_kn if (is_finite(velocity_kn) and velocity_kn >= 0.0) else NAN
	_current_hz = current_hz(velocity_kn)
	_current_towards = towards_deg if is_finite(towards_deg) else NAN

## Areas play only with a cited source (catalogue_source). Without one the
## catalogue is empty: fail closed, silent.
func set_areas(areas: Array, source: Dictionary = {}) -> void:
	if source_ok(source):
		_areas = areas
		_mpa_source = source.duplicate()
	else:
		_areas = []
		_mpa_source = {}
	_mpa_known = false
	_mpa_target = 0.0
	_mpa_bearing = NAN

func boundary_count() -> int:
	return _areas.size()

## Reads a GeoJSON catalogue. A missing file is an empty catalogue (silent),
## not a default park. A file without source_url, publisher, licence and
## retrieved_at is refused as a whole (fail closed): nothing loads, the layer
## stays silent, and mpa_refusal says why.
func load_boundaries(path: String) -> int:
	mpa_refusal = ""
	if not FileAccess.file_exists(path):
		set_areas([])
		return 0
	var cat := catalogue_from_text(FileAccess.get_file_as_string(path))
	if not bool(cat["ok"]):
		set_areas([])
		mpa_refusal = refusal_line(path.get_file(), str(cat["reason"]))
		push_warning(mpa_refusal)
		return 0
	set_areas(cat["areas"], cat["source"])
	return _areas.size()

func boundary_source() -> Dictionary:
	return _mpa_source.duplicate()

## True when this sample crosses a boundary. The first finite sample only
## records which side the boat is on: spawning inside is not a crossing.
## A missing position clears that memory and stays silent.
func observe_position(lat_deg: float, lon_deg: float, heading_deg: float) -> bool:
	if _areas.is_empty() or not is_finite(lat_deg) or not is_finite(lon_deg):
		_mpa_known = false
		_mpa_target = 0.0
		_mpa_bearing = NAN
		_mpa_name = ""
		_place_player(mpa_player, NAN, heading_deg)
		return false
	var hit := nearest_boundary(lon_deg, lat_deg, _areas)
	_mpa_name = str(hit["name"])
	_mpa_target = mpa_gain(float(hit["dist_m"]))
	_mpa_bearing = bearing_to_deg(lat_deg, lon_deg, float(hit["lat"]), float(hit["lon"]))
	_place_player(mpa_player, _mpa_bearing, heading_deg)
	var inside := bool(hit["inside"])
	var ping := false
	if _mpa_known and inside != _mpa_inside:
		start_boundary_ping()
		ping = true
	_mpa_known = true
	_mpa_inside = inside
	return ping

## HUD lines for the cues that are sounding now (muted or not). Empty when no
## swell, current or boundary cue is active.
func cue_lines_now(lang: String) -> PackedStringArray:
	var mpa_on := mpa_cue_active()
	return cue_lines(lang, {
		"swell_on": _swell_target > 0.0, "swell_period_s": _swell_period, "swell_height_m": _swell_height, "swell_from_deg": _swell_from,
		"current_on": _current_target > 0.0, "current_kn": _current_kn, "current_towards_deg": _current_towards,
		"mpa_on": mpa_on, "mpa_inside": _mpa_known and _mpa_inside, "mpa_name": _mpa_name,
		"mpa_publisher": str(_mpa_source.get("publisher", "")), "mpa_retrieved_at": str(_mpa_source.get("retrieved_at", "")),
	})

## True while the boundary tone or the crossing ping is sounding (muted or not).
func mpa_cue_active() -> bool:
	return not _areas.is_empty() and (_mpa_target > 0.0 or not _mpa_voice.is_empty())

## Pure: the cue lines for a state dictionary (keys as in cue_lines_now).
## Swell: one line with the baked period, height and direction. Current: one
## line with the baked speed and towards-bearing. Boundary: the area name (n/a
## when the catalogue has none), "approximate boundary, not an official limit",
## and the publisher and date of the catalogue.
static func cue_lines(lang: String, d: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = []
	if bool(d.get("swell_on", false)):
		out.append(UiStrings.s("cue_swell", lang) % [HudPanel.fmt(float(d.get("swell_period_s", NAN))), HudPanel.fmt(float(d.get("swell_height_m", NAN)), 2), HudPanel.fmt(float(d.get("swell_from_deg", NAN)), 0)])
	if bool(d.get("current_on", false)):
		out.append(UiStrings.s("cue_current", lang) % [HudPanel.fmt(float(d.get("current_kn", NAN))), HudPanel.fmt(float(d.get("current_towards_deg", NAN)), 0)])
	if bool(d.get("mpa_on", false)):
		var nm := cue_cut(str(d.get("mpa_name", "")), CUE_NAME_MAX)
		out.append(UiStrings.s("cue_mpa_inside" if bool(d.get("mpa_inside", false)) else "cue_mpa_near", lang) % (nm if nm != "" else "n/a"))
		out.append(UiStrings.s("cue_mpa_note", lang))
		var pub := cue_cut(str(d.get("mpa_publisher", "")), CUE_PUBLISHER_MAX)
		var day := str(d.get("mpa_retrieved_at", "")).substr(0, 10)
		out.append(UiStrings.s("cue_mpa_source", lang) % [pub if pub != "" else "n/a", day if day != "" else "n/a"])
	return out

static func cue_cut(text: String, n: int) -> String:
	var t := text.strip_edges()
	if t.length() <= n:
		return t
	return t.substr(0, n - 1).strip_edges() + "…"

func start_boundary_ping() -> void:
	var total := int(MPA_PING_S * MIX_RATE)
	_mpa_voice = {"left": total, "total": total, "phase": 0.0}

func _place_player(player: AudioStreamPlayer3D, bearing_deg: float, heading_deg: float) -> void:
	if player == null:
		return
	player.position = source_local_offset(bearing_deg, heading_deg, SOURCE_DISTANCE_M)

func _take_swell_t0(scene_t_s: float) -> float:
	if not is_finite(scene_t_s):
		return _swell_audio_t
	# Resync when the scene clock restarts, or when the buffer fell behind.
	if not _swell_synced or scene_t_s + 0.05 < _swell_audio_t or scene_t_s > _swell_audio_t + 0.5:
		_swell_audio_t = scene_t_s
		_swell_synced = true
	return _swell_audio_t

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

## Review fix on PR #31: a new layer whose target and gain are both 0 (and,
## for the boundary, with no ping playing) writes a zero buffer without the
## per-sample loop. The output is the same exact 0 the loop would write; the
## mute master still moves, so a later un-mute fades in as before.
func _silent(n: int, layer: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(n)
	_master[layer] = move_toward(_master[layer], 0.0 if muted else 1.0, float(n) / (MUTE_FADE_S * MIX_RATE))
	return out

## Audible swell: the carrier is a design tone, the hump repeats once per
## baked period. t0 is the scene time of sample 0. An unusable period writes
## exact zeros (the gain target is already 0).
func render_swell(n: int, t0: float = 0.0) -> PackedVector2Array:
	if _swell_target == 0.0 and _swell_g == 0.0:
		return _silent(n, Layer.SWELL)
	var out := PackedVector2Array()
	out.resize(n)
	var step := 1.0 / (GAIN_SLEW_S * MIX_RATE)
	var m := _master[Layer.SWELL]
	var period := _swell_period
	var usable := is_finite(period) and period > 0.0
	var start := t0 if is_finite(t0) else 0.0
	for i in n:
		_swell_g = move_toward(_swell_g, _swell_target, step)
		m = move_toward(m, 0.0 if muted else 1.0, 1.0 / (MUTE_FADE_S * MIX_RATE))
		var s := 0.0
		if usable and _swell_target > 0.0:
			var t := start + float(i) / MIX_RATE
			var env := swell_envelope(t, period)
			s = sin(TAU * SWELL_CARRIER_HZ * t) * env * _swell_g * m
		out[i] = Vector2(s, s)
	_master[Layer.SWELL] = m
	return out

## Steady tone while a finite positive current is set. The 3D offset is the
## player's position, not this buffer.
func render_current(n: int) -> PackedVector2Array:
	if _current_target == 0.0 and _current_g == 0.0:
		return _silent(n, Layer.CURRENT)
	var out := PackedVector2Array()
	out.resize(n)
	var step := 1.0 / (GAIN_SLEW_S * MIX_RATE)
	var m := _master[Layer.CURRENT]
	var hz := _current_hz
	for i in n:
		_current_g = move_toward(_current_g, _current_target, step)
		m = move_toward(m, 0.0 if muted else 1.0, 1.0 / (MUTE_FADE_S * MIX_RATE))
		var s := 0.0
		if hz > 0.0 and _current_target > 0.0:
			_current_phase = fposmod(_current_phase + hz / MIX_RATE, 1.0)
			s = sin(TAU * _current_phase) * _current_g * m
		out[i] = Vector2(s, s)
	_master[Layer.CURRENT] = m
	return out

## Boundary tone plus a one-shot ping. Far from every ring, and with no ping
## playing, the buffer is silent.
func render_mpa(n: int) -> PackedVector2Array:
	if _mpa_target == 0.0 and _mpa_g == 0.0 and _mpa_voice.is_empty():
		return _silent(n, Layer.MPA)
	var out := PackedVector2Array()
	out.resize(n)
	var step := 1.0 / (GAIN_SLEW_S * MIX_RATE)
	var m := _master[Layer.MPA]
	for i in n:
		_mpa_g = move_toward(_mpa_g, _mpa_target, step)
		m = move_toward(m, 0.0 if muted else 1.0, 1.0 / (MUTE_FADE_S * MIX_RATE))
		var s := 0.0
		if _mpa_target > 0.0:
			_mpa_phase = fposmod(_mpa_phase + MPA_TONE_HZ / MIX_RATE, 1.0)
			s = sin(TAU * _mpa_phase) * _mpa_g * m
		if not _mpa_voice.is_empty():
			var left := int(_mpa_voice["left"])
			var total := int(_mpa_voice["total"])
			var t := float(total - left) / MIX_RATE
			var phase := fposmod(float(_mpa_voice["phase"]) + MPA_PING_HZ / MIX_RATE, 1.0)
			_mpa_voice["phase"] = phase
			var env := exp(-t / 0.05) * minf(t / 0.005, 1.0)
			s += sin(TAU * phase) * env * MPA_GAIN_MAX * m
			left -= 1
			if left <= 0:
				_mpa_voice = {}
			else:
				_mpa_voice["left"] = left
		out[i] = Vector2(s, s)
	_master[Layer.MPA] = m
	return out
