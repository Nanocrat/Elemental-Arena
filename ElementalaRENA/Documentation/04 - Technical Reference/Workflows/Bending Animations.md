# Bending Animations
Built by `tools/blender/build_bending_anims.py` into `assets/animations/bending/` (clips prefixed `bend/`). Referenced by the tables in `player_animation_controller.gd` (`DODGE_CLIPS`, `AIR_DODGE_CLIPS`, `HIT_CLIPS`, `LOOPED_BENDING_CLIPS`) and by abilities' `animation` field. See [[Animation Architecture]].

## How a clip is made (D67)
- Poses are keyed in the script; the bake (60 fps) interpolates them, runs a damped spring per body part (hands trail the body) and plants the feet with leg IK. Clips that leave the ground are listed in `UNPLANTED`, loops in `LOOPED`. `BEND_ONLY="clip1 clip2"` in the environment bakes only those, for quick tries (never ship that file). Whole-body strikes use `drive()` for legs and hips, then `fist_at_hip()` / `balance()` for the other arm, and are listed in `PIVOT`.
- Give strikes a stance (`lunge`) and a recovery back to `guard`; frozen poses and locked legs read as stiff.
- Keep the elbow in front of its own shoulder in crossing wind-ups; with the elbow across too, the arm cuts through the chest.

## Rebuild
```bash
blender -b --factory-startup --python tools/blender/build_bending_anims.py -- "assets/animations/Universal Animation Library[Standard]/Unreal-Godot/UAL1_Standard.glb" assets/animations/bending/bending_moves.glb   # about 1 min
"$GV" --headless --path . --import
```

## Check
`bash tools/anim_audit/audit.sh "$GV" <out folder>` (all fighters in parallel, about 40 s). POP = a joint jumps for one frame, SNAP = slow to fast in one frame, SINK = foot under the floor, ARM = hand or forearm inside the torso. Fast strikes and running feet always score some SNAP, so compare with Steel instead of aiming for 0; SINK must be 0.
Frame sheets need a window: run `tools/anim_audit/anim_audit.tscn` without `--headless`, with `-- --only=water --case=combo --shots=<absolute folder> --every=4 --until=120`.
