class_name EarthAttackDefinition
extends AbilityDefinition
## Configurable ground eruption; execution and ground validation are handled separately.

@export_group("Earth Eruption")
@export_range(2.0, 20.0, 0.5) var target_range: float = 12.0
@export_range(0.5, 3.0, 0.1) var minimum_target_distance: float = 1.4
@export_range(1.0, 20.0, 0.5) var ground_probe_height: float = 7.0
@export_range(2.0, 50.0, 1.0) var ground_probe_depth: float = 24.0
@export_range(0.4, 1.0, 0.05) var minimum_ground_normal_y: float = 0.55
@export_flags_3d_physics var ground_collision_mask: int = 1
@export_flags_3d_physics var target_collision_mask: int = 1
@export_range(0.0, 1.5, 0.05) var startup_seconds: float = 0.45
@export_range(0.03, 0.5, 0.01) var damage_window_seconds: float = 0.12
@export_range(0.5, 5.0, 0.1) var impact_radius: float = 1.0
@export_range(1, 9, 1) var rock_count: int = 1
@export_range(0.0, 3.0, 0.1) var formation_radius: float = 0.0
@export_range(0.3, 3.0, 0.1) var rise_height: float = 1.25
@export_range(0.4, 2.4, 0.05) var rock_scale: float = 1.0
@export var eruption_damage: float = 28.0
@export var stone_color: Color = Color(0.39, 0.31, 0.22, 1.0)
@export_range(0.2, 3.0, 0.1) var dust_intensity: float = 1.0
