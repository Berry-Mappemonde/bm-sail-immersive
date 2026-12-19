class_name XrMenu
extends RefCounted
## PICO-45 (docs/GAME-DESIGN.md section 6): the cockpit menu.
##
## Pure state first (rows and the enabled-state matrix of 6.5, highlight, Back,
## the long-press detector, the ray-plane row hit, thumbstick-Y stepping, the
## sheet re-arm), all callable headless; then the world-locked panel (same
## size and look as the Credits and port panels: 1.5 m ahead, font 88 at
## pixel size 0.0016, black backing, at most MAX_LINES rendered lines).
##
## Opening: hold the left Menu button LONG_PRESS_S (a shorter press keeps
## toggling Credits on release, PICO-42; menu + select stays the debug chord and
## opens neither), or Tab, or gamepad Start. Pointing: the -Z axis of either
## XRController3D (aim pose of the existing action map). Activation: trigger
## (trigger_click), Enter, or gamepad A. Thumbstick Y, ↑/↓ and D-pad step the
## highlight. While open the menu is modal: main.gd pauses the voyage and the
## ghosts and ignores helm, sheet, centre, autopilot, date and mute inputs.
##
## Basis labels, same style as boat_physics.gd:
##   ASSUMED (An)  a design choice listed in the docs/GAME-DESIGN.md register

## ASSUMED (A6). Hold time of the left Menu button that opens the menu, real s.
const LONG_PRESS_S := 0.6
## ASSUMED (A7). Thumbstick Y: one step at |y| >= STICK_STEP, re-armed under STICK_REARM.
const STICK_STEP := 0.6
const STICK_REARM := 0.3
## Measured worst case that fits the 1080p frame (docs/ROUTES.md, port panel).
const MAX_LINES := 12

const PANEL_DISTANCE_M := HudPanel.PANEL_DISTANCE_M
const PANEL_PIXEL_SIZE := HudPanel.PANEL_PIXEL_SIZE
const PANEL_FONT_SIZE := HudPanel.PANEL_FONT_SIZE
const PANEL_WIDTH_PX := HudPanel.PANEL_WIDTH_PX
const PANEL_PAD_M := HudPanel.PANEL_PAD_M
const LINE_SPACING_PX := HudPanel.CREDITS_LINE_SPACING_PX
const LOCKED_COLOUR := Color(0.55, 0.55, 0.55)
const TITLE_COLOUR := Color(0.7, 1.0, 0.8)
const HIGHLIGHT_COLOUR := Color(0.12, 0.28, 0.55, 0.95)

const LEVEL_MAIN := "main"
const LEVEL_SETTINGS := "settings"
const LEVEL_STAGES := "stages"
const LEVEL_LEGEND := "legend"

## Menu contexts, the columns of the 6.5 matrix.
const CTX_FREE := "free_underway"
const CTX_PORT := "at_port"
const CTX_PRESTART := "prestart"
const CTX_RUN := "running"
const CTX_RESULTS := "results"

const R_FREE := "free"
const R_REGATTA := "regatta"
const R_STAGED := "staged"
const R_CAST_OFF := "cast_off"
const R_STOP_PORT := "stop_port"
const R_PORT_INFO := "port_info"
const R_NEXT_PORT := "next_port"
const R_SETTINGS := "settings"
const R_CREDITS := "credits"
const R_RESTART := "restart"
const R_RESUME := "resume"
const R_CLOSE := "close"
const R_BACK := "back"
const R_LANG := "language"
const R_SOUND := "sound"
const R_AUTOPILOT := "autopilot"
const R_SPEED := "speed"
const R_DATE := "date"
const R_PAGE_NEXT := "page_next"
const R_PAGE_PREV := "page_prev"
const R_LEGEND := "legend"
const R_LEGEND_LINE := "legend_line"
const INFO_COLOUR := Color(0.85, 0.9, 1.0)

var is_open := false
var level := LEVEL_MAIN
var highlight := 0
var page := 0
## Rows of the level on screen: {id, text, enabled}.
var rows: Array[Dictionary] = []

# Long press of the left Menu button.
var menu_down := false
var menu_held_s := 0.0
var menu_fired := false
var menu_chord := false
# Thumbstick-Y stepping.
var stick_armed := true
# Sheet re-arm after the menu closes (both triggers under the deadzone).
var sheet_blocked := false

var root: Node3D
var backing: MeshInstance3D
var bar: MeshInstance3D
var labels: Array[Label3D] = []
## Panel-local [top, bottom] in metres of each row, for the ray hit.
var row_ranges: Array[Vector2] = []
var _boat: Node3D
var _cam: Camera3D

# ------------------------------------------------------------- context --
static func context_of(run: ScenarioRun, at_port: bool) -> String:
	if run != null and run.running():
		return CTX_RUN
	if run != null and run.ended():
		return CTX_RESULTS
	if run != null and run.state == ScenarioRun.ST_PRESTART:
		return CTX_PRESTART
	return CTX_PORT if at_port else CTX_FREE

static func _row(id: String, text: String, enabled: bool, reason_key: String, lang: String) -> Dictionary:
	var t := text
	if not enabled and reason_key != "":
		t += " · " + UiStrings.s(reason_key, lang)
	return {"id": id, "text": t, "enabled": enabled}

## Main level rows for a context (6.5). ctx keys: ctx, lang, has_data.
static func main_rows(ctx: Dictionary) -> Array[Dictionary]:
	var c := str(ctx.get("ctx", CTX_FREE))
	var lang := str(ctx.get("lang", "en"))
	var has_data := bool(ctx.get("has_data", true))
	var run := c == CTX_RUN
	var out: Array[Dictionary] = []
	out.append(_row(R_FREE, UiStrings.s("menu_free", lang), not run, "menu_locked_run", lang))
	for pair in [[R_REGATTA, "menu_regatta"], [R_STAGED, "menu_staged"]]:
		var reason := "menu_locked_run" if run else "menu_locked_no_data"
		out.append(_row(str(pair[0]), UiStrings.s(str(pair[1]), lang), not run and has_data, reason, lang))
	match c:
		CTX_FREE:
			out.append(_row(R_STOP_PORT, UiStrings.s("menu_stop_port", lang), true, "", lang))
		CTX_PORT, CTX_PRESTART:
			out.append(_row(R_CAST_OFF, UiStrings.s("menu_cast_off", lang), true, "", lang))
		CTX_RUN:
			out.append(_row(R_STOP_PORT, UiStrings.s("menu_stop_port", lang), false, "menu_locked_run", lang))
	var port_ok := c == CTX_PORT or c == CTX_PRESTART
	out.append(_row(R_PORT_INFO, UiStrings.s("menu_port_info", lang), port_ok, "menu_locked_run" if run else "menu_locked_sailing", lang))
	out.append(_row(R_NEXT_PORT, UiStrings.s("menu_next_port", lang), not run, "menu_locked_run", lang))
	out.append(_row(R_SETTINGS, UiStrings.s("menu_settings", lang), true, "", lang))
	out.append(_row(R_CREDITS, UiStrings.s("menu_credits", lang), true, "", lang))
	if c == CTX_PRESTART or c == CTX_RUN or c == CTX_RESULTS:
		out.append(_row(R_RESTART, UiStrings.s("menu_restart", lang), true, "", lang))
	if run:
		out.append(_row(R_RESUME, UiStrings.s("menu_resume", lang), true, "", lang))
	else:
		out.append(_row(R_CLOSE, UiStrings.s("menu_close", lang), true, "", lang))
	return out

## Settings rows. ctx keys: ctx, lang, muted, autopilot, scale, date.
static func settings_rows(ctx: Dictionary) -> Array[Dictionary]:
	var lang := str(ctx.get("lang", "en"))
	var run := str(ctx.get("ctx", CTX_FREE)) == CTX_RUN
	var on := UiStrings.s("menu_on", lang)
	var off := UiStrings.s("menu_off", lang)
	var date := str(ctx.get("date", ""))
	var out: Array[Dictionary] = []
	out.append(_row(R_LANG, UiStrings.s("menu_set_language", lang) % UiStrings.s("menu_lang_name", lang), true, "", lang))
	out.append(_row(R_SOUND, UiStrings.s("menu_set_sound", lang) % (off if bool(ctx.get("muted", false)) else on), true, "", lang))
	out.append(_row(R_AUTOPILOT, UiStrings.s("menu_set_autopilot", lang) % (on if bool(ctx.get("autopilot", true)) else off), true, "", lang))
	out.append(_row(R_SPEED, UiStrings.s("menu_set_speed", lang) % int(float(ctx.get("scale", 120.0))), not run, "menu_locked_run", lang))
	out.append(_row(R_DATE, UiStrings.s("menu_set_date", lang) % (date if date != "" else "n/a"), not run, "menu_locked_run", lang))
	out.append(_row(R_LEGEND, UiStrings.s("menu_sound_legend", lang), true, "", lang))
	out.append(_row(R_BACK, UiStrings.s("menu_back", lang), true, "", lang))
	return out

## PICO-2 review fix: the sound legend. Its lines are information rows (not
## choosable, drawn in the info colour, not the locked grey), then Back.
static func legend_rows(ctx: Dictionary) -> Array[Dictionary]:
	var lang := str(ctx.get("lang", "en"))
	var out: Array[Dictionary] = []
	for k in UiStrings.LEGEND_KEYS:
		out.append({"id": R_LEGEND_LINE, "text": UiStrings.s(k, lang), "enabled": false, "info": true})
	out.append(_row(R_BACK, UiStrings.s("menu_back", lang), true, "", lang))
	return out

## Stage list rows of the current page, then Next page, Previous page, Back.
## ctx keys: lang, legs, leg_nm, has_data, page.
static func stage_rows(ctx: Dictionary) -> Array[Dictionary]:
	var lang := str(ctx.get("lang", "en"))
	var legs: Array = ctx.get("legs", [])
	var out := StageList.page_rows(legs, int(ctx.get("page", 0)), lang, float(ctx.get("leg_nm", 60.0)), bool(ctx.get("has_data", true)))
	out.append(_row(R_PAGE_NEXT, UiStrings.s("menu_page_next", lang), true, "", lang))
	out.append(_row(R_PAGE_PREV, UiStrings.s("menu_page_prev", lang), true, "", lang))
	out.append(_row(R_BACK, UiStrings.s("menu_back", lang), true, "", lang))
	return out

static func rows_for(lvl: String, ctx: Dictionary) -> Array[Dictionary]:
	match lvl:
		LEVEL_SETTINGS:
			return settings_rows(ctx)
		LEVEL_STAGES:
			return stage_rows(ctx)
		LEVEL_LEGEND:
			return legend_rows(ctx)
	return main_rows(ctx)

## Title line of a level, and the footer line (empty: none).
static func title_for(lvl: String, ctx: Dictionary) -> String:
	var lang := str(ctx.get("lang", "en"))
	match lvl:
		LEVEL_SETTINGS:
			return UiStrings.s("menu_settings", lang)
		LEVEL_LEGEND:
			return UiStrings.s("menu_sound_legend", lang)
		LEVEL_STAGES:
			var legs: Array = ctx.get("legs", [])
			var pages := StageList.page_count(legs.size())
			return UiStrings.s("stage_title", lang) + "  ·  " + UiStrings.s("stage_page", lang) % [posmod(int(ctx.get("page", 0)), pages) + 1, pages]
	return UiStrings.s("menu_title", lang) + "  ·  " + UiStrings.s("menu_hint_ray", lang)

static func footer_for(lvl: String, ctx: Dictionary) -> String:
	if lvl == LEVEL_STAGES:
		return ""
	return UiStrings.s("menu_hint_stick", str(ctx.get("lang", "en")))

## Every line of a level: title, rows, footer.
static func lines_for(lvl: String, ctx: Dictionary) -> PackedStringArray:
	var out: PackedStringArray = [title_for(lvl, ctx)]
	for r in rows_for(lvl, ctx):
		out.append(str(r["text"]))
	var f := footer_for(lvl, ctx)
	if f != "":
		out.append(f)
	return out

# ---------------------------------------------------------- navigation --
func open_menu(ctx: Dictionary) -> void:
	is_open = true
	level = LEVEL_MAIN
	page = 0
	refresh(ctx)
	highlight = _first_enabled()
	if root != null:
		place()
		root.visible = true
	_draw(ctx)

func close_menu() -> void:
	if is_open:
		sheet_blocked = true
	is_open = false
	level = LEVEL_MAIN
	if root != null:
		root.visible = false

func set_level(lvl: String, ctx: Dictionary) -> void:
	level = lvl
	refresh(ctx)
	highlight = _first_enabled()
	_draw(ctx)

func refresh(ctx: Dictionary) -> void:
	var c := ctx.duplicate()
	c["page"] = page
	rows = rows_for(level, c)
	highlight = clampi(highlight, 0, maxi(rows.size() - 1, 0))

func _first_enabled() -> int:
	for i in rows.size():
		if bool(rows[i]["enabled"]):
			return i
	return 0

## Highlight step (+1 down, -1 up), wrapping.
func step_highlight(step: int) -> void:
	if rows.is_empty():
		return
	highlight = posmod(highlight + step, rows.size())

## Row id to activate, or "" when the highlighted row is locked.
func activate() -> String:
	if rows.is_empty():
		return ""
	var r: Dictionary = rows[clampi(highlight, 0, rows.size() - 1)]
	if not bool(r["enabled"]):
		return ""
	return str(r["id"])

# ------------------------------------------------- long press (left Menu) --
func menu_press() -> void:
	menu_down = true
	menu_held_s = 0.0
	menu_fired = false
	menu_chord = false

## Select pressed while Menu is held: the debug chord, neither Credits nor menu.
func menu_chord_press() -> void:
	menu_chord = true

## Real seconds. True on the frame the hold reaches LONG_PRESS_S (opens the menu).
func menu_update(dt_s: float) -> bool:
	if not menu_down or menu_fired or menu_chord:
		return false
	menu_held_s += maxf(dt_s, 0.0)
	if menu_held_s >= LONG_PRESS_S:
		menu_fired = true
		return true
	return false

## "short": a press released before LONG_PRESS_S (Credits, or close the menu
## when it is open). "": the release does nothing (long press or chord).
func menu_release() -> String:
	if not menu_down:
		return ""
	menu_down = false
	if menu_chord or menu_fired:
		return ""
	return "short"

# --------------------------------------------------------- thumbstick Y --
## Returns -1 (up), +1 (down) or 0. One step per push.
func stick_update(y: float) -> int:
	var v := y if is_finite(y) else 0.0
	if not stick_armed:
		if absf(v) < STICK_REARM:
			stick_armed = true
		return 0
	if absf(v) >= STICK_STEP:
		stick_armed = false
		return -1 if v > 0.0 else 1
	return 0

# ----------------------------------------------------------- sheet re-arm --
## After the menu closes the sheet input stays off until both triggers are
## under the deadzone, so the pull that activated a row does not pull the sheet.
## Returns true when the sheet input may pass.
func sheet_allowed(trigger_left: float, trigger_right: float) -> bool:
	if is_open:
		return false
	if sheet_blocked:
		var l := absf(trigger_left) if is_finite(trigger_left) else 0.0
		var r := absf(trigger_right) if is_finite(trigger_right) else 0.0
		if l < HelmInput.XR_DEADZONE and r < HelmInput.XR_DEADZONE:
			sheet_blocked = false
	return not sheet_blocked

# --------------------------------------------------------------- ray hit --
## Row index hit by a ray (global origin and direction) on the panel plane
## (panel-local z = 0, text facing +Z), or -1: a miss, a ray parallel to the
## plane, or a plane behind the ray.
static func hit_row(panel: Transform3D, origin: Vector3, dir: Vector3, ranges: Array[Vector2], half_w_m: float) -> int:
	var inv := panel.affine_inverse()
	var o := inv * origin
	var d := inv.basis * dir
	if absf(d.z) < 1e-6:
		return -1
	var t := -o.z / d.z
	if t <= 0.0:
		return -1
	var p := o + d * t
	if absf(p.x) > half_w_m:
		return -1
	for i in ranges.size():
		var rg := ranges[i]
		if p.y <= rg.x and p.y > rg.y:
			return i
	return -1

## Ray hit on the drawn panel; -1 when closed.
func hit_from(origin: Vector3, dir: Vector3) -> int:
	if not is_open or root == null or not root.is_inside_tree():
		return -1
	return hit_row(root.global_transform, origin, dir, row_ranges, half_width_m())

static func half_width_m() -> float:
	return 0.5 * PANEL_WIDTH_PX * PANEL_PIXEL_SIZE + PANEL_PAD_M

# ------------------------------------------------------------ measuring --
static func line_pitch_px() -> float:
	return ThemeDB.fallback_font.get_height(PANEL_FONT_SIZE) + LINE_SPACING_PX

## The panel font: the Credits panel font (fallback font, glyph spacing
## HudPanel.CREDITS_GLYPH_SPACING), so the menu and results panels look like it.
static var _font: FontVariation

static func panel_font() -> FontVariation:
	if _font == null:
		_font = FontVariation.new()
		_font.base_font = ThemeDB.fallback_font
		_font.spacing_glyph = HudPanel.CREDITS_GLYPH_SPACING
	return _font

static func _paragraph(text: String) -> TextParagraph:
	var tp := TextParagraph.new()
	tp.width = PANEL_WIDTH_PX
	tp.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	tp.add_string(text, panel_font(), PANEL_FONT_SIZE)
	return tp

## Rendered lines of one text at the panel width (word-smart wraps, as drawn).
static func rendered_lines(text: String) -> int:
	return _paragraph(text).get_line_count()

static func widest_line_px(text: String) -> float:
	var tp := _paragraph(text)
	var w := 0.0
	for i in tp.get_line_count():
		w = maxf(w, tp.get_line_width(i))
	return w

static func total_rendered_lines(lines: PackedStringArray) -> int:
	var n := 0
	for l in lines:
		n += rendered_lines(l)
	return n

# ----------------------------------------------------------------- panel --
## Hidden world-locked panel under the boat, like the Credits panel.
func attach(boat: Node3D, cam: Camera3D) -> void:
	_boat = boat
	_cam = cam
	root = Node3D.new()
	root.name = "CockpitMenu"
	root.visible = false
	boat.add_child(root)
	backing = _quad(Color(0.0, 0.0, 0.0, 0.97), 20)
	backing.name = "MenuBacking"
	root.add_child(backing)
	bar = _quad(HIGHLIGHT_COLOUR, 21)
	bar.name = "MenuHighlight"
	root.add_child(bar)
	for i in MAX_LINES:
		var l := Label3D.new()
		l.name = "MenuLine%d" % i
		l.pixel_size = PANEL_PIXEL_SIZE
		l.font_size = PANEL_FONT_SIZE
		l.outline_size = 10
		l.line_spacing = LINE_SPACING_PX
		l.width = PANEL_WIDTH_PX
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.position.x = -0.5 * PANEL_WIDTH_PX * PANEL_PIXEL_SIZE
		l.font = panel_font()
		l.no_depth_test = true
		l.render_priority = 22
		l.visible = false
		root.add_child(l)
		labels.append(l)

static func _quad(colour: Color, prio: int) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = colour
	mat.no_depth_test = true
	mat.render_priority = prio
	mi.material_override = mat
	return mi

## Redraw the open level (text, colours, row ranges, backing, highlight bar).
func redraw(ctx: Dictionary) -> void:
	refresh(ctx)
	_draw(ctx)

func _draw(ctx: Dictionary) -> void:
	if root == null:
		return
	var c := ctx.duplicate()
	c["page"] = page
	var lines: Array[String] = [title_for(level, c)]
	for r in rows:
		lines.append(str(r["text"]))
	var footer := footer_for(level, c)
	if footer != "":
		lines.append(footer)
	var counts: Array[int] = []
	var total := 0
	for t in lines:
		var n := rendered_lines(t)
		counts.append(n)
		total += n
	var pitch_m := line_pitch_px() * PANEL_PIXEL_SIZE
	var top := 0.5 * float(total) * pitch_m
	var y := top
	row_ranges.clear()
	for i in labels.size():
		var l := labels[i]
		if i >= lines.size():
			l.visible = false
			continue
		l.visible = true
		l.text = lines[i]
		l.position.y = y
		var h := float(counts[i]) * pitch_m
		if i == 0:
			l.modulate = TITLE_COLOUR
		elif i - 1 < rows.size():
			var r: Dictionary = rows[i - 1]
			l.modulate = INFO_COLOUR if bool(r.get("info", false)) else (Color(1, 1, 1) if bool(r["enabled"]) else LOCKED_COLOUR)
			row_ranges.append(Vector2(y, y - h))
		else:
			l.modulate = Color(0.85, 0.9, 1.0)
		y -= h
	(backing.mesh as QuadMesh).size = Vector2(PANEL_WIDTH_PX * PANEL_PIXEL_SIZE + 2.0 * PANEL_PAD_M, float(total) * pitch_m + 2.0 * PANEL_PAD_M)
	backing.position = Vector3(0.0, 0.0, -0.01)
	_draw_bar()

func _draw_bar() -> void:
	if bar == null:
		return
	if highlight < 0 or highlight >= row_ranges.size():
		bar.visible = false
		return
	var rg := row_ranges[highlight]
	(bar.mesh as QuadMesh).size = Vector2(PANEL_WIDTH_PX * PANEL_PIXEL_SIZE + 2.0 * PANEL_PAD_M, rg.x - rg.y)
	bar.position = Vector3(0.0, 0.5 * (rg.x + rg.y), -0.005)
	bar.visible = true

func set_highlight(i: int) -> void:
	if i < 0 or i >= rows.size():
		return
	highlight = i
	_draw_bar()

## 1.5 m ahead of the head, square to the view, child of the boat (world-locked).
func place() -> void:
	if root == null or _cam == null or _boat == null or not _cam.is_inside_tree():
		return
	var fwd := -_cam.global_transform.basis.z
	var target := Transform3D(_cam.global_transform.basis.orthonormalized(), _cam.global_position + fwd * PANEL_DISTANCE_M)
	root.transform = _boat.global_transform.affine_inverse() * target

## Thin home-made pointer line for one controller: a box 4 mm square, its
## length set each frame along the controller's -Z axis (no texture, no model).
static func make_ray_line() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "MenuRay"
	var b := BoxMesh.new()
	b.size = Vector3(0.004, 0.004, 1.0)
	mi.mesh = b
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.6, 0.85, 1.0)
	mi.material_override = mat
	mi.visible = false
	return mi
