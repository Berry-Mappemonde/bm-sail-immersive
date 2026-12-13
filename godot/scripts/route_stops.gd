class_name RouteStops
extends RefCounted
## PICO-43: route and stop catalogue (res://data/routes-naviguide.json, built by
## tools/make_routes.py from the NAVIGUIDE route GeoJSON @81369d7), the
## underway / stopped-at-port state, and the port-only diagnostics panel.
##
## Nothing is invented here. Port names and [lon, lat] come from the catalogue,
## leg lengths are the catalogue's great-circle values, and weather figures come
## only from a baked weather file that covers the port (bounding box of its own
## sample lat/lon). Outside that box every weather figure is "n/a": La Rochelle
## weather is never shown for another port. See docs/ROUTES.md.
##
## Hard rule: the panel is visible only while at_port is true. Opening or
## toggling it while underway leaves it hidden.

const CATALOGUE_PATH := "res://data/routes-naviguide.json"
const SCHEMA := "bm-sail-routes/1"
const R_NM := 3440.065   # same sphere as tools/make_routes.py and tools/make_leg.py

# Same look and size as the Credits panel (hud_panel.gd), so PICO-42 legibility holds.
const PANEL_DISTANCE_M := HudPanel.PANEL_DISTANCE_M
const PANEL_PIXEL_SIZE := HudPanel.PANEL_PIXEL_SIZE
const PANEL_FONT_SIZE := HudPanel.PANEL_FONT_SIZE
const PANEL_WIDTH_PX := HudPanel.PANEL_WIDTH_PX
const PANEL_PAD_M := HudPanel.PANEL_PAD_M
const LINE_SPACING_PX := HudPanel.CREDITS_LINE_SPACING_PX

var data: Dictionary = {}
var legs: Array = []
var waypoints: Array = []
var ports: Array = []
var at_port := false
var panel_open := false
var port_idx := 0
var leg_idx := -1

var root: Node3D
var label: Label3D
var backing: MeshInstance3D
var _boat: Node3D
var _cam: Camera3D

# ------------------------------------------------------------ catalogue --
func load_file(p: String) -> bool:
	var txt := FileAccess.get_file_as_string(p)
	if txt.is_empty():
		push_error("route catalogue missing: " + p)
		return false
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("route catalogue is not a JSON object: " + p)
		return false
	var doc: Dictionary = parsed
	if str(doc.get("schema", "")) != SCHEMA:
		push_error("route catalogue schema: unsupported " + str(doc.get("schema", "")))
		return false
	var why := WeatherStore.provenance_error(doc)
	if why != "":
		push_error("route catalogue provenance: " + why)
		return false
	data = doc
	legs = doc.get("legs", [])
	waypoints = doc.get("waypoints", [])
	ports = doc.get("ports", [])
	select_port(0)
	return true

func source_label() -> String:
	return str(data.get("source", ""))

func active_port() -> Dictionary:
	if ports.is_empty():
		return {}
	var p: Dictionary = ports[clampi(port_idx, 0, ports.size() - 1)]
	return p

func active_leg() -> Dictionary:
	if leg_idx < 0 or leg_idx >= legs.size():
		return {}
	var l: Dictionary = legs[leg_idx]
	return l

## Active port i (wraps). The active leg is the first maritime leg leaving the
## port, else the first one arriving there, else none (n/a).
func select_port(i: int) -> void:
	if ports.is_empty():
		port_idx = 0
		leg_idx = -1
		return
	port_idx = posmod(i, ports.size())
	var p := active_port()
	leg_idx = -1
	for key in ["departing_leg_index", "arriving_leg_index"]:
		var v: Variant = p.get(key)
		if v != null:
			leg_idx = int(v)
			break

func next_port(step: int = 1) -> void:
	select_port(port_idx + step)

static func port_lat(p: Dictionary) -> float:
	var c: Array = p.get("coordinates", [])
	return float(c[1]) if c.size() >= 2 else NAN

static func port_lon(p: Dictionary) -> float:
	var c: Array = p.get("coordinates", [])
	return float(c[0]) if c.size() >= 2 else NAN

# ---------------------------------------------------------------- state --
## Stopped at the active port (true) or underway (false). Arriving opens the
## panel; casting off closes it.
func set_at_port(value: bool) -> void:
	at_port = value
	panel_open = value
	_sync()

func toggle_at_port() -> void:
	set_at_port(not at_port)

## Open or close the diagnostics panel. Underway this always ends hidden.
func request_panel(open: bool) -> void:
	panel_open = open and at_port
	_sync()

func toggle_panel() -> void:
	request_panel(not panel_open)

func panel_visible() -> bool:
	return at_port and panel_open

## Visible only when stopped at a port with the panel open, and not behind the
## Credits panel. Called every frame by main.gd.
func apply_visibility(credits_open: bool) -> void:
	if not at_port:
		panel_open = false
	if root != null:
		root.visible = panel_visible() and not credits_open

func _sync() -> void:
	if not at_port:
		panel_open = false
	if root != null:
		if panel_visible() and not root.visible:
			place()
		root.visible = panel_visible()

# ------------------------------------------------------------- coverage --
static func hav_nm(lon1: float, lat1: float, lon2: float, lat2: float) -> float:
	var la1 := deg_to_rad(lat1)
	var la2 := deg_to_rad(lat2)
	var dla := la2 - la1
	var dlo := deg_to_rad(lon2 - lon1)
	var h := sin(dla / 2.0) * sin(dla / 2.0) + cos(la1) * cos(la2) * sin(dlo / 2.0) * sin(dlo / 2.0)
	return 2.0 * R_NM * asin(sqrt(minf(1.0, h)))

## Bounding box of a baked weather file, from its own samples[].lat / .lon.
## ok is false when the file has no sample position.
static func weather_bbox(doc: Dictionary) -> Dictionary:
	var samples: Array = doc.get("samples", [])
	var out := {"ok": false, "lat_min": INF, "lat_max": -INF, "lon_min": INF, "lon_max": -INF}
	for s in samples:
		if typeof(s) != TYPE_DICTIONARY:
			continue
		var sd: Dictionary = s
		if sd.get("lat") == null or sd.get("lon") == null:
			continue
		var la := float(sd["lat"])
		var lo := float(sd["lon"])
		out["lat_min"] = minf(float(out["lat_min"]), la)
		out["lat_max"] = maxf(float(out["lat_max"]), la)
		out["lon_min"] = minf(float(out["lon_min"]), lo)
		out["lon_max"] = maxf(float(out["lon_max"]), lo)
		out["ok"] = true
	return out

## True when (lat, lon) lies inside the file's sample box (edges included).
static func covers(doc: Dictionary, lat: float, lon: float) -> bool:
	if not is_finite(lat) or not is_finite(lon):
		return false
	var b := weather_bbox(doc)
	if not bool(b["ok"]):
		return false
	return lat >= float(b["lat_min"]) and lat <= float(b["lat_max"]) and lon >= float(b["lon_min"]) and lon <= float(b["lon_max"])

## Baked weather at the port, from the sample nearest to the port's coordinates
## (great circle), at the given hour. Outside the box: covered=false, all NaN.
static func weather_at_port(store: WeatherStore, p: Dictionary, hour: float) -> Dictionary:
	var out := {"covered": false, "mode": "", "date": "", "source": "",
		"tws": NAN, "gust": NAN, "wdir": NAN, "hs": NAN, "wvper": NAN, "wvdir": NAN,
		"sample_nm": NAN, "sample_dist_nm": NAN}
	if store == null or store.data.is_empty() or p.is_empty():
		return out
	var lat := port_lat(p)
	var lon := port_lon(p)
	if not covers(store.data, lat, lon):
		return out
	var best_nm := NAN
	var best_d := INF
	for s in (store.data.get("samples", []) as Array):
		var sd: Dictionary = s
		if sd.get("lat") == null or sd.get("lon") == null or sd.get("nm") == null:
			continue
		var d := hav_nm(lon, lat, float(sd["lon"]), float(sd["lat"]))
		if d < best_d:
			best_d = d
			best_nm = float(sd["nm"])
	if is_nan(best_nm):
		return out
	out["covered"] = true
	out["mode"] = store.mode()
	out["date"] = store.departure_date()
	out["source"] = str(store.data.get("source", ""))
	out["sample_nm"] = best_nm
	out["sample_dist_nm"] = best_d
	out["tws"] = store.at(best_nm, hour, "wind_speed_10m")
	out["gust"] = store.at(best_nm, hour, "wind_gusts_10m")
	out["wdir"] = store.at(best_nm, hour, "wind_direction_10m")
	out["hs"] = store.at(best_nm, hour, "wave_height")
	out["wvper"] = store.at(best_nm, hour, "wave_period")
	out["wvdir"] = store.at(best_nm, hour, "wave_direction")
	return out

# ----------------------------------------------------------------- text --
## Commit after "@" in the catalogue source (81369d7), "" when absent.
static func source_revision(src: String) -> String:
	var re := RegEx.new()
	re.compile("@([0-9a-f]{7,40})")
	var hit := re.search(src)
	return hit.get_string(1) if hit != null else ""

## Licence words in the catalogue source, e.g. "MIT/Apache-2.0" (last parenthesis,
## without "own work, "), "" when absent.
static func source_licence(src: String) -> String:
	var a := src.rfind("(")
	var b := src.rfind(")")
	if a < 0 or b <= a:
		return ""
	var inner := src.substr(a + 1, b - a - 1).strip_edges()
	var parts := inner.split(",")
	return parts[parts.size() - 1].strip_edges()
static func leg_display(l: Dictionary) -> String:
	if l.is_empty():
		return ""
	var t := str(l.get("from", "")) + " – " + str(l.get("to", ""))
	if l.get("antimeridian_part") != null:
		t += " (%d)" % int(l["antimeridian_part"])
	return t

## Diagnostics text. w is weather_at_port(); mode_label is the label main.gd
## shows on the banner for the loaded file; hour is the voyage hour. The route
## line carries the commit and licence read from the catalogue source.
static func diag_text(lang: String, p: Dictionary, l: Dictionary, route_source: String, w: Dictionary, mode_label: String, hour: float) -> String:
	var lines: PackedStringArray = []
	lines.append(UiStrings.s("port_title", lang) % (str(p.get("name", "")) if not p.is_empty() else "n/a"))
	var lat_t := str(p.get("lat_text", "n/a")) if not p.is_empty() else "n/a"
	var lon_t := str(p.get("lon_text", "n/a")) if not p.is_empty() else "n/a"
	lines.append(UiStrings.s("port_coords", lang) % [lat_t, lon_t])
	if l.is_empty():
		lines.append(UiStrings.s("port_leg_na", lang))
	else:
		lines.append(UiStrings.s("port_leg", lang) % [leg_display(l), HudPanel.fmt(float(l.get("length_nm", NAN)), 1)])
	var rev := source_revision(route_source)
	var lic := source_licence(route_source)
	lines.append(UiStrings.s("port_route_source", lang) % [rev if rev != "" else "n/a", lic if lic != "" else "n/a"])
	if bool(w.get("covered", false)):
		var lab := mode_label.strip_edges()
		if lab == "":
			lab = str(w.get("mode", "n/a"))
		var date := str(w.get("date", ""))
		lines.append(UiStrings.s("port_weather", lang) % [lab, date if date != "" else "n/a"])
		lines.append(UiStrings.s("port_wind", lang) % [int(maxf(hour, 0.0)),
			HudPanel.fmt(float(w["tws"])), HudPanel.fmt(float(w["gust"])), HudPanel.fmt(float(w["wdir"]), 0)])
		lines.append(UiStrings.s("port_waves", lang) % [
			HudPanel.fmt(float(w["hs"]), 2), HudPanel.fmt(float(w["wvper"])), HudPanel.fmt(float(w["wvdir"]), 0)])
		var src := str(w.get("source", ""))
		lines.append(UiStrings.s("port_weather_source", lang) % (src if src != "" else "n/a"))
	else:
		lines.append(UiStrings.s("port_weather_na", lang))
		lines.append(UiStrings.s("port_wind_na", lang))
		lines.append(UiStrings.s("port_weather_source", lang) % "n/a")
	lines.append(UiStrings.s("port_hint", lang))
	return "\n".join(lines)

# ---------------------------------------------------------------- panel --
## Build the hidden panel under the boat (world-locked, like the Credits panel).
func attach(boat: Node3D, cam: Camera3D) -> void:
	_boat = boat
	_cam = cam
	root = Node3D.new()
	root.name = "PortDiagnosticsPanel"
	root.visible = false
	boat.add_child(root)
	label = Label3D.new()
	label.name = "PortDiagnosticsText"
	label.pixel_size = PANEL_PIXEL_SIZE
	label.font_size = PANEL_FONT_SIZE
	label.outline_size = 10
	label.line_spacing = LINE_SPACING_PX
	label.width = PANEL_WIDTH_PX
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.position.x = -0.5 * PANEL_WIDTH_PX * PANEL_PIXEL_SIZE
	label.no_depth_test = true
	label.render_priority = 21
	root.add_child(label)
	backing = MeshInstance3D.new()
	backing.mesh = QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.0, 0.0, 0.0, 0.97)
	mat.no_depth_test = true
	mat.render_priority = 20
	backing.material_override = mat
	root.add_child(backing)

func set_text(text: String) -> void:
	if label != null and label.text != text:
		label.text = text
	fit()

## Same backing fit as HudPanel.fit (without the sun label).
func fit() -> void:
	if label == null or backing == null:
		return
	var box := label.get_aabb()
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return
	label.position.y = 0.5 * LINE_SPACING_PX * PANEL_PIXEL_SIZE
	box.position += Vector3(label.position.x, label.position.y, 0.0)
	(backing.mesh as QuadMesh).size = Vector2(box.size.x + 2.0 * PANEL_PAD_M, box.size.y + 2.0 * PANEL_PAD_M)
	var c := box.get_center()
	backing.position = Vector3(c.x, c.y, -0.01)

## In front of the head at PANEL_DISTANCE_M, square to the view, child of the boat.
func place() -> void:
	if root == null or _cam == null or _boat == null or not _cam.is_inside_tree():
		return
	var fwd := -_cam.global_transform.basis.z
	var target := Transform3D(_cam.global_transform.basis.orthonormalized(), _cam.global_position + fwd * PANEL_DISTANCE_M)
	root.transform = _boat.global_transform.affine_inverse() * target
