class_name AbilityDefinition
extends Resource
## Shared ability data. Behavior is supplied by an executor scene.

enum BehaviorType { PROJECTILE, AREA, CHANNELLED, MOVEMENT, TERRAIN }

@export var ability_id: StringName
@export var display_name: String = ""
## One-line summary shown on the fighter select screen.
@export_multiline var description: String = ""
@export var behavior_type: BehaviorType = BehaviorType.PROJECTILE
@export_range(0.0, 300.0, 0.1, "or_greater") var cooldown_seconds: float = 1.0
@export var executor_scene: PackedScene
## Stance this version of the slot belongs to (Steel's &"sword"); empty = the base kit. A form
## variant shares the slot id with its base move and replaces it while the stance is active.
@export var form: StringName = &""

## Escapes and guards: pressed during a basic attack's wind-up they cut it short at once. Other abilities let the
## blow land first, if it will within a moment (BasicAttackComboController.cut_wind_up).
@export var urgent: bool = false

@export_group("Animation")
## Clip on the character's AnimationPlayer (UAL1 names, or "ual2/<clip>"). Empty = generic cast.
@export var cast_animation: StringName = &""
## Playback speed; 0 uses the animation controller's default.
@export_range(0.0, 4.0, 0.05) var cast_animation_speed: float = 0.0
## Skips this much of the clip's start (seconds at speed 1): a long wind-up is cut rather than sped up.
@export_range(0.0, 3.0, 0.01) var cast_start_seconds: float = 0.0
## Play the cast animation on the whole body (legs too) instead of only the upper body.
@export var cast_full_body: bool = false
## Seconds into the cast clip (at speed 1) where the strike lands; the executor releases the hit
## then (minus cast_start_seconds, divided by cast_animation_speed). -1 = no sync (fires at once). Measured by
## tools/strike_frames/measure_strike_frames.tscn.
@export var impact_seconds: float = -1.0
## Full-body strikes (Steel's greatsword, Shadow's palms): the attacker moves at this
## fraction of their speed for self_slow_seconds from the start, so the clip's feet don't slide
## (1 = off).
@export_range(0.1, 1.0, 0.05) var self_slow_factor: float = 1.0
@export_range(0.0, 2.0, 0.05) var self_slow_seconds: float = 0.0
## How far the clip's footwork steps forward (metres, measured on the source clip, whose
## horizontal travel the retarget strips). The attacker is carried that far over
## self_slow_seconds, so the feet plant instead of sliding; it stops short of the enemy.
@export_range(0.0, 3.0, 0.05) var swing_travel: float = 0.0

## Sound played at the caster when the ability starts (see assets/audio/README.md).
@export var cast_sound: StringName = &""
@export var cast_sound_volume_db: float = 0.0

## Heat added when cast (only for elements that use heat).
@export var heat_cost: float = 0.0

@export_group("Hit Reaction")
## A basic-attack combo hit: it never launches, knocks down or shoves, and stuns only by
## auto_hitstun_seconds (D95). DamageService ignores the four values below for it.
@export var basic_attack: bool = false
## A catch (Duelist, D88) can turn this aside or hold it. Off for moves that must be dodged: heavies,
## ultimates and lingering zones.
@export var catchable: bool = true
## Swung or thrown with Steel's greatsword: draws it, and its hits build Temper instead of spending it.
@export var sword_move: bool = false
## What a basic attack does besides damage (D95): a small push (needed for the stun) and this much
## hitstun (0 = none). It wears out over about one string (Duelist.wear_out).
@export var auto_knockback: float = 0.0
@export_range(0.0, 1.0, 0.01) var auto_hitstun_seconds: float = 0.0
## Horizontal shove applied to fighters that are hit.
@export var knockback_force: float = 0.0
## Upward launch applied to fighters that are hit.
@export var knockup_force: float = 0.0
## Seconds the target loses control after being hit.
@export_range(0.0, 2.0, 0.01) var hitstun_seconds: float = 0.0
## Knocks a hit fighter off their feet: they stay down this long after landing, then get up.
@export_range(0.0, 3.0, 0.05) var knockdown_seconds: float = 0.0
## Scales the camera shake and hit burst for this ability's hits (0 = damage numbers only).
@export_range(0.0, 3.0, 0.05) var hit_feel: float = 1.0
@export var hit_color: Color = Color.WHITE
## A FlipbookFx effect (e.g. &"spark_snap") played on every landed hit instead of the element's
## hit burst; empty = the element's burst (hits of 6+ damage).
@export var hit_flipbook: StringName = &""
## Size multiplier for hit_flipbook (Lightning's autos read small at 1.0).
@export_range(0.5, 2.0, 0.05) var hit_flipbook_scale: float = 1.0

@export_group("AI")
## The AI only uses this ability when its target is inside [ai_min_range, ai_max_range]. 0 max = never.
@export var ai_min_range: float = 0.0
@export var ai_max_range: float = 0.0
## Chance per AI decision tick to use it when ready and in range.
@export_range(0.0, 1.0, 0.01) var ai_use_chance: float = 0.1
## The AI only uses this when its own health fraction is at or below this (heals use < 1).
@export_range(0.0, 1.0, 0.01) var ai_max_health_fraction: float = 1.0

@export_group("Projectile")
@export var projectile_scene: PackedScene
@export var projectile_damage: float = 25.0
@export var projectile_speed: float = 30.0
@export var projectile_lifetime: float = 5.0
@export var projectile_gravity: Vector3 = Vector3.ZERO
@export var projectile_arc_velocity: float = 0.0
@export var projectile_spawn_height: float = 1.25
@export var projectile_spawn_distance: float = 0.85
## Effect socket the projectile launches from on the strike frame (VfxSockets: hand_l, hand_r,
## foot_l, foot_r, chest, weapon_tip); empty keeps the fixed spawn height and distance.
@export var spawn_socket: StringName = &""
## Effect recipe played on `spawn_socket` as the projectile leaves it (Fire's fist burst).
@export var release_vfx: StringName = &""
@export var projectile_aim_distance: float = 150.0
@export_range(0.1, 3.0, 0.05) var projectile_scale: float = 1.0
## Homing (D45): how fast the projectile turns after the enemy near its aim, in degrees per
## second (0 = flies straight). The lock breaks for good once that enemy dodges (AutoAim).
@export_range(0.0, 720.0, 5.0) var homing_turn_degrees: float = 0.0
@export var impact_color: Color = Color.WHITE
## Splash damage around the impact point (0 = none). Uses the Hit Reaction knockback.
@export var explosion_radius: float = 0.0
## Played where a projectile with an explosion radius lands.
@export var explosion_sound: StringName = &"nova"
@export var explosion_damage: float = 0.0
## Burning/lingering ground left at the impact point (0 damage = none).
@export var impact_hazard_damage: float = 0.0
@export var impact_hazard_radius: float = 2.0
@export var impact_hazard_duration: float = 3.0
## Earth's heavy moves: casting this with at least AbilityController.ARMOR_COST of a
## damage-taken gauge (Fortitude) spends it for super-armour while the move plays.
@export var gauge_armor: bool = false
## Castable while overheated (Fire's Heat Vent, which ends the overheat).
@export var allowed_while_overheated: bool = false
## Freezes a directly hit fighter solid for this long (0 = no freeze).
@export var freeze_seconds: float = 0.0
## Hold-to-aim placement: hold the key to show where this lands, release to cast.
## 0 range = casts instantly. Shapes: 0 circle (placement_radius), 1 wall bar (width x depth),
## 2 line from the caster (placement_radius = half width).
@export_group("Placement")
@export var placement_range: float = 0.0
@export var placement_min_range: float = 0.0
@export var placement_radius: float = 2.0
@export_range(0, 2, 1) var placement_shape: int = 0
@export var placement_bar_size: Vector2 = Vector2(6.5, 1.0)
@export_group("")
## Charges: cast this many times back to back; each recharges over cooldown_seconds.
@export_range(1, 5, 1) var max_charges: int = 1
## Extra Static stacks this adds on a hit (on top of the element's per-hit stacks).
@export var extra_static_stacks: int = 0
## Projectiles: after a direct hit, jump to this many more nearby enemies.
@export var chain_count: int = 0
@export var chain_range: float = 6.0
@export_range(0.1, 1.0, 0.05) var chain_damage_scale: float = 0.5
## Heat change on the caster each time this lands (negative cools: Fire's autos vent heat).
@export var heat_on_hit: float = 0.0
## Whether the impact hazard (if any) sets grass alight.
@export var impact_hazard_ignites_grass: bool = true

## Seconds after the cast starts that the hit should land (impact_seconds in the clip, minus the skipped start, at the clip speed), or -1.
func impact_delay() -> float:
	if impact_seconds < 0.0:
		return -1.0
	return maxf(impact_seconds - cast_start_seconds, 0.0) / (cast_animation_speed if cast_animation_speed > 0.0 else 1.0)
