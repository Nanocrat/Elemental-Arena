class_name SignatureDefinition
extends AbilityDefinition
## Tuning for the seven signature moves (D89), one per element: moves that change with what you do after casting them.
## Paper Sun (Fire), Moon Pool (Water), Stone Rider (Earth), Walk the Circle (Air), Closed Circuit (Lightning),
## Shadow Stitch (Shadow) and Called Home (Steel). Each executor reads the fields it needs.

@export_group("Signature")
## The first thing that lands, and what the follow-up deals.
@export var damage: float = 10.0
@export var follow_damage: float = 14.0
## Added per volley (Paper Sun) or per Dread stack (Shadow Stitch).
@export var damage_step: float = 5.0
## How long it lasts, how wide it is, how far it reaches and how fast it moves.
@export var seconds: float = 4.0
@export var radius: float = 2.0
@export var reach: float = 16.0
@export var speed: float = 14.0
## Volleys of the Paper Sun, blades of Called Home.
@export var count: int = 3
@export var heal_total: float = 0.0
@export_range(0.0, 1.0, 0.05) var enemy_slow: float = 1.0
@export var tint: Color = Color.WHITE
## The clip of the second press.
@export var follow_animation: StringName = &""
@export var follow_animation_speed: float = 1.0
