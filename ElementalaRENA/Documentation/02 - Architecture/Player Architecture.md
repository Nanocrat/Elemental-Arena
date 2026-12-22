# Player Architecture

`player.tscn` (CharacterBody3D, group `fighters`):

| Node | Script | Role |
|---|---|---|
| root | `scripts/actors/character_movement.gd` | physics + movement modes |
| VisualRig | `scripts/actors/player_animation_controller.gd` | model, AnimationTree, retargeting → [[Animation Architecture]] |
| CameraRig | `scripts/actors/third_person_camera.gd` | orbit, own wall-avoiding arm, pull-back, shake, FOV kick, hit nudges |
| PlayerInput | `scripts/actors/player_input.gd` | input → movement/abilities; element keys 1–5 |
| AimProvider | `scripts/combat/aim_provider.gd` | screen-centre aim → `AimContext` |
| AbilityController | `scripts/abilities/ability_controller.gd` | → [[Ability Architecture]] |
| BasicAttackComboController | `scripts/actors/basic_attack_combo_controller.gd` | LMB combo timing |
| HealthComponent | `scripts/combat/health_component.gd` | → [[Combat Architecture]] |

## Facing, camera and input feel (D69)
- **Facing:** `CharacterMovement.aim_forward` (camera for players, target for AI). Moving fighters face it; `backpedal_speed` (4.2 m/s) applies to diagonal and straight back on the ground; sprinting faces the travel, backwards too (D72). Standing still, the body steps round once the aim is `stand_turn_angle` off. `Vector3.ZERO` keeps "turn to where you run" (tests).
- **Smooth drawing:** physics is 60 Hz. `PlayerAnimationController` draws the model between the last two ticks (`_remember_tick` / `_process`); cameras and labels use `smooth_position_of(fighter)`. Moves over 1.2 m in a tick are shown at once. Anything else moved in `_physics_process` needs `Vfx.glide(node)`; things moved per frame or by tween must not have it (`GameFeel` turns engine interpolation off by default).
- **Camera:** runs in `_process`. In at once from walls, out gently; backs off at sprint and with a visible enemy close; `nudge()` for hits and landings.
- **Remembered presses:** `PlayerInput` keeps a refused or waiting press for 0.15 s (staggered, cooldown nearly over, blow about to land, dodge recharging). Players only.
- **Controller vibration:** `GameFeel.rumble()`, only while a controller was the last input; setting "Controller vibration".

## CharacterMovement features (implemented)
Walk/jog/sprint, jumps + air jumps, levitate (Air), ice skate/rail (Water), wall run/jump, surface cling (`MovementMode.CLING`, Shadow Meld on walls), dodge (roll, backstep, element air dodges, charges), skid on turn-around, knockback/launch/juggle, wall splat, ground bounce, knockdown + immunity, shove slide, wading in `WaterZone`s, automatic step-up onto ledges ≤ `step_height` (0.5 m, `_step_up`), net puppet mode (`net_puppet`, `NET_*` flags). Element traits come from `ElementDefinition` → [[Elements]].

Verified by: `locomotion_test`, `smooth_motion_test`, `responsiveness_test`, `movement_rework_test`, `new_moves_test`, `elemental_abilities_test`.
