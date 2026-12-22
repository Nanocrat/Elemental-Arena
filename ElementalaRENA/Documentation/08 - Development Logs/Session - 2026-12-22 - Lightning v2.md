# Session - 2026-12-22 - Lightning v2

## Objective
Give Lightning the treatment Fire got: natural body, real clothes, moving cloth and hair, sculpted face. The owner picked the "storm runner" direction, then Sidewind hair and the Cool face, and asked for the face to be fixed from his right side. Decision: [[Decision Log]] D73. Design: `docs/superpowers/specs/2026-12-22-lightning-v2-design.md`.

## Changes Made
- `tools/blender/fighter_v2_kit.py` (new): parts shared by v2 fighters, taken out of `build_fire_v2.py`, which now uses it.
- `tools/blender/build_lightning_v2.py`, `lightning_hair_styles.py` (new); `fire_faces.py` takes `--fighter=lightning` (faces cool, sharp, charged).
- Sources `lightning_fighter_v2.blend`, `lightning_fighter_cool.blend`; models `prototypes/lightning_fighter_v2.glb`, `lightning_rival_v2.glb`; `player.tscn` and `ai_fighter.tscn` point at them.
- Face fix: shaded underside of the jaw and throat, two locks at the right temple, shorter lash, cheeks lit as one smooth surface.
- Four splash cutouts re-rendered. `splash_capture.gd` holds Lightning's pose at a fixed frame (like Fire's), since the tool no longer reached the bolt throw. `fighter_capture.gd` takes `--element=`.
- `cloth_physics_test.gd` checks Lightning's chains.

## Verification
- Fire's build and face come out unchanged after the refactor.
- Cloth points inside the body over all moves: 14.4 % (old model) to 0.8 %.
- Captures: all moves, eight head angles, rival, four colours, splash art.
- Twelve affected suites passed: [[Testing Strategy]]. Exe rebuilt. **Not hand-played**, online tests not re-run.

## Left as is
- To go back: point the two scenes at the `_proto` GLBs. The old splash art is in git.
- Previews in `build/lightning_v2/`.
