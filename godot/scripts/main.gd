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
## PICO-45 (docs/GAME-DESIGN.md): cockpit menu (xr_menu.gd: Tab, gamepad Start, or
## hold the left Menu button 0.6 s; ray + trigger, ↑/↓ + Enter, D-pad + A), Free sail
## (the default), Regatta against two deterministic ghosts (ghost_agent.gd) and
## Staged legs (stage_list.gd); run state, ranking and results (scenario_run.gd);
## leg progress credit distance × cos(helm offset) (leg_progress.gd).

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
## Free sail voyage clock default (1 s of scene = 2 min of voyage), unchanged since the spike.
const DEFAULT_TIME_SCALE := 120.0
var time_scale := DEFAULT_TIME_SCALE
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
var run := ScenarioRun.new()   # PICO-45 scenario state (Free sail = idle)
var ghosts: Array[GhostAgent] = []
var beacons: Array[GhostBeacon] = []
var menu := XrMenu.new()   # PICO-45 cockpit menu
var ray_lines := {}
var _results_shown := ""

func _ready() -> void:
	polar.load_csv("res://data/cruising-cat-46-estimate.txt")
	physics.polar = polar
	leg = JSON.parse_string(FileAccess.get_file_as_string("res://data/leg-larochelle-60nm.json"))
	route.load_file(RouteStops.CATALOGUE_PATH)
	for pair in [[ScenarioRun.ID_GHOST_A, GhostAgent.POLICY_COURSE], [ScenarioRun.ID_GHOST_B, GhostAgent.POLICY_VMG]]:
		var g := GhostAgent.new()
		g.setup(str(pair[0]), str(pair[1]), polar)
		ghosts.append(g)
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
	menu.attach(boat, cam)
	# PICO-45 ghost beacons: home-made primitives (ghost_beacon.gd), hidden outside a Regatta run.
	for colour in [Color(1.0, 0.55, 0.1), Color(0.75, 0.35, 1.0)]:
		var b := GhostBeacon.new()
		b.build(colour)
		b.visible = false
		add_child(b)
		beacons.append(b)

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
		var ray := XrMenu.make_ray_line()
		c.add_child(ray)
		ray_lines[hand] = ray
	var probe := preload("res://scripts/perf_probe.gd").new()
	probe.name = "PerfProbe"
	add_child(probe)

func _on_xr_button(name: String, hand: String) -> void:
	# PICO-42: left menu button toggles Credits on release, unless the select button
	# was pressed meanwhile (menu+select is the debug perf overlay). PICO-45: held
	# XrMenu.LONG_PRESS_S it opens the cockpit menu instead (xr_menu.gd).
	if name == "menu_button" and hand == "left_hand":
		menu.menu_press()
		return
	if name == "select_button" and hand == "left_hand":
		menu.menu_chord_press()
		return
	if menu.is_open:
		# Modal: the trigger activates the highlighted row; grip still switches FR/EN.
		match name:
			"trigger_click": _menu_activate()
			"grip_click": _toggle_lang()
		return
	match name:
		"ax_button":
			if not run.locks_active():
				_load_index(file_idx + 1)
		"by_button":
			if not run.locks_active():
				_load_index(file_idx - 1)
		"grip_click": _toggle_lang()
		"select_button":
			# PICO-26: the right hand's select button is the mute toggle (no chord on that
			# hand: right menu is not bound on the PICO 4 profile). Left stays the chord.
			if hand == "right_hand":
				_toggle_mute()
		"primary_click":
			_note_helm_input()
			if hand == "right_hand":
				helm.centre()
			else:
				helm.toggle_autopilot()

func _on_xr_button_released(name: String, hand: String) -> void:
	if name == "menu_button" and hand == "left_hand":
		if menu.menu_release() == "short":
			if menu.is_open:
				_close_menu()
			else:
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

## PICO-45: left and right trigger values (0 when a controller is not active),
## for the sheet re-arm after the menu closes.
func _xr_triggers() -> Vector2:
	var out := Vector2.ZERO
	for hand in xr_hands:
		var c := xr_hands[hand] as XRController3D
		if c == null or not c.get_is_active():
			continue
		if hand == "left_hand":
			out.x = c.get_float("trigger")
		else:
			out.y = c.get_float("trigger")
	return out

## PICO-45: strongest thumbstick Y of either hand (menu highlight stepping).
func _xr_stick_y() -> float:
	var y := 0.0
	for hand in xr_hands:
		var c := xr_hands[hand] as XRController3D
		if c == null or not c.get_is_active():
			continue
		var v := c.get_vector2("primary").y
		if absf(v) > absf(y):
			y = v
	return y

# ---------------------------------------------------------------- audio --
func _build_audio() -> void:
	# PICO-26 layers plus swell, current and MPA boundaries (sound_scape.gd, docs/AUDIO.md).
	sound = SoundScape.new()
	sound.name = "SoundScape"
	add_child(sound)
	sound.attach(boat)
	# No catalogue in this tree: the boundary layer stays silent (n/a).
	sound.load_boundaries("res://data/mpa-boundaries.json")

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
		_after_date_change()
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
		_after_date_change()
		return
	var idx := files.find(path)
	if idx >= 0:
		file_idx = idx
	date_highlight = int(result["index"])
	_refresh_date_list()
	print("loaded ", path, " mode=", store.mode(), " date=", selected_date)
	_after_date_change()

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
	if menu.is_open:
		menu.redraw(_menu_ctx())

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

# ------------------------------------------------------------ scenarios --
## PICO-45: after every date load. A Regatta or Staged legs scenario goes back
## to its start line (prestart); with no baked file it falls back to Free sail
## (scenarios are locked without data, docs/GAME-DESIGN.md section 4).
func _after_date_change() -> void:
	if not run.is_scenario():
		return
	if no_data or store.data.is_empty():
		run.prepare(ScenarioRun.MODE_FREE, float(leg["length_nm"]))
		hud_panel.set_results_open(false)
		return
	run.prepare(run.mode, float(leg["length_nm"]))
	for g in ghosts:
		g.reset()
	hud_panel.set_results_open(false)
	_results_shown = ""
	boat.position = Vector3.ZERO
	# The start line is the leg's nm 0, stopped at La Rochelle (catalogue port 0).
	route.select_port(0)
	if not route.at_port:
		route.set_at_port(true)
	phys_state = BoatPhysics.start_state()
	_boat_speed_kn = 0.0
	_port_shown = ""

## Free sail, Regatta or Staged legs, on the current date. Leaving a running
## scenario abandons it (DNF, section 4).
func _start_scenario(mode: String) -> void:
	if mode != ScenarioRun.MODE_FREE and (no_data or store.data.is_empty()):
		return
	run.abandon()
	hud_panel.set_results_open(false)
	run.mode = mode
	if mode == ScenarioRun.MODE_FREE:
		run.prepare(ScenarioRun.MODE_FREE, float(leg["length_nm"]))
		time_scale = DEFAULT_TIME_SCALE
		_load_index(file_idx)
		# _after_date_change resets the boat only for a scenario. Free sail is
		# idle by then, so put the hull back on the start line here.
		boat.position = Vector3.ZERO
		if route.at_port:
			route.set_at_port(false)
		return
	time_scale = ScenarioRun.RUN_DEFAULT_SCALE
	_load_index(file_idx)   # same date; _after_date_change puts everybody on the start line

## Menu → Restart: same scenario, same date, back to the start line.
func _restart_run() -> void:
	if not run.is_scenario():
		return
	_start_scenario(run.mode)

## Cast off: the clock starts for the player and both ghosts.
func _cast_off() -> void:
	if run.state != ScenarioRun.ST_PRESTART:
		return
	route.set_at_port(false)
	phys_state = BoatPhysics.start_state()
	# Same start as the ghosts (reset just below): offset 0, heading not yet placed.
	# A heading set while the clock was held must not carry into the run.
	helm.reset()
	for g in ghosts:
		g.reset()
	run.cast_off()
	_port_shown = ""

## O key and the menu row: cast off in prestart, else the PICO-43 toggle.
## Locked during a run; not offered on the results.
func _port_key() -> void:
	if run.locks_active() or run.ended():
		return
	if run.state == ScenarioRun.ST_PRESTART:
		_cast_off()
		return
	_toggle_port()

func _note_helm_input() -> void:
	if run.running():
		run.manual_helm = true

func _ghost_name(id: String) -> String:
	match id:
		ScenarioRun.ID_GHOST_A: return UiStrings.s("run_ghost_a", lang)
		ScenarioRun.ID_GHOST_B: return UiStrings.s("run_ghost_b", lang)
	return UiStrings.s("run_you", lang)

## One frame of the run, after the player's step (t_prev -> sim_s). Ghosts
## step with the same real dt and voyage clock, from the same voyage time.
func _step_run(t_prev: float, p_prev: float, distance: float, dt: float) -> void:
	run.run_s = sim_s
	run.advance(ScenarioRun.ID_YOU, p_prev, progress_nm, distance, t_prev, sim_s)
	if run.mode == ScenarioRun.MODE_REGATTA:
		for g in ghosts:
			if run.is_done(run.entry(g.id)):
				continue
			var gs := g.step(store, leg, t_prev, dt, time_scale)
			run.advance(g.id, float(gs["progress_prev_nm"]), g.progress_nm, float(gs["distance_nm"]), t_prev, t_prev + float(gs["sim_dt_s"]))
	run.update_state()
	if run.ended():
		_finish_ghosts(dt)
		_results_shown = ""
		hud_panel.set_open(false)
		hud_panel.set_results_open(true)

## When the player has finished, the ghosts that are still sailing go on with
## the same frame step and voyage clock until they finish or reach the run limit,
## so every ghost has a finish time or a DNF on the results.
func _finish_ghosts(dt: float) -> void:
	if run.mode != ScenarioRun.MODE_REGATTA or dt <= 0.0:
		for e in run.entries:
			if not run.is_done(e):
				e["dnf"] = true
		return
	var t := run.run_s
	var guard := 0
	while guard < 10000000:
		guard += 1
		var left := 0
		var t_next := t
		for g in ghosts:
			if run.is_done(run.entry(g.id)):
				continue
			var gs := g.step(store, leg, t, dt, time_scale)
			t_next = t + float(gs["sim_dt_s"])
			run.advance(g.id, float(gs["progress_prev_nm"]), g.progress_nm, float(gs["distance_nm"]), t, t_next)
			if not run.is_done(run.entry(g.id)):
				left += 1
		if left == 0 or t_next <= t:
			break
		t = t_next
	for e in run.entries:
		if not run.is_done(e):
			e["dnf"] = true

# ----------------------------------------------------------------- menu --
func _menu_ctx() -> Dictionary:
	return {
		"ctx": XrMenu.context_of(run, route.at_port), "lang": lang,
		"has_data": not no_data and not store.data.is_empty(),
		"muted": sound != null and sound.is_muted(), "autopilot": helm.autopilot,
		"scale": time_scale, "date": selected_date if selected_date != "" else store.departure_date(),
		"legs": route.legs, "leg_nm": float(leg["length_nm"]),
	}

## Modal: the voyage and the ghosts pause, the port panel, Credits and the date list close.
func _open_menu() -> void:
	hud_panel.set_open(false)
	route.request_panel(false)
	date_list_open = false
	_refresh_date_list()
	menu.open_menu(_menu_ctx())

func _close_menu() -> void:
	menu.close_menu()
	for hand in ray_lines:
		(ray_lines[hand] as MeshInstance3D).visible = false

func _toggle_menu() -> void:
	if menu.is_open:
		_close_menu()
	else:
		_open_menu()

func _menu_activate() -> void:
	var id := menu.activate()
	if id == "":
		return
	if id.begins_with("stage:"):
		if int(id.substr(6)) == StageList.PLAYABLE_INDEX:
			_close_menu()
			_start_scenario(ScenarioRun.MODE_STAGED)
		return
	match id:
		XrMenu.R_FREE:
			_close_menu()
			_start_scenario(ScenarioRun.MODE_FREE)
		XrMenu.R_REGATTA:
			_close_menu()
			_start_scenario(ScenarioRun.MODE_REGATTA)
		XrMenu.R_STAGED:
			menu.page = 0
			menu.set_level(XrMenu.LEVEL_STAGES, _menu_ctx())
		XrMenu.R_CAST_OFF, XrMenu.R_STOP_PORT:
			_close_menu()
			_port_key()
		XrMenu.R_PORT_INFO:
			_close_menu()
			route.request_panel(true)
			_port_shown = ""
		XrMenu.R_NEXT_PORT:
			_close_menu()
			if not run.locks_active():
				_next_port()
		XrMenu.R_SETTINGS:
			menu.set_level(XrMenu.LEVEL_SETTINGS, _menu_ctx())
		XrMenu.R_CREDITS:
			_close_menu()
			hud_panel.set_open(true)
			_credits_shown = ""
		XrMenu.R_RESTART:
			_close_menu()
			_restart_run()
		XrMenu.R_RESUME, XrMenu.R_CLOSE:
			_close_menu()
		XrMenu.R_LEGEND:
			menu.set_level(XrMenu.LEVEL_LEGEND, _menu_ctx())
		XrMenu.R_BACK:
			# The sound legend goes back to Settings; the other levels to the main menu.
			menu.set_level(XrMenu.LEVEL_SETTINGS if menu.level == XrMenu.LEVEL_LEGEND else XrMenu.LEVEL_MAIN, _menu_ctx())
		XrMenu.R_LANG:
			_toggle_lang()
		XrMenu.R_SOUND:
			_toggle_mute()
			menu.redraw(_menu_ctx())
		XrMenu.R_AUTOPILOT:
			_note_helm_input()
			helm.toggle_autopilot()
			menu.redraw(_menu_ctx())
		XrMenu.R_SPEED:
			if not run.locks_active():
				var i := ScenarioRun.SCALE_CHOICES.find(time_scale)
				time_scale = ScenarioRun.SCALE_CHOICES[(i + 1) % ScenarioRun.SCALE_CHOICES.size()]
			menu.redraw(_menu_ctx())
		XrMenu.R_DATE:
			if not run.locks_active():
				_load_index(file_idx + 1)
			menu.redraw(_menu_ctx())
		XrMenu.R_PAGE_NEXT:
			menu.page += 1
			menu.redraw(_menu_ctx())
		XrMenu.R_PAGE_PREV:
			menu.page -= 1
			menu.redraw(_menu_ctx())

## Ray of either controller highlights the row it hits; thumbstick Y steps it.
func _menu_pointer() -> void:
	for hand in xr_hands:
		var c := xr_hands[hand] as XRController3D
		var ray := ray_lines.get(hand) as MeshInstance3D
		if c == null or not c.get_is_active() or not c.is_inside_tree():
			if ray != null:
				ray.visible = false
			continue
		var origin := c.global_position
		var dir := -c.global_transform.basis.z
		var hit := menu.hit_from(origin, dir)
		var length := 2.0
		if menu.root != null:
			var plane := Plane(menu.root.global_transform.basis.z.normalized(), menu.root.global_position)
			var p: Variant = plane.intersects_ray(origin, dir)
			if p != null:
				length = minf(origin.distance_to(p as Vector3), 3.0)
		if ray != null:
			ray.visible = true
			ray.scale = Vector3(1.0, 1.0, length)
			ray.position = Vector3(0.0, 0.0, -0.5 * length)
		if hit >= 0:
			menu.set_highlight(hit)
	var step := menu.stick_update(_xr_stick_y())
	if step != 0:
		menu.step_highlight(step)
		menu.set_highlight(menu.highlight)

func _unhandled_input(ev: InputEvent) -> void:
	# PICO-45 menu (Tab / gamepad Start); modal while open: only the menu
	# actions and L (language) pass.
	if ev.is_action_pressed("menu_toggle"):
		_toggle_menu()
		return
	if menu.is_open:
		if ev.is_action_pressed("menu_up"):
			menu.step_highlight(-1)
			menu.set_highlight(menu.highlight)
		elif ev.is_action_pressed("menu_down"):
			menu.step_highlight(1)
			menu.set_highlight(menu.highlight)
		elif ev.is_action_pressed("menu_accept"):
			_menu_activate()
		elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_L:
			_toggle_lang()
		return
	if ev.is_action_pressed("helm_centre"):
		_note_helm_input()
		helm.centre()
		return
	if ev.is_action_pressed("toggle_autopilot"):
		_note_helm_input()
		helm.toggle_autopilot()
		return
	if ev.is_action_pressed("toggle_mute"):
		_toggle_mute()
		return
	if ev is InputEventKey and ev.pressed and not ev.echo:
		# PICO-45 locks during a run: date (B, N, list), voyage speed, stop/cast off, next port.
		if run.locks_active() and ev.keycode in [KEY_N, KEY_B, KEY_O, KEY_J, KEY_BRACKETLEFT, KEY_BRACKETRIGHT, KEY_COMMA, KEY_PERIOD, KEY_SLASH, KEY_ENTER, KEY_KP_ENTER]:
			return
		match ev.keycode:
			KEY_N: _load_index(file_idx + 1)
			KEY_B: _load_index(file_idx - 1)
			KEY_L: _toggle_lang()
			KEY_K: _toggle_credits()
			KEY_O: _port_key()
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
	return LegProgress.course_at(leg, nm)

func _fmt(v: float, d := 1) -> String:
	return "n/a" if is_nan(v) else ("%." + str(d) + "f") % v

func _process(dt: float) -> void:
	scene_t += dt
	# PICO-45: long press of the left Menu button (real seconds), ray and stick while open.
	if menu.menu_update(dt) and not menu.is_open:
		_open_menu()
	if menu.is_open:
		_menu_pointer()
	# The port diagnostics panel stays hidden in running, finished and dnf (forced or not).
	if run.blocks_port() and route.at_port:
		route.set_at_port(false)
	if no_data or store.data.is_empty():
		_push_sun()
		if sail_wake != null:
			sail_wake.apply(NAN, true, NAN, {"absent": true}, NAN)
		sound.update(NAN, NAN, NAN, {"absent": true}, NAN, scene_t)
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
	# The voyage clock is held at a port, while paused, while the menu is open,
	# and after the run ends. Helm and sheet get dt 0 for that whole time.
	# Ghosts only step while the clock runs, so a turn here would be free.
	# A non-zero axis with dt 0 would still clear the autopilot inside
	# HelmInput.update_helm, so the axis is ignored too. An unknown heading
	# (NaN, just after reset) is still placed on the course once; that is not a turn.
	var held := paused or route.at_port or menu.is_open or run.ended()
	var keys := HelmInput.read_actions()
	var xr := _xr_axes()
	var trig := _xr_triggers()
	if menu.is_open:
		# Modal: helm and sheet inputs are ignored while the menu is open.
		keys = Vector2.ZERO
		xr = Vector2.ZERO
	elif not menu.sheet_allowed(trig.x, trig.y):
		xr.y = 0.0   # sheet re-arm: the trigger pull that chose a row does not pull the sheet
	var helm_axis := 0.0 if held else HelmInput.merge_axis(keys.x, xr.x)
	var sheet_axis := 0.0 if held else HelmInput.merge_axis(keys.y, xr.y)
	var helm_dt := 0.0 if held else dt
	if helm_axis != 0.0:
		_note_helm_input()
	var helmed := helm.update_helm(_course_at(progress_nm), helm_axis, helm_dt)
	if is_finite(helmed):
		_heading = helmed
	var twa := NAN
	if not is_nan(tws):
		twa = HelmInput.twa_deg(wdir, _heading)   # + = wind from starboard
	_trim_target = Boat.trim_target_deg(twa)
	helm.update_sheet(sheet_axis, _trim_target, helm_dt)
	if is_finite(twa):
		boat.set_boom(helm.boom_deg(_trim_target), twa < 0.0)
	# Speed lag on sim time: the voyage clock goes in, paused is 0 s.
	# PICO-43: stopped at a port holds the boat like a pause (no voyage time, no distance, 0 kn).
	# PICO-45: the open menu (modal pause) and a finished run hold it the same way.
	if route.at_port or menu.is_open or run.ended():
		dt = 0.0
	var step := physics.step(phys_state, twa, tws, hs, 0.0 if paused else dt, time_scale)
	_boat_speed_kn = float(step["speed_kn"])
	_heel_deg = float(step["heel_deg"])
	_leeway_deg = float(step["leeway_deg"])

	# Unknown speed is n/a on the HUD. Distance for that frame is 0.
	# sim_dt_s and distance_nm already include SIM_TIME_SCALE and time_scale.
	var sailed_kn := _boat_speed_kn if is_finite(_boat_speed_kn) else 0.0
	if not held:
		var t_prev := sim_s
		var p_prev := progress_nm
		var d_nm := float(step["distance_nm"])
		sim_s += float(step["sim_dt_s"])
		# PICO-45 (GAME-DESIGN 2.0.1): leg progress is distance × cos(helm offset).
		progress_nm += LegProgress.credit_nm(d_nm, helm.offset_deg)
		if run.running():
			_step_run(t_prev, p_prev, d_nm, dt)
		elif not run.is_scenario():
			var L := float(leg["length_nm"])
			if progress_nm >= L or sim_s >= 48.0 * 3600.0:
				_load_index(file_idx)   # Free sail: leg finished, restart the same date (spike behaviour)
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

	var swell_h := store.at(progress_nm, hour, "swell_wave_height")
	var swell_p := store.at(progress_nm, hour, "swell_wave_period")
	var swell_d := store.at(progress_nm, hour, "swell_wave_direction")
	var current_kn := store.at(progress_nm, hour, "ocean_current_velocity")
	var current_to := store.at(progress_nm, hour, "ocean_current_direction")
	var here := SkySun.track_lat_lon(leg.get("points", []), progress_nm)
	sound.update(tws, _boat_speed_kn, hs, sea, ph, scene_t, swell_p, swell_h, swell_d, current_kn, current_to, here.x, here.y, _heading)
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
	# While a boundary cue is written (three lines), the estimated heel/leeway line,
	# the run-limit line and the key/menu hint lines give way to it, so the HUD
	# stays inside the view in a regatta too.
	var mpa_cue := sound != null and sound.mpa_cue_active()
	if not mpa_cue:
		extra.append(BoatPhysics.hud_motion_line(lang, _heel_deg, _leeway_deg))
	extra.append(helm.helm_line(lang) + "  ·  " + HelmInput.trim_line(lang, helm.trim_state(_trim_target)))
	if sound != null and sound.is_muted():
		extra.append(UiStrings.s("sound_off", lang))
	# PICO-2 review fix: what the swell, current and boundary sounds say, written
	# on the HUD whether the sound is on or muted (sound_scape.gd cue_lines).
	if sound != null:
		extra.append_array(sound.cue_lines_now(lang))
	if route.at_port and not route.panel_visible():
		extra.append(UiStrings.s("hud_at_port", lang))
	# PICO-45 run lines: ghost gaps (+ = ahead of you), legend and run limit.
	var limit_line := UiStrings.s("run_limit", lang) % int(ScenarioRun.RUN_LIMIT_H)
	var in_run := run.running() or run.ended()
	if run.state == ScenarioRun.ST_PRESTART:
		extra.append(UiStrings.s("run_prestart", lang))
		extra.append(limit_line)
	elif in_run and run.mode == ScenarioRun.MODE_REGATTA:
		# The legend rides on the first gap line so every line stays inside the frame in FR.
		for i in ghosts.size():
			var g := ghosts[i]
			var gl := HudPanel.gap_line(lang, _ghost_name(g.id), float(run.entry(g.id).get("progress_nm", NAN)) - minf(progress_nm, run.leg_nm))
			if i == 0:
				gl += "  ·  " + UiStrings.s("run_gap_legend", lang)
			extra.append(gl)
		if not mpa_cue:
			extra.append(limit_line)
	elif in_run and not mpa_cue:
		extra.append(limit_line)
	_update_beacons()
	var sun_na := sky_sun != null and sky_sun.is_na
	var shown := HudPanel.strip(lang, {
		"mode_label": t, "date": dep_shown, "sim_s": sim_s,
		"tws": tws, "gust": gust, "wdir": wdir, "hs": hs, "wvper": wvper, "wvdir": wvdir,
		"speed_kn": _boat_speed_kn, "progress_nm": progress_nm, "leg_nm": float(leg["length_nm"]),
		"sun_na": sun_na, "extra": extra,
		"hints": run.state == ScenarioRun.ST_IDLE and not mpa_cue, "menu_hint": not mpa_cue,
	})
	banner.text = str(shown["mode"])
	banner.modulate = BANNER_CLIMO_COLOR if (not no_data and store.mode() == "climatology") else Color(0.7, 1.0, 0.8)
	hud.text = str(shown["body"])
	hud_panel.set_aux(str(shown["aux"]))
	hud_panel.layout(banner, hud)
	# PICO-42: while the Credits panel is open the HUD labels behind it are hidden,
	# so no strip or secondary line shows around the panel.
	# PICO-43: same rule for the port diagnostics panel (shown only when stopped at a port).
	route.apply_visibility(hud_panel.is_open or menu.is_open or hud_panel.results_open)
	var hud_on := not hud_panel.is_open and not route.panel_visible() and not menu.is_open and not hud_panel.results_open
	hud.visible = hud_on
	banner.visible = hud_on
	hud_panel.aux.visible = hud_on
	if hud_panel.is_open:
		var ct := HudPanel.credits_text(lang, sun_na)
		if ct != _credits_shown:
			_credits_shown = ct
			hud_panel.set_text(ct)
		hud_panel.fit()
	if hud_panel.results_open and not menu.is_open:
		var rt := HudPanel.results_text(lang, _results_data(t, dep_shown))
		if rt != _results_shown:
			_results_shown = rt
			hud_panel.set_results_text(rt)
		hud_panel.fit_results()
	hud_panel.results_root.visible = hud_panel.results_open and not menu.is_open and not hud_panel.is_open
	if route.panel_visible() and not hud_panel.is_open:
		var ws: WeatherStore = store
		if no_data:
			ws = null
		var w := RouteStops.weather_at_port(ws, route.active_port(), sim_s / 3600.0)
		var pt := RouteStops.diag_text(lang, route.active_port(), route.active_leg(), route.source_label(), w, t, sim_s / 3600.0)
		_port_shown = pt
		route.set_text(pt)

## PICO-45 results panel data (docs/GAME-DESIGN.md section 4).
func _results_data(mode_label: String, date: String) -> Dictionary:
	var ranking := ScenarioRun.ranking(run.entries)
	var names := {}
	var you := {}
	for r in ranking:
		names[str(r["id"])] = _ghost_name(str(r["id"]))
		if str(r["id"]) == ScenarioRun.ID_YOU:
			you = r
	var you_e := run.entry(ScenarioRun.ID_YOU)
	var elapsed := float(you_e.get("finish_s", NAN))
	if not is_finite(elapsed):
		elapsed = minf(run.run_s, run.limit_s())
	return {
		"scenario_key": "menu_staged" if run.mode == ScenarioRun.MODE_STAGED else "menu_regatta",
		"mode_label": mode_label, "date": date, "scale": time_scale,
		"ranking": ranking, "names": names, "you": you, "elapsed_s": elapsed,
		"leg_nm": run.leg_nm, "manual_helm": run.manual_helm,
	}

## PICO-45 ghost beacons: on the leg course, gap_nm ahead of (or behind) the
## player, beside the track. Shown only in a Regatta run and on its results.
func _update_beacons() -> void:
	var show := run.mode == ScenarioRun.MODE_REGATTA and (run.running() or run.ended())
	for i in beacons.size():
		var b := beacons[i]
		b.visible = show
		if not show or i >= ghosts.size():
			continue
		var g := ghosts[i]
		var gap := float(run.entry(g.id).get("progress_nm", NAN)) - minf(progress_nm, run.leg_nm)
		var side := GhostBeacon.LATERAL_M if i == 0 else -GhostBeacon.LATERAL_M
		b.position = GhostBeacon.place(boat.position, _course_at(progress_nm), gap, side)
		b.set_text(_ghost_name(g.id))
