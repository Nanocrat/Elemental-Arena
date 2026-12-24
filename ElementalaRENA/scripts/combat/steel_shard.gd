class_name SteelShard
extends Node3D
## One of Steel's blades (D56). It flies (Shrapnel Fan, Blade Wave launches), plants where it stops
## and stays for a while, then fades. Planted blades join Razor Orbit. Each Steel fighter's planted blades are listed by
## `planted_for` (oldest first); past MAX_PLANTED the oldest one goes.
## Every machine flies its own copy from the replayed cast (online), but only the copy whose hits
## DamageService routes counts, like any other projectile.

enum State { FLYING, PLANTED, RETURNING }

const GROUP: StringName = &"steel_shards"
const MAX_PLANTED: int = 10
const PROPS_SCENE: String = "res://assets/vfx/steel/steel_props.glb"
## How close a flying blade passes to hit a fighter.
const HIT_RADIUS: float = 0.55
const RETURN_SPEED: float = 40.0

var state: State = State.FLYING
var owner_fighter: Node3D
var velocity: Vector3 = Vector3.ZERO
var damage: float = 6.0
var definition: AbilityDefinition
var color: Color = Color(0.62, 0.8, 1.0)
## Flying blades that pierce keep going after a hit (Blade Wave launches); the rest stop and plant.
var pierce: bool = false
var _life: float = 1.0
var _plant_left: float = 6.0
var _plant_seconds: float = 6.0
var _planted_msec: int = 0
var _hit: Dictionary = {}
var _visual: Node3D
var _glint: OmniLight3D

static var _props: PackedScene

## Throws a blade from `from` at `initial_velocity`; it flies `life` seconds before dropping.
static func throw(fighter: Node3D, from: Vector3, initial_velocity: Vector3, life: float, hit_damage: float,
		ability: AbilityDefinition, plant_seconds: float, tint: Color, piercing: bool = false) -> SteelShard:
	var root := Vfx.scene_root()
	if root == null:
		return null
	var shard := SteelShard.new()
	shard.owner_fighter = fighter
	shard.velocity = initial_velocity
	shard.damage = hit_damage
	shard.definition = ability
	shard.color = tint
	shard.pierce = piercing
	shard._life = life
	shard._plant_seconds = plant_seconds
	Vfx.glide(shard)
	root.add_child(shard)
	shard.global_position = from
	shard._face(initial_velocity)
	return shard

## The planted blades of `fighter`, oldest first.
static func planted_for(fighter: Node3D) -> Array[SteelShard]:
	var result: Array[SteelShard] = []
	if fighter == null or not fighter.is_inside_tree():
		return result
	for node in fighter.get_tree().get_nodes_in_group(GROUP):
		var shard := node as SteelShard
		if shard != null and shard.owner_fighter == fighter and shard.state == State.PLANTED and not shard.is_queued_for_deletion():
			result.append(shard)
	result.sort_custom(func(a: SteelShard, b: SteelShard) -> bool: return a._planted_msec < b._planted_msec)
	return result

## A clone of the named object from the Steel props GLB (Shard, Greatsword, Anvil), toon-shaded.
## rim = false for big flat props (the anvil): the rim light washes their faces white.
static func make_prop(prop_name: String, rim: bool = true) -> Node3D:
	if _props == null:
		_props = load(PROPS_SCENE) as PackedScene
	if _props == null:
		return null
	var scene := _props.instantiate()
	var source := scene.find_child(prop_name, true, false) as Node3D
	var prop: Node3D = null
	if source != null:
		prop = source.duplicate() as Node3D
		prop.transform = Transform3D.IDENTITY
		ToonStyle.apply(prop, 0.002, ToonStyle.INK, rim)
	scene.free()
	return prop

## A ray against level geometry only (fighters and other hurtboxes are skipped).
static func world_ray(world_node: Node3D, from: Vector3, to: Vector3, exclude: Array[RID] = []) -> Dictionary:
	var exclusions := exclude.duplicate()
	var space := world_node.get_world_3d().direct_space_state
	for attempt in range(6):
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, exclusions))
		if hit.is_empty():
			return hit
		var collider := hit.get("collider") as CollisionObject3D
		if collider == null or HealthComponent.find_on(collider) == null:
			return hit
		exclusions.append(collider.get_rid())
	return {}

func _ready() -> void:
	add_to_group(GROUP)
	_visual = make_prop("Shard")
	if _visual != null:
		add_child(_visual)
		_visual.scale = Vector3.ONE * 1.3
	_glint = OmniLight3D.new()
	_glint.light_color = color
	_glint.light_energy = 0.6
	_glint.omni_range = 1.4
	_glint.shadow_enabled = false
	add_child(_glint)

## Sends a planted blade flying again (Blade Wave), piercing this time.
func relaunch(new_velocity: Vector3, hit_damage: float, ability: AbilityDefinition, life: float) -> void:
	state = State.FLYING
	velocity = new_velocity
	damage = hit_damage
	definition = ability
	pierce = true
	_life = life
	_hit.clear()
	_face(new_velocity)

## Recall: flies back to its owner, hitting enemies on the way, and is gone when it gets there.
func recall(hit_damage: float, ability: AbilityDefinition) -> void:
	state = State.RETURNING
	damage = hit_damage
	definition = ability
	_hit.clear()

## Removes it with a small glint (picked up by Rail Ride, spent by Reforge).
func consume() -> void:
	Vfx.burst(global_position, color, 8, 2.5, 0.04, 0.25, 0.0, Vector3.UP, 180.0)
	queue_free()

func _physics_process(delta: float) -> void:
	match state:
		State.FLYING:
			_fly(delta)
		State.PLANTED:
			_plant_left -= delta
			if _plant_left <= 0.0:
				consume()
		State.RETURNING:
			_return(delta)

func _fly(delta: float) -> void:
	_life -= delta
	velocity += Vector3.DOWN * 4.0 * delta
	var from := global_position
	var to := from + velocity * delta
	var exclude: Array[RID] = []
	if is_instance_valid(owner_fighter):
		exclude = CombatQuery.collect_rids(owner_fighter)
	var wall := world_ray(self, from, to, exclude)
	if not _strike_along(from, to):
		_drop()
		return
	if not wall.is_empty():
		_plant(wall.position as Vector3, wall.normal as Vector3)
		return
	global_position = to
	_face(velocity)
	if _life <= 0.0:
		_drop()

## Falls to the ground below and plants there (after hitting someone, or out of range).
func _drop() -> void:
	var thrower: Node3D = owner_fighter if is_instance_valid(owner_fighter) else null   # gone mid-throw
	var ground := CombatQuery.ground_below(self, global_position + Vector3.UP * 0.3, thrower, 0.3, 30.0, 0.1)
	if ground.is_empty():
		consume()
		return
	_plant(ground.position as Vector3, ground.normal as Vector3)

func _return(delta: float) -> void:
	if not is_instance_valid(owner_fighter):
		queue_free()
		return
	var target := owner_fighter.global_position + Vector3.UP * 1.1
	var from := global_position
	var to_target := target - from
	var step := RETURN_SPEED * delta
	if to_target.length() <= step + 0.3:
		Sound.play(&"blade_ring", target, -12.0, 0.15)
		queue_free()
		return
	var to := from + to_target.normalized() * step
	_strike_along(from, to)
	global_position = to
	_face(to_target)

## Hits every enemy the blade passes (each once). Returns false when a non-piercing blade hit one.
func _strike_along(from: Vector3, to: Vector3) -> bool:
	if owner_fighter == null or not is_instance_valid(owner_fighter):
		return true
	var middle := (from + to) * 0.5
	var reach := HIT_RADIUS + from.distance_to(to) * 0.5
	for target in CombatQuery.targets_in_sphere(self, middle, reach, owner_fighter):
		if _hit.has(target.get_instance_id()) or DamageService.is_structure(target):
			continue
		var health := HealthComponent.find_on(target)
		if health == null or not health.is_alive() or not DamageService.can_damage(owner_fighter, health):
			continue
		_hit[target.get_instance_id()] = true
		if DamageService.apply_ability_hit(target, damage, owner_fighter, velocity if state == State.FLYING else to - from, definition, color):
			Vfx.burst(target.global_position + Vector3.UP, color, 8, 4.0, 0.04, 0.25, 0.0, Vector3.UP, 180.0)
			if not pierce and state == State.FLYING:
				return false
	return true

func _plant(at: Vector3, normal: Vector3 = Vector3.UP) -> void:
	state = State.PLANTED
	_plant_left = _plant_seconds
	_planted_msec = GameClock.now_msec()
	velocity = Vector3.ZERO
	global_position = at + normal * 0.05
	# Stuck in point first, leaning a little, so it reads as a thrown blade.
	var into := -normal.normalized() if not normal.is_zero_approx() else Vector3.DOWN
	var tilt := into.lerp(-global_basis.z, 0.35).normalized()
	_face(tilt)
	global_position = at - tilt * 0.12
	Vfx.burst(at, color, 6, 2.0, 0.03, 0.2, -6.0, normal, 60.0)
	Sound.play(&"metal_impact", at, -16.0, 0.2)
	_trim_planted()

## Past MAX_PLANTED for this owner, the oldest planted blade goes.
func _trim_planted() -> void:
	if not is_instance_valid(owner_fighter):
		return  # the thrower is gone (left the match): nothing to trim against
	var planted := planted_for(owner_fighter)
	while planted.size() > MAX_PLANTED:
		planted.pop_front().consume()

func _face(direction: Vector3) -> void:
	if direction.length_squared() < 0.0001 or not is_inside_tree():
		return
	var up := Vector3.UP if absf(direction.normalized().y) < 0.98 else Vector3.FORWARD
	look_at(global_position + direction, up)
