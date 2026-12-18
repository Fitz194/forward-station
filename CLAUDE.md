# Forward Station: rules for AI builders

This file is for Claude Code (and any other AI working in this repo). Read it fully before changing anything.

## What this is

**Fracture Wars: Forward Station** is a 2D, side-on station management game in the style of Fallout Shelter. The player runs **Dawnward**, an Aethori forward operating base and medical centre in the Fracture Wars universe. The station mind is **Oriel**. The full design is in `lore/station_design.md`.

## Canon rules

1. `lore/universe_bible.md` is the source of truth for the Fracture Wars universe. If it's missing, ask Will for it before writing new lore. If the design doc and the bible disagree, the bible wins.
2. Anything marked "(proposed)" in the design doc is not canon until Will approves it.
3. Never explain the 11 second transmission, the Vorn retreat or the Deep itself. The game hints and never answers.
4. Aethori treat prisoners with maximum comfort and mercy. It looks kind, but it is a taunt aimed at the Varek.
5. Oriel is charming and hospitable, with steel underneath. Ilith (ship's mind of *Evenfall*) is dry, warm and watchful. Keep their voices distinct.

## Tech rules

- **Engine:** Godot 4.7.x, GDScript only, 2D. Renderer: GL Compatibility.
- **Targets:** Android first (landscape only), Pop!_OS Linux PC second.
- **Sim apart from view:** game rules live in `scripts/sim/` as plain `RefCounted` scripts with no nodes and no drawing. `scripts/view/` only draws state and turns input into calls on the sim.
- **Data-driven content:** modules, visitors, events, dialogue and prices go in `data/*.json`. Export includes `data/*.json` via the preset's include filter.
- **Use `preload` constants, not `class_name`,** so headless test runs don't depend on the global class cache.
- **Touch first:** single finger or mouse pans and taps (Android emulates mouse from the first touch); two fingers pinch to zoom; the wheel zooms on PC. See `scripts/view/camera_rig.gd`.
- **Sim entry point:** `scripts/sim/station_sim.gd` owns the layout, crew, power, air and rations and is ticked once a second by `scripts/view/main.gd`. Saves are `to_dict()` JSON in `user://dawnward_save.json` (`scripts/sim/save_game.gd`); bump `SAVE_VERSION` when the format changes. Offline catch-up is capped at 8 hours and never raises warnings or drops morale below 40.
- **Crew names** in `data/crew_names.json` are placeholders until the bible sets naming conventions.
- **Pixel art:** everything is drawn from `data/art.json` (palette, room interiors as drawing ops, crew sprite frames, tug, Oriel's glyph) by `scripts/view/pixel_art.gd`. One art pixel = 4 world units; rooms are 60x34 art px and crew stand on art row 30. Keep the Aethori look: slim silver hulls, teal trim and running lights. Preview art changes without Godot: `python3 tools/preview_art.py data/art.json data/modules.json data/roles.json preview.png` (keep its ops interpreter in step with `pixel_art.gd`).
- **Font:** Pixelify Sans (SIL OFL, `fonts/OFL.txt`), loaded with antialiasing off via `PixelArt.pixel_font()`.
- **Tests:** add checks to `tests/run_tests.gd` for every sim rule. Run them with
  `godot --headless --path . --script res://tests/run_tests.gd`

## Build and CI

Every push to `main` runs `.github/workflows/build-apk.yml`, which:

1. imports the project, runs the unit tests and a 300-frame headless smoke run,
2. fails if the logs contain any GDScript error,
3. exports a debug APK and publishes it as the latest GitHub release.

The phone download link is always:
`https://github.com/Fitz194/forward-station/releases/latest/download/forward-station.apk`

Don't commit `build/` or `.godot/`.

## Milestones

| # | Milestone | Status |
| --- | --- | --- |
| 1 | Setup: project, Android export via CI, CLAUDE.md, lore folder | Done |
| 2 | Station frame: spine, docking ports, placeholder modules, pan and zoom | Done (with a simple tug-docking demo) |
| 3 | Crew and resources: walking crew, power and air, save/load, offline catch-up | Done |
| 4 | Medical loop: casualty waves, triage, surgery, recovery, credits | Next |
| 5 | Aethori deliveries: requisition costs, timers, port rules, upgrades | |
| 6 | Visitors and prisoners: dialogue, brig, transfers, faction standing | |
| 7 | Threats and events | |
| 8 | Minds and lore: Oriel and Ilith lines, story visitors, painted art | |
| 9 | Campaign: chapters, set pieces, escorted relocations | |
| 10 | Store (Conclave Favour via Play Billing) and Pop!_OS release | |

Work on one milestone at a time, keep every milestone playable on the phone, and update this table when one is done.
