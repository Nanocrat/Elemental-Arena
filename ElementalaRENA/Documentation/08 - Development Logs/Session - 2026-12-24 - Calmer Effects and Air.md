# Session - 2026-12-24 - Calmer Effects and Air

## Objective
Owner: effects are "too noisy at times", hard to see and react; keep the brush strokes but tone them down; rework Air's effects, which look out of place.

## Investigation
Captured every ability of every element through the player's camera, and both fighters striking at once (new `--mode=clash`). Causes: a landed blow drew its element burst twice under a white star up to 6.7 m wide; limb strokes up to 1 m wide passed the lens; ultimates tinted most of the screen; hottest colours burned to white. Air was the only element drawn in hairlines.

## Changes Made
- Rules and dials → [[Painted VFX]] ("One hit, one picture"), decision D98.
- Air: new sheets `gust`, `wind_band`, `wind_orb`, new palette, fewer layers per recipe.
- Fire's charge balls are orange instead of white; the full one opens round its fighter. Water's ice pane opens for the player behind it.
- Capture tool: low graphics by default, `--foe`, `--mode=clash`.

## Files Modified
`tools/vfx/` (recipes, `bake_sheets.py`, `preview_sheets.py`), `resources/vfx/` (rebuilt), `assets/vfx/paint/` (three sheets), `shaders/vfx/` (`vfx_brush`, `vfx_arc`, `ultimate_screen`), `scripts/vfx/` (`ink_trail`, `hit_fx`, `steel_greatsword`, `technique_props`), `scripts/combat/` (`game_feel`, `damage_service`), `tools/vfx_capture/vfx_capture.gd`.

## Tests Performed
Two at a time: `vfx_kit`, `vfx_fire`, `feel` (new checks: one picture per blow, hazards still burst, strokes stay short), `accessibility`, `lightning`, `shadow`, `steel`, `air_basic_attack`, `water_melee_combo`, `elemental_abilities`, `new_moves`, `ultimate`, `duel`, `guard_passive` (guard), `signature` (air, water, fire, earth), `air_combat` (air), `kit_test` for all seven, online duel. All pass. `feel_test` failed its known flaky ground mark once and passed three times; the online duel fell out of step once while another session ran suites, then passed. Other suites not run (maps, menus, AI: untouched). Before and after: `build/vfx_preview/calm/before_after.png`.

## Unresolved Issues
- Not hand-played. Captured on Stone Arena only.
- The ultimate's name banner (HUD) still crosses the fight for about a second.
