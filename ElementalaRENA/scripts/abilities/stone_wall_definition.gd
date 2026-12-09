class_name StoneWallDefinition
extends AbilityDefinition
## Raises a solid stone wall at the aimed ground point, perpendicular to the aim.

@export_group("Stone Wall")
@export var max_range: float = 11.0
@export var min_distance: float = 2.6
@export var wall_width: float = 6.5
@export var wall_height: float = 3.8
@export var wall_thickness: float = 1.0
@export_range(0.05, 1.5, 0.01) var rise_seconds: float = 0.22
## Seconds before the wall crumbles; 0 = it stays for the whole match.
@export var wall_lifetime: float = 0.0
## Walls per caster before the oldest crumbles; 0 = unlimited.
@export_range(0, 50, 1) var max_walls: int = 0
@export var stone_color: Color = Color(0.42, 0.34, 0.26)
@export var rise_damage: float = 12.0
