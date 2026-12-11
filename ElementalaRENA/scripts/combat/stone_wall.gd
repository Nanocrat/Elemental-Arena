class_name StoneWall
extends MovableStone
# A plain static body: an AnimatableBody would hand anyone standing where it rises its (tween-driven,
# effectively huge) platform velocity and fling them into the sky. The rise launch is applied explicitly.
## Solid stone wall that bursts out of the ground, launches anyone standing on its footprint, then crumbles.

var _source: Node3D
var _definition: StoneWallDefinition
var _ground_position: Vector3
var _facing: Vector3
var _age: float = 0.0
var _crumbling: bool = false

## Earth's walls and pillars: a fighter knocked hard into one smashes through it (see smash()).
const BREAKABLE_GROUP: StringName = &"breakable_stone"
## Extra damage for being slammed through stone (on top of the wall-splat stun).
const SMASH_DAMAGE: float = 12.0

## Breaks a wall or pillar that `victim` was slammed into: the stone shatters and the victim takes damage.
## Online the smash is sent to every peer by node path (walls and pillars get deterministic names,
## see `stone_name`), so the stone breaks everywhere; only the host applies the damage.
static func smash(stone: Node3D, victim: Node3D, from_network: bool = false) -> void:
	if stone == null or not is_instance_valid(stone) or stone.is_queued_for_deletion():
		return
	var network := stone.get_tree().root.get_node_or_null(^"Network")
	var online := network != null and bool(network.call("is_online"))
	if online and not from_network:
		network.call("broadcast_smash", stone, victim)
	stone.remove_from_group(BREAKABLE_GROUP)
	var color: Color = stone.get_meta(&"stone_color", Color(0.42, 0.34, 0.26))
	var center := stone.global_position + Vector3.UP * 1.4
	var where := victim.global_position + Vector3.UP if victim != null else center
	Vfx.burst(where, color, 50, 10.0, 0.2, 0.9, -16.0, Vector3.UP, 120.0, true)
	Vfx.burst(center, color.darkened(0.2), 30, 6.0, 0.25, 0.9, -16.0, Vector3.UP, 90.0, true)
	Vfx.ring(stone.global_position, 3.0, color.lightened(0.3), 0.35)
	Sound.play(&"rock_crack", where, 6.0)
	var feel := stone.get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.45, where)
	if victim != null and (not online or bool(network.call("is_host"))):
		# The caster may already be freed (round over), so check the raw meta before typing it.
		var raw_source: Variant = stone.get_meta(&"stone_source") if stone.has_meta(&"stone_source") else null
		var owner_source: Node3D = raw_source as Node3D if is_instance_valid(raw_source) else null
		var source: Node = owner_source if owner_source != null and owner_source != victim else null
		if DamageService.apply_damage(victim, SMASH_DAMAGE, source):
			Vfx.damage_number(where + Vector3.UP * 0.7, SMASH_DAMAGE, color.lightened(0.4))
	stone.queue_free()

static var _stone_counts: Dictionary = {}

## A name for a new wall or pillar that every peer agrees on: casts are replayed in the same order
## on each machine, so "<kind>_<caster>_<n>" matches across the network.
static func stone_name(kind: String, caster: Node) -> String:
	var key := "%s_%s" % [kind, caster.name if caster != null else "none"]
	_stone_counts[key] = int(_stone_counts.get(key, 0)) + 1
	return "%s_%d" % [key, _stone_counts[key]]

## Every arena (round) starts counting again, on every peer at once.
static func reset_names() -> void:
	_stone_counts.clear()

func configure(source: Node3D, wall_definition: StoneWallDefinition, ground_position: Vector3, facing: Vector3) -> void:
	_source = source
	_definition = wall_definition
	_ground_position = ground_position
	_facing = facing

func is_crumbling() -> bool:
	return _crumbling

## The caster who raised this wall (null once they are gone).
func get_source() -> Node3D:
	return _source if is_instance_valid(_source) else null

## Finished rising out of the ground and not crumbling: Stone Command can move it.
func is_movable() -> bool:
	return not _crumbling and _definition != null and _age >= _definition.rise_seconds and is_inside_tree()

func get_width() -> float:
	return _definition.wall_width if _definition != null else 1.0

func get_thickness() -> float:
	return _definition.wall_thickness if _definition != null else 1.0

func get_stone_color() -> Color:
	return _definition.stone_color if _definition != null else Color(0.42, 0.34, 0.26)

## Points along the wall's length at chest height (for contact checks).
func footprint_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	var right := global_transform.basis.x.normalized()
	var width := get_width()
	for i in range(-2, 3):
		points.append(global_position + right * (width * 0.22 * i) + Vector3.UP * 1.0)
	return points

## Slides the wall to a new ground point (Stone Command); later crumbling sinks it from there.
func move_to(ground: Vector3) -> void:
	_ground_position = ground
	global_position = ground

func _ready() -> void:
	add_to_group(BREAKABLE_GROUP)
	set_meta(&"stone_color", _definition.stone_color)
	set_meta(&"stone_source", _source)
	collision_layer = 1
	collision_mask = 0
	var width := _definition.wall_width
	var height := _definition.wall_height
	var thickness := _definition.wall_thickness
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, height, thickness)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, height * 0.5, 0.0)
	add_child(collision)
	_build_visual(width, height, thickness)
	# Face the caster: local -Z points along the aim, so the wall spans local X.
	global_transform = Transform3D(Basis.looking_at(_facing, Vector3.UP), _ground_position - Vector3.UP * (height + 0.2))
	var tween := create_tween()
	tween.tween_property(self, "global_position", _ground_position, _definition.rise_seconds).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_on_rise()

func _physics_process(delta: float) -> void:
	_age += delta
	if not _crumbling and _definition.wall_lifetime > 0.0 and _age >= _definition.wall_lifetime:
		crumble()

func crumble() -> void:
	if _crumbling:
		return
	_crumbling = true
	remove_from_group(BREAKABLE_GROUP)
	Sound.play(&"rock_crack", global_position + Vector3.UP, -2.0)
	Vfx.burst(global_position + Vector3.UP * 0.4, _definition.stone_color, 24, 5.0, 0.18, 0.8, -12.0, Vector3.UP, 70.0, true)
	var tween := create_tween()
	tween.tween_property(self, "global_position", _ground_position - Vector3.UP * (_definition.wall_height + 0.3), 0.6).set_ease(Tween.EASE_IN)
	tween.tween_callback(queue_free)

func _on_rise() -> void:
	var color := _definition.stone_color
	var right := Basis.looking_at(_facing, Vector3.UP).x
	for i in range(-2, 3):
		var point := _ground_position + right * (_definition.wall_width * 0.22 * i)
		Vfx.burst(point + Vector3.UP * 0.2, color, 8, 6.0, 0.16, 0.7, -14.0, Vector3.UP, 50.0, true)
	Vfx.ring(_ground_position, _definition.wall_width * 0.6, color.lightened(0.35), 0.35)
	Sound.play(&"wall_rise", _ground_position + Vector3.UP, 3.0)
	var feel := get_tree().root.get_node_or_null(^"GameFeel")
	if feel != null:
		feel.call("shake", 0.35, _ground_position)
	# Anyone caught on the footprint gets launched up and shoved aside.
	var source := _source if is_instance_valid(_source) else null
	var already: Dictionary = {}
	for i in range(-1, 2):
		var center := _ground_position + right * (_definition.wall_width * 0.33 * i) + Vector3.UP
		for target in CombatQuery.targets_in_sphere(self, center, maxf(_definition.wall_thickness, 1.1), source):
			if already.has(target.get_instance_id()):
				continue
			already[target.get_instance_id()] = true
			var away := target.global_position - _ground_position
			var push := _facing * signf(away.dot(_facing) + 0.001)
			DamageService.apply_hit(target, _definition.rise_damage, source, push, 7.0, 11.0, 0.5, color.lightened(0.3), 1.0)

func _build_visual(width: float, height: float, thickness: float) -> void:
	var material := Vfx.rock_material(_definition.stone_color)
	var dark := Vfx.rock_material(_definition.stone_color.darkened(0.2))
	var main := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(width, height, thickness)
	box.material = material
	main.mesh = box
	main.position = Vector3(0.0, height * 0.5, 0.0)
	add_child(main)
	# Jagged slabs so it reads as torn-up rock rather than a box.
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var slab_count := int(width / 0.9)
	for index in range(slab_count):
		var slab := MeshInstance3D.new()
		var slab_mesh := BoxMesh.new()
		var slab_height := rng.randf_range(0.5, 1.3)
		slab_mesh.size = Vector3(rng.randf_range(0.7, 1.2), slab_height, thickness * rng.randf_range(1.05, 1.3))
		slab_mesh.material = dark if index % 2 == 0 else material
		slab.mesh = slab_mesh
		var x := lerpf(-width * 0.5 + 0.4, width * 0.5 - 0.4, float(index) / maxf(float(slab_count - 1), 1.0))
		slab.position = Vector3(x, height - 0.1 + slab_height * 0.3 * rng.randf(), 0.0)
		slab.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.25, 0.25))
		add_child(slab)
	for side in [-1.0, 1.0]:
		var chunk := MeshInstance3D.new()
		var chunk_mesh := BoxMesh.new()
		chunk_mesh.size = Vector3(1.0, height * 0.6, thickness * 1.4)
		chunk_mesh.material = dark
		chunk.mesh = chunk_mesh
		chunk.position = Vector3(side * width * 0.5, height * 0.3, 0.0)
		chunk.rotation.z = side * -0.2
		add_child(chunk)
