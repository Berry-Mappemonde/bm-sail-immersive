# Audio (PICO-26)

All sound is synthesised at run time by `godot/scripts/sound_scape.gd` (`SoundScape`). There is no audio file in the repository or in the APK (home-made, CC0; `ASSETS.md`). Headset audibility and comfort are **[EMU]**: nothing here was heard on a headset.

## Layers

| Layer | Player | Input | Gain and tone | Silent when |
|---|---|---|---|---|
| Wind | `AudioStreamPlayer` (2D) | baked true wind speed, `wind_speed_10m` | low-passed white noise; gain `TWS x 0.02` (cap 0.6), cut-off coefficient `0.02 + TWS / 60` (0.02 to 0.5) | TWS is missing (NaN, infinite, negative): gain exactly 0. A real 0 kn is also 0. |
| Water on the hulls | `AudioStreamPlayer3D` on the `Bridgedeck` anchor, between the two hulls | boat speed from `BoatPhysics` (the HUD figure), and the baked significant wave height `wave_height` for the brightness | double low-passed noise; gain `speed x 0.03` (cap 0.35); cut-off `0.04 + speed x 0.012`, multiplied by `1 + 0.15 x Hs` (factor capped at 1.6) | speed is 0 kn or missing. A missing Hs gives a factor of exactly 1.0: speed term only, no default Hs. |
| Creaks | `AudioStreamPlayer3D` on `Hull_Port` or `Hull_Starboard` (the side comes from the seed) | the wave phase `ph = TAU x scene_t / per` that `main.gd` already uses for the boat pitch and roll, and the baked Hs for the level | one short stick-slip groan (falling sawtooth, one-pole filter, attack 15 ms, decay 0.12 s, 0.35 s long) per wave cycle, at the pitch peak (`sin ph = 1`); level `Hs / 2 m` (cap 1) | the sea is absent (`SeaState.resolve`: height, period or direction missing), or Hs is 0 m, or a creak is still sounding |
| Swell | `AudioStreamPlayer3D` on `Bridgedeck`, offset 8 m toward the baked swell direction when that direction is finite | baked `swell_wave_period` (s) and `swell_wave_height` (m); direction only places the source | a 90 Hz design tone, one hump per baked period (`sin` of the phase, quiet on the negative half); gain `height x 0.25` (cap 0.4) | period or height missing, or height 0 m. The sea-state period is not used as a substitute. ERA5 files in this tree have a null swell: the layer is silent |
| Current | `AudioStreamPlayer3D` on `Bridgedeck`, offset 8 m along the baked towards-bearing when that bearing is finite | baked `ocean_current_velocity` (kn) and `ocean_current_direction` (degrees towards) | steady design tone, `160 + 12 x kn` Hz (cap 420 Hz); gain `velocity x 0.12` (cap 0.35) | velocity missing, not finite, or 0 kn. The four shipped bakes have no current key: the layer is silent (`n/a`). A missing direction does not invent a bearing; the tone, if any, stays on the anchor |
| MPA boundary | `AudioStreamPlayer3D` on `Bridgedeck`, offset 8 m toward the nearest point on a ring when a bearing exists | GeoJSON polygons from `res://data/mpa-boundaries.json` (lon, lat rings, same coordinate order as the AMP reader in Berry-Mappemonde/Blue-Intelligence). The file is not in this tree. It must carry `source_url`, `publisher`, `licence` and `retrieved_at` at the top level, or it is refused as a whole (see `docs/DATA_SOURCES.md`, Protected-area boundaries) | design tone 520 Hz within 400 m of a ring (gain falls to 0 at 400 m); a 0.2 s 880 Hz ping when the track changes side. The first sample only records the side | no catalogue, a catalogue without a cited source (refused, logged), a missing lat/lon, or a point farther than 400 m from every ring with no crossing. Spawning inside a ring is not a crossing |

Every new layer (swell, current, MPA boundary) has an on-screen equivalent in the HUD secondary block, shown muted or not, and a line in the sound legend (Menu → Settings → Sound legend). See `docs/CONTROLS.md`, PICO-2 sound legend and on-screen cues.

No layer ever plays from a default value. In the no-data state every layer is fed NaN and stays silent.

## Determinism

Creaks come from `SoundScape.creak_for_cycle(seed, cycle, hs)`: the pitch, the side and the level depend only on the seed (`DEFAULT_SEED` = 26, arbitrary), the wave-cycle number and Hs. `creak_schedule(seed, sea, t0, t1)` lists them for a time window; the self-test checks that it is repeatable, that another seed differs, that adjacent windows join, and that it is empty for an absent or flat sea. The wind and water noise use a `RandomNumberGenerator` with Godot's default seed handling; only the creaks are made repeatable.

## Design constants (not measurements)

Every number in `sound_scape.gd` (gains, cut-offs, the 0.15 per metre Hs brightness slope, the 2 m full-level creak height, the 70 to 170 Hz creak pitch, the attack and decay times, the 3D `unit_size` of 10 m, the 90 Hz swell carrier, the current tone slope, the 8 m source offset, the 400 m boundary distance, the 520 Hz boundary tone and the 880 Hz ping) is a **design value** chosen for a plausible mix. None was measured on a boat or taken from a source. The inputs (TWS, Hs, wave period and direction, swell period and height, current velocity and direction) are the baked data of `docs/DATA_SOURCES.md` when those keys exist; the boat speed is the estimated-polar output of `docs/PHYSICS.md`, so the water layer follows an estimate. A missing key stays silent. The metre-per-degree figures used to place a boundary are a local geometric approximation, not a chart.

## Budgets

| Item | Limit | Value |
|---|---|---|
| Players | 6 | 6 (one 2D, five 3D). PICO-26 used 3; swell, current and the MPA boundary each add one 3D player . **The raise from 3 to 6 is Clément's decision**, pending his headset test of the six tracks; it is not changed here |
| Mix rate | 22 050 Hz | 22 050 Hz |
| Generator buffer | 0.25 s | 0.2 s |
| Gain change | no click | linear slew over 0.1 s to the exact target |
| Mute fade | 0.2 s | 0.15 s, reaches exactly 0 |
| Audio files | none | 0 (checked by the self-test) |

## Mute

See `docs/CONTROLS.md` (PICO-26 mute): key M, gamepad Back / View, right-hand `select_button` on the XR controller. The HUD shows `Sound off` / `Son coupé` while muted.

## Self-tests

`_pico26_sound_maths`, `_pico26_creaks`, `_pico26_mute_frames`, `_pico26_scene` and `_pico26_strings_and_strip` in `godot/tests/selftest.gd`.

`_pico2_helm_under_10s` checks that, from launch in free sail, holding the helm makes it manual in under 10 s of scene time and under 10 s of wall time. `_pico2_sonify` checks the swell rhythm against `weather-analysis-2026-12-03.json`, silence for the null swell in `weather-reanalysis-2026-07-14.json`, silence for the missing current, and the boundary tone and crossing ping on a GeoJSON ring that exists only inside that test. Headset audibility of the new layers is **[EMU]**.

`_pico2_mpa_provenance` checks that the boundary layer fails closed: a catalogue without `source_url`, `publisher`, `licence` or `retrieved_at` (missing, blank, not a string, an `http://` URL, an `https://` URL with no real host such as `https://` or `https:///x`, or a `retrieved_at` that is not a real date such as `2026-02-31`, `2026-02-28junk` or `2026/02/28`) loads no polygon, plays no tone or ping and logs the refusal; `set_areas` without a cited source is empty; a catalogue with the four keys loads. The fixture source is `example.org`, used only inside the test.

A new layer whose target and gain are both 0 (and, for the boundary, with no ping playing) pushes a zero buffer without the per-sample GDScript loop (`SoundScape._silent`); the mute master still moves. Self-test `_pico2_silent_fast_path`. The frame-time cost of the six players on PICO is **[EMU]**: not measured here. The 90 Hz swell carrier is unchanged; whether it is audible on the headset speakers is **[EMU]**.
