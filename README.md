 # BM Sail Immersive

Cockpit-view sailing on a generic 46 ft cruising catamaran. English is first; the same text follows in French.

## English

### What the app is

BM Sail Immersive is a cockpit-view sailing simulation on a generic 46 ft cruising catamaran. Wind and sea come from real data baked in this repository (no live weather call when the scene runs). The scene opens in the cockpit. The mode, the source and the date of the conditions stay on screen: a mode banner, the departure date on the HUD, and a source line (Open-Meteo, ERA5/C3S, NOAA GFS).

The baked modes are those in [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md):

- reanalysis replay of the past (ERA5);
- recent replay from archived GFS runs;
- GFS forecast, about the next 16 days from the baked run date;
- climatology beyond that, labelled as a statistical average and never as a forecast.

Boat speed uses an estimated polar. The HUD says “estimated polar”. Missing provider values stay `n/a`.

### Simulation only — not for navigation

**This application is a simulation only. It is not for navigation.** Do not use it to plan a passage, to judge depth, or to make any safety decision at sea.

### Build and run

Godot **4.7.2**.

```bash
python3 tools/make_leg.py                       # leg from the NAVIGUIDE route (no network)
python3 tools/bake_weather.py --depart 2027-05-15   # any date, past or future (no key)
python3 tools/polar_estimate.py                 # ESTIMATED polar from published test figures
tools/sync_godot_data.sh                        # copy data into godot/data
python3 tools/brand_guard.py                    # fail if a builder/brand name is in the tree or an APK
godot --path godot                              # Godot 4.7.2 ; B/N date, L language, space pause, helm/sheet: docs/CONTROLS.md
godot --headless --path godot --script tests/selftest.gd
```

### Build the debug APK

The export preset `Android PICO (debug)` builds a debug APK. The `spike-ci` workflow runs that export and uploads the artifact `bm-sail-immersive-debug-apk` (the APK, its SHA-256, `aapt` badging, and `apksigner` output) for 7 days. The workflow file requests `retention-days: 14`; the repository retention limit keeps the artifact 7 days (artifact created 2026-12-07T06:26:10Z, expires 2026-12-14T06:23:42Z). This task does not edit the workflow.

Gradle is on because the Godot OpenXR Vendors installation notes require a Gradle build for an Android plugin. The package name is `org.berrymappemonde.bmsail`. The app label is `BM Sail Immersive`. The ABI is arm64-v8a only. No keystore is stored in git. The CI job creates a debug keystore for that run and does not upload it.

```bash
godot --headless --path godot --export-debug "Android PICO (debug)" build/bm-sail-immersive-debug.apk
```

Performance capture is [`docs/PERF.md`](docs/PERF.md). The scene prints `bmsail-perf:` on stdout. On Android the logcat tag is `godot` (`adb logcat -s godot`). The headless self-test only checks that line's format.

Without an OpenXR runtime the scene stays on the desktop cockpit camera, so the headless self-test does not need a headset. Session startup is `godot/scripts/xr_boot.gd`, a child of the main scene (not an autoload). It logs `bmsail-xr:` lines: interface name, `initialize()` result, runtime name, refresh rate, and the reference space in use, then one line per signal `session_begun`, `session_visible`, `session_focussed`, `session_stopping`, and `pose_recentered`. The reference space is Local (seated). The helm origin stays at the existing design position `(0, 1.25, 3.6)`; 1.25 m is that design value, not a measurement. No runtime logs `bmsail-xr: fallback desktop`.

### Data and credits

Baked files live under `data/baked/` (copied into `godot/data/` by `tools/sync_godot_data.sh`). Each bake records its source, licence note, retrieval time, mode and coverage. Full wording and the mode table: [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md). Boat figures and the estimated polar: [`docs/POLAR_SOURCES.md`](docs/POLAR_SOURCES.md).

Credits:

- **Open-Meteo, CC BY 4.0**
- **Copernicus Climate Change Service (C3S) ERA5, DOI 10.24381/cds.adbb2d47** (licence and attribution wording as in [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md))
- **NOAA GFS — no endorsement by NOAA implied**
- **Sky: Kloofendal Overcast (Pure Sky) by Greg Zaal, Poly Haven, CC0.**

The on-screen credits panel is later (PICO-42). Whether baked Open-Meteo data in this hackathon entry counts as non-commercial use is still pending, as recorded in [`docs/PLAN.md`](docs/PLAN.md) (6 Dec 2026). Until an answer arrives, the app keeps the baked files and the credits above.

Component licences: [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES) and [`ASSETS.md`](ASSETS.md).

### Testing instructions for judges

The installable APK and the steps a judge needs to install and run it are not in this repository yet. They arrive with the Android export task. This page does not invent those steps.

Desktop run, until that task lands: install Godot 4.7.2, then `godot --path godot` as in the command list above.

### Licence

Original code in this repository is Apache-2.0. See [`LICENSE`](LICENSE).

### Documentation

- [`docs/`](docs/) — task list [`docs/PLAN.md`](docs/PLAN.md), data [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md), polar [`docs/POLAR_SOURCES.md`](docs/POLAR_SOURCES.md)
- [`ASSETS.md`](ASSETS.md)
- [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES)
- [`docs/DOCS-COMPLIANCE.md`](docs/DOCS-COMPLIANCE.md)
- [`docs/AI-USAGE.md`](docs/AI-USAGE.md)
- [`docs/GAME-DESIGN.md`](docs/GAME-DESIGN.md) — game loop design (regatta, staged legs, scoring, cockpit menu); a design document, not yet implemented

## Français

### Ce qu’est l’application

BM Sail Immersive est une simulation de navigation vue depuis le cockpit d’un catamaran de croisière générique de 46 pieds. Le vent et la mer viennent de données réelles intégrées dans ce dépôt (aucun appel météo en direct quand la scène tourne). La scène s’ouvre dans le cockpit. Le mode, la source et la date des conditions restent à l’écran : une bannière de mode, la date de départ sur le HUD, et une ligne de source (Open-Meteo, ERA5/C3S, NOAA GFS).

Les modes intégrés sont ceux de [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md) :

- rejeu de réanalyse du passé (ERA5) ;
- rejeu récent à partir de runs GFS archivés ;
- prévision GFS, environ les 16 jours qui suivent la date du run intégré ;
- climatologie au-delà, étiquetée comme une moyenne statistique et jamais comme une prévision.

La vitesse du bateau utilise une polaire estimée. Le HUD affiche « polaire estimée ». Une valeur absente chez le fournisseur reste `n/a`.

### Simulation uniquement — pas pour la navigation

**Cette application est une simulation uniquement. Elle ne sert pas à la navigation.** Ne l’utilisez pas pour préparer une traversée, juger une profondeur, ni prendre une décision de sécurité en mer.

### Compiler et lancer

Godot **4.7.2**.

```bash
python3 tools/make_leg.py                       # leg from the NAVIGUIDE route (no network)
python3 tools/bake_weather.py --depart 2027-05-15   # any date, past or future (no key)
python3 tools/polar_estimate.py                 # ESTIMATED polar from published test figures
tools/sync_godot_data.sh                        # copy data into godot/data
python3 tools/brand_guard.py                    # fail if a builder/brand name is in the tree or an APK
godot --path godot                              # Godot 4.7.2 ; B/N date, L language, space pause, helm/sheet: docs/CONTROLS.md
godot --headless --path godot --script tests/selftest.gd
```

### Compiler l'APK de débogage

Le préréglage d'export `Android PICO (debug)` produit un APK de débogage. Le workflow `spike-ci` lance cet export et dépose l'artefact `bm-sail-immersive-debug-apk` (l'APK, son SHA-256, le badging `aapt` et la sortie `apksigner`) pendant 7 jours. Le fichier du workflow demande `retention-days: 14` ; la limite de rétention du dépôt conserve l'artefact 7 jours (artefact créé le 2026-12-07T06:26:10Z, expiration 2026-12-14T06:23:42Z). Cette tâche ne modifie pas le workflow.

Gradle est activé parce que les notes d'installation du plugin Godot OpenXR Vendors exigent un build Gradle pour un plugin Android. Le nom de paquet est `org.berrymappemonde.bmsail`. Le libellé de l'application est `BM Sail Immersive`. L'ABI est arm64-v8a seulement. Aucun keystore n'est stocké dans git. Le job CI crée un keystore de débogage pour cette exécution et ne le téléverse pas.

```bash
godot --headless --path godot --export-debug "Android PICO (debug)" build/bm-sail-immersive-debug.apk
```

La capture de performance est dans [`docs/PERF.md`](docs/PERF.md). La scène écrit `bmsail-perf:` sur la sortie standard. Sur Android le tag logcat est `godot` (`adb logcat -s godot`). L'autotest headless ne vérifie que le format de cette ligne.

Sans runtime OpenXR, la scène reste sur la caméra de cockpit de bureau : l'autotest headless n'a pas besoin d'un casque. Le démarrage de session est `godot/scripts/xr_boot.gd`, un enfant de la scène principale (pas un autoload). Il écrit des lignes `bmsail-xr:` : nom d'interface, résultat de `initialize()`, nom du runtime, taux de rafraîchissement, et espace de référence réellement utilisé, puis une ligne par signal `session_begun`, `session_visible`, `session_focussed`, `session_stopping` et `pose_recentered`. L'espace de référence est Local (assis). L'origine de la barre reste à la position de conception existante `(0, 1.25, 3.6)` ; 1,25 m est cette valeur de conception, pas une mesure. Sans runtime, la ligne est `bmsail-xr: fallback desktop`.

### Données et crédits

Les fichiers intégrés sont sous `data/baked/` (copiés dans `godot/data/` par `tools/sync_godot_data.sh`). Chaque fichier enregistre sa source, une note de licence, l’instant de récupération, le mode et la couverture. Libellés et tableau des modes : [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md). Chiffres du bateau et polaire estimée : [`docs/POLAR_SOURCES.md`](docs/POLAR_SOURCES.md).

Crédits :

- **Open-Meteo, CC BY 4.0**
- **Copernicus Climate Change Service (C3S) ERA5, DOI 10.24381/cds.adbb2d47** (libellé de licence et d’attribution comme dans [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md))
- **NOAA GFS — aucun aval de la NOAA n’est impliqué**
- **Ciel : Kloofendal Overcast (Pure Sky), Greg Zaal, Poly Haven, CC0.**

Le panneau de crédits à l’écran viendra plus tard (PICO-42). La question de savoir si des données Open-Meteo intégrées dans cette participation au hackathon comptent comme un usage non commercial est encore en attente, comme indiqué dans [`docs/PLAN.md`](docs/PLAN.md) (6 déc. 2026). Jusqu’à la réponse, l’application conserve les fichiers intégrés et les crédits ci-dessus.

Licences des composants : [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES) et [`ASSETS.md`](ASSETS.md).

### Instructions de test pour le jury

L’APK installable et les étapes dont un juge a besoin pour l’installer et le lancer ne sont pas encore dans ce dépôt. Ils arrivent avec la tâche d’export Android. Cette page n’invente pas ces étapes.

Lancement sur bureau, en attendant cette tâche : installer Godot 4.7.2, puis `godot --path godot` comme dans la liste de commandes ci-dessus.

### Licence

Le code original de ce dépôt est sous Apache-2.0. Voir [`LICENSE`](LICENSE).

### Documentation

- [`docs/`](docs/) — liste des tâches [`docs/PLAN.md`](docs/PLAN.md), données [`docs/DATA_SOURCES.md`](docs/DATA_SOURCES.md), polaire [`docs/POLAR_SOURCES.md`](docs/POLAR_SOURCES.md)
- [`ASSETS.md`](ASSETS.md)
- [`THIRD_PARTY_LICENSES`](THIRD_PARTY_LICENSES)
- [`docs/DOCS-COMPLIANCE.md`](docs/DOCS-COMPLIANCE.md)
- [`docs/AI-USAGE.md`](docs/AI-USAGE.md)
- [`docs/GAME-DESIGN.md`](docs/GAME-DESIGN.md) — conception de la boucle de jeu (régate, étapes, score, menu dans le cockpit) ; document de conception en anglais, pas encore implémenté
