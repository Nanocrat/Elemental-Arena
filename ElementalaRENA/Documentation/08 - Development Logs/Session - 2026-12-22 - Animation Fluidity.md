# Session - 2026-12-22 - Animation Fluidity

## Objective
The owner: "make the animations feel fluid… just like steel's… make sure theres no clipping, no bugs in animation, no small issues". Shadow's autos were to stay as they are. Decision: [[Decision Log]] D67.

## Investigation
- New `tools/anim_audit/` plays movement, dodges, hits, combos and every ability of all seven fighters and scores each frame.
- The scripted `bend/` clips stood still for 20-90 % of their length, changed speed up to 10x more abruptly than Steel's Mixamo takes, and had feet 10-26 cm under the floor.
- Autos of Fire, Air, Water and Earth were played at 2-3x to hit in time.
- Two older bugs: the wall-run lean damped Air's screw dodge every tick (jumps over 1 m), and torso spins left the limbs behind (`launch_tumble`, `spin_sweep`, `air_recover`, `flame_flip`).

## Changes Made
- `PoseSmoother` replaces the crossfades; landing while running goes straight back to the run; the hit squash eases in.
- `build_bending_anims.py`: springs, foot planting, 60 fps, stances and longer recoveries for the strikes, spins turn the whole pose. GLB rebaked.
- Autos of Fire (3), Air (3), Water (1) and Earth (2) skip wind-up through `cast_start_seconds`; impact times are within 4 ms of before.
- Arms no longer pass through the chest in the whip sweep (up to 9 cm), Air's screw dodge (7 cm) and the ultimate gather (4 cm). UAL2's OverhandThrow keys are evened out on load.

## Verification
- Audit: no foot under the floor for anyone; POP 203-286 and SNAP 259-378 per fighter (Steel 243 / 259; Lightning highest on SNAP). Arm contacts left: two single frames of 3-4 cm (Lightning after a dodge, Steel's first whip-sweep frame), the rest under 1 cm.
- Frame sheets of combos and abilities viewed. Suites and online: [[Testing Strategy]]. Exe rebuilt. **Not hand-played.**

## Second round (same day, D71)
The owner asked for the leftovers to be fixed too.
- **Attack endings:** the tree's own fade-out mixed kick and run, and legs far apart flipped sides (0.93 m in a frame on Fire's high kick). Attacks are now cut when they start to fade and eased by the smoother.
- **Stopping, and switching to a backwards walk:** no longer slides down through jog and walk; cut and eased.
- **Any lurch** (a joint suddenly turning over 1 rad more per frame, or the whole body 0.35) is smoothed even if no code asked.
- **Arms** are kept 18 cm from the spine line (13 cm where the clip itself folds them): contacts now 0 for all seven.
- **Air's Meia Lua** and other whole-body autos hold their facing until the attack ends: foot peak 0.36 m a frame (was 0.59).
- **Earth's idle:** same body, head up (14-26 degrees down instead of 70).
- **Bug this round shipped in the 06:40 exe, found by the owner:** after a fighter's first clip every later one was cut after one frame (attacks, casts, double jumps). A one-shot's `fade_out_remaining` keeps its last value, and `_cut_ending_actions` took it for the new clip ending. `play_action` now clears it; `living_body_test` plays clips three times in a row on both layers. The audit had not shown it: clips that do not play score well, so a drop in its totals needs a look at the frames too.
- Audit after that fix: POP 141-182 and SNAP 183-289 per fighter (before this round 191-279 and 248-334), SINK 0, ARM 0.
- `living_body_test` now takes each foot's lowest point over a second: Fire's idle bounces on its toes, so a single instant was luck.

## Left as is
- Palm strikes reach full stretch 0.05 s after the hit lands (as before; moving it would change gameplay).
- The highest SNAP values left are mostly fast strikes and rolls, plus single foot moves of 0.31-0.35 m on the ground after three abilities/combos.
- Not hand-played.
