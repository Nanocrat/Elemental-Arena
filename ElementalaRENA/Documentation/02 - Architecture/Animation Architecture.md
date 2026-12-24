# Animation Architecture

`scripts/actors/player_animation_controller.gd` (VisualRig):
- Instantiates the element's model from `element_models` (hero GLBs on Player, rival GLBs on AI), swaps on `loadout_changed`, applies `ToonStyle`.
- Plays clips from an animation source rig (Universal Animation Library + "bend" library) retargeted onto the model at runtime.
- AnimationTree: locomotion state machine (Ground blend + cadence, Roll, Launched, Shoved…), `Action` (upper body) and `FullAction` one-shots.
- **Smoothing (D67):** `PoseSmoother` (`scripts/actors/pose_smoother.gd`), a skeleton modifier on the source rig that runs before the retarget. Clips and states cut (0 s crossfade); the smoother keeps the shown pose moving at its own speed and eases the difference away (halflife 0.04-0.065 s). It also lifts the hips when a foot would sink into the floor while grounded.
  - Change locomotion state through `_go(state)`, never `_playback.travel()` directly: `_go` asks the smoother for the blend. `play_action` does the same.
  - D71: `_cut_ending_actions` cuts an attack as soon as it starts to fade out (`play_action` must clear `fade_out_remaining`, which keeps the last clip's value); a run that stops, or turns into walking backwards, cuts the ground blend. The smoother also catches big jumps nobody requested (`LURCH_RADIANS`, `TURN_RADIANS`) and keeps elbows and hands off the spine (`_keep_arms_out`; clips that fold the arms keep their own distance).
  - Whole-body autos (`cast_full_body`) hold their facing until they end. `Idle_earth` gets its head raised on load (`_with_head_up`).
- **Procedural layers (D69)**, in order: source rig `StrideWarp` (hips and legs turn to the travel, reversed when backing away) → `RunStyle` (each fighter's lean, arms, bounce and step length; shorter, lower steps sideways and backwards) → `PoseSmoother` → `LivingSpine` (looks at the nearest visible enemy, bends with blows) → retarget → model `FootPlacement` (feet on stairs and slopes) → `ClothPhysics`. `_update_sway` tips the body into starts and stops. `LivingSpine` must never look at, or reveal, a melded or Masquerade Shadow (`CombatQuery.nearest_visible_enemy`).
  - Bones changed by modifiers are only visible during `skeleton_updated`; read them there.
  - Don't keep a `source as Node3D` local in a coroutine such as `_on_damaged`: Godot 4.4 then crashes on quit.
- **Run clips (D72):** library `run/` holds copies of Walk, Jog_Fwd and Sprint exactly one second long, so they blend in step and `Ground/Cadence` is cycles per second = speed / `_stride_metres()`. `WALK/JOG/SPRINT_STRIDE` are metres per cycle from the speed of the *planted* foot; `_leg_scale` adapts them to each model. `run/Sword_*` are the same legs with the arms of `GS_Idle` (Steel). Backing away has its own clip since D74 (`run/Back`, `run/Sword_Back`, from `bend/back_run`; `BACK_STRIDE` metres per cycle); `_pick_run_clips()` chooses. `locomotion_test` fails when planted feet slide.
- States `Stop` (`bend/run_stop`) and `Turn` (`bend/turn_step_l/r`) belong to `_update_standing_states`; never over an attack. With the greatsword drawn they use `run/Sword_run_stop` and `run/Sword_turn_step_l/r` (D74).
- **Idles (D74):** `_with_planted_feet()` pins both feet of the Mixamo idles flat on load (`IDLE_STANCE` widens Earth's); `FootPlacement.standing` settles them on the floor.
- **Faces (D74):** `HeroFace` (`scripts/actors/hero_face.gd`). `prepare(model)` swaps the face mesh for a copy with two blend shapes, `eyes_shut` and `effort`, built from the `face_*` material pieces; call it before `ToonStyle`. New hero models need those material names, or their face stays still.
- **Steel's grip (D74):** `has_both_hands_on_sword()` says when the left hand belongs on the hilt; `GreatswordGripIK` lets go when the arm would cross his body.
- `Action` and `FullAction` hold one clip each. `play_action(name, speed, full_body, start)`; `start` skips wind-up and comes from `AbilityDefinition.cast_start_seconds`. `impact_seconds` stays in clip time, so the hit delay is `impact_delay()` = (impact - start) / speed.
- Standing still, an upper-body attack also uses its clip's legs (`_update_action_legs()`), except `UPPER_BODY_CLIPS`.
- Clip tables: `DODGE_CLIPS`, `AIR_DODGE_CLIPS`, `HIT_CLIPS` (directional), `LOOPED_BENDING_CLIPS`, `UAL2_EXTRA_CLIPS`. Abilities name their clip/speed/full-body flag in their definition.
- Adds `HeatAura` (Fire) and status indicators.

Sources: `assets/animations/` — UAL1, UAL2, `bending/` (built by `tools/blender/build_bending_anims.py`), `Wall_Parkour/` (preview scenes only), `wall_run/wall_run.glb` (library "wallrun", WallRun_L/R; fallback only since D52), `mixamo/combat_moves.glb` (library "mixamo": FrontFlip, RoundhouseKick, HurricaneKick, SpinBackKick, Jab, Cross, Hook, Uppercut, plus idles, double jumps and the D52 wall moves WallRun_L/R (looped, Wall_Run state), WallJump_L/R (leaving a wall run, by wall side) Shadow_Combo1-3 (D64: Shadow's autos, cut from one continuous Mixamo take like the greatsword), the D61 greatsword clips GS_Combo1-3 (Steel's autos since D63: one continuous Mixamo take cut into three overlapping clips), GS_SlashQuick / GS_Attack / GS_SlashWide (Steel's former autos, unused), GS_Idle (sword stance, looped via `LOOPED_MIXAMO`), GS_Run (unused: it steps backwards), GS_Sheath (draw reversed), plus unused GS_SlashStep / GS_HighSpin, and WallKick (Wall_Jump state; `CharacterMovement.last_wall_jump_from_run` / `last_wall_jump_normal` pick the clip); built by `tools/blender/retarget_mixamo.py` from Mixamo FBXs, which are not in the repo).
Owner priority: animation quality ([[Owner Preferences]]). Workflows: [[Bending Animations]], [[Hero Models]].
Verification: suites exercise states; `tools/anim_audit/` plays every move of every fighter and scores jumps, sinking feet and arms inside the body, and can save frame sheets ([[Bending Animations]]).

## Duel and signature clips (D88, D89, 2026-12-23)
`tools/blender/duel_moves.py` (the heavies, launchers, slams, catches and Final Strokes of all seven fighters) and `tools/blender/signature_moves.py` (11 clips for the signature moves) are run by `build_bending_anims.py` in its own namespace. `BEND_ONLY="clip clip"` builds a few, `BEND_SHEET=1` renders a picture at every key. Build to a temporary file, then copy over `bending_moves.glb`; the full build takes a few minutes.

## Guard, parry and master clips (D91, 2026-12-23)
`tools/blender/guard_moves.py`: `gd_<element>` (held guard), `gd_hit`, `pr_<element>` (parries), `ms_*` (Master Oru's gestures).

## Air clips and feet (D93, 2026-12-23)
- Air strings, answers and air ultimates: `tools/blender/air_moves.py`. While stilled, the AnimationTree is stepped by hand at the fighter's own pace (`_keep_pace`).
- `FootPlacement` measured only the ball of the foot, so heels and toes went up to 5 cm into the floor while running and 11 cm on landing. It now lifts by the lowest of heel, ball and toe, at once on contact; Fire's and Lightning's long boots have their own toe length (`LONG_TOES`). Measured on the shoe meshes with `tools/foot_check/foot_check.tscn`: at most 2.6 cm for a few frames. `floor_check.tscn` compares a map's visible floor with the walked one.

## Kit clips (D90, 2026-12-23)
New hand-keyed clips for every new ability, ultimate, light string, opener and dodge step, built by the same `build_bending_anims.py` run. Prefix = element (`sh_feathers`, `sh_l2`). Contact sheets: `tools/duel_capture`, which also takes `step`, `step_side`, `long_jump` and `vault`.

## Feet on the visible floor (D94, 2026-12-24)
Replaces the heel, ball and toe guesses of D93. `FootPlacement` reads each fighter's soles off the shoe mesh itself, finds the ground under each foot, and raises the whole body when a foot would go through the floor (hits, throws, getting up). Stairs: fighters walk a hidden smooth slope, so feet sank up to 24 cm into the drawn steps (Oru on the dojo's dais stairs). `GreyboxArenaBuilder._add_steps()` puts the drawn steps on their own layer (`FootPlacement.STEPS_LAYER`) that only feet read; only `GB_Stair*` blocks are covered.
Measured with `tools/foot_check/foot_check.tscn` (seven fighters) and `lesson_feet.tscn` (Oru through a played lesson): no frame deeper than 2 cm.
