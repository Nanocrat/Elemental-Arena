class_name TechniqueShot
extends ElementalProjectile
## A shot thrown by a TechniqueExecutor beat (D90): it can pierce, home, hang in the air at the end of its flight, come
## back to its thrower, stick where it lands and burst. Bots, catches and mirrors see it as any other projectile.

enum Phase { OUT, STAYING, BACK }

var data: Dictionary
var executor: TechniqueExecutor
var move: TechniqueDefinition
var scale_by: float = 1.0
var phase: Phase = Phase.OUT
var stuck: bool = false
var _radius: float = 0.4
var _flown: float = 0.0
var _reach: float = 20.0
var _stay_left: float = 0.0
var _struck: Dictionary = {}
var _props_hit: Dictionary = {}
var _prop: Node3D
var _spin: Vector3
var _loop: VfxPlayer

func setup(from: TechniqueExecutor, beat: Dictionary, power: float) -> void:
	executor = from
	move = from.tech
	data = beat
	scale_by = power
	_radius = float(beat.get("r", 0.4))
	_reach = float(beat.get("life", 20.0))
	_stay_left = float(beat.get("stay", 0.0))
	configure(from.body, float(beat.get("dmg", 8.0)) * power, 99.0, Vector3.ZERO, Vector3.DOWN * float(beat.get("fall", 0.0)), move.hit_color)
	configure_reaction(from.blow(beat))
	collision_layer = 0
	collision_mask = 0

func _ready() -> void:
	add_to_group(GROUP)
	Vfx.glide(self)
	var size := float(data.get("size", 1.0))
	if data.has("recipe"):
		_loop = VfxSpawner.play(VfxSpawner.load_recipe(String(data.recipe)), Transform3D.IDENTITY, size, self)
	if data.has("tether"):
		_line = MeshInstance3D.new()
		_line.mesh = ImmediateMesh.new()
		_line.top_level = true
		_line.material_override = load("res://resources/vfx/materials/paint_ink_stroke.tres") as Material
		add_child(_line)
	if data.has("prop"):
		_prop = TechniqueProps.make(StringName(data.prop), size)
		add_child(_prop)
		_spin = data.get("spin", Vector3.ZERO)

var _line: MeshInstance3D

## The arm of shadow between the hand that threw it and the hand that grabs.
func _process(_delta: float) -> void:
	if _line == null or not is_instance_valid(_owner_node):
		return
	_line.global_transform = Transform3D.IDENTITY
	var ribbon := _line.mesh as ImmediateMesh
	ribbon.clear_surfaces()
	var from := VfxSockets.position_of(_owner_node, &"hand_r")
	var to := get_global_transform_interpolated().origin
	var eye := get_viewport().get_camera_3d()
	if eye == null or from.distance_to(to) < 0.2:
		return
	var side := (to - from).cross(eye.global_position - from).normalized()
	ribbon.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for step in range(13):
		var k := step / 12.0
		var bend := side * sin(k * TAU + _age * 14.0) * 0.12 * sin(k * PI)
		var wide := lerpf(0.1, 0.26, k)
		for edge: float in [-1.0, 1.0]:
			ribbon.surface_set_color(Color(0.05, 0.02, 0.09))
			ribbon.surface_set_uv(Vector2(k, edge * 0.5 + 0.5))
			ribbon.surface_add_vertex(from.lerp(to, k) + bend + side * wide * edge)
	ribbon.surface_end()

func _physics_process(delta: float) -> void:
	if _spent:
		return
	if start_position == Vector3.INF:
		start_position = global_position
	if not is_instance_valid(_owner_node):
		queue_free()
		return
	_age += delta
	if _prop != null and not stuck:
		_prop.rotate_object_local(Vector3.RIGHT, _spin.x * delta)
		_prop.rotate_object_local(Vector3.UP, _spin.y * delta)
		_prop.rotate_object_local(Vector3.BACK, _spin.z * delta)
	match phase:
		Phase.STAYING:
			_stay_left -= delta
			if _stay_left <= 0.0:
				_finish_stay()
			return
		Phase.BACK:
			var home := _owner_node.global_position + Vector3.UP * 1.1
			velocity = (home - global_position).normalized() * float(data.get("speed", 20.0)) * 1.25
			if global_position.distance_to(home) < 1.1:
				vanish(0.5)
				return
		Phase.OUT:
			if _home_target != null:
				_steer(delta)
			velocity += _gravity * delta
	var from := global_position
	var to := from + velocity * delta
	_flown += from.distance_to(to)
	if velocity.length_squared() > 0.01:
		look_at(global_position + velocity.normalized(), Vector3.UP if absf(velocity.normalized().y) < 0.98 else Vector3.FORWARD)
	if _strike_along(from, to):
		return
	if phase == Phase.OUT:
		var wall := SteelShard.world_ray(_owner_node, from, to, CombatQuery.collect_rids(_owner_node))
		if not wall.is_empty():
			global_position = wall.position + wall.normal * 0.1
			_land(true)
			return
	global_position = to
	if phase == Phase.OUT and _flown >= _reach:
		_land(false)

## True when it is spent on somebody.
func _strike_along(from: Vector3, to: Vector3) -> bool:
	var props := _props_hit.size()
	# Props are met by its middle, not by the generous radius that catches fighters: it flies between two pillars.
	for along: float in [0.25, 0.75]:
		TechniqueExecutor.touch_map(_owner_node, from.lerp(to, along), 0.15 + from.distance_to(to) * 0.25, _damage, _definition, velocity, _props_hit)
	if _props_hit.size() > props and not bool(data.get("pierce", false)) and phase == Phase.OUT:
		_land(true)
		return true
	for target in SteelMoves.enemies_near(_owner_node, (from + to) * 0.5, _radius + from.distance_to(to) * 0.5 + 0.35):
		var id := target.get_instance_id()
		if _struck.has(id):
			continue
		_struck[id] = true
		var met := _met_duelist(target)
		if met == Duelist.Meet.CAUGHT:
			vanish(0.4)
			return true
		if met == Duelist.Meet.SLIPPED:
			continue
		global_position = target.global_position + Vector3.UP
		if is_instance_valid(executor):
			executor.shot_struck(self, target)
		else:
			_blow_on(target)
		_show_impact()
		if not bool(data.get("pierce", false)):
			_burst(target)
			vanish(0.0)
			return true
	return false

func _blow_on(target: Node3D) -> void:
	DamageService.apply_ability_hit(target, _damage, _owner_node, velocity, _definition, _impact_color, 1.0, _definition.freeze_seconds)

func _show_impact() -> void:
	VfxSpawner.play_at(String(data.get("impact", "%s/pop" % DuelFx.element_id(_owner_node))), global_position, maxf(_radius * 2.2, 0.8), -velocity.normalized())
	Sound.play(StringName(data.get("hit_sound", "")), global_position, -3.0, 0.1)

## The end of the way out: against a wall, or as far as it flies.
func _land(wall: bool) -> void:
	if bool(data.get("back", false)) and _stay_left <= 0.0:
		recall()
		return
	if _stay_left > 0.0:
		phase = Phase.STAYING
		stuck = wall or bool(data.get("stick", false))
		velocity = Vector3.ZERO
		return
	_show_impact()
	_burst(null)
	vanish(0.0)

func _finish_stay() -> void:
	if bool(data.get("back", false)):
		recall()
	else:
		_burst(null)
		vanish(0.2)

## Flies home, through whoever stands between.
func recall() -> void:
	if phase == Phase.BACK or _spent:
		return
	phase = Phase.BACK
	stuck = false
	_home_target = null
	_struck.clear()
	data = data.duplicate()
	for key: String in ["dmg", "kb", "ku", "stun"]:   # the way home hits differently
		if data.has("back_" + key):
			data[key] = data["back_" + key]
	_damage = float(data.get("dmg", 8.0)) * scale_by
	if is_instance_valid(executor) and executor.tech != null:
		configure_reaction(executor.blow(data))
	Sound.play(&"whoosh", global_position, -6.0, 0.2)

func burst_now() -> void:
	_burst(null)
	vanish(0.0)

func _burst(direct: Node3D) -> void:
	var radius := float(data.get("burst", 0.0))
	if radius <= 0.0:
		return
	var at := global_position
	TechniqueExecutor.touch_map(_owner_node, at, radius, float(data.get("burst_dmg", 8.0)) * scale_by, _definition, velocity, _props_hit)
	for target in SteelMoves.enemies_near(_owner_node, at, radius):
		if target != direct:
			DamageService.apply_ability_hit(target, float(data.get("burst_dmg", 8.0)) * scale_by, _owner_node, target.global_position - at, _definition, _impact_color, 1.0, _definition.freeze_seconds)
	VfxSpawner.play_at(String(data.get("burst_fx", "%s/pop" % DuelFx.element_id(_owner_node))), at, radius)
	Vfx.ring(at, radius, _impact_color, 0.35, 0.25, DuelFx.element_id(_owner_node))
	Sound.play(StringName(data.get("burst_sound", "nova")), at, -1.0, 0.08)
	GameFeel.shake(0.2 + radius * 0.06, at)

func deflect(new_owner: Node3D, new_velocity: Vector3, damage_multiplier: float = 1.0) -> void:
	super.deflect(new_owner, new_velocity, damage_multiplier)
	executor = null
	phase = Phase.OUT
	_struck.clear()
	_flown = 0.0
	data = data.duplicate()
	data.erase("back")
	data.erase("stay")
	_stay_left = 0.0

func vanish(puff: float) -> void:
	if _spent:
		return
	_spent = true
	if puff > 0.0:
		VfxSpawner.play_at("%s/flick" % DuelFx.element_id(_owner_node), global_position, puff)
	if is_instance_valid(_loop):
		var at := _loop.global_transform
		remove_child(_loop)
		Vfx.scene_root().add_child(_loop)
		_loop.global_transform = at
		_loop.stop(0.12)
	queue_free()
