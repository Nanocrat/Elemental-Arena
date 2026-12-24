# Session - 2026-12-23 - Combat Overhaul

## Objective
Owner: redesign the gameplay from scratch, "absolutely unique, different dynamic abilities, different specialized animations", smooth, triple-A feel. Full creative freedom.

## Investigation
Fights had attacks and dodges but no answer in between, and several ability slots were stat buffs, plain heals or held guards. Read up on anticipation, impact frames and follow-through in fighting games, and on Baguazhang circle walking for Air.

## Changes Made
- **D88, the duel layer** for everyone: Catch & Return, Heavies, launcher, slam, Balance, Final Stroke, Chase, Stillness, Flow → [[Combat Architecture]].
- **D89, seven signature moves** with a second half → [[Elements]], [[Ability Architecture]].
- Hand-keyed clips for all of them: `duel_moves.py`, `signature_moves.py` → [[Animation Architecture]].
- HUD: Balance strokes, Flow strokes, prompts, move list, trials, seven icons → [[HUD and Menus]].
- Bots use all of it → [[AI Opponent]].

## Files Modified
New: `scripts/combat/duelist.gd`, `scripts/abilities/duel_*.gd`, `signature_definition.gd`, `executors/duel_strike*`, `return_shot*`, `signature*` and the seven moves, `scripts/vfx/duel_fx.gd`, `ground_stroke.gd`, `scripts/ui/duel_marks.gd`, `resources/duel/`, `resources/abilities/*_duel_*`, `tools/duel_capture/`, `duel_test`, `signature_test`.
Changed: `ability_controller.gd`, `damage_service.gd`, `ai_fighter_brain.gd`, `network_fighter_sync.gd`, `player_input.gd`, `basic_attack_combo_controller.gd`, HUD and training panels, element resources, tests of the replaced moves.

## Tests Performed
See [[Testing Strategy]] → 2026-12-23 (combat overhaul).

## Unresolved Issues
- Not hand-played. Damage, windows and cooldowns are first values; bots don't tell how they feel.
- Replaced moves are still on disk ([[Technical Debt]]).

## Recommended Next Steps
Play each fighter for a few rounds, then tune the catch window (0.26 s), Balance and the signature cooldowns.
