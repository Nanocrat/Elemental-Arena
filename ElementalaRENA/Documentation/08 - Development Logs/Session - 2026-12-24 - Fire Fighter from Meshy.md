# Session - 2026-12-24 - Fire Fighter from Meshy

## Objective
Rebuild the owner's Meshy Fire character in Blender as clean, separate low-poly parts ("the same character, not a new interpretation"), with working hands and hair that can move at runtime. **First a prototype for review; put in the game the same day (D96), see [[Session - 2026-12-24 - Shadow, New Faces and Storm Drummer]].**

## Changes Made
- `tools/blender/fire_meshy/` (new): `build.py` builds everything; `kit.py` (reference cameras, panels, plates), `stance.py` (game skeleton posed like the reference), `body.py`, `clothing.py`, `armor.py`, `hair.py`, `bind.py` (weights, bone chains, back to the T-pose), `poses.py`, `hair_check.gd`, `ref_cameras.json`.
- Output: `tools/blender/source/fire_fighter_meshy/Fire_Fighter.blend` (own folder: next to `fire_fighter.blend` it would overwrite it on Windows), review pictures in `review/`, and `assets/characters/heroes/prototypes/fire_meshy/Fire_Fighter.glb`.
- Method: the cameras of seven screenshots were solved, so outlines could be read off the pictures and put back in 3D. The model is built in the reference stance, then taken back to the T-pose with its own weights.
- 61 meshes, 13,432 triangles, 12 flat materials, no textures. Skeleton: the game's 65 bones plus 100 `cloth_*` bones (18 hair locks, 8 skirt chains, 3 cape chains), driven by the existing `ClothPhysics` with its existing tuning.

## Tests Performed
- Build checks: every mesh closed, facing outwards, no loose or zero-area geometry, at most 4 weights; posed model equals the modelled one to 0.001 mm. A rebuild in a clean background Blender gives an identical GLB.
- Silhouette overlap with the screenshots (1 = same): front .93, side .91, three-quarter .91 / .91, head close-ups .93 / .92, back of the head .87.
- Hands: open, fist, relaxed, pointing, half-curled, plus wrist bend and twist; body: guard, punch, kick, arms up (all stored as actions in the `.blend`).
- `hair_check.gd` in Godot 4.4: roots stay on the head, no stretching, hair swings in a head turn (9°), trails in a run (up to 49°), settles to its shape. Passed headless and in a window.
- `tools/fighter_capture` ran the model through every move on Stone Arena.
- Not run: the project's test suites (no game code changed). Not hand-played.

## Unresolved Issues
- Not an exact copy. Differences: cloth folds (scarf, shirt, trousers) are simpler; the crest and back hair locks have different facets; hair at the jaw is slightly wide and the scarf's back rim slightly narrow; hands a few pixels large.
- In the T-pose the legs are 1.3 cm longer than in the reference, so the soles stand on the ground.
- Hanging still, a corner of the hip panel can show through the cape: `ClothPhysics` has no collision between cloth pieces.

## Recommended Next Steps
None: face, rival colours, joined meshes and the swap are done.
