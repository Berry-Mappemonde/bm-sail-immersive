# Assets / Ressources — CC0 or home-made only

Third-party licence texts: [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES).

| Asset | Origin | Licence |
|---|---|---|
| Catamaran hulls, deck, rig — home-made (script) | `godot/scripts/boat_mesh.gd` builds the hulls, bridgedeck, coachroof, cockpit well, trampolines, mast, boom, sail, rudders and stub keels at load. Flat colours, generic, no builder styling. Anchors stay in `godot/scripts/cockpit_layout.gd`. `godot/scripts/boat.gd` only yaws the boom | Apache-2.0 (home-made) |
| Ocean (`godot/shaders/ocean.gdshader`) | home-made Gerstner sum, driven by real Hs / direction / period | CC0 (home-made) |
| Sky HDRI `godot/assets/sky/kloofendal_overcast_puresky_1k.hdr` (`godot/assets/sky/*`) | [Kloofendal Overcast (Pure Sky)](https://polyhaven.com/a/kloofendal_overcast_puresky), Greg Zaal, Poly Haven. Downloaded 2026-12-07, the 1k Radiance file, 1024×512. The 2k file is 4335717 bytes, above the 4 MB export cap. SHA-256 `5f98aa01d43a49cd899299751a978b3e5559a76300198b5dd2d9c68ecc4ad130` | CC0 |
| Sound | generated at runtime in code (PICO-26: filtered noise for wind and water, synthesised hull creaks; swell period, ocean current and MPA boundary cues are synthesised in the same script; no audio file in the repo, see docs/AUDIO.md) | CC0 (home-made) |
| Route leg, polar estimate, weather bakes | this repo's tools (see [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md), [`docs/POLAR_SOURCES.md`](docs/POLAR_SOURCES.md)) | code Apache-2.0 ([`LICENSE`](LICENSE)); data licences in [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES): Open-Meteo CC BY 4.0; Copernicus C3S ERA5 as worded in [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md); NOAA GFS, US Government work, no endorsement by NOAA implied |
| `godot/addons/godotopenxrvendors/` | official `godotopenxrvendorsaddon.zip` from [godot_openxr_vendors 5.2.0-stable](https://github.com/GodotVR/godot_openxr_vendors/releases/tag/5.2.0-stable). Android arm64 libraries, the Linux x86_64 editor library, and the PICO debug AAR only. SHA-256 of that archive: `2a3958fff0de2dbdc4f1a036b5e4cfcea12ae7e45f8deebf4b45e5e9718c4e35` | MIT (`LICENSE` in that folder). `pico/LICENSE` from the same archive is Apache-2.0 |
| Ocean mesh and look (`godot/scripts/ocean_surface.gd`, PICO-23) | home-made graded grid built at load (2.5 m cells near the boat, up to 10 m at the edge), crest foam and distance fade added to the home-made `godot/shaders/ocean.gdshader`. No texture, no downloaded shader | CC0 (home-made) |
| Sail shape, bow wave, wake and rigging (`godot/scripts/sail_wake.gd`, PICO-25) | home-made sail camber from the existing boom angle, bow waves and wake from the computed speed and the baked sea, thin forestay, shrouds and mainsheet. No downloaded model, no texture | CC0 (home-made) |
| Ghost beacons, menu panel, results panel and controller ray (`godot/scripts/ghost_beacon.gd`, `godot/scripts/xr_menu.gd`, `godot/scripts/hud_panel.gd`, PICO-45) | home-made at load from Godot primitives: an 8-segment cone in a flat colour with a text label per ghost (no hull silhouette), dark backing quads and a highlight bar behind `Label3D` text, a 4 mm box for the ray. No downloaded model, no texture | CC0 (home-made) |
| Cockpit props (`godot/scripts/cockpit_props.gd`, PICO-22) | home-made helm spokes and pivot, blank instrument pod, winches, cleats, side benches and cushions, cockpit table and companionway step, built at load under the PICO-20 anchors. No downloaded model, no texture | CC0 (home-made) |

No marketplace asset, no brand, no logo. The boat silhouette deliberately avoids a builder's signature
(hard-top, a production window pattern, a vertical bow, a forward cockpit).
