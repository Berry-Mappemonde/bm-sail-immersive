class_name StageList
extends RefCounted
## PICO-45 (docs/GAME-DESIGN.md 2.2): the Staged legs list, from the route
## catalogue (data/routes-naviguide.json via RouteStops, read-only use).
##
## Each row shows the stage number, the leg name (from – to, as RouteStops
## prints it), its great-circle length from the catalogue and a state. Only
## stage 1 (catalogue leg 0, La Rochelle) is playable, over the first
## leg_nm of baked weather; every other stage is locked with the reason
## "locked: no baked weather" and shows no wind, sea or time. With no baked
## file loaded, stage 1 is locked for the same reason. Nothing is invented.

## ASSUMED (A9). Rows per page: the largest size for which every page of the
## longest EN and FR stage names fits the 12-line panel limit
## (_pico45_stage_page_in_view measures it). At most 8.
const PAGE_SIZE := 3
const PLAYABLE_INDEX := 0

static func page_count(n_rows: int) -> int:
	if n_rows <= 0:
		return 1
	return int(ceil(float(n_rows) / float(PAGE_SIZE)))

## Row of catalogue leg i: {id, text, enabled, leg_index, playable}.
static func row(legs: Array, i: int, lang: String, leg_nm: float, has_data: bool) -> Dictionary:
	var l: Dictionary = legs[i]
	var playable := i == PLAYABLE_INDEX and has_data
	var state := ""
	if playable:
		state = UiStrings.s("stage_playable", lang) % HudPanel.fmt(leg_nm, 0)
	else:
		state = UiStrings.s("menu_locked_no_data", lang)
	var text := "%d. %s · %s nm · %s" % [i + 1, RouteStops.leg_display(l), HudPanel.fmt(float(l.get("length_nm", NAN)), 1), state]
	return {"id": "stage:%d" % i, "text": text, "enabled": playable, "leg_index": i, "playable": playable}

## Rows of one page (0-based page, wrapped into range).
static func page_rows(legs: Array, page: int, lang: String, leg_nm: float, has_data: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pages := page_count(legs.size())
	var p := posmod(page, pages)
	var start := p * PAGE_SIZE
	for i in range(start, mini(start + PAGE_SIZE, legs.size())):
		out.append(row(legs, i, lang, leg_nm, has_data))
	return out
