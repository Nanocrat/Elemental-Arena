# Session - 2026-12-23 - New Kits

## Objective
Owner: what was still "mostly the same as before" after the combat overhaul needs a change: abilities, animations, combat method, who is ranged or melee, movement. Polished.

## Changes Made
- **D90**: new abilities, ultimates, light strings, openers and dodge steps for all seven, one role each → [[Elements]].
- Moves are timelines of beats played by one executor → [[Ability Architecture]].
- Combos wear out; long jump and vault → [[Combat Architecture]].

## Problems Found and Fixed
- Random crash when a fight closed during a ground warning ([[Known Bugs]]).
- The Stormcage fence hit every frame; combos could kill in about 5 s; the new moves ignored map props and grass; shots burst on pillars they should fly past.

## Tests Performed
See [[Testing Strategy]] → 2026-12-23 (new kits).

## Unresolved Issues
- Not hand-played. Balance numbers come from bots.
- Replaced moves are still on disk ([[Technical Debt]]).
- Fighter models and maps were not part of this.

## Recommended Next Steps
Play each fighter, then tune damage and cooldowns. State before the change: `build/before_kits_rework.tgz`.
