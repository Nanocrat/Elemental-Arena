class_name FireCometVisual
extends Node3D
## Look of Fire's punched fireballs: a white-hot core stretched along the flight path inside a
## flickering orange flame shell, shedding a tapering ember tail. The parent projectile faces
## its velocity (-Z forward), so everything stretches back along +Z.

@export var flame_color: Color = Color(1.0, 0.42, 0.08)
@export var core_color: Color = Color(1.0, 0.9, 0.55)

var _shell: MeshInstance3D
var _time: float = 0.0

func _ready() -> void:
	var core_mesh := SphereMesh.new()
	core_mesh.radius = 0.16
	core_mesh.height = 0.32
	core_mesh.radial_segments = 10
	core_mesh.rings = 5
	core_mesh.material = Vfx.glow_material(core_color, 4.0, false)
	var core := MeshInstance3D.new()
	core.mesh = core_mesh
	core.scale = Vector3(1.0, 1.0, 1.9)
	core.position.z = 0.08
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	var shell_mesh := SphereMesh.new()
	shell_mesh.radius = 0.27
	shell_mesh.height = 0.54
	shell_mesh.radial_segments = 8
	shell_mesh.rings = 4
	var shell_material := Vfx.glow_material(Color(flame_color, 0.55), 2.5)
	shell_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shell_mesh.material = shell_material
	_shell = MeshInstance3D.new()
	_shell.mesh = shell_mesh
	_shell.position.z = 0.18
	_shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shell)
	var tail := CPUParticles3D.new()
	tail.amount = 34
	tail.lifetime = 0.22
	tail.local_coords = false
	tail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	tail.emission_sphere_radius = 0.12
	tail.direction = Vector3(0.0, 0.0, 1.0)
	tail.spread = 14.0
	tail.initial_velocity_min = 1.0
	tail.initial_velocity_max = 2.5
	tail.gravity = Vector3(0.0, 1.5, 0.0)
	Vfx.style_glow_particles(tail, flame_color, 0.13)
	add_child(tail)
	tail.emitting = true
	var embers := CPUParticles3D.new()
	embers.amount = 10
	embers.lifetime = 0.4
	embers.local_coords = false
	embers.direction = Vector3(0.0, 0.0, 1.0)
	embers.spread = 60.0
	embers.initial_velocity_min = 1.5
	embers.initial_velocity_max = 3.5
	embers.gravity = Vector3(0.0, -3.0, 0.0)
	Vfx.style_glow_particles(embers, core_color, 0.035)
	add_child(embers)
	embers.emitting = true
	var light := OmniLight3D.new()
	light.light_color = flame_color
	light.light_energy = 1.4
	light.omni_range = 3.0
	add_child(light)

func _process(delta: float) -> void:
	_time += delta
	# Flicker: the shell breathes and wobbles so it reads as flame, not a solid ball.
	var flicker := 1.0 + 0.14 * sin(_time * 41.0) + 0.08 * sin(_time * 67.0)
	_shell.scale = Vector3(flicker, 1.0 / flicker, 1.5 + 0.25 * sin(_time * 29.0))
