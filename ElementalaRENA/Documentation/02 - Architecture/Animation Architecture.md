# Animation Architecture

`scripts/actors/player_animation_controller.gd` (VisualRig):
- Instantiates the element's model from `element_models` (hero GLBs on Player, rival GLBs on AI), swaps on `loadout_changed`, applies `ToonStyle`.
- Plays clips from an animation source rig (Universal Animation Library + "bend" library) retargeted onto the model at runtime.
- AnimationTree: locomotion state machine (Ground blend + cadence, Roll, Launched, Shoved…), `Action` (upper body) and `FullAction` one-shots.
- Clip tables: `DODGE_CLIPS`, `AIR_DODGE_CLIPS`, `HIT_CLIPS` (directional), `LOOPED_BENDING_CLIPS`, `UAL2_EXTRA_CLIPS`. Abilities name their clip/speed/full-body flag in their definition.
- Adds `HeatAura` (Fire) and status indicators.

Sources: `assets/animations/` — UAL1, UAL2, `bending/` (built by `tools/blender/build_bending_anims.py`), `Wall_Parkour/` (preview scenes only), `wall_run/wall_run.glb` (library "wallrun", WallRun_L/R on the Wall_Run state), `mixamo/combat_moves.glb` (library "mixamo": FrontFlip, RoundhouseKick, HurricaneKick, SpinBackKick, Jab, Cross, Hook, Uppercut; built by `tools/blender/retarget_mixamo.py` from Mixamo FBXs, which are not in the repo).
Owner priority: animation quality ([[Owner Preferences]]). Workflows: [[Bending Animations]], [[Hero Models]].
Verification: indirect (suites exercise states); visuals checked by screenshots.
