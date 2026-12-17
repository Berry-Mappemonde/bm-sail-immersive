# Controls (PICO-41)

This is a simulation, not a navigation aid. The helm and the sheet change what the simulator shows. They do not give sailing advice.

Code: `godot/scripts/helm_input.gd` (`HelmInput`, pure state, no nodes). Wiring: `godot/scripts/main.gd`. Desktop and gamepad bindings are the six InputMap actions in `godot/project.godot`. XR controller bindings use the existing OpenXR action map `godot/openxr_action_map.tres` (Godot's default map, unchanged by this task). Godot's XR action map page says the XR action map and Godot's InputMap are separate systems, so the XR inputs are read in `main.gd` from the action names and fed to the same `HelmInput` functions.

## Actions

| Action | EN | FR |
|---|---|---|
| `helm_left` | Helm to port | Barre à bâbord |
| `helm_right` | Helm to starboard | Barre à tribord |
| `sheet_in` | Sheet in (boom towards the centreline) | Border l'écoute |
| `sheet_out` | Ease the sheet (boom out) | Choquer l'écoute |
| `helm_centre` | Centre the helm (back to the course, smoothly) | Barre au centre |
| `toggle_autopilot` | Autopilot on/off | Pilote auto marche/arrêt |
| `toggle_mute` | Sound on/off (PICO-26) | Son marche/coupé (PICO-26) |

## Bindings per device

| Action | Keyboard (physical keys) | Gamepad | XR controllers (OpenXR action map) |
|---|---|---|---|
| `helm_left` | A or ← | left stick X, negative | `primary` (thumbstick) X < 0, either hand |
| `helm_right` | D or → | left stick X, positive | `primary` (thumbstick) X > 0, either hand |
| `sheet_in` | W | right trigger (`JOY_AXIS_TRIGGER_RIGHT`) | `trigger`, right hand |
| `sheet_out` | S | left trigger (`JOY_AXIS_TRIGGER_LEFT`) | `trigger`, left hand |
| `helm_centre` | C | left stick click (`JOY_BUTTON_LEFT_STICK`) | `primary_click` (thumbstick click), right hand |
| `toggle_autopilot` | P | Y (`JOY_BUTTON_Y`) | `primary_click` (thumbstick click), left hand |
| `toggle_mute` | M (by keycode, so M on AZERTY too) | Back / View (`JOY_BUTTON_BACK`, button 4) | `select_button`, right hand (PICO 4 profile: `/user/hand/right/input/system/click`), see PICO-26 below |

Keys are bound by `physical_keycode`, which is a key position. The positions are A, D, W and S on a QWERTY layout and Q, D, Z and S on an AZERTY layout.

On the PICO 4 controller profile (`/interaction_profiles/bytedance/pico4_controller`) the default action map binds `primary` to `input/thumbstick`, `primary_click` to `input/thumbstick/click` and `trigger` to `input/trigger/value`. These component paths are listed for `pico4_controller` in the Khronos `XR_BD_controller_interaction` source. The grip (`grip_click`) still switches the language, and A/X and B/Y still change the date. The squeeze is not used for the sheet, because it already switches the language.

Other keys (unchanged except the date): B / N previous / next baked date (were ← / →, now the helm), L FR/EN, K Credits panel (PICO-42), M sound on/off (PICO-26), Space pause, `[` / `]` voyage time scale, Shift+F3 performance overlay (debug builds).

PICO-43 port keys (by keycode, matched in `main.gd` like K; no InputMap action, nothing remapped): **O** stop at the active port / cast off, **I** show / hide the port diagnostics panel (only while stopped at a port; underway it stays hidden), **J** next port in the route catalogue. These three letters were not used by any InputMap action (physical or keycode) or by `main.gd`. They have no gamepad or XR binding in this task: every PICO 4 controller button is already bound (A/X, B/Y, grip, menu, select, thumbstick clicks). The help line names O (`[… · P autopilot · O port]` / `[… · P pilote · O port]`); the panel names O, J and I. See `docs/ROUTES.md`.

**Hand tracking and eye input are not supported in v1.** The `godot_openxr_vendors` manual documents hand tracking only for Meta and eye tracking only for Android XR. It has no PICO hand or eye input page. `xr/openxr/extensions/hand_tracking` and `eye_gaze_interaction` stay `false`, and no manifest or permission flag is changed (office hour 9 Dec).

## Behaviour

- **Autopilot (default on).** The heading follows the leg course (`main.gd` `_course_at`). Any helm input switches to manual helm. Switching the autopilot back on brings the offset back to 0 at `CENTRE_RATE_DEG_S`, so the boat rejoins the course.
- **Manual helm.** Helm input moves an offset from the leg course at `HELM_RATE_DEG_S`, clamped to ±`HELM_MAX_OFFSET_DEG`. Without input the offset stays. `helm_centre` brings it back to 0 smoothly and leaves the autopilot off.
- **Heading.** The boat node turns towards `course + offset` at no more than `YAW_RATE_MAX_DEG_S`. This applies to helm turns and to course changes at leg points. The view rides on the boat, so it never snaps. Helm input never rolls the camera. The seated origin is unchanged. True wind angle, speed, heel and leeway are computed from this helmed heading (PICO-40 physics).
- **Sheet.** The boom follows the existing automatic trim (`Boat.trim_target_deg`) until the sheet is used. After that the boom stays at the user's angle, between 8° and 88°, the clamp that `Boat.set_trim` already used. The HUD shows `Sheet: over-trimmed / eased / trimmed` / `Écoute : bordée / choquée / réglée` against the automatic target (`n/a` without wind). **Speed does not change with the sheet.** See `docs/PHYSICS.md`.
- Helm and sheet rates are in real seconds (view comfort). The voyage clock does not speed them up.

## Constants (all ASSUMED comfort or display values, none measured)

| Name | Value | Basis |
|---|---|---|
| `HELM_RATE_DEG_S` | 10 °/s | ASSUMED comfort value. No helm or rudder rate is published for this generic boat. |
| `HELM_MAX_OFFSET_DEG` | 60° | ASSUMED display and gameplay clamp. Not a boat figure. |
| `CENTRE_RATE_DEG_S` | 6 °/s | ASSUMED comfort value for centring and for the autopilot rejoining the course. |
| `YAW_RATE_MAX_DEG_S` | 6 °/s | ASSUMED comfort cap on the yaw of the boat and of the seated view. Not a measured turning rate. |
| `SHEET_RATE_DEG_S` | 15 °/s | ASSUMED. Boom angle change per second at full input. |
| `TRIM_TOLERANCE_DEG` | 5° | ASSUMED display tolerance for « réglée » / "trimmed". Display only. |
| `XR_DEADZONE` / InputMap deadzone | 0.2 | ASSUMED. The default deadzone of `InputMap.add_action`. |

## Verified headless vs emulator

Verified headless (`godot --headless --path godot --script tests/selftest.gd`, CI `spike-ci`):

- the six actions exist with at least one keyboard and one gamepad event each;
- the offset clamp, smooth return to centre, autopilot rejoin, and the yaw-rate cap with no snap on a course jump;
- the trim indicator states and the exact EN/FR strings, including `n/a` without wind, and no sheet or trim term in `boat_physics.gd`;
- the 0 kn start, the speed lag on sim time (×1 and ×120 give the same speed after 4 s of sim time), the paused clock;
- TWA recomputed from the helmed heading, and NaN wind giving `n/a`.

Needs the emulator **[EMU]** (requested by the Testeur after merge via `EMULATOR_REQUESTED`):

- [EMU] XR thumbstick X helm, triggers sheet, thumbstick clicks centre / autopilot on the simulated PICO controllers;
- [EMU] the view comfort of helm turns in the headset view;
- [EMU] the HUD helm and sheet line legibility in the headset view.

Keyboard and gamepad were not tried on a physical device on the box. The headless run checks the InputMap, not real key presses.

## PICO-31 date list

B / N and the XR A/X and B/Y buttons stay previous / next baked date. Helm and sheet keys are unchanged.

Desktop list, keys that are not helm or sheet keys: comma (`,`) shows or hides the world-locked list of baked departure dates; period (`.`) highlights the next date; slash (`/`) highlights the previous date; Enter chooses the highlighted date. The list contains only dates that have a baked file.

XR: A/X and B/Y still step through the baked dates. No hand-tracking or eye-gaze pointer is added.


## PICO-42 HUD, language and Credits panel

Code: `godot/scripts/ui_strings.gd` (`UiStrings`, the EN/FR table and the locale rule) and `godot/scripts/hud_panel.gd` (`HudPanel`, the strip text and the Credits panel). Wiring is in `godot/scripts/main.gd`. The InputMap in `godot/project.godot` and the OpenXR action map are unchanged.

**Language at start.** `UiStrings.lang_for_locale(OS.get_locale())`: a locale that starts with `fr` (`fr`, `fr_CA`, `fr_FR`, case-insensitive) starts in French. Anything else, including an empty locale, starts in English. L on the keyboard and the grip (`grip_click`) still toggle FR/EN.

**Credits control (1 interaction to open, 1 to close).**

| Device | Control | Label shown (EN / FR) |
|---|---|---|
| Keyboard | K, handled in `main.gd` `_unhandled_input` (no InputMap action; K is not bound to anything else) | `[K] close` / `[K] fermer`, and `K credits` / `K crédits` in the key hint |
| XR controller | left hand `menu_button` (existing OpenXR action), toggles on release | same labels |

The left menu button already takes part in the debug performance overlay chord (menu + select, `perf_probe.gd`). If `select_button` is pressed while the menu button is held, the release does not toggle Credits. How the PICO 4 system treats this button is [EMU] and was not tried on a device.

**Credits panel.** A world-locked panel on the boat node: it opens 1.6 m in front of the head along the boat's forward axis, stays there and turns with the boat. It lists only wording already in the repo: Open-Meteo, CC BY 4.0; Copernicus Climate Change Service (C3S) ERA5 as in `docs/DATA_SOURCES.md` (doi:10.24381/cds.adbb2d47); NOAA GFS — no endorsement by NOAA implied; the sky credit from `SkySun.CREDIT_EN` / `CREDIT_FR`; the home-made assets (`ASSETS.md`); the engine licence (Godot Engine and godot_openxr_vendors, MIT, `THIRD_PARTY_LICENSES`). It adds `Sun: n/a` / `Soleil : n/a` when the default light is in use.

**Always-visible strip.** The mode label (banner), then the date of the conditions, wind, sea, estimated-polar speed and the source line. `Sun: n/a` / `Soleil : n/a` is added only when `SkySun.is_na` is true (no baked time or position, so the default light is used; no sun position is invented). A missing value prints `n/a`. The smaller lines above the banner keep the heel and leeway (ESTIMATED / ESTIMÉE), the helm and sheet state and the key hints.

**Date list footer.** `[,] list  ·  . next  ·  / previous  ·  Enter choose` / `[,] liste  ·  . suivant  ·  / précédent  ·  Entrée choisir`. The keys did not change.

**Legibility (headless desktop capture, not the headset view).** `docs/screenshots/pico-42-hud-en.png`, `pico-42-hud-fr.png`, `pico-42-credits-en.png` and `pico-42-credits-fr.png` are 1920×1080 captures of the real `main.tscn` (Godot 4.7.2, `gl_compatibility`, xvfb, the desktop camera with its default 75° vertical field of view).

Cap height is the height in pixels of a capital letter (baseline to top of the capital), measured on the bright pixels of each text line. After the Testeur FAIL (secondary lines 2.8–3.3 %), the secondary block uses the same size as the strip:

| Block | Label3D size | Measured cap height | Share of 1080 |
|---|---|---|---|
| Secondary block: heel/leeway (ESTIMATED), helm/sheet, two key-hint lines incl. `K credits` / `K crédits` | font 88, pixel 0.0016, 1.5 m | 47–48 px | 4.4 % |
| Mode banner | font 80, pixel 0.0018, 1.5 m | 47–49 px | 4.4–4.5 % |
| Strip: departure, wind, sea, speed, source | font 88, pixel 0.0016, 1.5 m | 47–49 px | 4.4–4.5 % |
| Credits panel | font 88, pixel 0.0016, 1.5 m | 47–49 px | 4.4–4.5 % |

The pre-existing boat nameplate on the instrument panel (`boat_mesh.gd`, two lines at the bottom) is about 23 px (2.1 %) and was not changed.

Layout: the secondary block, the banner and the strip are stacked from the top of the view (`HudPanel.layout`), each block's height taken from its Label3D, so a banner that wraps to two lines (long mode labels: reanalysis, climatology) or an extra `Sun: n/a` line pushes the blocks below it down instead of overlapping them. The banner wraps (`BANNER_WRAP_PX`) instead of running off both sides of the view.

Credits panel placement: it is put at the eye position with the camera's orientation, 1.5 m ahead along the camera's forward axis, and stays attached to the boat (world-locked). While it is open the HUD labels behind it (strip, banner, secondary block) are hidden. In French the NOAA credit has a manual line break before the second `NOAA`, so the second line starts with a capital.

Derivation of the self-test threshold: cap height (screen px) = K × font_size × pixel_size / distance_m, with K = 502 fixed by the earlier measurement (strip font 84, pixel 0.0016, 1.5 m → 45 px: K = 45 × 1.5 / (84 × 0.0016)). 4.3 % of 1080 = 46.44 px, so font_size × pixel_size / distance_m must be at least 0.0925 m. The self-test `_pico42_legibility` checks the strip, the banner, the secondary block and the Credits panel. The headset view stays [EMU].

## PICO-26 mute

Details of the sound: `docs/AUDIO.md`. One new InputMap action, `toggle_mute`, in `godot/project.godot`: key M (bound by `keycode`, so it stays M on an AZERTY keyboard; Godot's own `ui_focus_mode` is Ctrl+M, which is not the same event) and the gamepad Back / View button (`JOY_BUTTON_BACK`, button 4). The other actions use buttons 7 (left stick click) and 3 (Y); Godot's built-in `ui_*` actions use 2, 3 and 11 to 14. The self-test `_pico26_scene` checks that neither M nor button 4 is shared.

**XR controller input chosen: the right hand's `select_button`.** The OpenXR action map is unchanged. The PICO 4 controller has no spare physical button: A/X and B/Y change the date, the thumbstick clicks centre the helm and toggle the autopilot, the grip switches the language, the triggers set the sheet, and the left menu button toggles Credits. `select_button` is an action of the existing map, bound on the `pico4_controller` profile to `/user/hand/left/input/system/click` and `/user/hand/right/input/system/click`. `main.gd` used it only as the second half of the debug chord (menu + select on one controller, `perf_probe.gd`). The right menu button is not bound on that profile, so that chord can only be made on the left hand. PICO-26 therefore keeps the left `select_button` as the chord half and uses the right one alone as the mute toggle. No existing binding is remapped. **[EMU] Whether the PICO system delivers the right system button to the app is not verified**: on many headsets the system button is reserved. If it is not delivered, XR users have no mute input until a spare one is chosen; keyboard and gamepad work.

Behaviour: one press toggles. All three layers fade to exactly 0 in 0.15 s (limit 0.2 s) and come back in the same time. The state is kept in `SoundScape`, so it survives a date change (`_apply_date` does not touch it) and the Credits panel. While muted the secondary HUD block shows `Sound off` / `Son coupé`; the help line names the key: `M sound` / `M son` (`docs/screenshots/pico-26-hud-en-muted.png`, `pico-26-hud-fr-muted.png`).

The FR source line now reads `Source :` with U+202F (narrow no-break space) before the colon. The default font draws it (see the FR capture). The widest HUD line, that source line, is 1901 px wide on the 1920 px capture (about 10 px from each edge; the EN line is about 13 px); the self-test `_pico26_strings_and_strip` requires at least 8 px.

## PICO-45 cockpit menu

Code: `godot/scripts/xr_menu.gd` (`XrMenu`: rows, enabled-state matrix, highlight, long press, ray hit, thumbstick stepping, the world-locked panel), wired in `main.gd`. Design: `docs/GAME-DESIGN.md` section 6.

Four new InputMap actions, bound by keycode in `godot/project.godot`. They share no event with the seven existing actions or with the keys L, K, O, I, J, B, N, comma, period, slash, Space, `[`, `]` (self-test `_pico45_input_collisions`):

| Action | Keyboard | Gamepad | EN / FR |
|---|---|---|---|
| `menu_toggle` | Tab | Start / Menu (`JOY_BUTTON_START`, button 6) | Open / close the menu · Ouvrir / fermer le menu |
| `menu_up` | ↑ | D-pad up (button 11) | Previous row · Ligne précédente |
| `menu_down` | ↓ | D-pad down (button 12) | Next row · Ligne suivante |
| `menu_accept` | Enter, keypad Enter | A (button 0) | Choose the highlighted row · Choisir la ligne surlignée |

XR controllers (the OpenXR action map is unchanged):

- **Open:** hold the left Menu button for `LONG_PRESS_S` (0.6 s, ASSUMED A6). A shorter press still toggles Credits on release (PICO-42); Menu + select on the left controller (debug performance overlay) opens neither.
- **Point and choose:** each active controller draws a thin home-made ray (4 mm box); the row it hits is highlighted, and the trigger chooses it. Thumbstick Y steps the highlight one row per push (step at |y| ≥ `STICK_STEP` 0.6, re-arm under `STICK_REARM` 0.3, ASSUMED A7).
- **Modal:** while the menu or the results panel is open the voyage clock and the ghosts stop, and helm, sheet, centre, autopilot, date and mute inputs are ignored; the grip (and L) still switches FR/EN. After a trigger pull chooses a row the sheet input stays off until both triggers are back under 0.2.

Rows (EN/FR, `ui_strings.gd` keys `menu_*`): Free sail, Regatta, Staged legs (list of the 35 catalogue legs, 3 per page, ASSUMED A9; only stage 1 has baked weather, the others are shown locked with the reason), Cast off, Port info, Next port, Settings (language, sound, autopilot, voyage speed ×60/×120/×240/×480, date), Credits, Restart, Close. A row that cannot act in the current state stays visible and ends with its reason, for example "locked during a run".

**Locks during a run** (after Cast off and until the results): A/X, B/Y, B, N, the date list (comma, period, slash, Enter), `[` / `]` and O do nothing (self-test `_pico45_locks_in_run`). Language, sound, autopilot, helm, sheet and pause are not locked; pause stops the ghosts too.

| Name (`xr_menu.gd`) | Value | Basis |
|---|---|---|
| `LONG_PRESS_S` | 0.6 s | ASSUMED A6 comfort value |
| `STICK_STEP` / `STICK_REARM` | 0.6 / 0.3 | ASSUMED A7, above the 0.2 deadzone |
| `MAX_LINES` | 12 | Panel line limit of `docs/GAME-DESIGN.md` section 6; checked by `_pico45_menu_panel_in_view` |

## PICO-2 sound legend and on-screen cues

**Legend.** Menu (Tab, or hold the left Menu button) → Settings → **Sound legend** / **Légende des sons**. Back returns to Settings. The lines are information only (not choosable).

| Sound | EN | FR |
|---|---|---|
| Wind | Wind: hiss, louder in stronger wind | Vent : souffle, plus fort quand le vent forcit |
| Water | Water: rush on the hulls, louder with speed | Eau : bruit sur les coques, plus fort avec la vitesse |
| Creaks | Creak: one per wave, from a hull | Craquement : un par vague, depuis une coque |
| Swell (90 Hz pulse) | Low pulse: one beat per swell period | Pulsation grave : un battement par période de houle |
| Current | Steady tone: ocean current, from its direction | Son continu : courant, depuis sa direction |
| MPA boundary (520 Hz tone, 880 Hz ping) | High tone, ping: protected area near, crossed | Son aigu, bip : aire protégée proche, franchie |
| — | Also written on the HUD: swell, current, protected area | Aussi écrit sur le HUD : houle, courant, aire protégée |

**On-screen cues.** The secondary HUD block writes what the new sounds say, whether the sound is on or muted (M), so a player who cannot hear them gets the same information:

- swell: `Swell pulse: every 11.8 s, 0.82 m, from 255°` / `Houle (pulsation) : toutes les 11.8 s, 0.82 m, de 255°` (baked swell period, height, direction; only when the swell layer has a target);
- current: `Current tone: 1.5 kn towards 90°` / `Courant (son) : 1.5 kn vers 90°` (only with a baked current; the shipped bakes have none);
- protected area, while the boundary tone or the crossing ping sounds: `Protected area near: <name>` or `In protected area: <name>` / `Aire protégée proche : <nom>` or `Dans l'aire protégée : <nom>` (n/a when the catalogue has no name; cut at 30 characters), then `Approximate boundary, not an official limit` / `Limite approximative, pas une limite officielle`, then `Source: <publisher>, <date>`. While these three lines are shown, the heel/leeway line, the key and menu hint lines and the run-limit line are hidden so the block stays in view. No catalogue ships, so this never shows today; a catalogue without a cited source is refused (`docs/DATA_SOURCES.md`).

Self-test: `_pico2_cues`. Desktop captures with a test-only catalogue (not committed) were checked at 1920×1080, free sail and regatta, EN and FR. Headset view is [EMU].
