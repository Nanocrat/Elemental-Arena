# Session - 2026-12-22 - Lightning v2

## Objective
Give Lightning the treatment Fire got: natural body, real clothes, moving cloth and hair, sculpted face. The owner picked the "storm runner" direction, then Sidewind hair and the Cool face, and asked for the face to be fixed from his right side. Decision: [[Decision Log]] D73. Design: `Documentation/10 - Plans and Specs/specs/2026-12-22-lightning-v2-design.md`.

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

## Later: 2026-12-24, splash pose and cloth texture
- Five pale triangles in `source/textures/lightning_cloth_facets.png` landed on his knee and gauntlet as lavender patches; painted out. Both v2 GLBs re-exported from `lightning_fighter_cool.blend` (geometry, rig and materials unchanged).
- New splash pose in `tools/splash_capture`: the torn shoulder was a trailing elbow bent backwards (it wrings the upper arm), not the rig. New pose keys `no_glint` and `ripple`.
- Cutouts and painted ink are in `build/splash/new_poses/ready/`, with the other fighters' new poses; that set is **not in the game yet**. The ones before are in `build/splash/before_lightning_fix/ready/`.
- Second pass (owner: neck and right arm look wrong): the striking elbow folded downwards, which rolled the pauldron under the arm, and the chest hid the shoulder behind the neck. It now bends level and the chest turns with the strike. Bare skin round the foot of the collar is shirt now (`build_lightning_v2.py`, both v2 `.blend` files, both GLBs).
- The twelve affected suites pass (`living_body_test` needs `--fixed-fps 60`). Exe not rebuilt.
- Open: Earth's splash render now shows a brown boulder behind his shoulder; cause not traced.
