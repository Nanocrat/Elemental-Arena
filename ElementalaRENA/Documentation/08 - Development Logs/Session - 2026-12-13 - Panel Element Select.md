# Session - 2026-12-13 - Panel Element Select

## Objective
Replace the 3D fighter on element select with 2D art (owner request).

## Investigation
- Captured the old select screen per fighter (`tools/select_capture` → `build/select/`).
- HTML mock-up of two layouts using in-engine fighter cutouts; owner picked **Layout A** (one big inked splash). Poses were re-shot with the owner until faces read (Water, Lightning, Shadow, Air).
- Layout A was built and passed the full run (22/23 + online; see below), then the owner supplied painted six-panel artwork (`references/concept_art/Character Select Panels.webp`) and approved a panel-select preview, so Layout A was replaced the same day (its `SplashArt`, ink shader, stand-in cutouts and `tools/splash_capture` were removed).

## Changes Made
- `ElementSelectScreen` rewritten as the panel select: the artwork covers the screen; each fighter's slanted panel is a focusable `ElementTile` with a slant hit-test, lit/dimmed/glow states and its name in Cinzel; screen order is the artwork's (Air, Earth, Fire, Lightning, Shadow, Water); a bottom band holds name/motto/description, stats + SELECT, kit + hover text.
- `MainMenu`: drag/stick turning removed (`turn_fighter`, `get_yaw_offset`, stage click hookup); the 3D fighter is still staged, hidden, for match setup.
- Animations and effects (owner: "a little bit of animations… and some sort of effects"): `shaders/select_panel.gdshader` (art drawn on a child layer behind the panel's outline and name: brightness, slow zoom/pan, shine sweep; modulate kept through the vertex colour), `PanelFx` per-element additive particles with bursts on pick/show-off and lightning arcs, staggered intro rise, band fade on pick. `tools/select_capture` now also saves the intro mid-rise and a just-picked frame per fighter.
- Game icon (owner pick A of three previews: Fire's face from the artwork): `tools/make_game_icon.py` → `icon.png` (`config/icon`) + `icon.ico` (`config/windows_native_icon`, added to the export `include_filter`); `tools/set_exe_icon.py` replaces the stock Godot icon in the copied exe via Windows `UpdateResource`, run by `tools/build_windows.sh`.
- `tools/slice_select_panels.py` cuts the artwork into `assets/ui/select_panels/<id>.png`.
- `menu_flow_test` updated (screen order, slant hit-test, hover keeps the pick, staging).
- Decision D51.
- **`new_moves_test` "one fired 20° off misses even with homing" fixed (test bug):** the 5° shot just before it is a Fire hit, so Fire's Heat passive left the rival burning for 1 s; the test reset health while the burn was still ticking, and a tick (280 → 278, measured with no shot in flight) was blamed on the 20° shot, which in fact flew past (ended ~11 m from the rival). The test now waits for the burn to end before resetting. Homing itself was correct; no game code changed.

## Files Modified
`scripts/ui/element_select_screen.gd`, `scripts/ui/main_menu.gd`, `scripts/tests/menu_flow_test.gd`; new: `shaders/select_panel.gdshader`, `tools/slice_select_panels.py`, `tools/select_capture/`, `assets/ui/select_panels/*.png`, `references/concept_art/Character Select Panels.webp`; vault: HUD and Menus, Menu UI Design, Current State, Decision Log, Known Bugs, Testing Strategy.

## Tests Performed
`menu_flow_test`, `match_flow_test`; full run of all 23 suites + online duel test (see [[Testing Strategy]] latest run). `new_moves_test` also run on the committed code (changes stashed): fails there too. Screenshots of every fighter in `build/select/`.

## Results
After the `new_moves_test` fix: all 23 suites + online duel pass. Exe rebuilt; its icon verified by reading it back, game launches. Not hand-played.

## Unresolved Issues
- The artwork is a single 1672x941 image: slightly soft at 1080p, more at 1440p; panels can light and dim but not animate their effects separately.

## Recommended Next Steps
- Owner hand-play of select → setup (mouse, keyboard, controller).
- Higher-resolution or layered versions of the artwork if they become available (same file names, re-run the slicer).
