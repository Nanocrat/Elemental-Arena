# Animation Architecture

`scripts/actors/player_animation_controller.gd` (VisualRig):
- Instantiates the element's model from `element_models` (hero GLBs on Player, rival GLBs on AI), swaps on `loadout_changed`, applies `ToonStyle`.
- Plays clips from an animation source rig (Universal Animation Library + "bend" library) retargeted onto the model at runtime.
- AnimationTree: locomotion state machine (Ground blend + cadence, Roll, Launched, Shoved…), `Action` (upper body) and `FullAction` one-shots.
- Clip tables: `DODGE_CLIPS`, `AIR_DODGE_CLIPS`, `HIT_CLIPS` (directional), `LOOPED_BENDING_CLIPS`, `UAL2_EXTRA_CLIPS`. Abilities name their clip/speed/full-body flag in their definition.
- Adds `HeatAura` (Fire) and status indicators.

Sources: `assets/animations/` — UAL1, UAL2, `bending/` (built by `tools/blender/build_bending_anims.py`), `Wall_Parkour/` (preview scenes only), `wall_run/wall_run.glb` (library "wallrun", WallRun_L/R; fallback only since D52), `mixamo/combat_moves.glb` (library "mixamo": FrontFlip, RoundhouseKick, HurricaneKick, SpinBackKick, Jab, Cross, Hook, Uppercut, plus idles, double jumps and the D52 wall moves WallRun_L/R (looped, Wall_Run state), WallJump_L/R (leaving a wall run, by wall side) the D61 greatsword clips GS_SlashQuick / GS_Attack / GS_SlashWide (Steel's autos) plus unused GS_SlashStep / GS_HighSpin, and WallKick (Wall_Jump state; `CharacterMovement.last_wall_jump_from_run` / `last_wall_jump_normal` pick the clip); built by `tools/blender/retarget_mixamo.py` from Mixamo FBXs, which are not in the repo).
Owner priority: animation quality ([[Owner Preferences]]). Workflows: [[Bending Animations]], [[Hero Models]].
Verification: indirect (suites exercise states); visuals checked by screenshots.
