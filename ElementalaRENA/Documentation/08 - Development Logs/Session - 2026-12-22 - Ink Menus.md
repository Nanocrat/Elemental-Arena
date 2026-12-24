# Session - 2026-12-22 - Ink Menus

## Objective
Continue the UI overhaul begun with [[Session - 2026-12-22 - Ink HUD]]: bring every menu into the "Stillness" look (D77) with smooth motion, and refine the HUD (D85).

## Changes Made
- One painted scroll behind all menus; new ink controls, screens, results and pause (table in [[HUD and Menus]]).
- Loading: brush strokes cover and clear the screen, the map is painted as it loads. The black HUD fades are gone.
- New for the player: "Play again", "Change fighter" / "Change map" after a match, moves always shown on the pause screen, "Unstick me" one press closer, press to copy the lobby address, trials struck through when done.
- HUD: overhead bars are brush strokes with a trail, bars jolt when hit and breathe when health is low.
- Headless runs no longer write to the player's win record.

## Files Modified
`scripts/ui/` (new: `ink_landscape`, `ink_screen`, `ink_motion`, `seal_button`, `ink_picker`, `ink_toggle`, `ink_slider`, `ink_enso`, `ink_picture`, `ink_wipe`, `pause_screen`, `results_screen`; most menu files rewritten), `scripts/arena/shared/arena_match.gd`, `scripts/game/match_settings.gd`, `shaders/ink_*.gdshader`, `scenes/ui/main_menu.tscn`, `tools/menu_capture` (new), `tools/loading_capture`, four test scripts.

## Tests Performed
See [[Testing Strategy]], Latest run. Looks checked in screenshots (`build/menus/`, `build/loading/`).

## Unresolved Issues
- Not hand-played, and not tried on a controller. Motion was judged from stills.
- Opening the router's port from the new lobby was not tried on a real router.

## Recommended Next Steps
Owner hand-play; then delete the leftovers listed in [[Technical Debt]].
