# Player Architecture

`player.tscn` (CharacterBody3D, group `fighters`):

| Node | Script | Role |
|---|---|---|
| root | `scripts/actors/character_movement.gd` | physics + movement modes |
| VisualRig | `scripts/actors/player_animation_controller.gd` | model, AnimationTree, retargeting → [[Animation Architecture]] |
| CameraRig | `scripts/actors/third_person_camera.gd` | orbit, spring arm, shake, FOV kick |
| PlayerInput | `scripts/actors/player_input.gd` | input → movement/abilities; element keys 1–5 |
| AimProvider | `scripts/combat/aim_provider.gd` | screen-centre aim → `AimContext` |
| AbilityController | `scripts/abilities/ability_controller.gd` | → [[Ability Architecture]] |
| BasicAttackComboController | `scripts/actors/basic_attack_combo_controller.gd` | LMB combo timing |
| HealthComponent | `scripts/combat/health_component.gd` | → [[Combat Architecture]] |

## CharacterMovement features (implemented)
Walk/jog/sprint, jumps + air jumps, levitate (Air), ice skate/rail (Water), wall run/jump, surface cling (`MovementMode.CLING`, Shadow Meld on walls), dodge (roll, backstep, element air dodges, charges), skid on turn-around, knockback/launch/juggle, wall splat, ground bounce, knockdown + immunity, shove slide, wading in `WaterZone`s, automatic step-up onto ledges ≤ `step_height` (0.5 m, `_step_up`), net puppet mode (`net_puppet`, `NET_*` flags). Element traits come from `ElementDefinition` → [[Elements]].

Verified by: `movement_rework_test`, `new_moves_test`, `elemental_abilities_test`.
