class_name FighterStatusIndicator
extends Node3D
## Floating status markers above a fighter's head, always turned to the camera:
## a flickering fire orb while burning (left) and one violet orb per Static stack (right),
## filling up toward the discharge.

const HEIGHT: float = 2.25
const FIRE: Color = Color(1.0, 0.5, 0.12)
const STATIC: Color = Color(0.72, 0.64, 1.0)

var _fire: Node3D
var _fire_core: MeshInstance3D
var _static_orbs: Array[MeshInstance3D] = []
var _static_count: int = 0
var _static_max: int = 5
var _time: float = 0.0
var _arc_left: float = 0.0
## Shadow's Dread reuses the stack orbs, dark violet and without arcs.
const DREAD: Color = Color(0.5, 0.18, 0.85)
var _dread_mode: bool = false

static func for_fighter(fighter: Node3D) -> FighterStatusIndicator:
	var existing := fighter.get_node_or_null("StatusIndicator") as FighterStatusIndicator
	if existing != null:
		return existing
	var created := FighterStatusIndicator.new()
	created.name = "StatusIndicator"
	fighter.add_child(created)
	created.position = Vector3.UP * HEIGHT
	return created

func _ready() -> void:
	_build_fire()

func set_burning(on: bool) -> void:
	if on == _fire.visible:
		return
	_fire.visible = on
	if on:
		_fire.scale = Vector3.ONE * 0.2
		create_tween().tween_property(_fire, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Shows `count` of the `maximum - 1` slots that fill before a discharge.
func set_static(count: int, maximum: int = 5) -> void:
	_static_max = maxi(maximum, 2)
	while _static_orbs.size() < _static_max - 1:
		_static_orbs.append(_make_static_orb())
	for index in range(_static_orbs.size()):
		var orb := _static_orbs[index]
		var lit := index < count
		if lit and not orb.visible:
			orb.visible = true
			orb.scale = Vector3.ONE * 0.1
			orb.create_tween().tween_property(orb, "scale", Vector3.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		elif not lit:
			orb.visible = false
	_static_count = count

## Shows Dread stacks: one orb per stack up to the Night-blind threshold.
func set_dread(count: int, threshold: int = 4) -> void:
	_dread_mode = true
	set_static(count, threshold + 1)

## The stacks just discharged: burst every orb outward.
func pop_static() -> void:
	for orb in _static_orbs:
		if orb.visible:
			Vfx.burst(orb.global_position, STATIC, 6, 3.0, 0.04, 0.25, 0.0, Vector3.UP, 180.0)
		orb.visible = false
	_static_count = 0

func _process(delta: float) -> void:
	_time += delta
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		var to_camera := camera.global_position - global_position
		to_camera.y = 0.0
		if to_camera.length_squared() > 0.01:
			global_basis = Basis.looking_at(-to_camera.normalized(), Vector3.UP)
	if _fire.visible:
		var flicker := 1.0 + 0.12 * sin(_time * 23.0) + 0.06 * sin(_time * 37.0)
		_fire_core.scale = Vector3(1.0, 1.15, 1.0) * flicker
	# The fuller the Static, the more the orbs jitter and arc to each other.
	var tension := float(_static_count) / float(maxi(_static_max - 1, 1))
	for index in range(_static_orbs.size()):
		var orb := _static_orbs[index]
		if orb.visible:
			orb.position = _static_slot(index) + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * 0.015 * tension
	_arc_left -= delta
	if _static_count >= 2 and _arc_left <= 0.0 and not _dread_mode:
		_arc_left = lerpf(0.5, 0.12, tension)
		var a := randi() % _static_count
		var b := mini(a + 1, _static_count - 1)
		if a != b:
			LightningArc.strike(_static_orbs[a].global_position, _static_orbs[b].global_position, STATIC, 0.08, 0.012)

func _static_slot(index: int) -> Vector3:
	return Vector3(0.14 + index * 0.24, 0.0, 0.0)

func _make_static_orb() -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.065
	mesh.height = 0.13
	mesh.radial_segments = 10
	mesh.rings = 5
	var tint := DREAD if _dread_mode else STATIC
	var material := Vfx.glow_material(Color(tint, 1.0), 3.5, false)
	material.no_depth_test = true
	material.render_priority = 3
	mesh.material = material
	var orb := MeshInstance3D.new()
	orb.mesh = mesh
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.visible = false
	add_child(orb)
	orb.position = _static_slot(_static_orbs.size())
	# A faint halo makes each stack read from a distance.
	var halo_mesh := SphereMesh.new()
	halo_mesh.radius = 0.11
	halo_mesh.height = 0.22
	var halo_material := Vfx.glow_material(Color(tint, 0.35), 2.0)
	halo_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo_material.no_depth_test = true
	halo_mesh.material = halo_material
	var halo := MeshInstance3D.new()
	halo.mesh = halo_mesh
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	orb.add_child(halo)
	return orb

func _build_fire() -> void:
	_fire = Node3D.new()
	add_child(_fire)
	_fire.position = Vector3(-0.2, 0.0, 0.0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.1
	mesh.height = 0.2
	var material := Vfx.glow_material(Color(1.0, 0.75, 0.35, 1.0), 4.0, false)
	material.no_depth_test = true
	material.render_priority = 3
	mesh.material = material
	_fire_core = MeshInstance3D.new()
	_fire_core.mesh = mesh
	_fire_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire.add_child(_fire_core)
	var flames := CPUParticles3D.new()
	flames.amount = 14
	flames.lifetime = 0.35
	flames.local_coords = false
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	flames.emission_sphere_radius = 0.07
	flames.direction = Vector3.UP
	flames.spread = 20.0
	flames.initial_velocity_min = 0.6
	flames.initial_velocity_max = 1.2
	flames.gravity = Vector3(0.0, 1.0, 0.0)
	Vfx.style_glow_particles(flames, FIRE, 0.06)
	(flames.mesh.surface_get_material(0) as StandardMaterial3D).no_depth_test = true
	_fire.add_child(flames)
	flames.emitting = true
	_fire.visible = false
