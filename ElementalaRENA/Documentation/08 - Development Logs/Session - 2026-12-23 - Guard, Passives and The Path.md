# Session - 2026-12-23 - Guard, Passives and The Path

## Objective
Owner: new passives, a block and a parry that reflects, a proper training plan with cutscenes and dialogue, hits that feel satisfying, and cooldowns that looked bugged.

## Changes Made
- **D91**: guard and reflecting parry on one key, seven new passives, `HitFeel` → [[Combat Architecture]], [[Elements]].
- **D92**: The Path, six lessons with Master Oru → [[Match Flow]].
- Ability slots show uses left and when a press spends Flow → [[HUD and Menus]].

## Problems Found and Fixed
- Cooldowns were not broken: Flow silently cast abilities on cooldown, and three abilities have two uses. Neither showed.
- Heavies and lights swung past an enemy right in front when the crosshair's spot lay to the side ([[Known Bugs]]).
- Burn ticks made the victim flash white and flinch like a real blow.

## Tests Performed
See [[Testing Strategy]] → 2026-12-23 (guard, passives, feel, lessons).

## Unresolved Issues
- Not hand-played; balance from bots only (12 fights per fighter: wins between 25 and 75 %).
- Master Oru has no voice and no model of his own.

## Recommended Next Steps
Play lessons 1 to 3 and a few fights, then tune weight and parry timing. State before: `build/before_guard_passives.tgz`.
