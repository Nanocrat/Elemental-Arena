class_name LashDefinition
extends AbilityDefinition
## A whip that shoots out, hooks the first enemy and yanks them to the caster.

@export_group("Lash")
@export var lash_range: float = 13.0
@export var extend_speed: float = 55.0
@export var hook_radius: float = 0.75
@export var lash_damage: float = 14.0
## Where the hooked target lands, measured from the caster.
@export var pull_to_distance: float = 3.4
@export var pull_lift: float = 3.5
## Horizontal speed while reeling the hooked target in.
@export var reel_speed: float = 24.0
@export var pull_stun: float = 0.7
@export var lash_color: Color = Color(0.25, 0.75, 1.0)
