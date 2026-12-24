class_name TechniqueZone
extends Node3D
## A patch of ground (or air) a TechniqueExecutor beat leaves behind (D90): hurts, slows, pulls, roots or soaks enemies in
## it, may heal its owner, and may go off when it ends. Read by bots as a "danger_zone".

var user: Node3D
var danger_center: Vector3
var danger_radius: float = 0.0
var _data: Dictionary
var _move: AbilityDefinition
var _last: AbilityDefinition
var _left: float = 3.0
var _tick: float = 0.0
var _radius: float = 3.0
var _start_radius: float = 3.0
var _age: float = 0.0
var _seconds: float = 3.0
var _power: float = 1.0
var _loop: VfxPlayer
var _edge: Node3D

static func open(from: TechniqueExecutor, beat: Dictionary, at: Vector3, power: float) -> TechniqueZone:
	var root := Vfx.scene_root()
	if root == null:
		return null
	var zone := TechniqueZone.new()
	zone.user = from.body
	zone._data = beat
	zone._move = from.blow(beat)
	zone._last = from.blow({"dmg": 1.0, "kb": beat.get("end_kb", 4.0), "ku": beat.get("end_ku", 0.0), "stun": beat.get("end_stun", 0.3),
			"kd": beat.get("end_kd", 0.0), "freeze": beat.get("end_freeze", 0.0), "id": "end"})
	zone._power = power
	zone._seconds = float(beat.get("secs", 3.0))
	zone._left = zone._seconds
	zone._start_radius = float(beat.get("r", 3.0))
	root.add_child(zone)
	zone.global_position = at
	return zone

func _ready() -> void:
	add_to_group(&"danger_zone")
	_radius = _start_radius
	var element := DuelFx.element_id(user)
	if bool(_data.get("edge", true)):
		_edge = Vfx.telegraph(global_position, _start_radius, ElementFx.color_of(element), element)
		if _edge != null:
			_edge.reparent(self)
	if _data.has("recipe"):
		_loop = VfxSpawner.play(VfxSpawner.load_recipe(String(_data.recipe)), Transform3D.IDENTITY, float(_data.get("size", _start_radius)), self)

func _physics_process(delta: float) -> void:
	if not is_instance_valid(user) or (HealthComponent.find_on(user) != null and not HealthComponent.find_on(user).is_alive()):
		queue_free()
		return
	_age += delta
	_left -= delta
	_radius = _start_radius + float(_data.get("grow", 0.0)) * minf(_age / _seconds, 1.0)
	if _edge != null and _data.has("grow"):
		_edge.scale = Vector3.ONE * (_radius / _start_radius)
	if bool(_data.get("follow", false)):
		global_position = user.global_position
	danger_center = global_position
	danger_radius = _radius
	if _data.has("fence"):
		_guard_fence(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick += float(_data.get("every", 0.4))
		_touch_all()
	if _left <= 0.0:
		_end()

var _inside: Dictionary = {}
var _props_hit: Dictionary = {}
var _spark: float = 0.0
## The fence bites each fighter at most once per FENCE_REST: being thrown back through it isn't a second crossing.
const FENCE_REST: float = 0.7
var _bitten: Dictionary = {}

## Stormcage: whoever is in may stay in; crossing the posts either way costs `fence` damage and throws them back.
func _guard_fence(delta: float) -> void:
	_spark -= delta
	if _spark <= 0.0:
		_spark = 0.11
		var post := randi() % 6
		var here := global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * post / 6.0) * _radius
		var there := global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * (post + 1) / 6.0) * _radius
		var up := Vector3.UP * randf_range(0.5, 1.7)
		LightningArc.strike(here + up, there + up, _move.hit_color, 0.14, 0.05)
	for target in SteelMoves.enemies_near(user, global_position + Vector3.UP, _radius + 2.5):
		var out := target.global_position - global_position
		out.y = 0.0
		var id := target.get_instance_id()
		var within := out.length() < _radius - 0.15
		if _age < float(_bitten.get(id, 0.0)):
			continue
		if _inside.has(id) and _inside[id] != within and absf(out.length() - _radius) < 1.4:
			DamageService.apply_ability_hit(target, float(_data.fence), user, -out if not within else out, _move, _move.hit_color)
			VfxSpawner.play_at("lightning/bolt_hit", target.global_position + Vector3.UP, 1.4)
			Sound.play(&"zap", target.global_position, 0.0, 0.1)
			_bitten[id] = _age + FENCE_REST
			_inside[id] = not within   # back to the side they came from
			continue
		_inside[id] = within

func _touch_all() -> void:
	TechniqueExecutor.touch_map(user, global_position, _radius, float(_data.get("dmg", 0.0)) * _power, _move, Vector3.UP, _props_hit)
	var puppet := (user as CharacterMovement).net_puppet
	var pull := float(_data.get("pull", 0.0))
	for target in SteelMoves.enemies_near(user, global_position + Vector3.UP, _radius):
		var inward := global_position - target.global_position
		inward.y = 0.0
		var amount := float(_data.get("dmg", 0.0)) * _power
		if amount > 0.0 or pull > 0.0:
			var push := inward if pull > 0.0 else -inward
			DamageService.apply_hit(target, maxf(amount, 0.1), user, push, pull * clampf(inward.length() / 2.0, 0.0, 1.0),
					float(_data.get("lift", 0.0)), float(_data.get("stun", 0.0)), _move.hit_color, 0.35)
		if not (target as CharacterMovement != null and Duelist.of(target) != null and Duelist.of(target).is_evading()):
			TechniqueExecutor.afflict(target, _data, puppet)
	if _data.has("heal") and user.global_position.distance_to(global_position) <= _radius:
		var health := HealthComponent.find_on(user)
		if health != null and not HealthComponent.is_damage_blocked():
			health.heal(float(_data.heal))

func _end() -> void:
	var amount := float(_data.get("end_dmg", 0.0)) * _power
	var reach := float(_data.get("end_r", _radius))
	if amount > 0.0:
		for target in SteelMoves.enemies_near(user, global_position + Vector3.UP, reach):
			var push := target.global_position - global_position
			if bool(_data.get("end_pull", false)):
				push = -push
			DamageService.apply_ability_hit(target, amount, user, push, _last, _last.hit_color, 1.0, _last.freeze_seconds)
		if _data.has("end_spikes"):
			Vfx.rock_spikes(global_position, reach * 0.8, int(_data.end_spikes), Color(0.45, 0.37, 0.28), 2.0, 0.6)
		VfxSpawner.play_at(String(_data.get("end_fx", "%s/pop" % DuelFx.element_id(user))), global_position + Vector3.UP * 0.2, float(_data.get("end_size", reach)))
		Vfx.ring(global_position, reach, _last.hit_color, 0.4, 0.25, DuelFx.element_id(user))
		Sound.play(StringName(_data.get("end_sound", "nova")), global_position, 1.0, 0.06)
		GameFeel.shake(0.4, global_position)
	if is_instance_valid(_loop):
		_loop.stop(0.2)
	queue_free()
