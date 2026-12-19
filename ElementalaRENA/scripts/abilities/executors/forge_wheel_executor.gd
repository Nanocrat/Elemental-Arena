class_name ForgeWheelExecutor
extends AbilityExecutor
## The Forge Wheel (Steel's ultimate, D56). A ring of `blade_count` big blades rises around the
## enemy nearest the aim (the tell: `wheel_form_seconds`, the ring glows on the ground), then
## closes in over `wheel_close_seconds`. An enemy that touches a standing blade takes
## `wheel_cross_damage` and is thrown out (they're free after that); one still inside the final
## ring at the end takes `wheel_crush_damage`. Any hit from an enemy knocks a blade out (each blade
## is a breakable "structure"), leaving a gap to walk out through.
## Online: a blade breaks on the machine where the hit on it resolves (see Technical Debt).

const BLADE_HEALTH: float = 1000.0
## How close (along the ring) a standing blade has to be to block, in metres.
const BLADE_REACH: float = 1.0
const SPIN_SPEED: float = 0.5

var _steel: SteelDefinition
var _center: Vector3
var _blades: Array[Node3D] = []
var _angles: Array[float] = []
var _done: Dictionary = {}
var _age: float = 0.0
var _marker: Node3D
var danger_center: Vector3
var danger_radius: float = 0.0

func activate(aim: AimContext) -> bool:
	_steel = definition as SteelDefinition
	if _steel == null or aim == null or user == null or not user.is_inside_tree():
		return false
	var target := SteelMoves.pick_enemy(user, aim, _steel.wheel_range, -0.2)
	if target != null:
		_center = target.global_position
	else:
		var forward := Vector3(aim.direction.x, 0.0, aim.direction.z).normalized()
		_center = user.global_position + forward * 6.0
	var ground := CombatQuery.ground_below(user, _center + Vector3.UP, null, 2.0, 10.0)
	if not ground.is_empty():
		_center = ground.position as Vector3
	var count := _steel.blade_count
	for index in range(count):
		_angles.append(TAU * float(index) / float(count))
		_blades.append(_make_blade())
	_marker = Vfx.telegraph(_center, _steel.wheel_radius, _steel.steel_color)
	danger_center = _center
	danger_radius = _steel.wheel_radius
	add_to_group(&"danger_zone")
	_place_blades(_steel.wheel_radius, 0.0)
	Sound.play(&"blade_ring", _center + Vector3.UP, 4.0, 0.0)
	return true

func _physics_process(delta: float) -> void:
	if _steel == null:
		return
	_age += delta
	var forming := _age < _steel.wheel_form_seconds
	var t := clampf((_age - _steel.wheel_form_seconds) / _steel.wheel_close_seconds, 0.0, 1.0)
	var radius := lerpf(_steel.wheel_radius, _steel.wheel_final_radius, t * t * (3.0 - 2.0 * t))
	danger_radius = radius
	var rise := clampf(_age / maxf(_steel.wheel_form_seconds, 0.01), 0.0, 1.0)
	_place_blades(radius, rise)
	if not forming:
		_check_contact(radius)
	if t >= 1.0:
		_crush(radius)

func _place_blades(radius: float, rise: float) -> void:
	for index in range(_blades.size()):
		var blade := _blades[index]
		if not is_instance_valid(blade):
			continue
		var angle := _angles[index] + _age * SPIN_SPEED
		var spot := _center + Vector3(cos(angle), 0.0, sin(angle)) * radius
		blade.global_position = spot + Vector3.DOWN * (1.0 - rise) * 2.2
		blade.global_rotation = Vector3(0.0, -angle, 0.0)

## Enemies reaching the ring: blocked by a standing blade = hit and thrown out; a gap = free.
func _check_contact(radius: float) -> void:
	var source := user if is_instance_valid(user) else null
	for target in SteelMoves.enemies_near(user, _center + Vector3.UP, radius + 1.0):
		if _done.has(target.get_instance_id()):
			continue
		var offset := target.global_position - _center
		offset.y = 0.0
		if offset.length() < radius - 0.5:
			continue
		_done[target.get_instance_id()] = true
		var angle := atan2(offset.z, offset.x)
		if _blade_near(angle, radius):
			DamageService.apply_hit(target, _steel.wheel_cross_damage, source, offset, 14.0, 7.0, 0.6,
				_steel.steel_color, 1.6)
			Vfx.burst(target.global_position + Vector3.UP, _steel.steel_color, 24, 6.0, 0.05, 0.35, 0.0, offset.normalized(), 50.0)
			Sound.play(&"metal_impact", target.global_position + Vector3.UP, 0.0, 0.1)

func _blade_near(angle: float, radius: float) -> bool:
	for index in range(_blades.size()):
		if not is_instance_valid(_blades[index]):
			continue
		var blade_angle := _angles[index] + _age * SPIN_SPEED
		var gap := absf(wrapf(angle - blade_angle, -PI, PI)) * radius
		if gap < BLADE_REACH:
			return true
	return false

func _crush(radius: float) -> void:
	var source := user if is_instance_valid(user) else null
	for target in SteelMoves.enemies_near(user, _center + Vector3.UP, radius + 0.4):
		if _done.has(target.get_instance_id()):
			continue
		DamageService.apply_hit(target, _steel.wheel_crush_damage, source, Vector3.ZERO, 4.0, 9.0, 0.8,
			_steel.steel_color, 2.5)
	Vfx.burst(_center + Vector3.UP, _steel.steel_color, 60, 10.0, 0.07, 0.5, -4.0, Vector3.UP, 180.0)
	Vfx.flash_light(_center + Vector3.UP, _steel.steel_color, 8.0, 10.0, 0.4)
	Vfx.ring(_center, radius * 3.0, _steel.steel_color, 0.4, 0.5)
	Sound.play(&"metal_impact", _center + Vector3.UP, 6.0, 0.0)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.6, _center)
	_end()

## One wheel blade: the Shard art scaled up and stood point-up, on a breakable hurtbox.
func _make_blade() -> Node3D:
	var root := Vfx.scene_root()
	var body := StaticBody3D.new()
	body.collision_layer = HealthComponent.HURTBOX_MASK
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 2.4
	shape.shape = capsule
	shape.position = Vector3.UP * 1.2
	body.add_child(shape)
	var art := SteelShard.make_prop("Shard")
	if art != null:
		body.add_child(art)
		art.scale = Vector3.ONE * 4.2
		art.rotation = Vector3(PI * 0.5, 0.0, 0.0)   # point up
		art.position = Vector3.UP * 0.9
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = BLADE_HEALTH
	body.add_child(health)
	body.add_to_group(&"structures")
	root.add_child(body)
	health.damaged.connect(_on_blade_damaged.bind(body))
	return body

## Any hit from someone other than Steel knocks the blade out.
func _on_blade_damaged(_amount: float, source: Node, blade: Node3D) -> void:
	if not is_instance_valid(blade) or (source != null and DamageService.find_movement(source) == user):
		return
	Vfx.burst(blade.global_position + Vector3.UP, _steel.steel_color if _steel != null else Color.WHITE, 16, 5.0, 0.05, 0.3, -8.0, Vector3.UP, 120.0)
	Sound.play(&"metal_impact", blade.global_position + Vector3.UP, -2.0, 0.2)
	blade.queue_free()

func _end() -> void:
	for blade in _blades:
		if is_instance_valid(blade):
			blade.queue_free()
	_blades.clear()
	if is_instance_valid(_marker):
		_marker.queue_free()
	_steel = null
	finish()

func cancel() -> void:
	if _steel != null:
		_end()
	else:
		super.cancel()
