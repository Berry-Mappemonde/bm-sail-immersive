extends Node3D
## Spike scene: cockpit view of a generic 46 ft cruising catamaran on a short real
## route leg. Wind and sea come from baked REAL data (tools/bake_weather.py); the
## source, mode and date are ALWAYS on screen. No data is invented: missing -> "n/a".
##
## Desktop / emulator-without-XR keys:  B/N = previous/next baked departure date,
## L = FR/EN, M = sound on/off (PICO-26), Space = pause, [ / ] = voyage time scale.
## PICO-31 date list (world-locked): comma toggles, period / slash highlight, Enter chooses. XR: A/B = next/previous date,
## grip = language, right system button (select_button) = sound on/off. Debug builds: Shift+F3, or menu+select on one controller,
## toggles the performance overlay (hidden until then). See docs/PERF.md.
## Helm and sheet (PICO-41, helm_input.gd): A/D or ←/→ helm, W/S sheet, C centre,
## P autopilot; gamepad and XR bindings in docs/CONTROLS.md.
## PICO-43 (route_stops.gd, docs/ROUTES.md): O = stop at the active port / cast off,
## I = port diagnostics panel (only while stopped at a port), J = next catalogue port.

const KN_TO_MS := 0.514444
const BANNER_CLIMO_COLOR := Color(1.0, 0.6, 0.1)
const COCKPIT_SCENE := preload("res://scenes/cockpit.tscn")

var store := WeatherStore.new()
var picker := SailDatePicker.new()
var polar := Polar.new()
var physics := BoatPhysics.new()
var phys_state := BoatPhysics.start_state()
var helm := HelmInput.new()
var xr_hands := {}
var leg: Dictionary = {}
var files: Array[String] = []
var file_idx := 0
var lang := UiStrings.lang_for_locale(OS.get_locale())   # PICO-42: fr* locale -> fr, else en
var paused := false
var time_scale := 120.0     # 1 s of scene = 2 min of voyage
var sim_s := 0.0            # scene seconds since departure (scaled -> voyage seconds)
var progress_nm := 0.0
var scene_t := 0.0

var boat: Boat
var ocean: OceanSurface
var sail_wake: RefCounted
var cam: Camera3D
var sky_sun: SkySun
var xr_origin: XROrigin3D
var hud: Label3D
var banner: Label3D
var date_list: Label3D
var hud_panel := HudPanel.new()   # PICO-42 Credits panel (K, or left menu button)
var _credits_shown := ""
var _menu_chord := false
var date_list_open := false
var date_highlight := 0
var selected_date := ""
var no_data := false
var shown_label_en := ""
var shown_label_fr := ""
var sound: SoundScape   # PICO-26 generated soundscape and mute (sound_scape.gd)
var route := RouteStops.new()   # PICO-43 route catalogue, port state, port-only diagnostics panel
var _port_shown := ""
var _heading := 0.0
var _boat_speed_kn := NAN
var _heel_deg := NAN
var _leeway_deg := NAN
var _trim_target := NAN

func _ready() -> void:
	polar.load_csv("res://data/cruising-cat-46-estimate.txt")
	physics.polar = polar
	leg = JSON.parse_string(FileAccess.get_file_as_string("res://data/leg-larochelle-60nm.json"))
	route.load_file(RouteStops.CATALOGUE_PATH)
	files = WeatherStore.list_baked()
	picker.build(files)
	_build_world()
	_try_start_xr()
	_build_audio()
	if files.is_empty():
		push_error("no baked weather file in res://data")
	else:
		# Open directly in the cockpit, on the first baked date.
		_load_index(0)

# ---------------------------------------------------------------- world --
func _build_world() -> void:
	sky_sun = $SkySun as SkySun

	boat = Boat.new()
	add_child(boat)
	var cockpit := COCKPIT_SCENE.instantiate() as CockpitLayout
	cockpit.name = "Cockpit"
	boat.add_child(cockpit)

	# Ocean mesh, LOD and shader: OceanSurface (PICO-23). Visual only.
	ocean = OceanSurface.new()
	add_child(ocean)
	sail_wake = preload("res://scripts/sail_wake.gd").new()
	sail_wake.attach(boat)

	# PICO-31: baked-date list, world-locked on the boat (not on the camera).
	date_list = Label3D.new()
	date_list.position = Vector3(0.85, 1.15, -0.7)
	date_list.pixel_size = 0.0014
	date_list.font_size = 42
	date_list.outline_size = 10
	date_list.no_depth_test = true
	date_list.visible = false
	boat.add_child(date_list)

	# XR origin on the cockpit anchor. Seated is the PICO-10 default.
	# That anchor keeps the existing design height (not a measured eye height).
	# Local / seated OpenXR puts the tracked head on this node.
	# Standing is CockpitLayout.USE_STANDING_ORIGIN or BMSAIL_STANDING_ORIGIN=1.
	# The UI toggle is PICO-51. The camera local Y = 1.6 is the existing
	# desktop offset; XRCamera3D tracking replaces it while Viewport.use_xr is true.
	xr_origin = XROrigin3D.new()
	var origin_anchor := cockpit.get_node(cockpit.selected_origin_name()) as Node3D
	origin_anchor.add_child(xr_origin)
	cam = XRCamera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	cam.far = 3000.0
	xr_origin.add_child(cam)

	# HUD: world-locked slightly below eye level in front of the camera.
	# Big pixel_size and an outline so it stays legible on a 1080p screen capture.
	hud = Label3D.new()
	hud.position = Vector3(0, -0.32, -1.5)
	hud.pixel_size = HudPanel.STRIP_PIXEL_SIZE
	hud.font_size = HudPanel.STRIP_FONT_SIZE   # PICO-42: >= 4.3 % cap height at 1080p (see docs/CONTROLS.md)
	hud.line_spacing = HudPanel.LINE_SPACING_PX
	hud.outline_size = 16
	hud.modulate = Color(1, 1, 1)
	hud.no_depth_test = true
	hud.render_priority = 10
	cam.add_child(hud)
	banner = Label3D.new()
	banner.position = Vector3(0, 0.42, -1.5)
	banner.pixel_size = HudPanel.BANNER_PIXEL_SIZE
	banner.font_size = HudPanel.BANNER_FONT_SIZE
	banner.outline_size = 18
	# PICO-42: a long mode label (reanalysis, climatology) wraps to a second line
	# instead of running off both sides of the view. Size unchanged.
	banner.width = HudPanel.BANNER_WRAP_PX
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.no_depth_test = true
	banner.render_priority = 10
	cam.add_child(banner)
	hud_panel.attach(boat, cam)
	route.attach(boat, cam)

func _try_start_xr() -> void:
	# Session lifecycle is xr_boot.gd, a child of this scene (not an autoload).
	# No runtime: that script leaves use_xr off, so this cockpit camera stays.
	var boot := preload("res://scripts/xr_boot.gd").new()
	boot.name = "XRBoot"
	add_child(boot)
	boot.start()
	# Controller buttons (names from the default OpenXR action map).
	for hand in ["left_hand", "right_hand"]:
		var c := XRController3D.new()
		c.tracker = hand
		c.button_pressed.connect(_on_xr_button.bind(hand))
		c.button_released.connect(_on_xr_button_released.bind(hand))
		xr_origin.add_child(c)
		xr_hands[hand] = c
	var probe := preload("res://scripts/perf_probe.gd").new()
	probe.name = "PerfProbe"
	add_child(probe)

func _on_xr_button(name: String, hand: String) -> void:
	match name:
		"ax_button": _load_index(file_idx + 1)
		"by_button": _load_index(file_idx - 1)
		"grip_click": _toggle_lang()
		"menu_button":
			# PICO-42: left menu button toggles Credits on release, unless the
			# select button was pressed meanwhile (menu+select is the debug perf overlay).
			if hand == "left_hand":
				_menu_chord = false
		"select_button":
			# PICO-26: the right hand's select button is the mute toggle (no chord on that
			# hand: right menu is not bound on the PICO 4 profile). Left stays the chord.
			if hand == "right_hand":
				_toggle_mute()
			else:
				_menu_chord = true
		"primary_click":
			if hand == "right_hand":
				helm.centre()
			else:
				helm.toggle_autopilot()

func _on_xr_button_released(name: String, hand: String) -> void:
	if name == "menu_button" and hand == "left_hand" and not _menu_chord:
		_toggle_credits()

## XR thumbstick X (either hand, the stronger one) and triggers
## (right = sheet in, left = sheet out). Names from openxr_action_map.tres.
func _xr_axes() -> Vector2:
	var helm_x := 0.0
	var sheet := 0.0
	for hand in xr_hands:
		var c := xr_hands[hand] as XRController3D
		if c == null or not c.get_is_active():
			continue
		var x := c.get_vector2("primary").x
		if absf(x) > absf(helm_x):
			helm_x = x
		var trig := c.get_float("trigger")
		if absf(trig) >= HelmInput.XR_DEADZONE:
			sheet += trig if hand == "right_hand" else -trig
	return Vector2(helm_x, sheet)

# ---------------------------------------------------------------- audio --
func _build_audio() -> void:
	# PICO-26: three generated layers (wind, water, creaks), see sound_scape.gd and docs/AUDIO.md.
	sound = SoundScape.new()
	sound.name = "SoundScape"
	add_child(sound)
	sound.attach(boat)

func _toggle_mute() -> void:
	sound.toggle_muted()

# ----------------------------------------------------------------- data --
func _load_index(i: int) -> void:
	if files.is_empty():
		return
	file_idx = posmod(i, files.size())
	var path := files[file_idx]
	var dep := ""
	var cat := picker.index_of_path(path)
	if cat >= 0:
		dep = str(picker.entries[cat]["departure_date_utc"])
	_apply_date(dep if dep != "" else "")

## Load the baked file that covers requested_date, or the labelled no-data state.
func _apply_date(requested_date: String) -> void:
	var clock := SailDatePicker.utc_today()
	var result := picker.resolve(requested_date, clock)
	selected_date = requested_date.substr(0, 10)
	shown_label_en = picker.label_of(result, "en")
	shown_label_fr = picker.label_of(result, "fr")
	sim_s = 0.0
	progress_nm = 0.0
	phys_state = BoatPhysics.start_state()
	helm.reset()
	_boat_speed_kn = NAN
	_heel_deg = NAN
	_leeway_deg = NAN
	if bool(result["no_data"]) or str(result["path"]) == "":
		no_data = true
		store.data = {}
		store.path = ""
		_refresh_date_list()
		print("no data for ", selected_date)
		return
	no_data = false
	var path := str(result["path"])
	if not store.load_file(path):
		no_data = true
		store.data = {}
		store.path = ""
		shown_label_en = SailDatePicker.NO_DATA_EN
		shown_label_fr = SailDatePicker.NO_DATA_FR
		push_error("cannot load " + path)
		_refresh_date_list()
		return
	var idx := files.find(path)
	if idx >= 0:
		file_idx = idx
	date_highlight = int(result["index"])
	_refresh_date_list()
	print("loaded ", path, " mode=", store.mode(), " date=", selected_date)

func _refresh_date_list() -> void:
	if date_list == null:
		return
	date_list.visible = date_list_open
	if not date_list_open:
		return
	var selected := picker.index_of_path(store.path) if not no_data else -1
	date_list.text = picker.list_text(lang, selected, date_highlight, SailDatePicker.utc_today())

func _move_highlight(step: int) -> void:
	if picker.entries.is_empty():
		return
	date_highlight = posmod(date_highlight + step, picker.entries.size())
	_refresh_date_list()

func _choose_highlight() -> void:
	if picker.entries.is_empty():
		return
	date_highlight = clampi(date_highlight, 0, picker.entries.size() - 1)
	_apply_date(str(picker.entries[date_highlight]["departure_date_utc"]))

func _toggle_lang() -> void:
	lang = "en" if lang == "fr" else "fr"
	_refresh_date_list()

func _toggle_credits() -> void:
	hud_panel.toggle()
	_credits_shown = ""

## PICO-43: stop at the active port (boat held, speed back to 0 kn, panel opens)
## or cast off (panel closes and cannot be opened underway).
func _toggle_port() -> void:
	route.toggle_at_port()
	if route.at_port:
		phys_state = BoatPhysics.start_state()
		_boat_speed_kn = 0.0
		hud_panel.set_open(false)
	_port_shown = ""

func _toggle_port_panel() -> void:
	route.toggle_panel()
	if route.panel_visible():
		hud_panel.set_open(false)
	_port_shown = ""

func _next_port() -> void:
	route.next_port(1)
	_port_shown = ""

func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("helm_centre"):
		helm.centre()
		return
	if ev.is_action_pressed("toggle_autopilot"):
		helm.toggle_autopilot()
		return
	if ev.is_action_pressed("toggle_mute"):
		_toggle_mute()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_N: _load_index(file_idx + 1)
			KEY_B: _load_index(file_idx - 1)
			KEY_L: _toggle_lang()
			KEY_K: _toggle_credits()
			KEY_O: _toggle_port()
			KEY_I: _toggle_port_panel()
			KEY_J: _next_port()
			KEY_SPACE: paused = not paused
			KEY_BRACKETRIGHT: time_scale = minf(time_scale * 2.0, 3600.0)
			KEY_BRACKETLEFT: time_scale = maxf(time_scale * 0.5, 1.0)
			KEY_COMMA:
				date_list_open = not date_list_open
				_refresh_date_list()
			KEY_PERIOD:
				if date_list_open:
					_move_highlight(1)
			KEY_SLASH:
				if date_list_open:
					_move_highlight(-1)
			KEY_ENTER, KEY_KP_ENTER:
				if date_list_open:
					_choose_highlight()

# ---------------------------------------------------------------- frame --
func _course_at(nm: float) -> float:
	var pts: Array = leg["points"]
	for i in range(pts.size() - 1):
		if nm >= pts[i]["nm"] and nm <= pts[i + 1]["nm"] and pts[i]["course_deg"] != null:
			return float(pts[i]["course_deg"])
	return float(pts[0]["course_deg"])

func _fmt(v: float, d := 1) -> String:
	return "n/a" if is_nan(v) else ("%." + str(d) + "f") % v

func _process(dt: float) -> void:
	scene_t += dt
	if no_data or store.data.is_empty():
		_push_sun()
		if sail_wake != null:
			sail_wake.apply(NAN, true, NAN, {"absent": true}, NAN)
		sound.update(NAN, NAN, NAN, {"absent": true}, NAN)
		_update_hud(NAN, NAN, NAN, NAN, NAN, NAN, NAN)
		return
	var hour := sim_s / 3600.0
	_push_sun()
	var tws := store.at(progress_nm, hour, "wind_speed_10m")
	var wdir := store.at(progress_nm, hour, "wind_direction_10m")
	var gust := store.at(progress_nm, hour, "wind_gusts_10m")
	var hs := store.at(progress_nm, hour, "wave_height")
	var wvdir := store.at(progress_nm, hour, "wave_direction")
	var wvper := store.at(progress_nm, hour, "wave_period")

	# Helm (PICO-41): autopilot follows the leg course; manual helm offsets it.
	# The helmed heading is rate-capped (comfort) and is the heading for TWA.
	var keys := HelmInput.read_actions()
	var xr := _xr_axes()
	var helm_axis := HelmInput.merge_axis(keys.x, xr.x)
	var sheet_axis := HelmInput.merge_axis(keys.y, xr.y)
	var helmed := helm.update_helm(_course_at(progress_nm), helm_axis, dt)
	if is_finite(helmed):
		_heading = helmed
	var twa := NAN
	if not is_nan(tws):
		twa = HelmInput.twa_deg(wdir, _heading)   # + = wind from starboard
	_trim_target = Boat.trim_target_deg(twa)
	helm.update_sheet(sheet_axis, _trim_target, dt)
	if is_finite(twa):
		boat.set_boom(helm.boom_deg(_trim_target), twa < 0.0)
	# Speed lag on sim time: the voyage clock goes in, paused is 0 s.
	# PICO-43: stopped at a port holds the boat like a pause (no voyage time, no distance, 0 kn).
	var held := paused or route.at_port
	if route.at_port:
		dt = 0.0
	var step := physics.step(phys_state, twa, tws, hs, 0.0 if paused else dt, time_scale)
	_boat_speed_kn = float(step["speed_kn"])
	_heel_deg = float(step["heel_deg"])
	_leeway_deg = float(step["leeway_deg"])

	# Unknown speed is n/a on the HUD. Distance for that frame is 0.
	# sim_dt_s and distance_nm already include SIM_TIME_SCALE and time_scale.
	var sailed_kn := _boat_speed_kn if is_finite(_boat_speed_kn) else 0.0
	if not held:
		sim_s += float(step["sim_dt_s"])
		progress_nm += float(step["distance_nm"])
		var L := float(leg["length_nm"])
		if progress_nm >= L or sim_s >= 48.0 * 3600.0:
			_load_index(file_idx)   # leg finished: restart the same date (spike behaviour)
			return

	# Boat moves at its REAL speed through the world (no time scale on the visuals).
	# Leeway shifts the track. rotation.y stays on the route heading.
	var track := _heading
	if is_finite(_leeway_deg):
		track = _heading + _leeway_deg
	var fwd := Vector3(sin(deg_to_rad(track)), 0.0, -cos(deg_to_rad(track)))
	boat.rotation.y = -deg_to_rad(_heading)
	if not held:
		boat.position += fwd * sailed_kn * KN_TO_MS * dt
	# Unusable height, period, or direction: flat sea. No guessed swell.
	# `per` is the only data-derived divisor in this file. It is used only when
	# it is finite and strictly positive (a period of 0 would make the phase NaN).
	var sea := SeaState.resolve(hs, wvper, wvdir)
	var per: float = float(sea["per"])
	var ph := NAN   # wave phase, also the creak trigger (sound_scape.gd); NaN = no wave motion
	if bool(sea["absent"]) or not is_finite(per) or per <= 0.0:
		boat.rotation.x = 0.0
		boat.rotation.z = 0.0
		boat.position.y = 0.0
	else:
		var h: float = float(sea["hs"])
		var rel := deg_to_rad(float(sea["dir"]) - _heading)
		ph = TAU * scene_t / per
		boat.rotation.x = sin(ph) * deg_to_rad(1.6 * h) * absf(cos(rel))
		boat.rotation.z = sin(ph + 1.2) * deg_to_rad(1.8 * h) * absf(sin(rel))
		boat.position.y = sin(ph) * 0.35 * h

	# Heel estimate, on this node. Not applied inside boat.gd.
	if is_finite(_heel_deg):
		boat.rotation.z += deg_to_rad(_heel_deg)

	# Ocean follows the boat and draws the baked sea (absent = flat, no foam).
	# Uniforms stay finite inside OceanSurface.uniforms_for. Visual only.
	ocean.follow(boat.position)
	ocean.apply_sea(sea, scene_t)
	if sail_wake != null:
		var boom_now := helm.boom_deg(_trim_target) if is_finite(twa) else NAN
		sail_wake.apply(boom_now, twa < 0.0, _boat_speed_kn, sea, _heel_deg)

	sound.update(tws, _boat_speed_kn, hs, sea, ph)
	_update_hud(tws, wdir, gust, hs, wvdir, wvper, twa)

## Active baked sample: voyage seconds and the leg position at progress_nm.
## Missing time or position is n/a inside SkySun. No date is invented here.
func _push_sun() -> void:
	if sky_sun == null:
		return
	var sample := SkySun.baked_sample(store.data, leg, progress_nm, sim_s)
	sky_sun.set_sample(float(sample["utc_unix"]), float(sample["lat_deg"]), float(sample["lon_deg"]), bool(sample["ok"]))


func _update_hud(tws: float, wdir: float, gust: float, hs: float, wvdir: float, wvper: float, twa: float) -> void:
	var t := shown_label_fr if lang == "fr" else shown_label_en
	if t == "":
		t = store.label(lang)
	var dep_shown := selected_date if selected_date != "" else store.departure_date()
	var extra: PackedStringArray = []
	extra.append(BoatPhysics.hud_motion_line(lang, _heel_deg, _leeway_deg))
	extra.append(helm.helm_line(lang) + "  ·  " + HelmInput.trim_line(lang, helm.trim_state(_trim_target)))
	if sound != null and sound.is_muted():
		extra.append(UiStrings.s("sound_off", lang))
	if route.at_port and not route.panel_visible():
		extra.append(UiStrings.s("hud_at_port", lang))
	var sun_na := sky_sun != null and sky_sun.is_na
	var shown := HudPanel.strip(lang, {
		"mode_label": t, "date": dep_shown, "sim_s": sim_s,
		"tws": tws, "gust": gust, "wdir": wdir, "hs": hs, "wvper": wvper, "wvdir": wvdir,
		"speed_kn": _boat_speed_kn, "progress_nm": progress_nm, "leg_nm": float(leg["length_nm"]),
		"sun_na": sun_na, "extra": extra,
	})
	banner.text = str(shown["mode"])
	banner.modulate = BANNER_CLIMO_COLOR if (not no_data and store.mode() == "climatology") else Color(0.7, 1.0, 0.8)
	hud.text = str(shown["body"])
	hud_panel.set_aux(str(shown["aux"]))
	hud_panel.layout(banner, hud)
	# PICO-42: while the Credits panel is open the HUD labels behind it are hidden,
	# so no strip or secondary line shows around the panel.
	# PICO-43: same rule for the port diagnostics panel (shown only when stopped at a port).
	route.apply_visibility(hud_panel.is_open)
	var hud_on := not hud_panel.is_open and not route.panel_visible()
	hud.visible = hud_on
	banner.visible = hud_on
	hud_panel.aux.visible = hud_on
	if hud_panel.is_open:
		var ct := HudPanel.credits_text(lang, sun_na)
		if ct != _credits_shown:
			_credits_shown = ct
			hud_panel.set_text(ct)
		hud_panel.fit()
	if route.panel_visible() and not hud_panel.is_open:
		var ws: WeatherStore = store
		if no_data:
			ws = null
		var w := RouteStops.weather_at_port(ws, route.active_port(), sim_s / 3600.0)
		var pt := RouteStops.diag_text(lang, route.active_port(), route.active_leg(), route.source_label(), w, t, sim_s / 3600.0)
		_port_shown = pt
		route.set_text(pt)
