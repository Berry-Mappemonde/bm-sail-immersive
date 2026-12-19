# Weather and sea data / Données vent et mer

All baked by `tools/bake_weather.py` from the **Open-Meteo** public APIs (no key, no account),
data licence **CC BY 4.0**. Open-Meteo's FREE API is **non-commercial** and < 10 000 calls/day
(https://open-meteo.com/en/terms, read 2026-12-06): the app bakes JSON in the repo, so the viewer makes
no live call. Attribution is stored in every baked file (`attribution`) and shown in the scene.

| Departure date | Mode (`mode`) | Wind | Waves | Label shown in scene |
|---|---|---|---|---|
| ≥ 7 days in the past | `reanalysis` | ERA5 (`archive-api`, `models=era5`) | ERA5-Ocean (`marine-api`, `models=era5_ocean`; no swell split → `n/a`) | Past replay · ERA5 reanalysis |
| last 7 days | `analysis` | GFS archived runs (`historical-forecast-api`, `gfs_seamless`) | GFS-Wave (`ncep_gfswave025`) | Recent replay · archived GFS runs |
| today … +15 days | `forecast` | GFS (`api`, `gfs_seamless`) | best-match wave model | GFS forecast (≤ 16 d) |
| > +15 days | `climatology` | median of the same dates over the last 10 full years (ERA5) | same, ERA5-Ocean | **CLIMATOLOGY · NOT a forecast** |

Rules: a value the provider does not return stays `null` and the HUD prints `n/a`; nothing is interpolated in time
beyond the hourly steps; the speed is zero if the wind is missing. Wave heights are real model values at the
nearest grid cell (stored under `grid_cells`), not sea-state observations at the boat. Not for navigation.

Known data quirk, kept as delivered: the GFS gust can be below the mean wind in some hours.

## Waves (PICO-42b)

The wave values come from the Open-Meteo Marine API, as listed in the table above: ERA5-Ocean (`era5_ocean`) for `reanalysis` and `climatology`, GFS-Wave (`ncep_gfswave025`) for `analysis`, and the best-match wave model for `forecast`. The four shipped files carry the same waves sentence in their `licence` (and `attribution`) field:

> Waves: ERA5-Ocean (C3S), GFS-Wave (NOAA NCEP), MFWAM (Meteo-France, generated using E.U. Copernicus Marine Service Information).

Files: `godot/data/weather-reanalysis-2026-07-14.json`, `godot/data/weather-analysis-2026-12-03.json`, `godot/data/weather-forecast-2026-12-10.json`, `godot/data/weather-climatology-2027-05-15.json`.

The in-app Credits panel shows this sentence (`credits_waves` in `godot/scripts/ui_strings.gd`, placed after the ERA5 credit): unchanged in English, and in French with the label « Vagues : » followed by the same source names and the same Copernicus Marine phrase in English. The headless self-test `_pico42b_waves_credit` reads the `licence` field of the four files at test time and checks that the English Credits line equals it byte for byte.

Route leg: first 60 nm of the NAVIGUIDE maritime route (`data/source-route-naviguide-81369d7.geojson`,
copy of `naviguide-simulator/public/route.geojson`, MIT/Apache-2.0).

Route catalogue (PICO-43): `data/routes-naviguide.json`, all maritime legs, waypoints and ports of the same
GeoJSON, built offline by `tools/make_routes.py`; provenance, great-circle formula and coverage rule in `docs/ROUTES.md`.

## Wind vs gust (baker rule, 6 Dec 2026)

Open-Meteo applies the same `wind_speed_unit` to `wind_speed_10m` and `wind_gusts_10m`
(verified on 2026-12-06 in kn, km/h and m/s). The earlier cases of “gust < mean wind”
were **not** a unit bug. Official docs: Forecast/GFS `wind_speed_10m` is Instant,
`wind_gusts_10m` is “Preceding hour max”; Historical/ERA5 gusts are “Instant” of the
indicated hour. An instant wind at time T can exceed the preceding-hour gust ending
at T when the wind is rising, and ERA5 can also return a lower instant gust.

The baker therefore stores the raw provider value in `wind_gusts_10m_provider` and
sets `wind_gusts_10m` to the max of that value, the next hour’s gust (Forecast/GFS
only, to cover the hour after T) and the instant wind. That is a consistency floor,
not a new observation. A missing provider gust stays `null` / `n/a`.

## Provenance fields

`tools/data_guard.py` (CI, after the brand guard) scans `data/baked/*.json`, `data/polar/*.json`, `data/leg-*.json` and `godot/data/*.json`. It fails if any of the five keys below is missing, if `retrieved_at` is not ISO-8601 UTC, if a numeric field has no declared unit, or if a `godot/data/` copy is not byte-identical to its `data/` source. `WeatherStore.load_file` refuses a weather file that fails the same five-key check; the headless self-test asserts it on every baked weather file and on the leg.

| Key | Meaning in the files shipped here |
|---|---|
| `source` | Weather: the existing `sources` list joined with `"; "` (`sources` is unchanged). Leg: the existing `source` string. Polar: `calibration_checks[].source` joined the same way. |
| `licence` | Weather: the existing `attribution` text, then `NOAA GFS — no endorsement by NOAA implied`. Open-Meteo is CC BY 4.0. ERA5 wording already in the repo: Copernicus Climate Change Service / ECMWF (doi:10.24381/cds.adbb2d47). Leg: `MIT/Apache-2.0`, the licence stated in its `source` string. Polar: `Apache-2.0 (estimate computed by tools/polar_estimate.py from published figures, see docs/POLAR_SOURCES.md)`. |
| `retrieved_at` | Weather: the existing `baked_utc` value (same instant). Leg and polar had no date in the file. Their `retrieved_at` is the committer date of the first commit that added them, `83a5ada` (`git log -1 --diff-filter=A --format=%cI`), `2026-12-06T23:44:39-05:00`, written in UTC as `2026-12-07T04:44:39Z`. A later run of `make_leg.py` or `polar_estimate.py` stamps the time of that run instead. These files were not regenerated for this change. |
| `mode` | Weather: unchanged (`reanalysis`, `analysis`, `forecast`, `climatology`). Leg: `route`. Polar: `estimate`. |
| `coverage` | Taken only from values already in the file. Weather: along-track `nm` of the first and last sample, plus the first and last `t`, or for climatology the `h` index range and `departure_date_utc` (no absolute sample time is stored). Leg: min/max of `nm`, `lat` and `lon` on `points`. Polar: min/max of `anchors[].twa`. The TWS grid is not in the JSON, so that part is `n/a`. |

A numeric field is accepted when its key ends with `_kn`, `_nm`, `_deg`, `_utc`, `_hpa`, `_km`, `_mm`, `_ft`, `_kg`, `_m` or `_s`, when that key (or a longer dotted path such as `grid_cells.wind`) is in the file's `units` map, or when the key is on the guard's count allow-list (`api_calls`, `h`). A `units` value of `unitless` marks a dimensionless factor (`anchors[].a`). Booleans and JSON `null` are not measurements. Lat/lon and Open-Meteo grid-cell coordinates are decimal degrees. Wind speeds and gusts, including `wind_gusts_10m_provider`, are knots (`wind_speed_unit=kn`). Wave and swell heights are metres, periods are seconds, and directions are `deg (from)`, matching the units map the baker already wrote. `provenance.requests[].http_status` is declared as `http status code`. Ocean-current units are not hard-coded: a schema v2 bake copies `hourly_units` from the currents response when that response actually contains the variable (see below).

## Layout v2 (PICO-30)

A new bake is schema `bm-sail-weather/2` at `data/baked/<leg-id>/weather-<mode>-<YYYY-MM-DD>.json`. `<leg-id>` is the leg filename stem, so `data/leg-larochelle-60nm.json` writes under `data/baked/leg-larochelle-60nm/`. `--leg` accepts any `data/leg-*.json`.

The four files already at `data/baked/weather-*.json` stay schema `bm-sail-weather/1` and stay byte-identical to commit `15e45eb` (same bytes in `godot/data/`). They are not re-baked here. `tools/sync_godot_data.sh` still copies those flat files, and also copies `data/baked/<leg-id>/weather-*.json` to `godot/data/<leg-id>/` when that directory exists. `WeatherStore` lists both layouts and loads schema `/1` and `/2`. Scene labels are unchanged:

| `mode` | `label_fr` | `label_en` |
|---|---|---|
| `reanalysis` | Rejeu du passé · réanalyse ERA5 (vent) + ERA5-Ocean (vagues) | Past replay · ERA5 reanalysis (wind) + ERA5-Ocean (waves) |
| `analysis` | Rejeu récent · runs GFS archivés | Recent replay · archived GFS runs |
| `forecast` | Prévision GFS (≤ 16 j) · vagues : meilleur modèle | GFS forecast (≤ 16 d) · waves: best-match model |
| `climatology` | CLIMATOLOGIE (médiane ERA5, 10 ans) · PAS une prévision | CLIMATOLOGY (ERA5 median, 10 years) · NOT a forecast |

`--depart` and `--replay` contact Open-Meteo. They were not run for PICO-30. The commercial-use answer is still pending, so this change ships no new download. The live re-bake and the live replay check are PICO-30b. `--offline-report` only hashes the legacy files, replays the on-disk fixture, and checks the size budget. It does not open a socket.

## Provenance block

Schema v2 adds `provenance` next to the five guard keys (`source`, `licence`, `retrieved_at`, `mode`, `coverage`), which stay top-level and non-empty.

| Field | Source |
|---|---|
| `provenance.requests[].endpoint` | API origin and path that was called |
| `provenance.requests[].query` | Full query string, keys sorted, exactly as sent |
| `provenance.requests[].requested_at` | UTC time of that attempt |
| `provenance.requests[].http_status` | HTTP status of that response |
| `provenance.requests[].sha256` | SHA-256 of the raw response body |
| `provenance.requests[].models_returned` | `model` / `models` strings on that JSON object, or `null` when the body has none |
| `provenance.models_returned` | Those names, in order, de-duplicated, or `null` when no body carried one |
| `provenance.baker_git_sha` | `git rev-parse HEAD` when it is a 40-character hex SHA, otherwise `null` |

The OpenAPI response object for the Marine API has no model-name property. A requested `models=` value stays in the query string. It is not copied into `models_returned`. Every retry that received an HTTP response is listed. A non-200 currents call is listed and does not invent a value.

## Replay

`python3 tools/bake_weather.py --replay FILE` re-fetches each `provenance.requests` entry at `endpoint + "?" + query` and prints `MATCH` or `DIFFER` for the raw-body SHA-256. It never writes the file. Archive and reanalysis bodies are expected to match. A forecast body may change between runs; `DIFFER` is a report, not a repair. A schema v1 file has no request list, so replay prints `REPLAY SKIP no provenance.requests` and does not call the network.

The live replay of the shipped files is PICO-30b. The offline tests compare hashes against `tools/tests/fixtures/open-meteo-recorded-body.json`, a test double shaped like an Open-Meteo object, not a live capture and not shipped weather.

## Size budget

256 KB means 262144 bytes of compact JSON. That cap is a planner decision for PICO-30. The baker exits before writing when the file would be larger, and the message says to lower `--hours` or `--points`.

## Variables in schema v2

| Variable | Request | When the number is missing |
|---|---|---|
| `wind_speed_10m`, `wind_direction_10m`, `wind_gusts_10m` | same endpoints and `wind_speed_unit=kn` as before | `null` / HUD `n/a`; gust floor unchanged (`wind_gusts_10m_provider` keeps the provider value) |
| `wave_height`, `wave_direction`, `wave_period` | same marine models as before | `null` |
| `swell_wave_height`, `swell_wave_direction`, `swell_wave_period` | requested with the wave call; the split is kept only when the provider sends it | `null` (ERA5-Ocean does not split swell) |
| `ocean_current_velocity`, `ocean_current_direction` | separate Marine call, `models=meteofrance_currents`, same `wind_speed_unit=kn` | `null` |

Ocean current is documented on the Marine Weather API (read 2026-12-07; cited in `docs/DOCS-COMPLIANCE.md`). Velocity is `km/h` (`mph`, `m/s`, `knots` via `wind_speed_unit`; OpenAPI default `kmh`, enum includes `kn`). Direction is degrees **towards** the flow, not the "from" convention used for wind and waves. The currents model in the OpenAPI enum is `meteofrance_currents`. The data-source table on that page lists MeteoFrance SMOC currents as global, hourly, 10-day forecast length, available from January 2022. ERA5-Ocean on the same table is a wave reanalysis, not a current product.

The baker therefore does not fold currents into the ERA5 climatology median, and it does not add the current variables onto the `era5_ocean` or `ncep_gfswave025` wave request. A separate call is used for `reanalysis`, `analysis`, and `forecast`. If that call is not HTTP 200, or the hourly object omits the variable, or an hour is JSON `null`, the baked hour is `null`. A numeric value is stored unchanged, and its unit is the `hourly_units` string from that same response (`°` is labelled `deg (towards)`). There is no conversion. SMOC is named in `source` / `attribution` only when at least one current value is a number. This PR did not call the API, so it does not claim that SMOC returns a value for the La Rochelle cell.

## Run log

A bake, a replay, or `--offline-report` writes `tools/bake-logs/bake-log-<UTC>.txt` (or `--log PATH`): the command, duration, `api_calls`, and hashes. The log committed with PICO-30 is the offline report (`live_open_meteo_calls 0`). The tester copies it to `evidence/PICO-30/`.

## Protected-area boundaries (PICO-2 sound layer)

No protected-area polygon file is shipped. `godot/scripts/sound_scape.gd` would read `res://data/mpa-boundaries.json`, and it **fails closed**: the file must carry these four top-level keys as non-empty strings, or nothing is loaded and the boundary sound stays silent (`n/a`). The refusal is logged as `bmsail: MPA boundaries refused (<file>: <reason>)`.

| Key | Required content |
|---|---|
| `source_url` | `https://` URL of the official publisher's page or service for the polygons |
| `publisher` | the official body that publishes the boundaries |
| `licence` | the licence of the polygons, as the publisher states it |
| `retrieved_at` | Real calendar date of the download, `YYYY-MM-DD`, or that date with a UTC time (`YYYY-MM-DDTHH:MM:SSZ`). Anything else is refused |

The pull request that adds such a file must also add a row here naming the publisher, the URL, the licence and the date, and a `THIRD_PARTY_LICENSES` entry when the licence asks for one. `tools/data_guard.py` also applies to `godot/data/**/*.json` (the `source`, `licence`, `retrieved_at`, `mode` and `coverage` keys and a `data/` source copy). The boundary is drawn and heard as an approximate boundary, never as an official limit.
