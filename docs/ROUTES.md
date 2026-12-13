# Routes, stops and the port diagnostics panel (PICO-43)

This is a simulation, not a navigation aid. The catalogue lists the NAVIGUIDE expedition route as published. It gives no port facility, depth, service or approach information.

## Catalogue

- Generator: `tools/make_routes.py` (Python stdlib only, no network, deterministic: two runs give the same bytes; `--check` compares the shipped file with a fresh build).
- Input: `data/source-route-naviguide-81369d7.geojson`, the copy of NAVIGUIDE `naviguide-simulator/public/route.geojson` at commit `81369d7` (own work, MIT/Apache-2.0), already used by `tools/make_leg.py`.
- Output: `data/routes-naviguide.json` (schema `bm-sail-routes/1`), copied byte for byte to `godot/data/routes-naviguide.json` by `tools/sync_godot_data.sh`. `tools/data_guard.py` checks provenance, units and the byte-identical copy; `tools/apk_data_guard.py` checks that the file is packed in the debug APK.
- Content (counts from the file): 35 maritime legs, 36 waypoints, 15 ports.
  - **Legs**: every `LineString` with `properties.type == "maritime"`, in source order, with `from`, `to`, the source `antimeridian_part` when present, and the coordinates exactly as in the GeoJSON. The one overland leg (Saint-Maur to La Rochelle) is left out.
  - **Waypoints**: every `Point` in source order with `name`, `point_type` (`escale` or `intermediate`) and the exact `[lon, lat]`. `lon_text` / `lat_text` hold the same numbers as text (Python `repr`, which round-trips) so the panel prints them unchanged.
  - **Ports**: the `escale` waypoints that are the `from` or `to` of at least one maritime leg. La Rochelle is listed twice in the source with identical coordinates and is counted once. Saint-Maur (Berry, Indre) is an `escale` only on the overland leg, so it is not a port here. Each port keeps `waypoint_index` and the indices of its first departing and first arriving maritime leg (`null` when none).
- No port, coordinate, depth, service or facility is added.

### Provenance fields

| Key | Value | Basis |
|---|---|---|
| `source` | `NAVIGUIDE naviguide-simulator/public/route.geojson @81369d7 (own work, MIT/Apache-2.0)` | same wording as `data/leg-larochelle-60nm.json` |
| `licence` | `MIT/Apache-2.0` | the licence stated in `source` |
| `retrieved_at` | `2026-12-07T04:44:39Z` | The NAVIGUIDE copy records no retrieval date. This is the commit date of the GeoJSON in this repository (commit `83a5adae`, 2026-12-06 23:44:39 -05:00, converted to UTC), the value `data/leg-larochelle-60nm.json` already carries (`docs/DATA_SOURCES.md`). It is a constant in the generator so the output does not depend on the run time. The basis is also written in the file (`retrieved_at_basis`). |
| `mode` | `route` | |
| `coverage` | counts and the lat / lon extent of all stored coordinates | computed from the file |
| `units` | `coordinates` in degrees `[lon, lat]` WGS 84, `length_nm` in nautical miles, indices and counts unitless | |

## Great-circle length

Each leg length is the sum, over consecutive `[lon, lat]` pairs of the LineString, of the haversine distance on a sphere of radius R = 3440.065 nm (the same formula and radius as `tools/make_leg.py`):

    h = sin²((φ2 − φ1) / 2) + cos φ1 · cos φ2 · sin²((λ2 − λ1) / 2)
    d = 2 · R · asin(√h)

with φ the latitude and λ the longitude in radians. The total is rounded to 0.1 nm. It is the length of the polyline as drawn in the source, not a sailed distance. The headless self-test recomputes every leg in GDScript (`RouteStops.hav_nm`); the worst difference is 0.049 nm (rounding).

## Route and stop module

`godot/scripts/route_stops.gd` (`RouteStops`) loads `res://data/routes-naviguide.json` (schema and the five provenance keys checked as for the weather files) and keeps:

- `at_port`: `false` = underway, `true` = stopped at the active port;
- the active port (port 0, La Rochelle, at start; J goes to the next one and wraps);
- the active leg: the first maritime leg leaving the active port, else the first arriving, else none (`n/a`).

While stopped, `main.gd` holds the boat like a pause: no voyage time, no distance, the boat does not move, and the speed state is reset to the 0 kn start (`BoatPhysics.start_state()`), so casting off starts from 0 kn with the usual speed lag. The 3D scene does not move to the port: there is no port scenery, and the sea and sky still follow the loaded baked file.

## Port-only diagnostics rule

- The panel is shown **only** when `at_port == true`. Underway, `request_panel(true)`, `toggle_panel()`, the I key, or a forced `panel_open` flag all leave it hidden (`apply_visibility` runs every frame and closes it). The self-test `_pico43_hidden_while_sailing` asserts each case.
- Stopping (O) opens it. I hides or shows it while stopped. Casting off (O) closes it. The Credits panel (K) covers it, and it comes back when Credits close. While it is shown the HUD labels behind it are hidden, as for Credits. When stopped with the panel hidden the HUD adds « Stopped at port · I port info » / « À l'arrêt au port · I infos escale ».
- Content, all from the catalogue or a baked file, else `n/a`: port name; `lat_text` / `lon_text` from the GeoJSON; active leg (from – to) and its great-circle length; route line with the commit and licence read from the catalogue `source`; baked weather at the port (mode label and departure date of the loaded file, voyage hour, wind, gusts and direction, wave height, period and direction, and the file's `source`).
- World-locked like the Credits panel: child of the boat, opened 1.5 m in front of the head, square to the view, font 88 at pixel size 0.0016 (predicted cap height 47.1 px = 4.36 % of 1080p), black backing fitted to the text, and inside the 1920 × 1080 frame with at least 40 px margin for every port × every baked file in EN and FR (self-test `_pico43_strings_legibility`: worst case 12 rendered lines, margins 125.9 px top/bottom, 43.3 px left, 44.8 px right).

## Out-of-coverage rule

A baked weather file covers a port when the port's coordinates lie inside the bounding box of the file's own `samples[].lat` / `samples[].lon` (edges included). For the four shipped files the box is lat 45.9327..46.1904, lon −2.2247..−1.167 (the first 60 nm of the La Rochelle leg), so **only La Rochelle** is covered. There the values are read with `WeatherStore.at` at the sample nearest to the port (great circle; for La Rochelle the nm 0 sample, 0 nm away) and the current voyage hour.

Outside the box, or with no baked file loaded, every weather figure is `n/a` (« Weather: n/a (no baked weather covers this port) », « Wind n/a · Waves n/a », « Weather source: n/a »). La Rochelle weather is never shown for another port. The self-test `_pico43_out_of_coverage` checks the rule for every port and every file, and in the scene checks that Ajaccio shows `n/a` and none of La Rochelle's wind line.

## Controls

O stop at the active port / cast off, I show / hide the panel (stopped only), J next port. Keyboard only, see `docs/CONTROLS.md`.

## Verified headless vs emulator

Verified headless (`_pico43_*` in `godot/tests/selftest.gd`, `tools/tests/test_make_routes.py`): catalogue counts, provenance, exact coordinates, leg lengths, hidden underway, shown at port with the exact coordinates and baked values, `n/a` outside coverage, EN/FR strings, legibility and in-frame bounds. Screenshots: `docs/screenshots/pico-43-port-en.png` and `pico-43-port-fr.png` (La Rochelle), `pico-43-port-en-na.png` and `pico-43-port-fr-na.png` (Ajaccio, out of coverage), desktop 1920 × 1080 under Xvfb with the Compatibility renderer.

Needs the emulator **[EMU]**: legibility and comfort of the panel in the headset view.
