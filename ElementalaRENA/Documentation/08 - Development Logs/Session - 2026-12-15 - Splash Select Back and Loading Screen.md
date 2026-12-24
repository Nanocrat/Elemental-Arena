# Session - 2026-12-15 - Splash Select Back and Loading Screen

## Objective
1. Owner: go back to the 2D splash element select (Layout A, with the adjusted poses) instead of the six-panel artwork screen.
2. Owner: loading screens instead of the grey screens seen when loading in or rematching.

## Investigation
- Layout A (2026-12-13) was never committed: it was replaced by the panel select the same day. Rebuilt it from that session's transcript (the `splash_art.gd` / `splash_ink.gdshader` writes and the recorded patch scripts) on top of the pre-panel `element_select_screen.gd` (32be8b0). The approved cutouts were still in that session's mock-up folder; reused as-is with the 24 px clear border.
- Grey screens: `change_scene_to_file` / `reload_current_scene` load on the main thread; between the old scene going away and the new one drawing, the engine shows its default grey clear colour, and the new scene's first frames hitch (shader compiles). Call sites: `MainMenu._start_match`, `ArenaMatch._reload_arena` (rounds + rematch) and `_go_to_main_menu`, `NetworkManager._begin_match`, `_do_rematch`, `_end_match`.

## Changes Made
- Element select: `SplashArt` + ink shader + portrait cards restored; `MainMenu` re-connects `stage_clicked` (click the fighter → cast move/sound). Panel select removed (`shaders/select_panel.gdshader`, `assets/ui/select_panels/`, `tools/slice_select_panels.py`). `menu_flow_test` back to the splash checks. Decision D54.
- `LoadingScreen` autoload (`scripts/ui/loading_screen.gd`): threaded load, splash-style screen with the player's fighter, map card, mode/round, hint, progress bar; minimum 0.9 s (match) / 0.45 s (reload, menu); 4 settle frames; fade out. All six call sites use it. Dark `default_clear_color` and boot splash background. Decision D55.
- New `loading_screen_test` (real scene changes) and `tools/loading_capture` (screenshots).

## Files Modified
`scripts/ui/element_select_screen.gd`, `scripts/ui/main_menu.gd`, `scripts/arena/shared/arena_match.gd`, `scripts/net/network_manager.gd`, `scripts/tests/menu_flow_test.gd`, `project.godot`; new: `scripts/ui/splash_art.gd`, `shaders/splash_ink.gdshader`, `assets/ui/splash/*.png`, `scripts/ui/loading_screen.gd`, `scripts/tests/loading_screen_test.gd`, `scenes/tests/loading_screen_test.tscn`, `tools/loading_capture/`; removed: panel select files above. Vault: HUD and Menus, Match Flow, Current State, Decision Log, Testing Strategy.

## Tests Performed
`menu_flow_test`, `match_flow_test`, `loading_screen_test`, then all 24 suites + online test (see [[Testing Strategy]] latest run). Screenshots `build/select/`, `build/loading/`.

## Results
See [[Testing Strategy]] latest run. Not hand-played.

## Unresolved Issues
- Splash art is still in-engine renders (slightly soft at 1080p); `tools/splash_capture` was not restored.
- Round reloads now take at least 0.45 s longer (by design, so the screen doesn't flash).

## Recommended Next Steps
- Owner hand-play: start a match, play rounds, rematch, return to menu, and an online match.
