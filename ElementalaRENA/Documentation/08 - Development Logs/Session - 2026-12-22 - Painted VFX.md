# Session - 2026-12-22 - Painted VFX

## Objective
Replace every effect with 2D-looking ones that match the owner's references and the hitboxes (Fire and Shadow look approved, then the rollout to Water, Earth, Air, Lightning and Steel).

## Changes Made
- 29 baked sheets, paint / arc / brush / flood shaders, recipes for all seven elements ([[Painted VFX]]).
- `Vfx`, `FlipbookFx`, `VfxSpawner`, projectiles, statuses, movement effects, grass fire and the ability executors play recipes; new `StoneArt`.
- Ultimates: High Tide wave, flood and ice finale; Typhoon; Fault Line spires; the rest restaged.
- Fire leftovers: Kindle readable, painted burn marker, lower open vortex, effects thin out near the camera.
- Greatsword trail is curved and follows the blade in the same frame. The heavy hit's shock ring is a thin drawn ring.
- Damage, range and timing unchanged (ability data identical; executor changes are visual only).

## Tests Performed
See [[Testing Strategy]] → Latest run. Captures: `build/vfx_preview/final/`.

## Results
3v3 on the Grand Dojo, 1280x720, two 20 s runs each, before → after: all-Fire average 13.4 → 12.6 ms, worst frame 47-51 → 28-43 ms; mixed average 11.2 → 10.9 ms, worst 69-70 → 32-35 ms.

## Unresolved Issues
- Not hand-played. Verdant grass fire, the ice rail, double jumps and landings are covered by tests but were not looked at in captures.
- The old layered sheets (`assets/vfx/<element>/`, about 200 files) are unused and still in the exe; kept until the owner says to remove them.

## Recommended Next Steps
Owner playtest; then remove the old sheets.
