class_name UiStrings
extends RefCounted
## PICO-42: one EN/FR table for the visible HUD, date-list and Credits strings.
## PICO-43 adds the port diagnostics panel strings (port_*) and hud_at_port.
## PICO-45 adds the cockpit menu, scenario, stage list, run and results strings
## (docs/GAME-DESIGN.md section 9; PICO45_KEYS lists them).
## No value is invented here: only fixed labels and credit wording that already
## stand in docs/DATA_SOURCES.md, THIRD_PARTY_LICENSES, ASSETS.md and SkySun.
## Strings that other scripts already own in both languages (sea line in
## sea_state.gd, heel and leeway in boat_physics.gd, helm and trim in
## helm_input.gd, mode labels in the baked files) stay where they are.

const TABLE := {
	"hud_departure": {
		"en": "Departure: %s  ·  t+%02d h %02d",
		"fr": "Départ : %s  ·  t+%02d h %02d",
	},
	"hud_wind": {
		"en": "Wind %s kn (gusts %s) from %s°",
		"fr": "Vent %s kn (rafales %s) de %s°",
	},
	"hud_speed": {
		"en": "Speed (ESTIMATED polar) %s kn  ·  %s / %s nm",
		"fr": "Vitesse (polaire ESTIMÉE) %s kn  ·  %s / %s nm",
	},
	"hud_source": {
		"en": "Source: Open-Meteo.com (CC BY 4.0) · ERA5/C3S · NOAA GFS",
		"fr": "Source\u202f: Open-Meteo.com (CC BY 4.0) · ERA5/C3S · NOAA GFS",   # U+202F narrow no-break space before the colon (PICO-26)
	},
	"hud_hint_keys": {
		"en": "[A/D helm · W/S sheet · C centre · P autopilot · O port]",
		"fr": "[A/D barre · W/S écoute · C centre · P pilote · O port]",
	},
	"hud_hint_more": {
		"en": "[B/N date · , list · L FR/EN · K credits · M sound]",
		"fr": "[B/N date · , liste · L FR/EN · K crédits · M son]",
	},
	"sound_off": {
		"en": "Sound off",
		"fr": "Son coupé",
	},
	"hud_no_mode": {
		"en": "n/a",
		"fr": "n/a",
	},
	"sun_na": {
		"en": "Sun: n/a",
		"fr": "Soleil : n/a",
	},
	"list_title": {
		"en": "Baked dates",
		"fr": "Dates enregistrées",
	},
	"list_footer": {
		"en": "[,] list  ·  . next  ·  / previous  ·  Enter choose",
		"fr": "[,] liste  ·  . suivant  ·  / précédent  ·  Entrée choisir",
	},
	"no_data": {
		"en": "No data for this date",
		"fr": "Pas de données pour cette date",
	},
	"stale": {
		"en": "Forecast date has passed · shown as a replay",
		"fr": "Date de prévision passée · affichée comme un rejeu",
	},
	"port_title": {
		"en": "Stopped at port: %s",
		"fr": "À l'arrêt au port : %s",
	},
	"port_coords": {
		"en": "Lat %s · Lon %s (route GeoJSON)",
		"fr": "Lat %s · Lon %s (GeoJSON de la route)",
	},
	"port_leg": {
		"en": "Leg: %s · %s nm (great circle)",
		"fr": "Étape : %s · %s nm (orthodromie)",
	},
	"port_leg_na": {
		"en": "Leg: n/a",
		"fr": "Étape : n/a",
	},
	"port_route_source": {
		"en": "Route: NAVIGUIDE GeoJSON @%s · %s",
		"fr": "Route : GeoJSON NAVIGUIDE @%s · %s",
	},
	"port_weather": {
		"en": "Weather: %s · %s",
		"fr": "Météo : %s · %s",
	},
	"port_wind": {
		"en": "t+%02d h · Wind %s kn (gusts %s) from %s°",
		"fr": "t+%02d h · Vent %s kn (rafales %s) de %s°",
	},
	"port_weather_na": {
		"en": "Weather: n/a (no baked weather covers this port)",
		"fr": "Météo : n/a (aucune météo enregistrée ne couvre ce port)",
	},
	"port_waves": {
		"en": "Waves %s m, %s s from %s°",
		"fr": "Vagues %s m, %s s de %s°",
	},
	"port_wind_na": {
		"en": "Wind n/a · Waves n/a",
		"fr": "Vent n/a · Vagues n/a",
	},
	"port_weather_source": {
		"en": "Weather source: %s",
		"fr": "Source météo : %s",
	},
	"port_hint": {
		"en": "[O cast off · J next port · I hide]",
		"fr": "[O larguer · J port suivant · I masquer]",
	},
	"hud_at_port": {
		"en": "Stopped at port · I port info",
		"fr": "À l'arrêt au port · I infos escale",
	},
	# PICO-45 (docs/GAME-DESIGN.md section 9): cockpit menu, scenarios, stage list, run HUD and results.
	"menu_title": {
		"en": "Menu",
		"fr": "Menu",
	},
	"menu_free": {
		"en": "Free sail",
		"fr": "Navigation libre",
	},
	"menu_regatta": {
		"en": "Regatta",
		"fr": "Régate",
	},
	"menu_staged": {
		"en": "Staged legs",
		"fr": "Étapes",
	},
	"menu_cast_off": {
		"en": "Cast off",
		"fr": "Larguer les amarres",
	},
	"menu_stop_port": {
		"en": "Stop at port",
		"fr": "S'arrêter au port",
	},
	"menu_port_info": {
		"en": "Port info",
		"fr": "Infos escale",
	},
	"menu_next_port": {
		"en": "Next port",
		"fr": "Port suivant",
	},
	"menu_settings": {
		"en": "Settings",
		"fr": "Réglages",
	},
	"menu_credits": {
		"en": "Credits",
		"fr": "Crédits",
	},
	"menu_restart": {
		"en": "Restart",
		"fr": "Recommencer",
	},
	"menu_resume": {
		"en": "Resume",
		"fr": "Reprendre",
	},
	"menu_close": {
		"en": "Close menu",
		"fr": "Fermer le menu",
	},
	"menu_back": {
		"en": "Back",
		"fr": "Retour",
	},
	"menu_set_language": {
		"en": "Language: %s",
		"fr": "Langue : %s",
	},
	"menu_lang_name": {
		"en": "English",
		"fr": "français",
	},
	"menu_set_sound": {
		"en": "Sound: %s",
		"fr": "Son : %s",
	},
	"menu_set_autopilot": {
		"en": "Autopilot: %s",
		"fr": "Pilote auto : %s",
	},
	"menu_on": {
		"en": "on",
		"fr": "activé",
	},
	"menu_off": {
		"en": "off",
		"fr": "coupé",
	},
	"menu_set_speed": {
		"en": "Voyage speed: ×%d",
		"fr": "Vitesse du voyage : ×%d",
	},
	"menu_set_date": {
		"en": "Departure date: %s",
		"fr": "Date de départ : %s",
	},
	"menu_page_next": {
		"en": "Next page",
		"fr": "Page suivante",
	},
	"menu_page_prev": {
		"en": "Previous page",
		"fr": "Page précédente",
	},
	"stage_page": {
		"en": "Page %d/%d",
		"fr": "Page %d/%d",
	},
	"menu_locked_sailing": {
		"en": "locked while sailing",
		"fr": "verrouillé en navigation",
	},
	"menu_locked_run": {
		"en": "locked during a run",
		"fr": "verrouillé pendant une course",
	},
	"menu_locked_no_data": {
		"en": "locked: no baked weather",
		"fr": "verrouillé : pas de météo enregistrée",
	},
	"menu_hint_ray": {
		"en": "Point, then pull the trigger",
		"fr": "Visez, puis appuyez sur la gâchette",
	},
	"menu_hint_stick": {
		"en": "or stick up/down, then trigger",
		"fr": "ou joystick haut/bas, puis gâchette",
	},
	"hud_hint_menu": {
		"en": "[Tab or hold left Menu: menu]",
		"fr": "[Tab ou Menu gauche maintenu : menu]",
	},
	"stage_title": {
		"en": "Stages",
		"fr": "Étapes",
	},
	"stage_playable": {
		"en": "playable: first %s nm",
		"fr": "jouable : %s premiers nm",
	},
	"run_prestart": {
		"en": "At the start: cast off to begin",
		"fr": "Au départ : larguez pour commencer",
	},
	"run_you": {
		"en": "You",
		"fr": "Vous",
	},
	"run_ghost_a": {
		"en": "Ghost A · fixed course",
		"fr": "Fantôme A · cap fixe",
	},
	"run_ghost_b": {
		"en": "Ghost B · best VMG",
		"fr": "Fantôme B · meilleur VMG",
	},
	"run_gap": {
		"en": "%s  %s nm",
		"fr": "%s  %s nm",
	},
	"run_gap_legend": {
		"en": "+ = ahead of you",
		"fr": "+ = devant vous",
	},
	"run_limit": {
		"en": "Run limit: %d h of voyage time",
		"fr": "Limite de la course : %d h de temps de voyage",
	},
	"results_title": {
		"en": "Results",
		"fr": "Résultats",
	},
	"results_scale": {
		"en": "Voyage speed ×%d",
		"fr": "Vitesse du voyage ×%d",
	},
	"results_time": {
		"en": "Elapsed (voyage time): %s",
		"fr": "Temps écoulé (temps de voyage) : %s",
	},
	"results_row": {
		"en": "%s  %s  %s",
		"fr": "%s  %s  %s",
	},
	"results_dnf": {
		"en": "DNF (did not finish)",
		"fr": "DNF (n'a pas fini)",
	},
	"results_reached": {
		"en": "Reached %s of %s nm",
		"fr": "Atteint : %s sur %s nm",
	},
	"results_dist": {
		"en": "Distance sailed: %s nm",
		"fr": "Distance parcourue : %s nm",
	},
	"results_speed": {
		"en": "Mean speed (estimated polar): %s kn",
		"fr": "Vitesse moyenne (polaire estimée) : %s kn",
	},
	"results_vmg": {
		"en": "Mean progress along the leg (VMG): %s kn",
		"fr": "Progression moyenne sur la route (VMG) : %s kn",
	},
	"results_helm_auto": {
		"en": "Helm: autopilot only",
		"fr": "Barre : pilote seul",
	},
	"results_helm_manual": {
		"en": "Helm: manual input used",
		"fr": "Barre : barre manuelle utilisée",
	},
	"results_restart": {
		"en": "Menu → Restart",
		"fr": "Menu → Recommencer",
	},
	"credits_title": {
		"en": "Credits",
		"fr": "Crédits",
	},
	"credits_open_meteo": {
		"en": "Weather and sea data: Open-Meteo.com, CC BY 4.0",
		"fr": "Données vent et mer : Open-Meteo.com, CC BY 4.0",
	},
	"credits_era5": {
		"en": "ERA5: Copernicus Climate Change Service (C3S) / ECMWF (doi:10.24381/cds.adbb2d47)",
		"fr": "ERA5 : Copernicus Climate Change Service (C3S) / ECMWF (doi:10.24381/cds.adbb2d47)",
	},
	"credits_waves": {
		"en": "Waves: ERA5-Ocean (C3S), GFS-Wave (NOAA NCEP), MFWAM (Meteo-France, generated using E.U. Copernicus Marine Service Information).",
		"fr": "Vagues : ERA5-Ocean (C3S), GFS-Wave (NOAA NCEP), MFWAM (Meteo-France, generated using E.U. Copernicus Marine Service Information).",
	},
	"credits_noaa": {
		"en": "NOAA GFS — no endorsement by NOAA implied",
		"fr": "NOAA GFS — aucune approbation de la\nNOAA n'est sous-entendue",
	},
	"credits_assets": {
		"en": "Boat, ocean, sail, props, sound: home-made (ASSETS.md)",
		"fr": "Bateau, océan, voile, accessoires, son : faits maison (ASSETS.md)",
	},
	"credits_engine": {
		"en": "Engine: Godot Engine, MIT licence · godot_openxr_vendors, MIT (THIRD_PARTY_LICENSES)",
		"fr": "Moteur : Godot Engine, licence MIT · godot_openxr_vendors, MIT (THIRD_PARTY_LICENSES)",
	},
	"credits_close": {
		"en": "[K] close",
		"fr": "[K] fermer",
	},
	# PICO-2 review fix: on-screen equivalent of the swell, current and
	# protected-area sounds, and the sound legend (Menu → Settings).
	"cue_swell": {
		"en": "Swell pulse: every %s s, %s m, from %s°",
		"fr": "Houle (pulsation) : toutes les %s s, %s m, de %s°",
	},
	"cue_current": {
		"en": "Current tone: %s kn towards %s°",
		"fr": "Courant (son) : %s kn vers %s°",
	},
	"cue_mpa_near": {
		"en": "Protected area near: %s",
		"fr": "Aire protégée proche : %s",
	},
	"cue_mpa_inside": {
		"en": "In protected area: %s",
		"fr": "Dans l'aire protégée : %s",
	},
	"cue_mpa_note": {
		"en": "Approximate boundary, not an official limit",
		"fr": "Limite approximative, pas une limite officielle",
	},
	"cue_mpa_source": {
		"en": "Source: %s, %s",
		"fr": "Source\u202f: %s, %s",
	},
	"menu_sound_legend": {
		"en": "Sound legend",
		"fr": "Légende des sons",
	},
	"legend_wind": {
		"en": "Wind: hiss, louder in stronger wind",
		"fr": "Vent : souffle, plus fort quand le vent forcit",
	},
	"legend_water": {
		"en": "Water: rush on the hulls, louder with speed",
		"fr": "Eau : bruit sur les coques, plus fort avec la vitesse",
	},
	"legend_creak": {
		"en": "Creak: one per wave, from a hull",
		"fr": "Craquement : un par vague, depuis une coque",
	},
	"legend_swell": {
		"en": "Low pulse: one beat per swell period",
		"fr": "Pulsation grave : un battement par période de houle",
	},
	"legend_current": {
		"en": "Steady tone: ocean current, from its direction",
		"fr": "Son continu : courant, depuis sa direction",
	},
	"legend_mpa": {
		"en": "High tone, ping: protected area near, crossed",
		"fr": "Son aigu, bip : aire protégée proche, franchie",
	},
	"legend_hud": {
		"en": "Also written on the HUD: swell, current, protected area",
		"fr": "Aussi écrit sur le HUD : houle, courant, aire protégée",
	},
}

## PICO-2 review-fix keys (cues and sound legend), checked by _pico2_cues.
const PICO2_CUE_KEYS: PackedStringArray = [
	"cue_swell", "cue_current", "cue_mpa_near", "cue_mpa_inside", "cue_mpa_note", "cue_mpa_source",
	"menu_sound_legend", "legend_wind", "legend_water", "legend_creak", "legend_swell",
	"legend_current", "legend_mpa", "legend_hud",
]

## Lines of the sound legend (Menu → Settings → Sound legend), in order.
const LEGEND_KEYS: PackedStringArray = [
	"legend_wind", "legend_water", "legend_creak", "legend_swell", "legend_current", "legend_mpa", "legend_hud",
]

## PICO-45 keys (docs/GAME-DESIGN.md section 9), checked by _pico45_strings_en_fr.
const PICO45_KEYS: PackedStringArray = [
	"menu_title",
	"menu_free",
	"menu_regatta",
	"menu_staged",
	"menu_cast_off",
	"menu_stop_port",
	"menu_port_info",
	"menu_next_port",
	"menu_settings",
	"menu_credits",
	"menu_restart",
	"menu_resume",
	"menu_close",
	"menu_back",
	"menu_set_language",
	"menu_lang_name",
	"menu_set_sound",
	"menu_set_autopilot",
	"menu_on",
	"menu_off",
	"menu_set_speed",
	"menu_set_date",
	"menu_page_next",
	"menu_page_prev",
	"stage_page",
	"menu_locked_sailing",
	"menu_locked_run",
	"menu_locked_no_data",
	"menu_hint_ray",
	"menu_hint_stick",
	"hud_hint_menu",
	"stage_title",
	"stage_playable",
	"run_prestart",
	"run_you",
	"run_ghost_a",
	"run_ghost_b",
	"run_gap",
	"run_gap_legend",
	"run_limit",
	"results_title",
	"results_scale",
	"results_time",
	"results_row",
	"results_dnf",
	"results_reached",
	"results_dist",
	"results_speed",
	"results_vmg",
	"results_helm_auto",
	"results_helm_manual",
	"results_restart",
]

## Lines of the Credits panel, in order. The sky credit is SkySun's own constant.
const CREDITS_KEYS: PackedStringArray = [
	"credits_open_meteo", "credits_era5", "credits_waves", "credits_noaa",
]
const CREDITS_TAIL_KEYS: PackedStringArray = [
	"credits_assets", "credits_engine",
]

## "fr" for any locale that starts with fr (fr, fr_CA, fr_FR, FR-be), else "en".
## Pure: main.gd passes OS.get_locale().
static func lang_for_locale(locale: String) -> String:
	return "fr" if locale.strip_edges().to_lower().begins_with("fr") else "en"

## One string. An unknown key or language returns "" so a test can see the hole.
static func s(key: String, lang: String) -> String:
	if not TABLE.has(key):
		return ""
	var row: Dictionary = TABLE[key]
	return str(row.get("fr" if lang == "fr" else "en", ""))

static func sky_credit(lang: String) -> String:
	return SkySun.CREDIT_FR if lang == "fr" else SkySun.CREDIT_EN
