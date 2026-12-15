class_name SkySun
extends Node3D
## Visual sun and sky for the cockpit. Not a navigation instrument.
##
## Sun direction is the NOAA solar position for the active baked sample
## (UTC instant and the leg's lat/lon). The page that prints azimuth and
## elevation is https://gml.noaa.gov/grad/solcalc/ (read 2026-12-07). The
## equations are the ones in NOAA_Solar_Calculations_day.ods, documented at
## https://gml.noaa.gov/grad/solcalc/calcdetails.html (read the same day).
## The calculator page says it is for research and entertainment only, and
## that observed sunrise, sunset, and solar position may differ. The details
## page says it is for research and recreational use only, and that NOAA
## cannot certify the solar position. This node only aims a light. It does
## not output a course, a fix, or a safety claim.
##
## The background is one CC0 overcast HDRI (Kloofendal pure sky, Greg Zaal,
## Poly Haven). It has no solar disk, only a diffuse glow, so it is not
## yawed to follow the computed sun. Environment.sky_rotation is one Euler
## and cannot lift that glow in elevation without tilting the horizon.
## The DirectionalLight3D is the only sun. There is no moon light.
##
## Tone mapping stays Filmic (the curve already used by this scene, and the
## one the Godot 4.7 docs describe as film-like and a bit faster than AgX).
## Exposure is the documented default, 1.0, and does not auto-adjust.
## Below the horizon the sun energy and the HDRI energy are scaled down.
##
## A missing baked time or position uses a fixed default light and logs
## "bmsail: sun n/a". It never invents a date. Climatology bakes store an
## hour index `h` and no UTC stamp `t`, so they take that path.

const HDRI_PATH := "res://assets/sky/kloofendal_overcast_puresky_1k.hdr"
## The 2k Radiance download is 4335717 bytes, over the 4 MB export cap.
const HDRI_BYTE_CAP := 4000000
const EXPOSURE := 1.0
const DAY_SUN_ENERGY := 1.1
const NIGHT_SUN_ENERGY := 0.04
## The 1k file's zenith is about 1.6. At 1.0 the upper sky clips to white
## under Filmic, so the panorama multiplier stays below the exposure.
const DAY_SKY_ENERGY := 0.4
const NIGHT_SKY_ENERGY := 0.08
const DEFAULT_ELEVATION_DEG := 35.0
const DEFAULT_AZIMUTH_DEG := 140.0
const NA_LINE := "bmsail: sun n/a"
const CREDIT_EN := "Sky: Kloofendal Overcast (Pure Sky) by Greg Zaal, Poly Haven, CC0."
const CREDIT_FR := "Ciel : Kloofendal Overcast (Pure Sky), Greg Zaal, Poly Haven, CC0."

var is_na := false
var applied_elevation := DEFAULT_ELEVATION_DEG
var applied_azimuth := DEFAULT_AZIMUTH_DEG
var logged_lines: PackedStringArray = PackedStringArray()
var sun: DirectionalLight3D
var sky_mat: PanoramaSkyMaterial

var _na_logged := false
static var _utc_re: RegEx


func _ready() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky_mat = PanoramaSkyMaterial.new()
	sky_mat.filter = true
	sky_mat.energy_multiplier = DAY_SKY_ENERGY
	if ResourceLoader.exists(HDRI_PATH):
		sky_mat.panorama = load(HDRI_PATH)
	else:
		push_error("bmsail: sky hdri missing")
	sky.sky_material = sky_mat
	# 256 is the documented default. The 4.7 page says 512 and above is
	# hard on some hardware, and fast radiance filtering stops at 256.
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.sky_rotation = Vector3.ZERO
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = EXPOSURE
	var world := WorldEnvironment.new()
	world.name = "WorldEnvironment"
	world.environment = env
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = false
	sun.light_color = Color.WHITE
	add_child(sun)
	_apply(DEFAULT_ELEVATION_DEG, DEFAULT_AZIMUTH_DEG)


## valid is false when the bake has no UTC time or no lat/lon.
## The numbers are ignored in that case, including any caller guess.
func set_sample(utc_unix: float, lat_deg: float, lon_deg: float, valid: bool) -> void:
	if not valid or not is_finite(utc_unix) or not is_finite(lat_deg) or not is_finite(lon_deg) or absf(lat_deg) > 90.0:
		_apply_default()
		return
	var pos := solar_position(utc_unix, lat_deg, lon_deg)
	if not is_finite(pos.x) or not is_finite(pos.y):
		_apply_default()
		return
	_na_logged = false
	is_na = false
	_apply(pos.x, pos.y)


## Elevation (x) and azimuth (y), degrees. Azimuth is clockwise from north.
## Longitude is degrees east (negative west), matching the baked leg and the
## current NOAA page. utc_unix is a UTC Unix time.
static func solar_position(utc_unix: float, lat_deg: float, lon_deg: float) -> Vector2:
	if not is_finite(utc_unix) or not is_finite(lat_deg) or not is_finite(lon_deg):
		return Vector2(NAN, NAN)
	var whole := int(floor(utc_unix))
	var frac := utc_unix - float(whole)
	var dt := Time.get_datetime_dict_from_unix_time(whole)
	var minutes := float(dt["hour"]) * 60.0 + float(dt["minute"]) + (float(dt["second"]) + frac) / 60.0
	var jd := _julian_day(int(dt["year"]), int(dt["month"]), int(dt["day"]))
	# Time zone offset is 0 because the input is already UTC.
	var t := (jd + minutes / 1440.0 - 2451545.0) / 36525.0
	return _azimuth_elevation(t, minutes, lat_deg, lon_deg)


## Reads field names from the bake. Time is hours[].t (ISO UTC).
## Position is the leg points[].lat / points[].lon at points[].nm.
## Weather samples[].lat / samples[].lon are only a fallback.
## Climatology hours carry `h` and no `t`: that is missing, not a date.
static func baked_sample(weather: Dictionary, leg: Dictionary, progress_nm: float, voyage_s: float) -> Dictionary:
	var latlon := _track_lat_lon(leg.get("points", []), progress_nm)
	if is_nan(latlon.x):
		latlon = _track_lat_lon(weather.get("samples", []), progress_nm)
	var utc := _sample_unix(weather, progress_nm, voyage_s)
	if not is_finite(latlon.x) or not is_finite(latlon.y) or not is_finite(utc) or absf(latlon.x) > 90.0:
		return {"ok": false, "utc_unix": NAN, "lat_deg": NAN, "lon_deg": NAN}
	return {"ok": true, "utc_unix": utc, "lat_deg": latlon.x, "lon_deg": latlon.y}


## Leg position at progress_nm. x is latitude, y is longitude. NaN when the
## points do not carry a finite lat/lon. No position is invented.
static func track_lat_lon(points: Array, nm: float) -> Vector2:
	return _track_lat_lon(points, nm)

static func _track_lat_lon(pts: Array, nm: float) -> Vector2:
	if pts.is_empty() or not is_finite(nm):
		return Vector2(NAN, NAN)
	var parsed: Array[Vector3] = []
	for raw in pts:
		if typeof(raw) != TYPE_DICTIONARY:
			return Vector2(NAN, NAN)
		var pnm := _number(raw.get("nm"))
		var plat := _number(raw.get("lat"))
		var plon := _number(raw.get("lon"))
		if is_nan(pnm) or is_nan(plat) or is_nan(plon) or absf(plat) > 90.0:
			return Vector2(NAN, NAN)
		parsed.append(Vector3(pnm, plat, plon))
	var first := parsed[0]
	if nm <= first.x:
		return Vector2(first.y, first.z)
	var last := parsed[parsed.size() - 1]
	if nm >= last.x:
		return Vector2(last.y, last.z)
	for i in parsed.size() - 1:
		var a := parsed[i]
		var b := parsed[i + 1]
		if nm < a.x or nm > b.x:
			continue
		var span := b.x - a.x
		var t := 0.0 if span <= 0.0 else (nm - a.x) / span
		return Vector2(lerpf(a.y, b.y, t), lerpf(a.z, b.z, t))
	return Vector2(NAN, NAN)


static func _sample_unix(weather: Dictionary, nm: float, voyage_s: float) -> float:
	var samples: Array = weather.get("samples", [])
	if samples.is_empty() or not is_finite(voyage_s) or not is_finite(nm):
		return NAN
	var lo: Dictionary = {}
	var placed := false
	if samples.size() == 1 and typeof(samples[0]) == TYPE_DICTIONARY:
		lo = samples[0]
		placed = true
	for i in samples.size() - 1:
		if typeof(samples[i]) != TYPE_DICTIONARY or typeof(samples[i + 1]) != TYPE_DICTIONARY:
			return NAN
		var a_nm := _number(samples[i].get("nm"))
		var b_nm := _number(samples[i + 1].get("nm"))
		if is_nan(a_nm) or is_nan(b_nm):
			return NAN
		if nm >= a_nm and nm <= b_nm:
			lo = samples[i]
			placed = true
			break
	if not placed:
		return NAN
	var hours: Array = lo.get("hours", [])
	if hours.is_empty():
		return NAN
	# Same hour index as WeatherStore.at: round(voyage seconds / 3600).
	var hour := clampi(int(round(voyage_s / 3600.0)), 0, hours.size() - 1)
	var slot = hours[hour]
	if typeof(slot) != TYPE_DICTIONARY:
		return NAN
	var stamp = slot.get("t", null)
	if typeof(stamp) != TYPE_STRING:
		return NAN
	return _unix_from_utc(stamp)


static func _unix_from_utc(text: String) -> float:
	if _utc_re == null:
		_utc_re = RegEx.new()
		if _utc_re.compile("^(\\d{4})-(\\d{2})-(\\d{2})T(\\d{2}):(\\d{2})(?::(\\d{2}))?Z$") != OK:
			return NAN
	var found := _utc_re.search(text.strip_edges())
	if found == null:
		return NAN
	var sec_s := found.get_string(6)
	var month := int(found.get_string(2))
	var day := int(found.get_string(3))
	var hour := int(found.get_string(4))
	var minute := int(found.get_string(5))
	var second := 0 if sec_s.is_empty() else int(sec_s)
	if month < 1 or month > 12 or day < 1 or day > 31:
		return NAN
	if hour > 23 or minute > 59 or second > 59:
		return NAN
	return float(Time.get_unix_time_from_datetime_dict({
		"year": int(found.get_string(1)),
		"month": month,
		"day": day,
		"hour": hour,
		"minute": minute,
		"second": second,
	}))


static func _number(value) -> float:
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		var n := float(value)
		return n if is_finite(n) else NAN
	return NAN


## Gregorian JD at 0h UT, the same getJD the NOAA page uses.
## getJD(2000, 1, 1) is 2451544.5.
static func _julian_day(year: int, month: int, day: int) -> float:
	var y := year
	var m := month
	if m <= 2:
		y -= 1
		m += 12
	var a := int(floor(float(y) / 100.0))
	var b := 2 - a + int(floor(float(a) / 4.0))
	return floor(365.25 * float(y + 4716)) + floor(30.6001 * float(m + 1)) + float(day + b) - 1524.5


static func _azimuth_elevation(t: float, minutes_utc: float, lat: float, lon_east: float) -> Vector2:
	var terms := _sun_terms(t)
	var eq_time: float = terms["eq_time"]
	var decl: float = terms["decl"]
	# Spreadsheet true solar time, time zone 0: minutes + eqTime + 4*longitude.
	var solar_time := minutes_utc + eq_time + 4.0 * lon_east
	while solar_time > 1440.0:
		solar_time -= 1440.0
	var hour_angle := solar_time / 4.0 - 180.0
	if hour_angle < -180.0:
		hour_angle += 360.0
	var ha_rad := deg_to_rad(hour_angle)
	var lat_rad := deg_to_rad(lat)
	var dec_rad := deg_to_rad(decl)
	var csz := sin(lat_rad) * sin(dec_rad) + cos(lat_rad) * cos(dec_rad) * cos(ha_rad)
	csz = clampf(csz, -1.0, 1.0)
	var zenith := rad_to_deg(acos(csz))
	var az_denom := cos(lat_rad) * sin(deg_to_rad(zenith))
	var azimuth: float
	if absf(az_denom) > 0.001:
		var az_cos := (sin(lat_rad) * cos(deg_to_rad(zenith)) - sin(dec_rad)) / az_denom
		az_cos = clampf(az_cos, -1.0, 1.0)
		azimuth = 180.0 - rad_to_deg(acos(az_cos))
		if hour_angle > 0.0:
			azimuth = -azimuth
	else:
		azimuth = 180.0 if lat > 0.0 else 0.0
	if azimuth < 0.0:
		azimuth += 360.0
	var elevation := 90.0 - zenith + _refraction(90.0 - zenith)
	return Vector2(elevation, azimuth)


static func _sun_terms(t: float) -> Dictionary:
	var l0 := _wrap360(280.46646 + t * (36000.76983 + t * 0.0003032))
	# Mean anomaly is not wrapped. The spreadsheet leaves it past 360.
	var mean_anom := 357.52911 + t * (35999.05029 - 0.0001537 * t)
	var ecc := 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
	var mrad := deg_to_rad(mean_anom)
	var center := sin(mrad) * (1.914602 - t * (0.004817 + 0.000014 * t)) \
		+ sin(mrad * 2.0) * (0.019993 - 0.000101 * t) \
		+ sin(mrad * 3.0) * 0.000289
	var omega := deg_to_rad(125.04 - 1934.136 * t)
	var app_long := l0 + center - 0.00569 - 0.00478 * sin(omega)
	var seconds := 21.448 - t * (46.8150 + t * (0.00059 - t * 0.001813))
	var mean_obliq := 23.0 + (26.0 + seconds / 60.0) / 60.0
	var obliq := mean_obliq + 0.00256 * cos(omega)
	var decl_sin := sin(deg_to_rad(obliq)) * sin(deg_to_rad(app_long))
	var decl := rad_to_deg(asin(clampf(decl_sin, -1.0, 1.0)))
	var y := tan(deg_to_rad(obliq) / 2.0)
	y *= y
	var e_time := y * sin(2.0 * deg_to_rad(l0)) \
		- 2.0 * ecc * sin(mrad) \
		+ 4.0 * ecc * y * sin(mrad) * cos(2.0 * deg_to_rad(l0)) \
		- 0.5 * y * y * sin(4.0 * deg_to_rad(l0)) \
		- 1.25 * ecc * ecc * sin(2.0 * mrad)
	return {"decl": decl, "eq_time": rad_to_deg(e_time) * 4.0}


static func _refraction(elev: float) -> float:
	if elev > 85.0:
		return 0.0
	var te := tan(deg_to_rad(elev))
	var correction: float
	if elev > 5.0:
		correction = 58.1 / te - 0.07 / (te * te * te) + 0.000086 / (te * te * te * te * te)
	elif elev > -0.575:
		correction = 1735.0 + elev * (-518.2 + elev * (103.4 + elev * (-12.79 + elev * 0.711)))
	else:
		# The page script main.js uses -20.774. The day spreadsheet uses -20.772.
		# Divided by 3600, that is about 0.0000006 degrees. The three printed
		# reference cases are above this branch. -20.774 matches the printer.
		correction = -20.774 / te
	return correction / 3600.0


static func _wrap360(deg: float) -> float:
	var wrapped := fposmod(deg, 360.0)
	return 0.0 if wrapped == 360.0 else wrapped


func _apply_default() -> void:
	is_na = true
	if not _na_logged:
		_na_logged = true
		logged_lines.append(NA_LINE)
		print(NA_LINE)
	_apply(DEFAULT_ELEVATION_DEG, DEFAULT_AZIMUTH_DEG)


func _apply(elevation: float, azimuth: float) -> void:
	applied_elevation = elevation
	applied_azimuth = azimuth
	var night := elevation < 0.0
	if sun != null:
		sun.light_energy = NIGHT_SUN_ENERGY if night else DAY_SUN_ENERGY
		sun.light_color = Color.WHITE
		_aim(azimuth, elevation)
	if sky_mat != null:
		sky_mat.energy_multiplier = NIGHT_SKY_ENERGY if night else DAY_SKY_ENERGY


## North is -Z, east is +X, up is +Y. The light shines along its -Z.
func _aim(azimuth_deg: float, elevation_deg: float) -> void:
	var az := deg_to_rad(azimuth_deg)
	var el := deg_to_rad(elevation_deg)
	var sun_dir := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	var up := Vector3.UP
	if absf(sun_dir.y) > 0.999:
		up = Vector3.FORWARD
	sun.look_at(sun.global_position - sun_dir, up)
