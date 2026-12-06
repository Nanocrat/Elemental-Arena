class_name ElementDefinition
extends Resource
## Data describing one independent elemental kit.

@export var element_id: StringName
@export var display_name: String = ""
@export var abilities: Array[AbilityDefinition] = []

@export_group("Movement Traits")
## Extra jumps available in the air (Air benders get one).
@export_range(0, 3, 1) var air_jumps: int = 0
## Hold jump while falling to hover.
@export var can_levitate: bool = false
## Hold sprint on the ground to ice skate (fast, carving, momentum-based).
@export var can_ice_skate: bool = false

@export_group("Heat")
## Casting builds heat; heat speeds up cooldowns; maxing it out overheats.
@export var uses_heat: bool = false
@export var heat_max: float = 100.0
@export var heat_decay_per_second: float = 14.0
@export var heat_decay_delay: float = 0.8
## At full heat cooldowns run (1 + bonus) times faster.
@export var heat_cooldown_bonus: float = 1.5
@export var overheat_seconds: float = 3.0
@export var overheat_self_damage: float = 15.0
@export var overheat_blast_radius: float = 4.0
@export var overheat_blast_damage: float = 14.0
