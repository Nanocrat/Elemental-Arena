# Session - 2026-12-13 - Mixamo Wall Moves

## Objective
Owner: add wall-jump animations from Mixamo and find a better wall run (the old one "looks a bit off").

## Investigation
- Wall jumps (leaving a wall run, and the wall kick off any wall) all played UAL2 `NinjaJump_Start`; the wall run used the uisco loops (`wall_run.glb`).
- Mixamo search ("wall", "parkour", "wall run"): no long side wall-run loop. Candidates: Wall Run (To Jump Pose), Diagonal Wall Run, Jump From Wall, Run To Flip. Downloaded (FBX, without skin, 30 fps) to `Downloads/mixamo_wall/` (not in the repo, like the other Mixamo sources).
- Preview `references/previews/wall_moves_candidates.png` (candidates retargeted onto the mannequin); owner approved the picks ([[Decision Log]] D52).
- Note: a first preview of the old wall run looked frozen; that was a Blender 4.4+ action-slot issue in the preview script (fixed by assigning `action_slot`), not the clip.

## Changes Made
- `tools/blender/retarget_mixamo.py`: wall clips WallRun_L/R (Diagonal Wall Run, frames 7-23, one stride), WallJump_L/R (Wall Run, frames 19-29), WallKick (Jump From Wall, frames 7-39); new per-clip options `mirror` (opposite-side bones, rotations reflected across the side plane) and `turn` (face the clip the other way). Rebuilt `assets/animations/mixamo/combat_moves.glb`; sides checked numerically (feet toward the wall) and by renders (`references/previews/wall_moves_baked.png`).
- `CharacterMovement`: `last_wall_jump_from_run`, `last_wall_jump_normal` set by `_perform_wall_jump`.
- `PlayerAnimationController`: Mixamo wall-run loop per wall side (falls back to "wallrun", then Jog_Fwd); Wall_Jump node clip picked per jump (WallJump_L/R or WallKick, else NinjaJump_Start); back-to-back wall jumps restart the clip; `WallRun_*` clips loop.

## Files Modified
`tools/blender/retarget_mixamo.py`, `assets/animations/mixamo/combat_moves.glb`, `scripts/actors/character_movement.gd`, `scripts/actors/player_animation_controller.gd`, `scripts/tests/movement_rework_test.gd`, docs.

## Tests Performed
`movement_rework_test` new phase: a real wall run plays WallRun_L, jumping off plays WallJump_L, a kick at a wall in front plays WallKick. Full suites + online: see [[Testing Strategy]]. In-game capture `build/wall_moves/ingame_wall_moves.png`.

## Results
Clips play in game for the right side and move type.

## Follow-up fix (owner hand-test: direct wall kick looked broken)
- Cause 1: "Jump From Wall" spins the body ~150 degrees (measured hip yaw f13-f39); with the game already turning the fighter away, the model first faced the wall, then spun.
- Cause 2: the facing snapped back toward the wall within ~3 frames because the stick still pointed at it.
- Fix: new retarget option `unspin` (hips kept facing forward every frame) for WallKick instead of `turn`; `_try_wall_kick` now holds the away-facing via `face_direction` for `wall_kick_facing_seconds` (0.5 s). Verified by a close in-game capture (yaw held at 180 for the push-off) and `movement_rework_test`.

## Unresolved Issues
- Not hand-played. Wall-run clip speed is not matched to `wall_run_speed` (8 m/s); the loop is one stride from a short clip, so the seam may show.
- Run To Flip (backflip off a wall) is downloaded but unused; it would need the wall kick's turn-away delayed.

## Recommended Next Steps
Hand-play wall runs and kicks; tune the wall-run playback speed if the feet slide.
