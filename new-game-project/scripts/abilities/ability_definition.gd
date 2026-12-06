class_name AbilityDefinition
extends Resource
## Shared ability data. Behavior is supplied by an executor scene.

enum BehaviorType { PROJECTILE, AREA, CHANNELLED, MOVEMENT, TERRAIN }

@export var ability_id: StringName
@export var display_name: String = ""
@export var behavior_type: BehaviorType = BehaviorType.PROJECTILE
@export_range(0.0, 300.0, 0.1, "or_greater") var cooldown_seconds: float = 1.0
@export var executor_scene: PackedScene

@export_group("Animation")
## Clip on the character's AnimationPlayer (UAL1 names, or "ual2/<clip>"). Empty = generic cast.
@export var cast_animation: StringName = &""
## Playback speed; 0 uses the animation controller's default.
@export_range(0.0, 4.0, 0.05) var cast_animation_speed: float = 0.0

@export_group("Projectile")
@export var projectile_scene: PackedScene
@export var projectile_damage: float = 25.0
@export var projectile_speed: float = 30.0
@export var projectile_lifetime: float = 5.0
@export var projectile_gravity: Vector3 = Vector3.ZERO
@export var projectile_arc_velocity: float = 0.0
@export var projectile_spawn_height: float = 1.25
@export var projectile_spawn_distance: float = 0.85
@export var projectile_aim_distance: float = 150.0
@export_range(0.1, 3.0, 0.05) var projectile_scale: float = 1.0
@export var impact_color: Color = Color.WHITE
