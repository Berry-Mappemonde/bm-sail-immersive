class_name LegProgress
extends RefCounted
## PICO-45 (docs/GAME-DESIGN.md 2.0.1): progress along the baked leg.
##
## The boat is credited distance_nm × cos(offset) of leg progress per step,
## where offset is the helm offset from the leg course (HelmInput.offset_deg,
## clamped to ±HELM_MAX_OFFSET_DEG, so the factor stays between 0.5 and 1).
## This is geometry, not data: it is the progress along the leg of a boat
## steering offset degrees off the leg course (VMG along the leg). The offset,
## not the lagging heading, is used so the credit never goes negative during a
## yaw-rate-limited turn at a course change. Used for the player in every mode
## (Free sail included, so "x / 60 nm" has one definition) and for the ghosts.

## Leg progress credited for one step. A non-finite or negative distance (no
## speed, NaN wind) credits 0. A non-finite offset is treated as 0 (no helm).
static func credit_nm(distance_nm: float, offset_deg: float) -> float:
	if not is_finite(distance_nm) or distance_nm <= 0.0:
		return 0.0
	return distance_nm * factor(offset_deg)

## cos(offset) with the offset clamped to the helm range: 1 at 0°, 0.5 at ±60°.
static func factor(offset_deg: float) -> float:
	var o := offset_deg if is_finite(offset_deg) else 0.0
	o = clampf(o, -HelmInput.HELM_MAX_OFFSET_DEG, HelmInput.HELM_MAX_OFFSET_DEG)
	return cos(deg_to_rad(o))

## Leg course at a leg position (nm), from points[].course_deg of the baked leg
## (data/leg-larochelle-60nm.json). Same rule as main.gd has used since PICO-41:
## the segment that contains nm, else the first segment's course.
static func course_at(leg: Dictionary, nm: float) -> float:
	var pts: Array = leg.get("points", [])
	if pts.is_empty():
		return NAN
	for i in range(pts.size() - 1):
		var a: Dictionary = pts[i]
		var b: Dictionary = pts[i + 1]
		if nm >= float(a["nm"]) and nm <= float(b["nm"]) and a["course_deg"] != null:
			return float(a["course_deg"])
	var first: Dictionary = pts[0]
	if first["course_deg"] == null:
		return NAN
	return float(first["course_deg"])
