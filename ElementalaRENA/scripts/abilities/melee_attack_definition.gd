class_name MeleeAttackDefinition
extends AbilityDefinition
## Tuning for a forward melee sweep; executor owns hit detection and effect shape.

@export_group("Melee")
@export_range(0.5, 8.0, 0.1) var attack_range: float = 3.0
@export_range(0.1, 1.5, 0.05) var hit_radius: float = 0.4
@export_range(1.0, 85.0, 1.0) var cone_half_angle_degrees: float = 20.0
@export_range(0.0, 0.5, 0.01) var startup_seconds: float = 0.08
@export_range(0.03, 0.6, 0.01) var active_seconds: float = 0.12
@export_range(0.2, 2.0, 0.05) var strike_height: float = 1.0
@export_flags_3d_physics var melee_collision_mask: int = 0xFFFFFFFF
@export var melee_damage: float = 20.0
@export var effect_color: Color = Color(0.12, 0.82, 1.0, 0.82)
## ARC: the generic glowing arc in front. INK: Shadow's ink ribbon following `trail_bones`
## (skeleton bone names, e.g. hand_r, foot_l) plus an ink splash on each hit. WEAPON: nothing here,
## the wielded weapon draws its own trail (Steel's greatsword, SteelGreatsword).
enum EffectStyle { ARC, INK, WEAPON }
@export var effect_style: EffectStyle = EffectStyle.ARC
@export var trail_bones: PackedStringArray = PackedStringArray()
@export_range(0.05, 0.8, 0.01) var arc_width: float = 0.22
@export_range(0.2, 5.0, 0.1) var effect_intensity: float = 1.2
