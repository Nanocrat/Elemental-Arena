# Session - 2026-12-24 - Timing Sounds and Feet

## Objective
Owner feedback on version 4: Oru's feet still sink, the "Now!" text in the dodge lesson is clutter and should be a sound (also for parries and Fire's C), and the lesson text is hard to understand.

## Changes Made
- **D94** timing sounds → [[Audio]].
- Feet from the real shoe mesh, on the drawn steps → [[Animation Architecture]].
- All six lessons rewritten in plain words, fewer lines and repeats → [[Match Flow]].

## Problems Found and Fixed
- Oru was knocked onto the dais stairs, where the hidden slope lies inside the drawn steps.
- "Slam down" failed when holding the attack late in a single jump; the lesson now asks for a double jump first.
- `PlatesPassive` kept freed stones when a map left the tree and came back (script errors).

## Tests Performed
See [[Testing Strategy]].

## Unresolved Issues
- Not hand-played; nobody has listened to the new sounds in a fight yet.
- Feet can still sink on stairs without a `GB_Stair*` block (Colosseum seats, castle).
- Another session changed the light attacks (knockback, hitstun) at the same time; both sets are uncommitted.
