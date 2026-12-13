# Game loop design (PICO-44)

This is a simulation, not a navigation aid. Nothing in the game loop gives sailing advice, a safe course, a time of arrival or any safety judgement. This file is a **design document only**: it changes no code, data, tool or CI file. PICO-45 implements the parts marked for it in section 8. Written against `main` at `7422f3a` (PICO-43 merged).

How to read the numbers: every figure is either read from a file of this repository (the file is named next to it) or it is marked **ASSUMED (An)** with a reason, and all ASSUMED items are listed in the register of section 10. A string, key or button that does not exist today is marked **new**. Dates written here are file facts (baked departure dates, read dates) or the one real external deadline: the submission period ends 1 February 2027, 12:00 pm Pacific (Official Rules, section 1). No freeze date, schedule or milestone is proposed.

## 1. Pitch and player goal

You sit in the cockpit of a generic 46 ft cruising catamaran and sail a real stretch of the Bay of Biscay under the wind and sea that were baked from real provider data for a date you choose: a past day (ERA5 replay), a recent GFS run, a GFS forecast, or a statistical climatology, each labelled on screen. Your goal in a **Regatta** is to cross the end of the baked leg before two deterministic ghost boats that obey the same estimated polar and read the same baked conditions; your goal in **Staged legs** is to cross the same stretch as fast as you can and to see where the rest of the published expedition route lies. The helm (heading offset from the leg course) is the only thing that changes your speed, because the boat speed comes from the labelled estimated polar for the true wind angle that your heading produces (`docs/PHYSICS.md`, `docs/CONTROLS.md`). The sheet changes what is drawn and the HUD trim indicator, not the speed (no published trim-loss coefficient). The game never says which heading is "right".

## 2. Modes

The app keeps opening directly in the cockpit with the autopilot on (the project rule that the app opens directly in the cockpit, and `main.gd` today). That start state stays and is called **Free sail** below. Regatta and Staged legs are reached from the cockpit menu of section 6.

### 2.0 Facts the modes rest on

| Fact | Value | Source |
|---|---|---|
| Baked leg | La Rochelle, first 60 nm of the NAVIGUIDE maritime route | `data/leg-larochelle-60nm.json` (`length_nm` 60.0) |
| Leg course by segment (deg) | nm 0.0 to 2.22: 241.9; 2.22 to 8.68: 342.4; 8.68 to 22.13: 288.7; 22.13 to 35.91: 203.4; 35.91 to 60.0: 245.5 | same file, `points[].course_deg` (the last point has none) |
| Catalogue | 35 maritime legs, 36 waypoints, 15 ports | `docs/ROUTES.md`, `data/routes-naviguide.json` |
| Catalogue leg 0 | La Rochelle to Point intermédiaire Avant Corse, 1727.1 nm; the baked 60 nm are its first 60 nm | `data/routes-naviguide.json` `legs[0].length_nm` |
| Baked weather covers | only the 60 nm leg: lat 45.9327..46.1904, lon −2.2247..−1.167 for the port test, so only La Rochelle among the 15 ports | `docs/ROUTES.md` (out-of-coverage rule) |
| Baked window | 3 samples (nm 0, 30, 60) × 48 hours in each of the four files | the four `godot/data/weather-*.json` |
| Voyage clock | default 120 (1 s of scene = 2 min of voyage); `[` halves, `]` doubles; limits 1 and 3600 | `main.gd` (`time_scale`), `docs/CONTROLS.md` |
| Helm | offset from the leg course, ±60° clamp, 10°/s, yaw cap 6°/s (real seconds) | `docs/CONTROLS.md` constants |
| 1 nm | 1852 m (`KN_TO_MS` 0.514444 m/s per kn) | `main.gd` |

The four baked dates (from each file's `departure_date_utc`, `label_en`, and the true wind speed of its samples; Hs = significant wave height):

| Departure date (file) | Mode label (EN, file) | TWS min / mean / max over the file (kn) | Hs min..max (m) |
|---|---|---|---|
| 2026-07-14 | Past replay · ERA5 reanalysis (wind) + ERA5-Ocean (waves) | 0.6 / 8.43 / 15.5 | 0.46..0.78 |
| 2026-12-03 | Recent replay · archived GFS runs | 3.2 / 6.72 / 10.4 | 0.42..2.14 |
| 2026-12-10 | GFS forecast (≤ 16 d) · waves: best-match model | 5.9 / 15.8 / 27.0 | 0.62..2.4 |
| 2027-05-15 | CLIMATOLOGY (ERA5 median, 10 years) · NOT a forecast | 5.75 / 11.77 / 16.25 | 1.0..1.44 |

(The picker may show a forecast file whose run date is stale as a replay, see PICO-31; the label on screen is whatever the HUD shows. TWS min, mean and max were computed from the files' `wind_speed_10m` with a one-off script; the files are the source.)

### 2.0.1 A gap in the current model that this design relies on PICO-45 to close

Today `main.gd` adds the full `distance_nm` of every step to `progress_nm` whatever the helm offset is. The helm changes the true wind angle (and so the speed), but a boat steering 60° off the leg course is still credited the whole distance along the leg. The sim does not compute a VMG (progress along the leg per hour) today. A fair race needs it: **PICO-45 must credit leg progress as `distance_nm × cos(offset)`**, where `offset` is `HelmInput.offset_deg` (±60°, so the factor is between 0.5 and 1). The offset, not the lagging heading, is used so the credit does not go negative during the yaw-rate-limited turn at a course change. This is geometry, not data. It also applies in Free sail, so the HUD "x / 60 nm" is one definition everywhere (test `_pico45_vmg_progress`). `docs/PHYSICS.md` gets a line.

### 2.1 Regatta

**Course and finish.** The 60 nm baked leg from La Rochelle. The start line is the leg's nm 0 (the boat is stopped at the port La Rochelle, as in PICO-43). The finish line is leg progress `≥ 60.0 nm` (`leg.length_nm`). The finish line is the end of the baked weather window. It is **not a port** and not the end of catalogue leg 0, which lies 1667.1 nm further (1727.1 − 60.0, from `routes-naviguide.json`).

**Competitors.** You and two ghosts (ASSUMED A4: two, one that shows what doing nothing gives, one that shows a polar-optimal heading). Ghosts are not boats with hulls: each is a **beacon** (a plain home-made marker built from Godot primitive meshes, flat colour, with a text label), so no production-boat silhouette can appear. No collision, no wake interaction, no blocking: ghosts never touch you (no hull-contact model exists in the sim, and inventing one would be invented physics). A beacon is visible only inside the camera far plane (3000 m in `main.gd`, about 1.6 nm); the HUD gap line below is the main read-out.

**Same rules for everybody.** A ghost runs the same `BoatPhysics.step`, the same `Polar`, the same `WeatherStore.at` at its own progress and the common voyage hour, the same `HelmInput` rate caps (helm 10°/s, yaw 6°/s, offset ±60°), and the same progress credit `distance × cos(offset)`. It starts at nm 0 at the same moment you cast off. It gets no data you do not have.

**Determinism.** No random number generator is used by the ghosts (a test greps the new file for `randf`, `randi` and `RandomNumberGenerator`). Given the same baked file and the same sequence of frame steps, a ghost produces the same track and finish time. The headless test uses a fixed step so the finish time is reproducible to the byte; on a device the frame steps differ, so the figures differ slightly between devices, and ghosts and player always share the same steps inside one run.

**Ghost A, "fixed course"** (policy `course`): offset 0 for the whole run, i.e. exactly what the boat does today if nobody touches the controls (autopilot on). A player who does not touch the controls therefore ties with ghost A, which is the baseline of the game.

**Ghost B, "best VMG"** (policy `vmg`), using only the polar and the baked wind at its own position and hour:

1. Every decision tick (300 s of voyage time, ASSUMED A5) read TWS and wind direction at its progress and hour (`WeatherStore.at`).
2. For each candidate offset from −60° to +60° in 5° steps (ASSUMED A5; the clamp is `HELM_MAX_OFFSET_DEG`) compute TWA with `HelmInput.twa_deg(wdir, course + offset)`, the polar speed `Polar.speed(twa, tws)` with the same wave factor as the boat, and `vmg = speed × cos(offset)`.
3. Pick the offset with the highest `vmg`. Exact ties: the smallest |offset|, then the negative one. If the best offset has the opposite sign to the current offset (a tack or a gybe), take it only if its `vmg` is at least 5 % above the best `vmg` on the current side (ASSUMED A5, to stop dithering); otherwise keep the best offset on the current side.
4. Steer to that offset through `HelmInput.update_helm` with a synthetic axis (±1 until the offset is reached), so the 10°/s helm rate and the 6°/s yaw cap apply: a tack or gybe costs real time for the ghost as for you.

For orientation, in the estimated polar table (`godot/data/cruising-cat-46-estimate.txt`) the table-angle VMG optimum is TWA 50° upwind and TWA 150° downwind for every TWS column from 4 to 30 kn (computed from the table nodes with `speed × cos`; the 5° candidate grid contains both nodes). That is a property of the labelled estimate, not a sailing recommendation, and it is never shown to the player.

**Starting state.** Choosing Regatta puts the boat at the start line stopped at La Rochelle, voyage clock held (the PICO-43 stopped state), results of an earlier run cleared, ghosts at nm 0. "Cast off" starts the clock for everybody. While stopped the port diagnostics panel works as in PICO-43. Once cast off, the panel stays hidden (the port-only rule of PICO-43 is unchanged).

**What the HUD adds during a run** (EN/FR, new keys in section 9): one line per ghost with the leg-progress gap in nm (positive = ahead of you), the legend `+ = ahead of you`, and the run limit. The mode, source and date of the conditions stay on the existing banner and strip.

**Locks during a run (after cast off and until results).** Date change (A/X, B/Y, B, N, and the date list), restart-by-date, the voyage speed and the stop/cast-off toggle are locked: today `_load_index` resets progress to 0, so a stray A/X press would silently restart the run. A locked control shows "locked during a run" in the menu and does nothing on the other devices. Language, sound, autopilot, helm, sheet and pause are not locked (they do not change the result), but pause freezes ghosts too.

**Run limit.** 24 h of voyage time after cast off (ASSUMED A3: set so a run lasts at most 6 minutes of real time at the Regatta default ×240, and above the slowest ghost measured by `_pico45_ghost_times` in the table below; far inside the 48 hourly samples of each file). Reaching the limit before the finish is a DNF (section 4).

**Voyage speed.** The Regatta default is ×240 (ASSUMED A2, checked against the measured table below: at ×120 ghost A on the 2026-12-10 file needs 10.6 minutes of real time, over the whole 10-minute session). Choices are ×60, ×120, ×240 and ×480 (the existing doubling and halving steps around 120), picked before cast off and locked during the run. Helm and yaw rates are in real seconds (`docs/CONTROLS.md`), so a higher scale makes each turn cost more voyage time: the ghosts pay it too, and the results panel names the scale.

**Ghost finish times, measured by the self-test `_pico45_ghost_times`** (`godot/tests/selftest.gd`). The test runs `GhostAgent` on each of the four baked files with the rules above through the same `BoatPhysics.step` as the player (wave factor, speed lag and the yaw-rate cap included), at the Regatta default ×240, with a fixed frame step of 1/60 s, and prints the finish time of each ghost. The figures are reproducible from the repository by running the Godot self-test. They replace the earlier one-off estimate (former ASSUMED A11), which had no speed lag and no yaw-rate delay.

| Baked file | Ghost A finish (voyage h) | Ghost B finish (voyage h) | Real min at ×120 (A / B) | Real min at ×240 (A / B) |
|---|---|---|---|---|
| 2026-07-14 | 19.09 (19:05:20) | 14.28 (14:16:40) | 9.5 / 7.1 | 4.8 / 3.6 |
| 2026-12-03 | 13.36 (13:21:44) | 12.83 (12:49:38) | 6.7 / 6.4 | 3.3 / 3.2 |
| 2026-12-10 | 21.21 (21:12:21) | 12.43 (12:26:01) | 10.6 / 6.2 | 5.3 / 3.1 |
| 2027-05-15 | 9.15 (9:09:10) | 8.91 (8:54:47) | 4.6 / 4.5 | 2.3 / 2.2 |

Check of A2 and A3 against these figures: the slowest ghost is ghost A on 2026-12-10 at 21.21 h, under the 24 h run limit (A3 holds) and inside the 48 baked hours; at ×120 the same run would need 10.6 real minutes, over the 10-minute session, and at ×240 it needs 5.3 minutes (A2 holds). Ghost B beats ghost A on every file. (Real minutes = voyage hours × 60 / scale. Illustration: 60 nm at 6 kn is 10 h, which is 5 min at ×120.)

### 2.2 Staged legs ("circumnavigation")

This mode shows the published NAVIGUIDE expedition route as a list of stages and lets you sail the one stage that real baked weather covers. It adds no stage, port, depth, service or weather that the data does not hold.

- **Stage list** from `routes-naviguide.json` (35 maritime legs, 15 ports): each row shows the leg name (from – to), its great-circle length (`length_nm`) and a state.
- **Playable today: stage 1 only, first 60 nm.** It is catalogue leg 0 (La Rochelle → Point intermédiaire Avant Corse, 1727.1 nm), played over the 60 nm for which weather is baked, from the start line to the end of the baked weather window. The row reads "playable: first 60 nm". It is the same course and data as the Regatta, played alone (no ghosts).
- **Every other stage is locked**: "locked: no baked weather" (EN) / "verrouillé : pas de météo enregistrée" (FR). No wind, sea or time is shown for it, and no default is used. A port outside the box shows `n/a` weather as in PICO-43 ("Weather: n/a (no baked weather covers this port)").
- **Stops.** At the start line (La Rochelle) the port panel works as in PICO-43. Ports further along the route can be selected with "Next port" and show their name, coordinates and `n/a` weather, but the boat cannot be sailed there. More stages need new baked weather (baker v2, `docs/DATA_SOURCES.md`), which is new data and out of scope for PICO-45 and PICO-46.
- **Scored like the Regatta without ghosts**: elapsed voyage time, distance, mean VMG; best result of the session kept in memory (the saved resume and local save belong to PICO-46, `docs/PLAN.md` loop plan).
- **Run limit, locks and default voyage speed** as in the Regatta.

## 3. Session flow for judges (at most 10 minutes)

Design budget per step (ASSUMED A1: sizes chosen so the whole session fits the 10 minutes of the brief; nothing was timed). The headless and emulator figures replace them later.

| # | Step | What the judge sees and does | Budget (ASSUMED A1) |
|---|---|---|---|
| 1 | Launch and seat | Opens in the cockpit, seated origin, language from the locale (`UiStrings.lang_for_locale`), mode banner, date, source line, key hints | 15 s |
| 2 | Controls hint | The hint line names the menu (new key `hud_hint_menu`); grip toggles FR/EN at any time | 15 s |
| 3 | Open the menu | Hold the left Menu button 0.6 s (A6) or press Tab; the menu appears 1.5 m ahead, world-locked | 10 s |
| 4 | Choose the scenario | Point at Regatta (or Staged legs) and pull the trigger | 10 s |
| 5 | Choose the date | Menu → Settings → Departure date (each activation steps to the next baked date), or A/X and B/Y before cast off; the mode label, source and date change with the file | 20 s |
| 6 | Cast off | Menu → Cast off (or O): the clock starts for you and both ghosts | 5 s |
| 7 | Play | Thumbstick X helm, triggers sheet, thumbstick clicks centre and autopilot; ghost gap lines on the HUD | up to 360 s (24 h of voyage at ×240, ASSUMED A3) |
| 8 | Finish | Crossing progress 60.0 nm freezes the clock and opens the results panel; DNF at the run limit | 0 s |
| 9 | Results | Mode label, source, date of the conditions, voyage speed, elapsed voyage time, ranking of the three, mean VMG, helm tag (section 4) | 30 s |
| 10 | Restart or another scenario | Menu → Restart (same date) or choose another scenario or date | 20 s |

Total of the steps with the 360 s run at its limit: 15 + 15 + 10 + 10 + 20 + 5 + 360 + 30 + 20 = 485 s, about 8.1 minutes, inside 10 minutes. At the ghost times measured by `_pico45_ghost_times` a run at ×240 lasts 2.2 to 5.3 minutes (table in 2.1).

Onboarding beyond the hint line (a first-60-second tutorial in the cockpit) is PICO-47, not PICO-45.

## 4. Scoring

All quantities exist in the sim or are one multiplication away; no penalty, bonus, handicap or points are invented.

**Primary score: elapsed voyage time from cast off to the finish line (lower is better).** The finish time is interpolated inside the frame that crosses 60.0 nm: `t_finish = t_prev + (60.0 − p_prev) / (p_now − p_prev) × dt_voyage`, so it does not depend on the frame rate. Time is voyage time (`sim_s`, which already includes the voyage clock), so pausing, opening the menu, or a slow frame does not change it; stopping at a port is locked during a run.

**Shown as information, not scored:**

| Item | Quantity |
|---|---|
| Distance sailed | sum of `distance_nm` (nm, through the water, estimated polar) |
| Mean speed | distance sailed / elapsed time (kn, estimated polar) |
| Mean VMG | 60.0 nm / elapsed time (kn): progress along the leg per hour |
| Helm tag | "autopilot only" if no helm input was made in the run, otherwise "manual input used" (a fact, not a penalty) |

**Ranking.** Finishers by finish time ascending. Ghosts are ranked with you. **Ties:** two finish times equal at a resolution of 1 s of voyage time (ASSUMED A8) share the rank ("1=") and the next rank is skipped (competition ranking). No secondary tie-break is invented. Because ghost A and an unattended boat run the same code with the same frame steps, doing nothing ties ghost A.

**DNF (did not finish).** A run that reaches the 24 h limit (A3), or that you abandon with Menu → Restart or by leaving the scenario, is a DNF. Ranking: all finishers first; DNFs after them, ordered by leg progress reached at the end of the run (nm, descending); equal progress at 0.1 nm shares the rank. A ghost that reaches the limit is a DNF too. The panel prints "Reached x of 60.0 nm" for a DNF and no elapsed time as a result.

**Missing data.** A run needs a baked file. If the chosen date has no file (the existing labelled no-data state) Regatta and Staged legs are locked ("locked: no baked weather"); nothing is scored on a default wind. If wind is missing at a frame (NaN), the boat speed is `n/a` for that frame with distance 0, as today.

**Results panel contents** (a world-locked panel like the Credits panel: 1.5 m ahead, font 88 at pixel size 0.0016, which is a cap height of 4.36 % of 1080 as for the port panel in `docs/ROUTES.md`): the mode label, the source line (the existing `hud_source` credit), the departure date of the conditions, the voyage speed, the three ranks and times, then mean VMG, then the helm tag, then the restart hint. Distance and mean speed are the first lines dropped if the panel would not fit. The panel has at most 12 rendered lines in EN and FR (the measured worst case that fits the frame in `docs/ROUTES.md`: margins 125.9 px top and bottom, 43.3 px left, 44.8 px right) and a test checks the frame margin (`_pico45_results_in_view`). The results panel is **not** the port diagnostics panel: it shows no port coordinates or port weather, so the rule that port diagnostics appear only at stops is untouched.

## 5. Difficulty

Only knobs that exist or are one constant away; no "AI skill" number.

| Knob | State | Effect |
|---|---|---|
| Departure date | exists (4 baked files, A/X, B/Y, B, N, list) | Sets the wind and sea. True wind speed ranges from 0.6 to 27.0 kn across the four files (table in 2.0). Light, steady wind makes the leg long; strong wind makes it short. The player picks it; the app does not rate it. |
| Voyage speed | exists (keys `[` and `]`, 1..3600, default 120), new menu rows ×60, ×120, ×240, ×480 | Higher scale means less real time per voyage hour and, because helm and yaw rates are in real seconds, each turn costs more voyage time. Locked during a run; named on the results. |
| Autopilot (helm assist) | exists (`P`, thumbstick click left) | Not a handicap. "Autopilot only" is a fact shown on the results; it is the ghost A baseline. |
| Sheet | exists | No speed effect, so it is not a difficulty knob (`docs/PHYSICS.md`: no published trim-loss coefficient). |
| Ghost policies | new, fixed | Two fixed rules (2.1). No difficulty slider, no ghost speed multiplier, no rubber-banding. |

## 6. XR interaction plan

### 6.1 The problem, checked in the repository

Every physical input of the PICO 4 controller profile is bound today. From `docs/CONTROLS.md`, `godot/scripts/main.gd` (`_on_xr_button`, `_xr_axes`) and `godot/openxr_action_map.tres` (profile `/interaction_profiles/bytedance/pico4_controller`):

| Physical input (PICO 4 profile) | Existing use | Source |
|---|---|---|
| Thumbstick X, either hand | helm | `main.gd` `_xr_axes` (reads `primary` `.x` only) |
| Thumbstick Y, either hand | **unused** | same |
| Thumbstick click, right | centre the helm | `_on_xr_button` `primary_click` |
| Thumbstick click, left | autopilot on/off | same |
| Trigger, right | sheet in (analog, deadzone 0.2) | `_xr_axes` |
| Trigger, left | sheet out (analog, deadzone 0.2) | same |
| Grip click, either hand | language FR/EN | `_on_xr_button` `grip_click` |
| A (right) / X (left) | next baked date | `ax_button` |
| B (right) / Y (left) | previous baked date | `by_button` |
| Menu button, left (the right one is not bound on this profile) | Credits panel, toggled on release | `menu_button` |
| System / select button, right | sound on/off | `select_button` (delivery by the PICO system is [EMU], PICO-26) |
| System / select button, left | half of the debug perf-overlay chord (menu + select) | `perf_probe.gd` |

The port keys O, I and J (PICO-43) and every other keyboard-only key have no XR binding. A headset user cannot stop at a port, open the port panel, pick the next port, start a scenario or change a setting. Hand tracking and eye input are not supported in v1 and `xr/openxr/extensions/hand_tracking` and `eye_gaze_interaction` stay `false` (`docs/CONTROLS.md`, `godot/project.godot`).

Two bindings already exist and are unused for input: `trigger_click` (a boolean bound to `/input/trigger/value` on both hands) and the pose actions. In this action map `default_pose` is bound to `/user/hand/{left,right}/input/aim/pose` on the PICO 4 profile, so the transform of each `XRController3D` that `main.gd` already creates is the aim pose: its −Z axis is a pointing ray. **No change to `openxr_action_map.tres` is needed.**

### 6.2 Chosen mechanism: a world-locked cockpit menu with a controller ray, opened by a long press of the left Menu button

- **Panel.** A world-locked panel child of the boat node, opened 1.5 m ahead along the head's forward direction and staying there (the Credits panel placement, `HudPanel.PANEL_DISTANCE_M`), text font 88 at pixel size 0.0016 (cap height 4.36 % of 1080), black backing, at most 12 rendered lines so it fits the frame as measured for the port panel. Two levels at most (the menu, then Settings or the stage list), always with a Back row. The main menu has at most 10 rows plus its title, so it stays inside the 12-line limit.
- **Pointing.** The ray is the −Z axis of the controller node. A pure function intersects the ray with the panel plane and returns the row (headless-testable with a synthetic transform). A thin home-made line is drawn from the controller to the hit point. The row under the ray of either controller is highlighted.
- **Activation.** The trigger of either controller, through `trigger_click`, activates the highlighted row.
- **Open.** Hold the left Menu button for 0.6 s (ASSUMED A6: comfort value, no source). It opens when the hold reaches 0.6 s, while the button is still down. A short press (released before 0.6 s) is unchanged: it toggles Credits on release, as in PICO-42. If select is pressed while Menu is held, the existing debug chord applies and neither Credits nor the menu opens. With the menu open, a short Menu press closes it (instead of toggling Credits).
- **Modal.** While the menu is open the voyage is paused (the same as the Space pause: ghosts too), helm, sheet, centre, autopilot, date and mute inputs are ignored, and the port panel and Credits are closed. On close, the sheet input is ignored until both triggers are below the 0.2 deadzone (`HelmInput.XR_DEADZONE`), so the trigger pull that activated a row does not pull the sheet.
- **No-ray fallback inside XR.** Thumbstick Y of either hand steps the highlight (one step when |y| reaches 0.6, re-armed under 0.3, ASSUMED A7), and the trigger activates. This is for a controller whose aim pose is not tracked, and for comfort. Thumbstick Y is unused today.
- **Desktop and gamepad** reach the same rows: Tab opens or closes, ↑ / ↓ highlight, Enter activates; gamepad Start (button 6) opens or closes, D-pad up / down (buttons 11 / 12) highlight, A (button 0) activates. Four new InputMap actions (`menu_toggle`, `menu_up`, `menu_down`, `menu_accept`) in `godot/project.godot`; none of those keys or buttons is used by an existing action (helm: A, D, ←, →, left stick X axis 0; sheet: W, S, axes 5 and 4; centre: C, button 7; autopilot: P, button 3; mute: M by keycode, button 4). Enter is also the date-list "choose" key, but the date list is closed when the menu opens, and the menu is modal.

### 6.3 Why this one (choice justified)

- The judging criterion for Spatial Experience Design asks for "interactions that make sense in a spatial context rather than a flat screen" (quoted in section 7). Pointing at a panel that floats in the cockpit is such an interaction; a button chord is not.
- It uses only inputs that already exist in the action map (aim pose and `trigger_click`), so no new permission, manifest entry, extension or action-map change is added.
- It does not remap or steal any physical button. A long press is a second gesture on a button whose short press stays as it is.
- It reaches every action that has no XR binding today with one mechanism (table 6.4), so nothing needs a keyboard in the headset.

Rejected, with the repository reason:

| Option | Why not |
|---|---|
| Chord (e.g. grip + Menu) | `grip_click` already fires the language toggle on press, so the chord would flip the language first. |
| Rebind A/X, B/Y, thumbstick clicks, grip or the triggers to the new actions | Each of those is a documented control; the date, helm, sheet and language would lose their XR input. |
| Right system button | It is already mute, and whether the PICO system delivers it to the app is not verified [EMU]. |
| Hand tracking or eye gaze pointer | Not supported in v1; disabled in `project.godot`; the `godot_openxr_vendors` manual documents no PICO page for either (`docs/CONTROLS.md`). |
| Head-gaze dwell | Needs an invented dwell time and has no source for comfort; the controller ray is more precise. |
| Voice | Not in the project; not a bound input. |

Risk, stated plainly: that the PICO emulator delivers a held Menu button and the aim pose is [EMU] and unverified (the same status as PICO-42 Credits and PICO-26 mute). The opening gesture is isolated behind one small function in `xr_menu.gd` so it can be replaced; a replacement needs a new decision recorded here. Keyboard, gamepad and the thumbstick-Y fallback make the menu usable without the ray.

### 6.4 Button map, per action, with collision check

| Action | XR controller | Keyboard | Gamepad | Collision check |
|---|---|---|---|---|
| Open / close the menu | hold left Menu ≥ 0.6 s opens; short left Menu press closes | Tab | Start (6) | Short left Menu press = Credits and the debug chord stay as they are (a press under 0.6 s is released before the menu fires). Tab, Start (6) are unused today. |
| Highlight a row | ray hover (either controller), or thumbstick Y (either hand) | ↑ / ↓ | D-pad up / down (11 / 12) | Thumbstick Y, ↑, ↓, buttons 11 and 12 are unused by any action. |
| Activate a row | trigger (via `trigger_click`), either hand | Enter | A (0) | Triggers are the sheet; the sheet is suspended while the menu is open and re-armed on close. Enter is the date-list key; the list is closed while the menu is open. Button 0 is unused by any action. |
| Start Regatta, Staged legs or Free sail | menu row | menu row | menu row | no direct key (new) |
| Stop at port / cast off | menu row | O (unchanged) | menu row | Enabled only at the start line or in Free sail; locked during a run. |
| Port info (panel) | menu row, enabled only when stopped at a port | I (unchanged) | menu row | The port panel stays hidden underway (PICO-43 rule). |
| Next port | menu row | J (unchanged) | menu row | Not available during a run. |
| Settings: language, sound, autopilot, voyage speed, departure date | menu → Settings rows | L, M, P, `[` `]`, B/N and the list (unchanged) | menu rows; Back/View still mutes | Grip (language), right select (mute), thumbstick clicks and A/X/B/Y keep working outside the menu. Inside the menu they are ignored (modal). |
| Credits | menu row, or short left Menu press | K (unchanged) | menu row | unchanged |
| Restart (same date) | menu row (run or results) | menu row | menu row | new |
| Resume | menu row or close | Tab | Start | new |

Headset comfort, the legibility of the menu in the headset view, ray accuracy and the long-press timing are [EMU]. The same applies to the existing `docs/CONTROLS.md` items.

### 6.5 Menu content by state

| Row | Free sail underway | At the port (stopped) | Regatta or Staged: before cast off | During a run | Results |
|---|---|---|---|---|---|
| Free sail / Regatta / Staged legs | enabled (Regatta and Staged need a baked file) | enabled | enabled | locked ("locked during a run") | enabled |
| Cast off / Stop at port | Stop at port: enabled | Cast off: enabled | Cast off: enabled | locked | not shown |
| Port info | locked ("locked while sailing") | enabled | enabled | locked | locked |
| Next port | enabled (as the J key today) | enabled | enabled | locked | enabled |
| Settings (language, sound, autopilot, departure date, voyage speed) | all enabled | all enabled | all enabled | language, sound, autopilot enabled; date and voyage speed locked | enabled |
| Credits | enabled | enabled | enabled | enabled | enabled |
| Restart | not shown | not shown | enabled | enabled | enabled |
| Resume / Close menu | enabled | enabled | enabled | enabled | enabled |

A locked row stays visible, greyed, with the reason in the same row (EN/FR keys in section 9). A row is never hidden silently.

## 7. Judging-criteria map

### 7.1 Criteria text, quoted

Source status: both pages were fetched with `curl` on 2026-12-13 (HTTP 200 for each: https://pico-space-program.devpost.com/rules and https://pico-space-program.devpost.com/) and the text below is copied from them without paraphrase. The weights are the ones printed on the pages.

From the Official Rules, section 6 "Judges & Criteria" (https://pico-space-program.devpost.com/rules):

> Innovation & Creativity (25%): Originality of the concept and how well it uses the PICO’s spatial capabilities (multi-window spatial layouts, passthrough, hand and eye input, scene understanding).
>
> Spatial Experience Design (25%): Quality of the user journey: intuitive navigation, clear onboarding, and interactions that make sense in a spatial context rather than a flat screen.
>
> Technical Implementation (25%): Reliability and performance on the PICO Platform or emulator, correct use of the PICO Spatial SDK or game engine integration, and, where used, effective use of AI-assisted workflows and the PICO CLI (highly encouraged for all Projects and required for the Best Use of Agentic Workflow and Best Use of Frontier Models categories).
>
> Polish & Presentation (25%): Visual cohesion, sound, UI/UX, and the quality of the submission materials. Videos should show real captured gameplay, not AI-generated footage standing in for the app.

From the hackathon page, "Judging Criteria" (https://pico-space-program.devpost.com/):

> **Innovation & Creativity (25%)** — Originality of the concept and how well it uses PICO's spatial capabilities (multi-window spatial layouts, passthrough, hand and eye input, scene understanding).
>
> **Spatial Experience Design (25%)** — Quality of the user journey: intuitive navigation, clear onboarding, and interactions that make sense in a spatial context rather than a flat screen.
>
> **Technical Implementation (25%)** — Reliability and performance on the PICO Platform or emulator, correct use of the PICO Spatial SDK or Unity, and, where used, effective use of AI-assisted workflows and the PICO CLI (required for the Agentic Workflow and Frontier Models categories).
>
> **Polish & Presentation (25%)** — Visual cohesion, sound, UI/UX, and the quality of the submission materials. Videos should show real captured gameplay, not AI-generated footage standing in for the app.

The two pages word the Technical Implementation criterion differently ("game engine integration" and "highly encouraged for all Projects and required for the Best Use of Agentic Workflow and Best Use of Frontier Models categories" in the Rules; "Unity" and "required for the Agentic Workflow and Frontier Models categories" on the hackathon page). Neither page gives a sub-weight inside a criterion; none is invented here.

### 7.2 Map

"V" means verified headless (`godot --headless --path godot --script tests/selftest.gd` and the unit tests in CI). "[EMU]" means it needs the official emulator (requested after merge, as in `docs/CONTROLS.md`); nothing here has been run in an emulator or on a headset.

| Feature (this design) | Innovation & Creativity | Spatial Experience Design | Technical Implementation | Polish & Presentation | Verified headless (V) / needs [EMU] |
|---|---|---|---|---|---|
| Sailing on real baked wind and sea with the mode, source and date always on screen (existing) | The idea: a labelled real-data replay, forecast or climatology as the course | Seated cockpit, world-locked HUD | Baked data with provenance, `n/a` when missing | EN/FR HUD at 4.36 % cap height, credits | V: existing self-tests. [EMU]: headset legibility |
| Regatta against two deterministic ghosts on the same polar and data (new) | A race whose opponents are explained by the same data, no hidden handicap | Beacons placed in the world, gap read-out | Same physics code path, no RNG, fixed-step reproducible | Results panel | V: `_pico45_ghost_*`, `_pico45_scripted_regatta`. [EMU]: beacon visibility and comfort |
| VMG progress credit (new, section 2.0.1) | – | – | Fair scoring from existing quantities | – | V: `_pico45_vmg_progress` |
| Scoring from elapsed voyage time, DNF, ranks, ties (new) | – | Clear result | Frame-rate-independent finish time | Results panel in EN/FR | V: `_pico45_run_*`, `_pico45_rank_ties_dnf` |
| Cockpit menu with controller ray, long-press open (new, section 6) | Uses the controller's spatial aim pose, not a flat menu | The interaction the criterion asks for, and the fix for the PICO-43 gap | Only existing action-map entries; pure-function ray test | Same text size as the HUD | V: `_pico45_menu_*`, `_pico45_input_collisions`. [EMU]: held Menu, aim pose, accuracy, comfort |
| Staged legs list with locked stages and honest `n/a` (new) | The published expedition route as the frame of the game | Stage list in the cockpit | Catalogue-driven, no invented stage | Locked rows say why | V: `_pico45_stage_list` |
| Port diagnostics only at stops, now reachable in XR (PICO-43 + new) | – | Port actions without a keyboard | Rule kept and tested | – | V: `_pico45_port_panel_rule`. [EMU] |
| Sound: wind, water, creaks, mute (existing, PICO-26) | – | – | No audio file, seeded creaks | Sound is named in the Polish criterion | V: existing. [EMU]: audibility |
| AI-assisted workflow disclosed per PR (`docs/AI-USAGE.md`) | – | – | The criterion text names "AI-assisted workflows" | Submission materials | n/a (documentation) |
| Session of at most 10 minutes with a built-in restart (section 3) | – | "clear onboarding" (hint line now, tutorial in PICO-47) | Reliability over a full run | Submission video can show a whole run | V: scripted run. [EMU]: timing |

### 7.3 Gaps to state honestly

- The Innovation criterion lists "multi-window spatial layouts, passthrough, hand and eye input, scene understanding". This app uses none of them in v1: the blend mode is opaque (`environment_blend_mode=0`), hand tracking and eye gaze are off. This design adds controller-ray interaction and world-locked panels only. It does not claim the listed capabilities. Any addition (for example passthrough) needs its own task and a manifest decision, and is out of scope here.
- The Official Rules, section 4 "How To Enter" (Submission Requirements), say the video must be less than three minutes and must include footage of the Project running on the PICO Platform or the official PICO emulator; the Polish criterion (section 6) adds that videos should show real captured gameplay. A run lasts up to 6 real minutes at ×240 (A3), so a video under three minutes cannot show a full run: it shows the menu, the cast-off, part of the run and the results panel, and says so. Whether the emulator can drive the held Menu button and the ray is [EMU]. If it cannot, keyboard or gamepad bindings of the same menu are the fallback for the capture, and the doc and video must say which input was used.
- No performance figure exists yet; `docs/PERF-BUDGET.md` keeps the targets (average ≥ 30 fps, p95 frame time < 50 ms, no ANR in 10 minutes) as targets.

## 8. PICO-45 work breakdown

Scope follows the task list in `docs/PLAN.md`: PICO-45 is "start menu inside the cockpit (no flat screen), scenario list, regatta with ghost/AI boats, finish and results panel, restart"; the multi-stage progress map and resume belong to PICO-46; the first-60-seconds tutorial to PICO-47; comfort and accessibility settings, and the French unit symbol for nautical miles, to PICO-51. Items in order; each is one commit-sized step. All self-test names go in `godot/tests/selftest.gd` and run in CI `spike-ci`.

| # | Item | Files to add or touch | Acceptance tests |
|---|---|---|---|
| 1 | VMG progress credit `distance × cos(offset)` in one static function used by `main.gd` | add `godot/scripts/leg_progress.gd`; touch `main.gd`, `docs/PHYSICS.md` | `_pico45_vmg_progress`: offset 0 gives the full distance; offset ±60° gives 0.5 of it; the factor is never below 0.5 or above 1 for offsets in ±60°; NaN speed gives 0 |
| 2 | Scenario run state machine: idle, prestart, running, finished, dnf; finish-time interpolation; 24 h limit; ranking with ties and DNF order | add `godot/scripts/scenario_run.gd` | `_pico45_run_state_machine`, `_pico45_finish_interpolation` (same finish time at two different frame steps within 1 s), `_pico45_rank_ties_dnf` |
| 3 | Ghost agents: policies `course` and `vmg`, deterministic, same physics, wave factor, helm caps and progress credit; no RNG | add `godot/scripts/ghost_agent.gd` | `_pico45_ghost_deterministic` (two runs give the same finish time; the file contains none of `randf`, `randi`, `RandomNumberGenerator`), `_pico45_ghost_policy_vmg` (the chosen offset has a VMG at least equal to every other 5° candidate, found by brute force on the same polar; ties pick the smaller |offset|), `_pico45_ghost_a_equals_idle_player` (an untouched boat ties ghost A), `_pico45_ghost_times` (both ghosts finish within the 24 h limit on every one of the four baked files; logs the four finish times so section 2.1 can be replaced by committed figures) |
| 4 | Ghost beacons and HUD gap lines (home-made primitive meshes, flat colour, text label; no hull silhouette) | add `godot/scripts/ghost_beacon.gd`; touch `hud_panel.gd`, `main.gd`, `ASSETS.md` (home-made row), `docs/PERF-BUDGET.md` (ghost row: ≤ 2 000 triangles and ≤ 4 draw calls in total, ASSUMED A10) | `_pico45_beacon_budget` (triangle and draw-call count within the row, same counting rule as `docs/PERF-BUDGET.md`), `_pico45_gap_line` (sign: positive means ahead of you; `n/a` before cast off) |
| 5 | Menu logic as pure state: rows, enabled-state matrix of 6.5, highlight, Back, long-press detector, ray-plane row hit, thumbstick-Y stepping | add `godot/scripts/xr_menu.gd` | `_pico45_menu_items_state` (every cell of 6.5), `_pico45_menu_longpress` (held 0.59 s then released opens Credits and not the menu; held 0.6 s opens the menu and the release does nothing; menu + select chord opens neither), `_pico45_menu_ray_hit` (synthetic ray hits row k; a miss and a ray parallel to the plane return no row), `_pico45_menu_stick_step` (one step per push, re-armed under 0.3) |
| 6 | Menu panel in the scene, world-locked, EN/FR; ray line; modal behaviour (pause, input suspension, trigger re-arm); four new InputMap actions | add the panel to `xr_menu.gd` or `hud_panel.gd`; touch `main.gd`, `godot/project.godot` | `_pico45_input_collisions` (the four new actions share no event with the seven existing actions or with the keys L, K, O, I, J, B, N, comma, period, slash, Space, `[`, `]`), `_pico45_menu_modal` (voyage clock and ghosts do not advance while open; helm, sheet, centre, autopilot, date and mute inputs are ignored; the sheet input re-arms after both triggers are below 0.2), `_pico45_menu_panel_in_view` (EN/FR, at most 12 lines, margin ≥ 40 px each side, cap height ≥ 4 %, same rule as `_pico43_strings_legibility`) |
| 7 | Scenario start from the menu: Free sail (unchanged default), Regatta, Staged legs stage list; locks during a run; the port rule | touch `main.gd`, `route_stops.gd` (read-only use) | `_pico45_scripted_regatta` (scripted, fixed step: menu → Regatta → Cast off → run → finish → results → Restart, end to end), `_pico45_locks_in_run` (A/X, B/Y, B, N, `[`, `]`, O do nothing in a run), `_pico45_port_panel_rule` (panel hidden in running, finished and dnf states, even forced), `_pico45_no_data_locked` (no baked file: Regatta and Staged rows locked), `_pico45_free_sail_unchanged` (the scene still opens in the cockpit in Free sail with autopilot on and no panel) |
| 8 | Staged legs list from the catalogue with locked stages, paged (page size 3 rows, ASSUMED A9: the largest size for which the longest EN and FR page fits the 12-line limit) | touch `xr_menu.gd` or add `stage_list.gd` | `_pico45_stage_list` (35 rows from the file, every row on exactly one page; only stage 1 is playable; every other row locked with the "no baked weather" reason; no weather value shown for a locked row), `_pico45_stage_page_in_view` (each page of the longest EN and FR names inside the frame, at most 12 lines) |
| 9 | Results panel (DNF case included) | add to `hud_panel.gd` | `_pico45_results_text` (all required fields present in EN and FR; DNF prints "Reached x of 60.0 nm"; no elapsed time for a DNF), `_pico45_results_in_view` (at most 12 lines, in the 1920 × 1080 frame with the margins of `_pico43_strings_legibility`, cap height ≥ 4 %) |
| 10 | Strings, EN and FR | touch `ui_strings.gd` | `_pico45_strings_en_fr` (every new key of section 9 exists with a non-empty EN and FR value, with the same `%` placeholders in both; the hint line is no wider than the existing widest HUD line, 8 px margin as in `_pico26_strings_and_strip`; `_pico42_legibility` still passes with the extra hint line) |
| 11 | Documentation | touch `docs/CONTROLS.md` (menu section), `docs/PHYSICS.md`, `docs/PERF-BUDGET.md`, `docs/AI-USAGE.md`; add 1080p screenshots under `docs/screenshots/` | the doc rows exist; the guards below pass |

Guards that must stay green for every PICO-45 PR: `tools/brand_guard.py`, `tools/data_guard.py`, `tools/licence_guard.py`, `python3 -m unittest discover -s tools/tests`, gitleaks, the Godot self-test, the Android export.

**Out of scope for PICO-45** (and for this document): stages 2 and later (needs new baked weather); save and resume (PICO-46); the first-60-seconds tutorial (PICO-47); comfort, snap-turn, vignette, text scale and the French unit symbol (PICO-51; new FR strings keep "nm" as the existing ones do so PICO-51 changes them together); hand tracking, eye gaze, passthrough and scene understanding; any new data, provider or baked file; any change to the polar, to `boat_physics.gd` constants or to the OpenXR action map; collision, multiplayer, online ranking or accounts; new audio files; any emulator or headset measurement (those are [EMU]).

## 9. Constraints restated and new strings

- **Zero invented data.** A missing provider value is `n/a`; no default wind, sea, port or stage is created; locked stages show no values. Polar speed stays labelled "estimated polar" / "polaire estimée".
- **Baked data only,** each file with `source`, `licence`, `retrieved_at`, `mode` and `coverage` (`tools/data_guard.py`). No network call. No new data file is part of this design or of PICO-45.
- **Credits stay visible:** Open-Meteo, CC BY 4.0; Copernicus Climate Change Service (C3S) ERA5, DOI 10.24381/cds.adbb2d47; NOAA GFS, no endorsement by NOAA implied. The results panel reuses the `hud_source` line; the Credits panel is one menu row or one short Menu press away.
- **Assets:** CC0, home-made or MIT only, each with a row in `ASSETS.md` and, where needed, `THIRD_PARTY_LICENSES`. The beacons and the ray line are home-made primitives; no texture, no downloaded mesh, no audio file.
- **No builder, designer, brand or production-model name, logo or silhouette** (no production-boat name or shape at all). Ghosts are beacons, not boats. The ghost names are "Ghost A · fixed course" and "Ghost B · best VMG".
- **No artificial dates, schedule, freeze or milestone.** The only external date quoted is the real submission deadline, 1 February 2027, 12:00 pm Pacific. After the submission the repository and the APK stay unchanged until the winner announcement (Official Rules, submission requirements).
- **Docs, commits and PRs in English; every new on-screen string in EN and FR.**

New string keys for `godot/scripts/ui_strings.gd` (all **new**; FR text uses a normal space before a colon like most existing French strings, only the source line uses U+202F; "nm" stays as in the existing strings):

| Key | EN | FR |
|---|---|---|
| `menu_title` | Menu | Menu |
| `menu_free` | Free sail | Navigation libre |
| `menu_regatta` | Regatta | Régate |
| `menu_staged` | Staged legs | Étapes |
| `menu_cast_off` | Cast off | Larguer les amarres |
| `menu_stop_port` | Stop at port | S'arrêter au port |
| `menu_port_info` | Port info | Infos escale |
| `menu_next_port` | Next port | Port suivant |
| `menu_settings` | Settings | Réglages |
| `menu_credits` | Credits | Crédits |
| `menu_restart` | Restart | Recommencer |
| `menu_resume` | Resume | Reprendre |
| `menu_close` | Close menu | Fermer le menu |
| `menu_back` | Back | Retour |
| `menu_set_language` | Language: %s | Langue : %s |
| `menu_lang_name` (value for %s) | English / français | English / français |
| `menu_set_sound` | Sound: %s | Son : %s |
| `menu_set_autopilot` | Autopilot: %s | Pilote auto : %s |
| `menu_on` / `menu_off` (values for %s) | on / off | activé / coupé |
| `menu_set_speed` | Voyage speed: ×%d | Vitesse du voyage : ×%d |
| `menu_set_date` | Departure date: %s | Date de départ : %s |
| `menu_page_next` / `menu_page_prev` | Next page / Previous page | Page suivante / Page précédente |
| `stage_page` | Page %d/%d | Page %d/%d |
| `menu_locked_sailing` | locked while sailing | verrouillé en navigation |
| `menu_locked_run` | locked during a run | verrouillé pendant une course |
| `menu_locked_no_data` | locked: no baked weather | verrouillé : pas de météo enregistrée |
| `menu_hint_ray` | Point, then pull the trigger | Visez, puis appuyez sur la gâchette |
| `menu_hint_stick` | or stick up/down, then trigger | ou joystick haut/bas, puis gâchette |
| `hud_hint_menu` | [Tab or hold left Menu: menu] | [Tab ou Menu gauche maintenu : menu] |
| `stage_title` | Stages | Étapes |
| `stage_playable` | playable: first %s nm | jouable : %s premiers nm |
| `run_prestart` | At the start: cast off to begin | Au départ : larguez pour commencer |
| `run_you` | You | Vous |
| `run_ghost_a` | Ghost A · fixed course | Fantôme A · cap fixe |
| `run_ghost_b` | Ghost B · best VMG | Fantôme B · meilleur VMG |
| `run_gap` | %s  %s nm | %s  %s nm |
| `run_gap_legend` | + = ahead of you | + = devant vous |
| `run_limit` | Run limit: %d h of voyage time | Limite de la course : %d h de temps de voyage |
| `results_title` | Results | Résultats |
| `results_scale` | Voyage speed ×%d | Vitesse du voyage ×%d |
| `results_time` | Elapsed (voyage time): %s | Temps écoulé (temps de voyage) : %s |
| `results_row` | %s  %s  %s | %s  %s  %s |
| `results_dnf` | DNF (did not finish) | DNF (n'a pas fini) |
| `results_reached` | Reached %s of %s nm | Atteint : %s sur %s nm |
| `results_dist` | Distance sailed: %s nm | Distance parcourue : %s nm |
| `results_speed` | Mean speed (estimated polar): %s kn | Vitesse moyenne (polaire estimée) : %s kn |
| `results_vmg` | Mean progress along the leg (VMG): %s kn | Progression moyenne sur la route (VMG) : %s kn |
| `results_helm_auto` | Helm: autopilot only | Barre : pilote seul |
| `results_helm_manual` | Helm: manual input used | Barre : barre manuelle utilisée |
| `results_restart` | Menu → Restart | Menu → Recommencer |

The existing keys keep their text. Strings that another script already owns in both languages (mode labels, sea line, heel and leeway, helm and trim) stay where they are (`ui_strings.gd` header).

## 10. ASSUMED register

Each item is a design choice with no measurement or published source. The reason is the reason it is allowed.

| Id | Item | Value | Reason |
|---|---|---|---|
| A1 | Time budget per session step | 15 / 15 / 10 / 10 / 20 / 5 / ≤ 360 / 30 / 20 s (section 3) | Fits the 10-minute session of the brief; nothing was timed. Replaced by headless and emulator figures later. |
| A2 | Regatta default voyage speed | ×240 | At ×120 the ghost A run on 2026-12-10 measured by `_pico45_ghost_times` is 10.6 real minutes, over the session; ×240 is the next doubling step of the existing clock. |
| A3 | Run limit | 24 h of voyage time | 6 real minutes at ×240; above the slowest ghost measured by `_pico45_ghost_times` (ghost A on 2026-12-10, 21.21 h); inside the 48 baked hours. |
| A4 | Number of ghosts | 2 | One baseline (idle) and one polar-optimal reference; more would add no information and cost frame time. |
| A5 | Ghost B constants | 300 s decision tick; 5° candidate step; 5 % tack hysteresis | Stop dithering and keep the search small; the candidate range is the existing ±60° clamp. |
| A6 | Long-press time to open the menu | 0.6 s | Comfort value: long enough not to fire on a short Credits press, short enough to feel direct. No source. |
| A7 | Thumbstick-Y stepping thresholds | step at \|y\| ≥ 0.6, re-arm under 0.3 | One step per push; above the existing 0.2 deadzone. |
| A8 | Tie resolution | 1 s of voyage time | Matches the display resolution of the results. |
| A9 | Stage list page size | 3 rows per page (12 pages) | 35 stages cannot fit in 12 lines; 3 is the largest size for which the longest EN and FR page passes `_pico45_stage_page_in_view` (rows wrap at the panel width). |
| A10 | Ghost beacon budget | ≤ 2 000 triangles and ≤ 4 draw calls in total | Same style as the existing `docs/PERF-BUDGET.md` rows; to be confirmed by the headless count and later by the emulator. |
| A11 | Ghost finish times | table in 2.1 | No longer assumed: the table in 2.1 is the output of the committed self-test `_pico45_ghost_times`. The row is kept so the ids stay stable. |
| A12 | Ghost beacon display sizes | cone 6 m high, 0.6 m base radius, 8 segments; drawn 30 m to the side of the leg line; label font 48 at pixel size 0.02 | Readability choice for a marker seen up to the 3000 m far plane; no source. Constants in `godot/scripts/ghost_beacon.gd`. |

The register holds 12 items.

## 11. Sources read for this design

Repository files: `docs/CONTROLS.md`, `docs/ROUTES.md`, `docs/PHYSICS.md`, `docs/AUDIO.md`, `docs/PERF-BUDGET.md`, `docs/PLAN.md`, `docs/COCKPIT-LAYOUT.md`, `docs/AI-USAGE.md`, `godot/project.godot`, `godot/openxr_action_map.tres`, `godot/scripts/main.gd`, `helm_input.gd`, `polar.gd`, `weather_store.gd`, `route_stops.gd`, `ui_strings.gd`, `hud_panel.gd`, `godot/tests/selftest.gd` (test naming), `data/leg-larochelle-60nm.json`, `data/routes-naviguide.json`, the four `godot/data/weather-*.json`, `godot/data/cruising-cat-46-estimate.txt`. External pages: the Official Rules and the hackathon page (section 7.1), fetched with `curl` on 2026-12-13.
