class_name StoneCommandDefinition
extends AbilityDefinition
## Earth's C: take hold of one of your own Stone Walls. Tap to shove it away, hold to drag it
## back to you. A moving wall crashes into the first fighter or wall it meets.

@export_group("Stone Command")
## How far (m) from the caster a wall can be taken hold of.
@export var command_range: float = 24.0
## Walls outside this cone around the aim (dot of directions) are ignored, unless none is inside it.
@export_range(-1.0, 1.0, 0.05) var aim_cone: float = 0.35
## Seconds C must be held before the press becomes a pull instead of a push.
@export_range(0.05, 1.0, 0.01) var hold_threshold: float = 0.22
@export var push_speed: float = 17.0
@export var pull_speed: float = 12.0
## A shoved wall stops (and stays standing) after travelling this far without hitting anything.
@export var push_distance: float = 20.0
## A pulled wall stops this far in front of the caster.
@export var pull_stop_distance: float = 2.6
## Damage to a fighter the moving wall crashes into (knockback from the Hit Reaction fields).
@export var crash_damage: float = 22.0
