class_name GhostBeacon
extends Node3D
## PICO-45 (docs/GAME-DESIGN.md 2.1): the marker of a ghost competitor.
##
## Home-made from one Godot primitive mesh (a slim cone standing on the water),
## one flat unshaded colour and one text label with the ghost's EN/FR name. It is
## a beacon, not a boat: no hull, no sail, no production-boat silhouette, no
## brand or builder name. No texture, no downloaded model (ASSETS.md row).
## Budget (docs/PERF-BUDGET.md ghost row, ASSUMED A10): 2 beacons together stay
## within 2 000 triangles and 4 draw calls (1 mesh surface + 1 label each).
##
## Display sizes below are ASSUMED (A12): drawing choices only, no boat figure.

## ASSUMED (A12). Height of the cone above the water, m.
const HEIGHT_M := 6.0
## ASSUMED (A12). Radius of the cone base, m.
const RADIUS_M := 0.6
## ASSUMED (A12). Radial segments of the cone (16 triangles per side ring).
const SEGMENTS := 8
## ASSUMED (A12). Side distance from the player's track, m, so a beacon level
## with the player is drawn beside the boat and not inside it.
const LATERAL_M := 30.0
## ASSUMED (A12). Label size: a 48 px font at 0.02 m per px is about 1 m high.
const LABEL_FONT_SIZE := 48
const LABEL_PIXEL_SIZE := 0.02

var cone: MeshInstance3D
var label: Label3D

func build(colour: Color) -> void:
	cone = MeshInstance3D.new()
	cone.name = "BeaconCone"
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = RADIUS_M
	m.height = HEIGHT_M
	m.radial_segments = SEGMENTS
	m.rings = 0
	m.cap_top = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = colour
	m.material = mat
	cone.mesh = m
	cone.position = Vector3(0.0, 0.5 * HEIGHT_M, 0.0)
	add_child(cone)
	label = Label3D.new()
	label.name = "BeaconLabel"
	label.font_size = LABEL_FONT_SIZE
	label.pixel_size = LABEL_PIXEL_SIZE
	label.outline_size = 12
	label.modulate = colour
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, HEIGHT_M + 1.0, 0.0)
	add_child(label)

func set_text(t: String) -> void:
	if label != null and label.text != t:
		label.text = t

## World position of a ghost gap_nm ahead of the player (negative: behind),
## along the leg course course_deg, side metres to starboard (negative: port).
## Same heading convention as main.gd: forward is (sin h, 0, -cos h).
static func place(player_pos: Vector3, course_deg: float, gap_nm: float, side_m: float) -> Vector3:
	var h := deg_to_rad(course_deg if is_finite(course_deg) else 0.0)
	var fwd := Vector3(sin(h), 0.0, -cos(h))
	var right := Vector3(cos(h), 0.0, sin(h))
	var g := gap_nm if is_finite(gap_nm) else 0.0
	return Vector3(player_pos.x, 0.0, player_pos.z) + fwd * g * 1852.0 + right * side_m
