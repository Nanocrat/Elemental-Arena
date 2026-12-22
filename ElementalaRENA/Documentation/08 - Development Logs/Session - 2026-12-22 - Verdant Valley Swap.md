# Session - 2026-12-22 - Verdant Valley Swap

## Objective
Stage 6: the new valley replaces the old one (owner: "Replace it"). Decision D75.

## Changes Made
- Map 0 is `duel_verdant_art.tscn` offline and `verdant_art_environment.tscn` online; new map card `map_0.png`.
- Main menu and the Air, Lightning and Shadow stages restaged in the new valley; castle brazier lights removed. `VerdantValleyBuilder.stand_still()` turns floods off and holds the sun there.
- `ValleyWildlife` survives leaving and re-entering the tree (menu stages): no awaits, loops restart.
- `ArenaBuilder._bake_navigation` does nothing when the map already left the tree.
- Valley glow set to the shared rule (no whole-scene bloom, intensity 0.6).
- Tests: `modes_test` checks free-for-all, 3 vs 3 and shrine starts in the valley; `menu_flow_test` checks the quiet valley; `verdant_online_test` now plays the real map 0; `vfx_kit_test` checks the new valley's glow.

## Tests Performed
On a frozen copy of the project: all 35 suites pass (six at a time; `valley_test` and `responsiveness_test` alone), online duel, `verdant_online_test`, `online_multi_test` teams 4, ffa 3, ffa 4, draft 2, koth 2 pass. The exe was built from that same copy and starts in the menu and in the valley. Menu and the three stages checked in screenshots.

## Results
- The first full run was thrown away: another session was changing the effects while it ran, and its effect pool crashed the game on exit (that session fixed it the same morning). The run above used a frozen copy of the project.

## Unresolved Issues
- Not hand-played; sounds not listened to. Costs about 5-7 ms more GPU time than the old valley at 2558x1438 ([[Technical Debt]]).
- Old valley files are unused; removal needs the owner's yes.

## Recommended Next Steps
Owner plays the map, then the Cinder Caldera rework starts with a design and layout preview.
