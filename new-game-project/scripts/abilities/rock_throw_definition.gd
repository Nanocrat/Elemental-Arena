class_name RockThrowDefinition
extends AbilityDefinition
## Pulls a rock out of the ground beside the bender, then hurls it as a projectile.

@export_group("Rock Throw")
@export_range(0.02, 1.0, 0.01) var rise_seconds: float = 0.12
## Positive = right side of the bender, negative = left.
@export var side_offset: float = 0.55
@export var forward_offset: float = 0.9
@export var hold_height: float = 1.35
@export var launch_shake: float = 0.0
@export var dust_color: Color = Color(0.5, 0.42, 0.32)
