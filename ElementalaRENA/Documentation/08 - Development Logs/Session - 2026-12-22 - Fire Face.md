# Session - 2026-12-22 - Fire Face

## Objective
The owner found Fire's face too cartoony. After a realistic full remake they kept the current Fire and asked for five face options, then clarified: a proper sculpted head in the current style, nothing hyperrealistic. They picked "Hothead" and asked for a jaw and slightly detailed ears. Decision: [[Decision Log]] D70.

## Changes Made
- `tools/blender/fire_faces.py`: five faces on the Fire v2 body; Hothead has a jaw outline, a tuck under the jaw and drawn ear folds.
- `source/fire_fighter_hothead.blend`, `prototypes/fire_fighter_hothead.glb`, `prototypes/fire_rival_hothead.glb`; `player.tscn`, `ai_fighter.tscn` and `cloth_physics_test.gd` point at them.
- `fire.tres`: brows of the blond colour set darkened. Fire's four splash cutouts re-rendered.

## Verification
- Captures in Stone Arena: close-ups, all moves, rival, three alternate colours; new splash art viewed.
- Ten affected suites passed: [[Testing Strategy]]. Exe rebuilt. **Not hand-played**, online tests not re-run.

## Left as is
- **Fire v3** (realistic martial artist: `build_fire_v3.py`, `fire_v3/`, `source/fire_fighter_v3.blend`, `source/textures/fire_v3/`) is not in the game. `fire_faces.py` needs `fire_v3/body.py`; the rest is only kept as a reference.
- To go back to the old face: point the two scenes at the `_v2` GLBs.
