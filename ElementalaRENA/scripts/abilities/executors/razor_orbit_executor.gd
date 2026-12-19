class_name RazorOrbitExecutor
extends AbilityExecutor
## Razor Orbit (Steel R, 2026-12-19; replaces Polarity). `orbit_blades` blades circle Steel at
## `orbit_radius` for `orbit_seconds`:
## - an enemy they touch takes `orbit_damage` (Momentum scales it; each enemy at most every
##   `orbit_hit_interval`), so swinging through people with the orbit up shreds them;
## - each blade stops one enemy projectile and is spent doing it;
## - his planted blades (Shrapnel Fan) within `orbit_join_radius` fly in and join, up to
##   `orbit_max_blades`;
## - pressing R again launches every remaining blade at the aim (piercing, `orbit_launch_damage`).

const SPIN_RATE: float = 6.0
const LAUNCH_SPEED: float = 34.0
const LAUNCH_LIFE: float = 0.7
const CHEST: float = 1.1

var _steel: SteelDefinition
var _blades: Array[Node3D] = []
var _left: float = 0.0
var _age: float = 0.0
var _spin: float = 0.0
var _next_hit: Dictionary = {}

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	if _steel == null or aim == null or user == null or not user.is_inside_tree():
		return false
	_left = _steel.orbit_seconds
	for index in range(_steel.orbit_blades):
		_add_blade(user.global_position + Vector3.UP * CHEST)
	# Planted blades nearby fly in and join the ring.
	for shard in SteelShard.planted_for(user):
		if _blades.size() >= _steel.orbit_max_blades:
			break
		if shard.global_position.distance_to(user.global_position) <= _steel.orbit_join_radius:
			SteelMoves.streak(shard.global_position, user.global_position + Vector3.UP * CHEST, _steel.steel_color, 0.25)
			_add_blade(shard.global_position)
			shard.consume()
	_update_ring(0.0)
	Sound.play(&"blade_ring", user.global_position + Vector3.UP, 0.0, 0.1)
	return true

## How many blades are circling right now (tests, HUD).
func get_blade_count() -> int:
	return _blades.size()

func can_recast() -> bool:
	return _steel != null and _age > 0.15 and not _blades.is_empty()

## Launches every remaining blade at the aim.
func recast(aim: AimContext) -> void:
	if not can_recast():
		return
	var target := Vector3.ZERO
	if aim != null:
		target = aim.target_position if aim.has_target_position else aim.origin + aim.direction * 30.0
	for blade in _blades:
		if not is_instance_valid(blade):
			continue
		var from := blade.global_position
		var direction := (target - from).normalized() if aim != null and target.distance_to(from) > 0.5 else -user.global_transform.basis.z
		SteelShard.throw(user, from, direction * LAUNCH_SPEED, LAUNCH_LIFE, _steel.orbit_launch_damage, _steel, _steel.plant_seconds, _steel.steel_color, true)
		blade.queue_free()
	_blades.clear()
	Sound.play(&"whip_crack", user.global_position + Vector3.UP, -2.0, 0.1)
	_end()

func _physics_process(delta: float) -> void:
	if _steel == null:
		return
	if not is_instance_valid(user) or not user.is_inside_tree():
		_end()
		return
	_age += delta
	_left -= delta
	if _left <= 0.0:
		_end()
		return
	_update_ring(delta)
	_cut()
	_block_projectiles()
	if _blades.is_empty():
		_end()

func _add_blade(at: Vector3) -> void:
	var root := Vfx.scene_root()
	var blade := SteelShard.make_prop("Shard")
	if root == null or blade == null:
		return
	blade.scale = Vector3.ONE * 1.4
	root.add_child(blade)
	blade.global_position = at
	_blades.append(blade)

func _update_ring(delta: float) -> void:
	_spin += delta * SPIN_RATE
	var center := user.global_position + Vector3.UP * CHEST
	var count := _blades.size()
	for index in range(count):
		var blade := _blades[index]
		if not is_instance_valid(blade):
			continue
		var angle := _spin + TAU * float(index) / float(count)
		var offset := Vector3(cos(angle), 0.15 * sin(angle * 2.0), sin(angle)) * _steel.orbit_radius
		var wanted := center + offset
		# Joining blades fly in instead of snapping onto the ring.
		blade.global_position = blade.global_position.lerp(wanted, clampf(delta * 14.0, 0.0, 1.0)) if delta > 0.0 and blade.global_position.distance_to(wanted) > 0.6 else wanted
		var tangent := Vector3(-sin(angle), 0.0, cos(angle))
		blade.look_at(blade.global_position + tangent, Vector3.UP)

## Enemies in the ring's band take a cut, each at most every orbit_hit_interval.
func _cut() -> void:
	var center := user.global_position + Vector3.UP * CHEST
	var now := GameClock.now_msec()
	for target in SteelMoves.enemies_near(user, center, _steel.orbit_radius + 0.7):
		var id := target.get_instance_id()
		if now < int(_next_hit.get(id, 0)):
			continue
		_next_hit[id] = now + int(_steel.orbit_hit_interval * 1000.0)
		var away := target.global_position - user.global_position
		DamageService.apply_hit(target, _steel.orbit_damage, user, away, 2.0, 0.0, 0.15, _steel.steel_color, 0.8)
		Vfx.burst(target.global_position + Vector3.UP, _steel.steel_color, 8, 4.0, 0.04, 0.25, 0.0, away.normalized(), 60.0)
		Sound.play(&"metal_impact", target.global_position + Vector3.UP, -6.0, 0.15)

## An enemy projectile reaching the ring is stopped by a blade, which is spent.
func _block_projectiles() -> void:
	var center := user.global_position + Vector3.UP * CHEST
	for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
		if _blades.is_empty():
			return
		var projectile := node as ElementalProjectile
		if projectile == null or projectile.is_queued_for_deletion() or projectile.get_owner_node() == user:
			continue
		var owner_node := projectile.get_owner_node()
		var owner_health := HealthComponent.find_on(owner_node) if is_instance_valid(owner_node) else null
		if owner_health != null and not DamageService.can_damage(user, owner_health):
			continue  # a teammate's shot
		if projectile.global_position.distance_to(center) > _steel.orbit_radius + 0.6:
			continue
		var blade: Node3D = _blades.pop_back()
		Vfx.burst(projectile.global_position, _steel.steel_color, 14, 5.0, 0.06, 0.3, 0.0, Vector3.UP, 180.0)
		Sound.play(&"blade_ring", projectile.global_position, -2.0, 0.1)
		projectile.queue_free()
		if is_instance_valid(blade):
			blade.queue_free()

func _end() -> void:
	if _steel == null:
		return
	var color := _steel.steel_color
	_steel = null
	for blade in _blades:
		if is_instance_valid(blade):
			Vfx.burst(blade.global_position, color, 4, 2.5, 0.04, 0.2, 0.0, Vector3.UP, 180.0)
			blade.queue_free()
	_blades.clear()
	finish()

func cancel() -> void:
	if _steel != null:
		_end()
	else:
		super.cancel()
