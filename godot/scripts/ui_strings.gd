class_name UiStrings
extends RefCounted
## PICO-42: one EN/FR table for the visible HUD, date-list and Credits strings.
## PICO-43 adds the port diagnostics panel strings (port_*) and hud_at_port.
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
}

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
