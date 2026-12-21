# Session - 2026-12-21 - Fire and Shadow Flow

## Objective
The owner: "this is exactly the type of work i need when it comes to animation. i want u to do that for fire and shadow's attacks. fluidity comes first as well as impact", "the same way you made it for Steel". Decision: [[Decision Log]] D64.

## Investigation
- In-game captures before the change (`build/attack_flow_preview/fire_before.png`, `shadow_before.png`):
  - **Fire:** the jab and cross were small upper-body twitches with the legs locked, sped up 2.4x / 3x. He stood still ~0.25 s between hits, and the fireball came out of his chest.
  - **Shadow:** a quick palm, then ~0.5 s of idle, a small elbow (3x), then Hurricane Kick (2.2x).
- Mixamo, with the owner signed in to the browser pane:
  - Searched the catalogue for continuous striking takes.
  - Exported ten candidates through the export API (X Bot, no skin, 30 fps), downloaded with curl into `Downloads/mixamo_fire_shadow/`.
  - Measured every take's fist and foot speeds and hip travel in Blender, and rendered the strongest on the Fire and Shadow models.
- What the candidates showed:
  - The sparring takes ("Engaged In A Fist Fight" A/B, "Eight Punch Combo") flow but strike softly or with the same hand twice.
  - "Vertical Elbow And Solar Plexus Strike" has a 1.4 m lunge before its first blow, too slow for an auto.
- Picked:
  - **Fire:** "Boxing Jab Cross Long". The jab extends at frame 12 during a 0.45 m step, the cross lands at frame 20, then it steps back (trimmed). Then "Roundhouse Kick With Front Foot Advancing", whose kick peaks at frame 29 at 9.5 m/s; both share the fighting stance.
  - **Shadow:** "Uppercut Jab And Open Palm Strike Combo": left uppercut at frame 25, right rising strike at frame 41, left palm thrust at frame 53. In place.

## Changes Made
- `retarget_mixamo.py` bakes these clips, each running 8 frames past the next hit's start (chaining as for Steel's greatsword, D63):
  - `Fire_Combo1` (6-22), `Fire_Combo2` (14-34), `Fire_Kick` (10-52);
  - `Shadow_Combo1` (12-38), `Shadow_Combo2` (30-53), `Shadow_Combo3` (45-72).
- **Fire autos:**
  - Full body at 1x / 1x / 1.3x; hits land 0.2 / 0.2 / 0.49 s after the click.
  - Durations 0.27 / 0.4 / 1.0 s.
  - Footwork carry 0.43 / 0.25 / 0.5 m, with a slowdown while striking.
  - Blasts leave the left fist, the right fist and the left foot: new `AbilityDefinition.projectile_spawn_bone`, read in `ProjectileAbilityExecutor.default_spawn_position`.
- **Shadow autos:**
  - Full body at 1.5x / 1.5x / 1.4x; hits land 0.29 / 0.24 / 0.19 s after the click.
  - Durations 0.4 / 0.33 / 0.75 s.
  - Ink trails on the striking hand.
  - The palm thrust keeps the old kick's knockback 5 and hit feel.
- **Shared code:**
  - `self_slow_factor` / `self_slow_seconds` / `swing_travel` moved from `MeleeAttackDefinition` to `AbilityDefinition`; Steel's resources load unchanged.
  - The slowdown and carry moved to `AbilityExecutor.begin_swing(forward, room)`.
  - `MeleeAbilityExecutor` passes its stop room; `ProjectileAbilityExecutor` stops 1.5 m short of the aimed enemy.
- `shadow_test`: the finisher check now expects the continuous full-body take.

## Files Modified
`tools/blender/retarget_mixamo.py`, `assets/animations/mixamo/combat_moves.glb`, `resources/abilities/fire_basic_attack_1..3.tres`, `fire_basic_combo.tres`, `shadow_basic_attack_1..3.tres`, `shadow_basic_combo.tres`, `scripts/abilities/ability_definition.gd`, `ability_executor.gd`, `melee_ability_executor.gd`, `melee_attack_definition.gd`, `projectile_ability_executor.gd`, `scripts/actors/character_movement.gd` (comment), `scripts/tests/shadow_test.gd`.

## Tests Performed
- Live in-game captures at fixed 60 fps: `build/attack_flow_preview/fire_after.png` and `shadow_after.png`. Every hit lands, and the chained hits start on the previous pose.
- Suites and the online test: see the Results section.

## Results
- All 25 suites pass and the online duel passes. The one exception is the known flaky ride-down slam in `steel_test` (see [[Known Bugs]]).
- Exe rebuilt.

## Unresolved Issues
- Not hand-played.
- Fire now slows while striking (full-body clips), so he kites less freely mid-combo.
- Shadow's first hit lands at 0.29 s (was ~0.06 s).
- Replaces the owner's 2026-12-09 pick for Shadow (Hurricane Kick finisher).

## Owner review (same day)
- "keep shadow's animations as is however revert fire back to what it was".
- **Fire reverted** to the committed version:
  - his attack resources (Jab / Cross / MMA High Kick);
  - `projectile_ability_executor.gd`;
  - the `projectile_spawn_bone` field was removed.
- The Fire clips were dropped from `retarget_mixamo.py`, and `combat_moves.glb` was rebaked from the committed file with only `Shadow_Combo1-3` added.
- "theres an instance where they look like they're holding a greatsword": a D61 bug, fixed.
  - Every fighter carries a `SteelGreatsword` node, and its `_on_ability_started` put any fighter's rig into the greatsword stance (`GS_Idle` / `GS_Run`) on their first basic attack.
  - The non-Steel branch never undid it, so after their first auto they idled and ran as if holding a sword.
  - Now only Steel draws, and the stance is released if the model isn't Steel.
  - `shadow_test` checks that his autos don't enter the stance.
- `valley_test` was intermittent: 3 of 6 runs failed "other elements sink in and wade".
  - When the AI's chase ended in the lake, the player dropped at the lake centre landed on its head (y ≈ -0.05 = a wading fighter's head).
  - The test now puts the AI back at its spawn before the lake checks; it then passed 3 of 3 runs.
- Final run: all suites pass and the online duel passes. The one exception is the known flaky ride-down slam in `steel_test`.
- Exe rebuilt.

## Recommended Next Steps
- Owner playtest. If Shadow should keep the Hurricane Kick, chain it as hit 3 after the palm take.
