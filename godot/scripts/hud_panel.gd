class_name HudPanel
extends RefCounted
## PICO-42: always-visible strip text and the world-locked Credits panel.
## Text builders are pure and static, so the headless self-test can call them.
## Missing values print "n/a". Nothing is invented.
##
## Credits control: K (keyboard, handled in main.gd, not in the InputMap) or the
## left controller menu button (existing OpenXR action menu_button). One press
## opens the panel, the next press closes it: at most 1 interaction.

const PANEL_DISTANCE_M := 1.5
const PANEL_PIXEL_SIZE := 0.0016
const PANEL_FONT_SIZE := 88
const AUX_FONT_SIZE := 88
const AUX_TOP_M := 1.14   # top of the secondary block, m above the camera axis
const BANNER_FONT_SIZE := 80
const BANNER_PIXEL_SIZE := 0.0018
const STRIP_FONT_SIZE := 88
const STRIP_PIXEL_SIZE := 0.0016
const LINE_SPACING_PX := -22.0
const CREDITS_LINE_SPACING_PX := -30.0   # tighter than the HUD (-22): the waves credit wraps, and the FR panel must stay inside the view
const GAP_M := 0.035
const BANNER_WRAP_PX := 2150.0   # font px; about 1800 screen px at 1080p

const PANEL_WIDTH_PX := 2440.0
# PICO-42b fix: 0.06 m of padding put the backing about 23 px from the left edge.
# 0.015 m keeps the backing >= 40 px inside the frame on every side.
const PANEL_PAD_M := 0.015
# Horizontal glyph spacing of the Credits text, in font px. -5 px (about 11 %
# tighter) pulls the short continuation lines ("Haven, CC0.", "(ASSETS.md)")
# back onto the line above, so the FR panel loses 2 rendered lines. Cap height
# is unchanged (spacing is horizontal only).
const CREDITS_GLYPH_SPACING := -5

var is_open := false
var root: Node3D
var label: Label3D
var sun_label: Label3D   # "Sun: n/a" moved to the top-right of the title row, so it adds no line
var backing: MeshInstance3D
var credits_font: FontVariation
var aux: Label3D   # secondary HUD lines (heel, helm, key hint), head-locked above the mode label
var _boat: Node3D
var _cam: Camera3D
# PICO-45 results panel: same look, size and placement as the Credits panel.
var results_open := false
var results_root: Node3D
var results_label: Label3D
var results_backing: MeshInstance3D

static func fmt(v: float, d := 1) -> String:
	return "n/a" if is_nan(v) or is_inf(v) else ("%." + str(d) + "f") % v

## d keys: mode_label, date, sim_s, tws, gust, wdir, hs, wvper, wvdir,
## speed_kn, progress_nm, leg_nm, sun_na, extra (PackedStringArray), hints
## (bool, default true: the two key-hint lines; PICO-45 turns them off in a run),
## menu_hint (bool, default true: the menu hint line).
## Returns {mode, body, full}. mode is the mode label (n/a if empty).
static func strip(lang: String, d: Dictionary) -> Dictionary:
	var mode := str(d.get("mode_label", "")).strip_edges()
	if mode == "":
		mode = UiStrings.s("hud_no_mode", lang)
	var date := str(d.get("date", "")).strip_edges()
	if date == "":
		date = "n/a"
	var sim_s := float(d.get("sim_s", 0.0))
	var lines: PackedStringArray = []
	lines.append(UiStrings.s("hud_departure", lang) % [date, int(sim_s / 3600.0), int(fmod(sim_s, 3600.0) / 60.0)])
	lines.append(UiStrings.s("hud_wind", lang) % [
		fmt(float(d.get("tws", NAN))), fmt(float(d.get("gust", NAN))), fmt(float(d.get("wdir", NAN)), 0)])
	lines.append(SeaState.hud_line(lang, float(d.get("hs", NAN)), float(d.get("wvper", NAN)), float(d.get("wvdir", NAN))))
	lines.append(UiStrings.s("hud_speed", lang) % [
		fmt(float(d.get("speed_kn", NAN))), fmt(float(d.get("progress_nm", 0.0))), fmt(float(d.get("leg_nm", NAN)), 0)])
	if bool(d.get("sun_na", false)):
		lines.append(UiStrings.s("sun_na", lang))
	lines.append(UiStrings.s("hud_source", lang))
	var body := "\n".join(lines)
	var secondary: PackedStringArray = []
	for e in (d.get("extra", PackedStringArray()) as PackedStringArray):
		secondary.append(e)
	# PICO-45: during a run the ghost gap lines (in extra) take the place of the
	# two key-hint lines, so the block does not grow; the menu hint stays.
	if bool(d.get("hints", true)):
		secondary.append(UiStrings.s("hud_hint_keys", lang))
		secondary.append(UiStrings.s("hud_hint_more", lang))
	# PICO-2 review fix: menu_hint false (a boundary cue is written) frees that line too.
	if bool(d.get("menu_hint", true)):
		secondary.append(UiStrings.s("hud_hint_menu", lang))
	var aux_text := "\n".join(secondary)
	return {"mode": mode, "body": body, "aux": aux_text, "full": mode + "\n" + body + "\n" + aux_text}

## Credits text. sun_na adds the Sun n/a line. Only wording that is already in
## docs/DATA_SOURCES.md, THIRD_PARTY_LICENSES, ASSETS.md and SkySun.
static func credits_text(lang: String, sun_na: bool) -> String:
	var lines: PackedStringArray = []
	lines.append(UiStrings.s("credits_title", lang))
	for k in UiStrings.CREDITS_KEYS:
		lines.append(UiStrings.s(k, lang))
	lines.append(UiStrings.sky_credit(lang))
	for k in UiStrings.CREDITS_TAIL_KEYS:
		lines.append(UiStrings.s(k, lang))
	if sun_na:
		lines.append(UiStrings.s("sun_na", lang))
	lines.append(UiStrings.s("credits_close", lang))
	return "\n".join(lines)

## PICO-45: one ghost gap line (positive = ahead of you). gap_nm NaN (before
## cast off) prints n/a.
static func gap_line(lang: String, name: String, gap_nm: float) -> String:
	var g := "n/a" if not is_finite(gap_nm) else "%+.1f" % gap_nm
	return UiStrings.s("run_gap", lang) % [name, g]

## PICO-45 results panel text (docs/GAME-DESIGN.md section 4). d keys:
## scenario_key (menu_regatta or menu_staged), mode_label, date, scale,
## ranking (ScenarioRun.ranking), names ({id: name}), you (the player's
## ranking row), elapsed_s (voyage time of the player's run, for the mean
## speed), leg_nm, manual_helm. Distance and mean speed are the first lines
## dropped when the panel would pass RESULTS_MAX_LINES rendered lines.
const RESULTS_MAX_LINES := 12

static func results_lines(lang: String, d: Dictionary) -> PackedStringArray:
	var leg_nm := float(d.get("leg_nm", 60.0))
	var head: PackedStringArray = []
	head.append(UiStrings.s("results_title", lang) + "  ·  " + UiStrings.s(str(d.get("scenario_key", "menu_regatta")), lang))
	var mode := str(d.get("mode_label", "")).strip_edges()
	head.append(mode if mode != "" else "n/a")
	head.append(UiStrings.s("hud_source", lang))
	var date := str(d.get("date", ""))
	head.append(UiStrings.s("menu_set_date", lang) % (date if date != "" else "n/a") + "  ·  " + UiStrings.s("results_scale", lang) % int(float(d.get("scale", 0.0))))
	var names: Dictionary = d.get("names", {})
	var ranking: Array = d.get("ranking", [])
	for r in ranking:
		var rd: Dictionary = r
		var nm := str(names.get(str(rd["id"]), str(rd["id"])))
		if bool(rd["finished"]):
			head.append(UiStrings.s("results_row", lang) % [ScenarioRun.rank_label(rd), nm, ScenarioRun.fmt_time(float(rd["time_s"]))])
		else:
			head.append(UiStrings.s("results_row", lang) % [ScenarioRun.rank_label(rd) + " DNF", nm, UiStrings.s("results_reached", lang) % [fmt(float(rd["progress_nm"])), fmt(leg_nm)]])
	var you: Dictionary = d.get("you", {})
	var finished := bool(you.get("finished", false))
	if finished:
		head.append(UiStrings.s("results_time", lang) % ScenarioRun.fmt_time(float(you["time_s"])))
		head.append(UiStrings.s("results_vmg", lang) % fmt(leg_nm / (float(you["time_s"]) / 3600.0)))
	else:
		head.append(UiStrings.s("results_dnf", lang) + " · " + UiStrings.s("results_reached", lang) % [fmt(float(you.get("progress_nm", NAN))), fmt(leg_nm)])
	var dist := float(you.get("distance_nm", NAN))
	var el := float(d.get("elapsed_s", NAN))
	var spd := NAN
	if is_finite(dist) and is_finite(el) and el > 0.0:
		spd = dist / (el / 3600.0)
	var dist_line := UiStrings.s("results_dist", lang) % fmt(dist)
	var speed_line := UiStrings.s("results_speed", lang) % fmt(spd)
	var tail: PackedStringArray = []
	tail.append(UiStrings.s("results_helm_manual" if bool(d.get("manual_helm", false)) else "results_helm_auto", lang) + "  ·  " + UiStrings.s("results_restart", lang))
	var full: PackedStringArray = head.duplicate()
	full.append(dist_line)
	full.append(speed_line)
	full.append_array(tail)
	if XrMenu.total_rendered_lines(full) <= RESULTS_MAX_LINES:
		return full
	var no_dist: PackedStringArray = head.duplicate()
	no_dist.append(speed_line)
	no_dist.append_array(tail)
	if XrMenu.total_rendered_lines(no_dist) <= RESULTS_MAX_LINES:
		return no_dist
	var short: PackedStringArray = head.duplicate()
	short.append_array(tail)
	return short

static func results_text(lang: String, d: Dictionary) -> String:
	return "\n".join(results_lines(lang, d))

## Build the (hidden) panel under the boat, so it is locked to the cockpit.
func attach(boat: Node3D, cam: Camera3D) -> void:
	_boat = boat
	_cam = cam
	aux = Label3D.new()
	aux.name = "HudAux"
	aux.position = Vector3(0.0, AUX_TOP_M, -1.5)
	aux.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	aux.line_spacing = LINE_SPACING_PX
	aux.pixel_size = 0.0016
	aux.font_size = AUX_FONT_SIZE
	aux.outline_size = 12
	aux.modulate = Color(0.85, 0.9, 1.0)
	aux.no_depth_test = true
	aux.render_priority = 10
	cam.add_child(aux)
	root = Node3D.new()
	root.name = "CreditsPanel"
	root.visible = false
	boat.add_child(root)
	label = Label3D.new()
	label.pixel_size = PANEL_PIXEL_SIZE
	label.font_size = PANEL_FONT_SIZE
	label.outline_size = 10
	label.line_spacing = CREDITS_LINE_SPACING_PX
	label.width = PANEL_WIDTH_PX
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.position.x = -0.5 * PANEL_WIDTH_PX * PANEL_PIXEL_SIZE   # left-aligned block, centred on the panel
	label.no_depth_test = true
	label.render_priority = 21
	credits_font = FontVariation.new()
	credits_font.base_font = ThemeDB.fallback_font
	credits_font.spacing_glyph = CREDITS_GLYPH_SPACING
	label.font = credits_font
	root.add_child(label)
	sun_label = Label3D.new()
	sun_label.name = "CreditsSunNA"
	sun_label.pixel_size = PANEL_PIXEL_SIZE
	sun_label.font_size = PANEL_FONT_SIZE
	sun_label.outline_size = 10
	sun_label.font = credits_font
	sun_label.width = PANEL_WIDTH_PX
	sun_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sun_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sun_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	# Right-aligned Label3D: the text ends at the node position, so put the node
	# on the right edge of the text block.
	sun_label.position.x = 0.5 * PANEL_WIDTH_PX * PANEL_PIXEL_SIZE
	sun_label.no_depth_test = true
	sun_label.render_priority = 21
	sun_label.visible = false
	root.add_child(sun_label)
	backing = MeshInstance3D.new()
	var quad := QuadMesh.new()
	backing.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.97)
	mat.no_depth_test = true
	mat.render_priority = 20
	backing.material_override = mat
	root.add_child(backing)
	results_root = Node3D.new()
	results_root.name = "ResultsPanel"
	results_root.visible = false
	boat.add_child(results_root)
	results_label = Label3D.new()
	results_label.name = "ResultsText"
	results_label.pixel_size = PANEL_PIXEL_SIZE
	results_label.font_size = PANEL_FONT_SIZE
	results_label.outline_size = 10
	results_label.line_spacing = CREDITS_LINE_SPACING_PX
	results_label.width = PANEL_WIDTH_PX
	results_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	results_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	results_label.position.x = -0.5 * PANEL_WIDTH_PX * PANEL_PIXEL_SIZE
	results_label.font = credits_font
	results_label.no_depth_test = true
	results_label.render_priority = 21
	results_root.add_child(results_label)
	results_backing = MeshInstance3D.new()
	results_backing.mesh = QuadMesh.new()
	results_backing.material_override = mat
	results_root.add_child(results_backing)

## The "Sun: n/a" / "Soleil : n/a" line is taken out of the vertical stack and
## drawn at the right end of the title row, so it costs no extra line.
func set_text(text: String) -> void:
	if label == null:
		return
	var body := text
	var sun := ""
	for lang in ["en", "fr"]:
		var s := UiStrings.s("sun_na", lang)
		if s != "" and body.contains("\n" + s + "\n"):
			sun = s
			body = body.replace("\n" + s + "\n", "\n")
	label.text = body
	if sun_label != null:
		sun_label.text = sun
		sun_label.visible = sun != ""
	fit()

## Size the backing to the text. Label3D builds its mesh lazily, so main.gd
## calls this every frame while the panel is open (an empty AABB is skipped).
func fit() -> void:
	if label == null or backing == null:
		return
	var box := label.get_aabb()
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	# Label3D centres the text block using the unadjusted line height, so a negative
	# line_spacing moves the drawn block up by half of |line_spacing| (measured:
	# +0.024 m for -30 font px, +0.0176 m for -22). Cancel it so the backing is
	# centred on the view and the top and bottom margins are equal.
	label.position.y = 0.5 * CREDITS_LINE_SPACING_PX * PANEL_PIXEL_SIZE
	box.position += Vector3(label.position.x, label.position.y, 0.0)
	if sun_label != null and sun_label.visible:
		# Top of the title row: a top-aligned Label3D starts at its node position,
		# so put the node on the top edge of the main text block.
		sun_label.position.y = box.position.y + box.size.y
		var sb := sun_label.get_aabb()
		if sb.size.x > 0.0 and sb.size.y > 0.0:
			sb.position += Vector3(sun_label.position.x, sun_label.position.y, 0.0)
			box = box.merge(sb)
	var w := box.size.x + 2.0 * PANEL_PAD_M
	var h := box.size.y + 2.0 * PANEL_PAD_M
	(backing.mesh as QuadMesh).size = Vector2(w, h)
	var c := box.get_center()
	backing.position = Vector3(c.x, c.y, -0.01)

## Open in front of the head, on the boat's forward axis (-Z), and stay there.
func set_open(value: bool) -> void:
	if root == null:
		return
	if value and not is_open and _cam != null and _boat != null and _cam.is_inside_tree():
		place_credits()
	is_open = value
	root.visible = value

## PICO-45: results panel open or closed (placed like the Credits panel).
func set_results_open(value: bool) -> void:
	if results_root == null:
		return
	if value and not results_open and _cam != null and _boat != null and _cam.is_inside_tree():
		var fwd := -_cam.global_transform.basis.z
		var target := Transform3D(_cam.global_transform.basis.orthonormalized(), _cam.global_position + fwd * PANEL_DISTANCE_M)
		results_root.transform = _boat.global_transform.affine_inverse() * target
	results_open = value
	results_root.visible = value

func set_results_text(text: String) -> void:
	if results_label != null and results_label.text != text:
		results_label.text = text
	fit_results()

## Same backing fit as fit() (no sun label).
func fit_results() -> void:
	if results_label == null or results_backing == null:
		return
	var box := results_label.get_aabb()
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	results_label.position.y = 0.5 * CREDITS_LINE_SPACING_PX * PANEL_PIXEL_SIZE
	box.position += Vector3(results_label.position.x, results_label.position.y, 0.0)
	(results_backing.mesh as QuadMesh).size = Vector2(box.size.x + 2.0 * PANEL_PAD_M, box.size.y + 2.0 * PANEL_PAD_M)
	var c := box.get_center()
	results_backing.position = Vector3(c.x, c.y, -0.01)

func set_aux(text: String) -> void:
	if aux != null:
		aux.text = text

func toggle() -> void:
	set_open(not is_open)

## Credits panel: at the eye's position, same orientation as the camera (square to
## the view), PANEL_DISTANCE_M ahead along the camera's forward axis. It is a
## child of the boat, so it is world-locked: it stays where it opened and turns
## with the boat.
func place_credits() -> void:
	if root == null or _cam == null or _boat == null or not _cam.is_inside_tree():
		return
	var fwd := -_cam.global_transform.basis.z
	var target := Transform3D(_cam.global_transform.basis.orthonormalized(), _cam.global_position + fwd * PANEL_DISTANCE_M)
	root.transform = _boat.global_transform.affine_inverse() * target

## Stack the secondary block, the banner and the strip from the top of the view.
## Each block's height comes from its Label3D, so a longer banner (a long mode
## label) or an extra strip line (Sun: n/a) pushes the blocks below it down
## instead of overlapping them.
func layout(banner: Label3D, hud: Label3D) -> void:
	var z := -1.5
	var y := AUX_TOP_M
	if aux != null:
		aux.position = Vector3(0.0, y, z)
		y -= text_height_m(aux) + GAP_M
	if banner != null:
		banner.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		banner.position = Vector3(0.0, y, z)
		y -= text_height_m(banner) + GAP_M
	if hud != null:
		hud.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		hud.position = Vector3(0.0, y, z)

static func text_height_m(l: Label3D) -> float:
	if l == null or l.text == "":
		return 0.0
	var h := l.get_aabb().size.y
	if h > 0.0:
		return h
	return float(l.text.split("\n").size()) * float(l.font_size) * l.pixel_size

