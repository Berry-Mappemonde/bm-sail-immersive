# Performance budget

Targets for the spike, and a provisional triangle and draw-call budget for the home-made boat. This file does not record an emulator measurement. [`PERF.md`](PERF.md) is the log format only. No cell in the S4 table of [`PLAN.md`](PLAN.md) is filled here.

## Spike targets (RULES §9)

The association's full RULES copy is not in this repository. The figures below are the spike success criteria already stated in [`PLAN.md`](PLAN.md) (items 1–3), which this budget treats as RULES §9:

| Target | Figure |
|---|---|
| Average frame rate | ≥ 30 fps over 2 minutes |
| 95th-percentile frame time | < 50 ms over 2 minutes |
| ANR | none in 10 minutes, including cold start |
| Crash buffer | empty (`adb logcat -b crash`) |
| HUD text | height ≥ 4 % of a 1080p frame |

These rows are targets. They are not a measured frame rate.

## Provisional boat budget

Label: provisional — to confirm with PICO-12 figures in PICO-11.

The whole boat is the cockpit scene: hulls, deck, coachroof, cockpit well, trampolines, mast, boom, sail, rudders, stub keels, and the helm furniture that lives on that scene.

| Limit | Value | How it is counted |
|---|---|---|
| Triangles | ≤ 30 000 | Sum, over every surface of every mesh, of the index-array length divided by 3. With no index array, the vertex-array length divided by 3. |
| Draw calls | ≤ 12 | Surfaces × instances. Each `MeshInstance3D` adds `get_surface_count()`. This is not a GPU batch count. |
| Materials | ≤ 4 | Distinct `StandardMaterial3D` resources. Flat `albedo_color` only. No albedo, normal, roughness, metallic, or ambient-occlusion texture. |

The headless self-test loads the cockpit scene and fails if the boat is outside this budget.

Ocean (PICO-23, logged separately from the boat budget, counted like the boat rows above): 51 842 triangles and 1 draw call before (400 m `PlaneMesh`, 160 × 160 subdivisions), 20 808 triangles and 1 draw call after (`OceanSurface` graded grid, same 400 m square); headless self-test count, not an emulator measurement, emulator fps stays [EMU].

Sky export ceiling (PICO-24): the sky HDRI export stays ≤ 4 MB.

Cockpit props (PICO-22): props ≤ 10 000 triangles and ≤ 5 draw calls, counted like the boat rows. They share the boat `StandardMaterial3D` colours. The headless self-test fails if the props are outside this budget.

Sail, wake and rigging (PICO-25): together they add at most 4 000 triangles and at most 3 draw calls. The boat, including cockpit props, stays ≤ 30 000 triangles and ≤ 12 draw calls. Headless count, not an emulator measurement; emulator fps stays [EMU].

Ghost beacons (PICO-45, `godot/scripts/ghost_beacon.gd`): both beacons together ≤ 2 000 triangles and ≤ 4 draw calls (ASSUMED A10 in `docs/GAME-DESIGN.md`), counted like the boat rows; the label `Label3D` of each beacon counts as one draw call. Headless count by the self-test `_pico45_beacon_budget`: 48 triangles and 4 draw calls (two 8-segment cones and two labels). Not an emulator measurement; emulator fps stays [EMU].
