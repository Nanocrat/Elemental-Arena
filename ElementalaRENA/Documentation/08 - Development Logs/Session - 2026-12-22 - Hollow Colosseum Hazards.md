# Session - 2026-12-22 - Hollow Colosseum Hazards

**Goal:** second [[Stone Arena]] rework, stage 4: falling braziers and element reactions. The owner approved the look first.

## Done
- `ColosseumBrazier`, `ColosseumElements`, `ColosseumFloor.raise_near`; each brazier now has its own fire (`ColosseumArt.make_fire`), so it can fall, go out and be relit.
- Numbers and rules: [[Stone Arena]], "Hazards and interactions" and "How it is built".
- Steel could not hit a bowl with any move, so a Sword Throw aimed at one counts.

## Verified
- `colosseum_test --art`: ground, floor, paths, braziers, elements pass; every element knocks a brazier down with a real cast from the floor. Braziers and elements pass on the plain look too. `training_test` passes.
- `colosseum_online_test` (new, host + client): both see the same falls, coals, raised block and floor change; the host's hit hurts the client's fighter.
- `verdant_hazards_test --part=elements` passes.
- Screenshots `build/stone_arena/rework/hazards/`, sheet `hazards_preview.png`; GPU 6.2-8.4 ms in those shots.

## Not done
- Not hand-played; damage and timing are first guesses. Chain and gong are stand-in sounds. Full suites and exe wait for stage 6.

**Next:** owner's approval, then stage 5 (life, light, sound).
