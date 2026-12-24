# Session - 2026-12-20 - Greatsword Flow

## Objective
The owner: Steel "isn't even holding the sword properly", and the greatsword autos should flow like Monster Hunter World's greatsword (no charging). Mid-session they clarified that the main problem is the sword's angle: "it doesn't follow the animation at all… it's very stiff". Decision: [[Decision Log]] D63.

## Investigation
- Measured Steel's fists through every greatsword clip with a temporary probe scene:
  - The sword was aimed along the line between both hands. After retargeting, the hands drift 0.09-0.30 m apart and twist relative to each other.
  - So the blade direction (in hand space) wandered by up to ~90° and didn't turn with the wrists. That's the stiff, disconnected look.
- The sword followed the **hidden animation source skeleton** (`find_children("Skeleton3D")[0]`), whose hands sit ~7 cm away from the visible model's hands.
- In the raw Mixamo X Bot data, the left hand also slides along the hilt (up to 45° spread), so no two-hand line is reliable. The right wrist's rotation is stable: per-clip mean hilt directions agree within ~10°.
- The pack's 107-frame "great sword slash" (an unused download) is one continuous take: three strikes, then a return to guard. Tip speed peaks at frames 26 / 53 / 80, with calm points at frames 36 and 62.
  - The three strikes: an overhead diagonal, a low horizontal sweep, a rising diagonal.
  - The hips travel 3.17 m over the take. The retarget strips that travel, so the feet would slide.
- The melee step-in stepped toward any `aim.hit_node`, including a pillar hit by the camera ray (8 m/s lunge at walls). This is a pre-existing bug and affects Shadow too.

## Changes Made
- **Grip** (`steel_greatsword.gd`): the sword is rigid in the visible model's right fist. It uses `GRIP_FIST` (-0.03, 0.10, 0), `GRIP_AXIS` (0.59, -0.12, 0.79) measured in GS_Idle / GS_Run, with the right fist 0.06 m up the grip by the guard, and the edge facing the fingers.
  - The two-hand blending (`TWO_HANDS`, `_bone_l`) is removed.
  - The skeleton comes from the new `PlayerAnimationController.get_model_skeleton()`.
- **Blade trail** (`steel_greatsword.gd`): a ribbon between 0.45 m and 1.6 m up the blade, kept for 0.14 s.
  - It only draws while the tip moves faster than 24 m/s (full at 38). Strikes run 35-50 m/s and wind-ups stay under 25, so only the blows leave a trail.
  - New `MeleeAttackDefinition.EffectStyle.WEAPON` skips the generic arc, which used to appear on the click before the wind-up.
- **Swings**: `retarget_mixamo.py` bakes `GS_Combo1/2/3` from `gs_combo.fbx` (frames 4-44 / 36-70 / 62-107). Each clip runs 8 frames past the next hit's start.
  - Speeds 1.35 / 1.2 / 1.15; impact 0.77 / 0.57 / 0.58 clip-seconds.
  - Combo durations 0.79 / 0.72 / 1.3 = exactly the next hit's start frame. A chained hit crossfades from the identical pose before the full-body fade-out begins.
  - Damage unchanged.
- **Footwork**: new `MeleeAttackDefinition.swing_travel` (0.8 / 1.05 / 1.3 m, measured from the take) and `CharacterMovement.carry()`. The carry adds that velocity over `self_slow_seconds`; knockback cancels it.
  - It stops at the swing's stop distance from the enemy, after the step-in's share.
- **Step-in**: only toward a `CharacterMovement` (an enemy), never whatever the aim ray hit. Heavy swings (`swing_travel` > 0) stop at half their reach instead of 1.5 m, so the greatsword isn't swung from inside the enemy.

## Files Modified
`scripts/vfx/steel_greatsword.gd`, `scripts/actors/player_animation_controller.gd`, `scripts/actors/character_movement.gd`, `scripts/abilities/melee_ability_executor.gd`, `scripts/abilities/melee_attack_definition.gd`, `resources/abilities/steel_basic_attack_1..3.tres`, `resources/abilities/steel/steel_basic_combo.tres`, `tools/blender/retarget_mixamo.py`, `assets/animations/mixamo/combat_moves.glb`, `scripts/tests/steel_test.gd`.

## Tests Performed
- In-game captures at fixed 60 fps (temporary scenes, deleted):
  - `build/greatsword_preview/grip_fix_combo.png` (whiffed combo, with the carry);
  - `grip_fix_vs_rival.png` (against a rival).
- Hits land at 0.55 / 1.25 / 2.02 s when chained. The carry totals 3.09 m against the take's 3.15 m.
- `steel_test` has a new `_test_greatsword_flow`: the sword is in the visible right fist, there's no generic arc, and a whiff carries him 0.5-1.2 m.
- The full suite run and the online test are recorded in Results.

## Results
- All 25 suites pass, and so does the online duel test. The one exception is `steel_test`'s ride-down slam check, the known flaky test in [[Known Bugs]] (it predates this change).
- The new greatsword checks pass: the sword sits 0.13 m from the visible wrist, and a whiff carries him 0.78 m.
- Exe rebuilt (`build/ElementalArena`).

## Unresolved Issues
- Not hand-played. Foot planting was judged from stills only.
- `GS_SlashQuick` / `GS_Attack` / `GS_SlashWide` / `GS_SlashStep` / `GS_HighSpin` are still baked into `combat_moves.glb`, unused.

## Polish pass: matching Mixamo's previews
The owner: "way better… polish it completely… make it match PERFECTLY", using how the sword looks on Mixamo.

- **Reference:** Mixamo's thumbnails render the pack with a greatsword prop.
  - The combo take is "Great Sword Combo Slash" (thumbnail `motions/122350901/animated.gif`, 35 frames, 0.1 s apart).
  - The GIF was downloaded to the scratchpad for comparison only. It is not in the repo.
  - GIF frame i ≈ source frame 3i + 4. Steel was rendered at the same moments from a camera matched to the thumbnail, and compared side by side.
- **The axis was wrong:** the first grip axis came from Steel's retargeted fists, and was 72° off.
  - Now `GRIP_AXIS` = the X Bot's left-to-right fist line in its own hand frame, averaged over all eight greatsword clips. The clips agree within ~8°; the stance within 2-4°.
  - It was carried into Steel's hand frame by fitting the constant rotation between the X Bot's and Steel's hand rotations, frame by frame over the combo and the idle (residual 0.3°).
  - New axis (-0.193, 0.657, 0.729), was (0.59, -0.12, 0.79). The blade now matches the thumbnails through the stance, backswing, sweep and rising slash.
  - Only frames where the blade points straight at the camera are ambiguous in 2D.
- **Aiming between both fists frame by frame was also tried:** it differs from the rigid grip by only a few degrees, so the rigid grip stays.
- **Left hand:** after retargeting, Steel's left fist sat 15-18 cm off the hilt.
  - New `GreatswordGripIK` (`scripts/vfx/greatsword_grip_ik.gd`), a `SkeletonModifier3D` on the model skeleton. It runs two-bone IK on the left arm, in the clip's own elbow plane, and keeps the hand's animated rotation.
  - The fist lands on the blade axis, clamped to the grip (-0.12 to -0.035 m), keeping the clip's slide.
  - Measured: 0 mm off the axis in nearly every frame, 3.8 cm worst case at the full reach of hit 1.
  - It fades in with the draw glide and out over the first 0.25 s of the sheath.
- **Tool gotchas (for next time):**
  - Freeze the AnimationPlayer (`speed_scale = 0`) when seeking for captures, or every sample lands 1.5-2 frames late.
  - `SkeletonModifier3D` results are only visible inside `skeleton_updated`, and are restored afterwards.
- `steel_test` checks that the left-hand grip is on while drawn and off once sheathed.
- Tests after the polish:
  - all suites pass, except the known flaky ride-down slam (`steel_test`) and Typhoon's air check (`ultimate_test`, passed on rerun);
  - the online duel passes.
- Exe rebuilt. Comparison images: `build/greatsword_preview/mixamo_match.png` (Mixamo left, Steel right) and `grip_closeups.png`.

## Recommended Next Steps
- Owner playtest of the grip and the combo rhythm.
