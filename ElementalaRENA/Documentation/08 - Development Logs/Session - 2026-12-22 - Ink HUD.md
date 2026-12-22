# Session - 2026-12-22 - Ink HUD

## Objective
First stage of the UI overhaul "Stillness" (D77): the fight HUD in ink and brush strokes.

## Investigation
- Three directions were mocked up; the owner picked Stillness, one fighter per element, seals with characters.
- After the first in-game pictures the owner asked for quieter alerts, a brushier font (option D) and animations for the ultimate, the K.O. and the intro.

## Changes Made
See [[HUD and Menus]], "The ink HUD". New: warnings for charge moves out of view, "Ultimate ready" on enemies, arrows to allies out of view.

## Files Modified
- New: `scripts/ui/ink_*.gd`, `scripts/ui/edge_markers.gd`, `shaders/ink_*`, `scripts/tests/hud_test.gd`, `assets/ui/fonts/` (three fonts with licences).
- Rewritten: `match_hud.gd`, `squad_plates.gd`, `versus_banner.gd`; restyled: `overhead_bars.gd`, `name_tags.gd`, `hill_zone.gd` (`HillMeter`), messages in `arena_match.gd`.
- `AbilityExecutor.is_charging`, `AbilityController.get_charging_ability`; `online_duel_test.gd`; `tools/hud_capture`.

## Tests Performed
See the entry for D77 in [[Testing Strategy]].

## Unresolved Issues
- Menus, lobby, element select and results still have the old look.
- The capital S of Protest Revolution has the shape of its small s, so "Steel" and "Shadow" look lowercase. That is the font's design.

## Recommended Next Steps
The menus in the same style, starting with the element select.
