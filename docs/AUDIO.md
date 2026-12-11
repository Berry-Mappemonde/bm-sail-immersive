# Audio (PICO-26)

All sound is synthesised at run time by `godot/scripts/sound_scape.gd` (`SoundScape`). There is no audio file in the repository or in the APK (home-made, CC0; `ASSETS.md`). Headset audibility and comfort are **[EMU]**: nothing here was heard on a headset.

## Layers

| Layer | Player | Input | Gain and tone | Silent when |
|---|---|---|---|---|
| Wind | `AudioStreamPlayer` (2D) | baked true wind speed, `wind_speed_10m` | low-passed white noise; gain `TWS x 0.02` (cap 0.6), cut-off coefficient `0.02 + TWS / 60` (0.02 to 0.5) | TWS is missing (NaN, infinite, negative): gain exactly 0. A real 0 kn is also 0. |
| Water on the hulls | `AudioStreamPlayer3D` on the `Bridgedeck` anchor, between the two hulls | boat speed from `BoatPhysics` (the HUD figure), and the baked significant wave height `wave_height` for the brightness | double low-passed noise; gain `speed x 0.03` (cap 0.35); cut-off `0.04 + speed x 0.012`, multiplied by `1 + 0.15 x Hs` (factor capped at 1.6) | speed is 0 kn or missing. A missing Hs gives a factor of exactly 1.0: speed term only, no default Hs. |
| Creaks | `AudioStreamPlayer3D` on `Hull_Port` or `Hull_Starboard` (the side comes from the seed) | the wave phase `ph = TAU x scene_t / per` that `main.gd` already uses for the boat pitch and roll, and the baked Hs for the level | one short stick-slip groan (falling sawtooth, one-pole filter, attack 15 ms, decay 0.12 s, 0.35 s long) per wave cycle, at the pitch peak (`sin ph = 1`); level `Hs / 2 m` (cap 1) | the sea is absent (`SeaState.resolve`: height, period or direction missing), or Hs is 0 m, or a creak is still sounding |

No layer ever plays from a default value. In the no-data state every layer is fed NaN and stays silent.

## Determinism

Creaks come from `SoundScape.creak_for_cycle(seed, cycle, hs)`: the pitch, the side and the level depend only on the seed (`DEFAULT_SEED` = 26, arbitrary), the wave-cycle number and Hs. `creak_schedule(seed, sea, t0, t1)` lists them for a time window; the self-test checks that it is repeatable, that another seed differs, that adjacent windows join, and that it is empty for an absent or flat sea. The wind and water noise use a `RandomNumberGenerator` with Godot's default seed handling; only the creaks are made repeatable.

## Design constants (not measurements)

Every number in `sound_scape.gd` (gains, cut-offs, the 0.15 per metre Hs brightness slope, the 2 m full-level creak height, the 70 to 170 Hz creak pitch, the attack and decay times, the 3D `unit_size` of 10 m) is a **design value** chosen for a plausible mix. None was measured on a boat or taken from a source. The inputs (TWS, Hs, wave period and direction) are the baked data of `docs/DATA_SOURCES.md`; the boat speed is the estimated-polar output of `docs/PHYSICS.md`, so the water layer follows an estimate.

## Budgets

| Item | Limit | Value |
|---|---|---|
| Players | 3 | 3 (one 2D, two 3D) |
| Mix rate | 22 050 Hz | 22 050 Hz |
| Generator buffer | 0.25 s | 0.2 s |
| Gain change | no click | linear slew over 0.1 s to the exact target |
| Mute fade | 0.2 s | 0.15 s, reaches exactly 0 |
| Audio files | none | 0 (checked by the self-test) |

## Mute

See `docs/CONTROLS.md` (PICO-26 mute): key M, gamepad Back / View, right-hand `select_button` on the XR controller. The HUD shows `Sound off` / `Son coupé` while muted.

## Self-tests

`_pico26_sound_maths`, `_pico26_creaks`, `_pico26_mute_frames`, `_pico26_scene` and `_pico26_strings_and_strip` in `godot/tests/selftest.gd`.
