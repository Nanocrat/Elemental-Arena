class_name IceTrack
extends Node3D
## Rollercoaster-style ice track laid down by a Water bender riding an ice rail.
## Segments are solid only on the water-surface layer (2), so only Water benders can ride them.

const WATER_SURFACE_LAYER: int = 2
const SEGMENT_LIFETIME: float = 5.0
const WIDTH: float = 0.95
const THICKNESS: float = 0.14

static var _deck_material: StandardMaterial3D
static var _rail_material: StandardMaterial3D

var _last_point: Vector3
var _has_point: bool = false
var _segment_count: int = 0

func _ready() -> void:
	if _deck_material == null:
		_deck_material = StandardMaterial3D.new()
		_deck_material.albedo_color = Color(0.72, 0.9, 1.0, 0.75)
		_deck_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_deck_material.roughness = 0.05
		_deck_material.metallic = 0.25
		_deck_material.emission_enabled = true
		_deck_material.emission = Color(0.45, 0.75, 1.0)
		_deck_material.emission_energy_multiplier = 0.35
		_rail_material = StandardMaterial3D.new()
		_rail_material.albedo_color = Color(0.88, 0.97, 1.0)
		_rail_material.roughness = 0.1
		_rail_material.emission_enabled = true
		_rail_material.emission = Color(0.6, 0.9, 1.0)
		_rail_material.emission_energy_multiplier = 0.9

## Adds track from the previous point to `point` (the rider's feet).
func add_point(point: Vector3) -> void:
	if not _has_point:
		_last_point = point
		_has_point = true
		return
	var delta := point - _last_point
	if delta.length() < 0.05:
		return
	_build_segment(_last_point, point)
	_last_point = point

func _build_segment(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to) + 0.08
	var forward := (to - from).normalized()
	var flat := Vector3(forward.x, 0.0, forward.z)
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.97 else Vector3.FORWARD
	var basis := Basis.looking_at(forward, up)
	var centre := (from + to) * 0.5 - basis.y * THICKNESS * 0.5
	var segment := StaticBody3D.new()
	segment.collision_layer = 0
	segment.collision_mask = 0
	segment.set_collision_layer_value(WATER_SURFACE_LAYER, true)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(WIDTH, THICKNESS, length)
	shape.shape = box
	segment.add_child(shape)
	# Only the look grows in and melts: the body itself never moves or scales. (Animating a
	# StaticBody's transform every frame made physics re-test it against the whole level; with a
	# Water bot railing in the Grand Dojo that cost 80+ ms per physics step.)
	var look := Node3D.new()
	segment.add_child(look)
	var deck := MeshInstance3D.new()
	var deck_mesh := BoxMesh.new()
	deck_mesh.size = box.size
	deck_mesh.material = _deck_material
	deck.mesh = deck_mesh
	deck.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	look.add_child(deck)
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rail_mesh := BoxMesh.new()
		rail_mesh.size = Vector3(0.06, 0.08, length)
		rail_mesh.material = _rail_material
		rail.mesh = rail_mesh
		rail.position = Vector3(side * WIDTH * 0.5, THICKNESS * 0.5 + 0.04, 0.0)
		rail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		look.add_child(rail)
	add_child(segment)
	segment.global_transform = Transform3D(basis, centre)
	_segment_count += 1
	if _segment_count % 4 == 0 and flat.length() > 0.1:
		_add_support(centre)
	look.scale = Vector3(0.3, 1.0, 1.0)
	var tween := look.create_tween()
	tween.tween_property(look, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(SEGMENT_LIFETIME)
	# Melting: no longer solid (one change, not one per frame), then shrink away.
	tween.tween_callback(func() -> void: shape.set_deferred("disabled", true))
	tween.tween_property(look, "scale", Vector3(0.05, 0.3, 1.0), 0.5).set_ease(Tween.EASE_IN)
	tween.tween_callback(segment.queue_free)

## Rollercoaster strut from the track down to the ground (visual only).
func _add_support(top: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 30.0, 1))
	if hit.is_empty():
		return
	var height := top.y - (hit.position as Vector3).y
	if height < 0.6:
		return
	var strut := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.05
	mesh.bottom_radius = 0.09
	mesh.height = height
	mesh.radial_segments = 6
	mesh.material = _rail_material
	strut.mesh = mesh
	add_child(strut)
	strut.global_position = (top + (hit.position as Vector3)) * 0.5
	var tween := strut.create_tween()
	tween.tween_interval(SEGMENT_LIFETIME + 0.1)
	tween.tween_property(strut, "scale", Vector3(0.1, 1.0, 0.1), 0.5)
	tween.tween_callback(strut.queue_free)

## Called when the rider leaves the rail; the node frees itself after the last segment melts.
func finish() -> void:
	get_tree().create_timer(SEGMENT_LIFETIME + 1.0, false).timeout.connect(queue_free)
