# Session - 2026-12-23 - Combat Update

## Objective
Owner feedback after playing: mashing abilities stunlocks, air combat feels thin, launches are low, Fire's smoulder is hard to see, Oru's blows are hard to time, feet sink, the dodge mark is hard to find. Publish it as "Combat Update" with patch notes in the main menu.

## Changes Made
- **D93**: commit, link and fumble; shrinking holds; higher launches and chase dash; air strings; air ultimates; near freeze and answers; shared recovery cooldown; Paper Sun as a timing game → [[Combat Architecture]], [[Ability Architecture]].
- Combo counter, dodge under the reticle, glowing smoulder, update tag and patch notes → [[HUD and Menus]].
- Lessons: Oru flashes before he strikes, new idle, new goals, a joke for Earth → [[Match Flow]].

## Problems Found and Fixed
- Fire's ball was cut in half by the soft-edge and clear-view settings of its material.
- Feet: `FootPlacement` only watched the ball of the foot → [[Animation Architecture]].
- Oru's flash was timed on a value techniques don't have, so parrying at the flash missed. It now uses the first blow's own time.
- A technique whose blow ended the round went on without its data (script error in `TechniqueExecutor._hit`).

## Tests Performed
See [[Testing Strategy]] → 2026-12-23 (combat update).

## Unresolved Issues
- Not hand-played; balance from bots only.
- Master Oru still wears the Earth fighter's model.

## Recommended Next Steps
Play a few fights and lessons 2 and 3, then tune `LINK_MEMORY`, the commit lengths and Paper Sun's window. State before: `build/before_feedback2.tgz`.
