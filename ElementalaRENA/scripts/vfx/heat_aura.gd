class_name HeatAura
extends Node3D
## Shows how hot a Heat fighter is running, in stages that stack up as heat climbs:
##  > 12%  flames lick from both hands, growing with heat
##  > 40%  embers rise around the body
##  > 65%  flares burst off the shoulders, faster the hotter you get, plus a warm glow
##  > 90%  a shimmering ring of heat at the feet
##  overheated: the flames gutter out into smoke and sputtering sparks.

var abilities: AbilityController
var rig: Node3D

var _skeleton: Skeleton3D
var _hands: Array[CPUParticles3D] = []
var _embers: CPUParticles3D
var _smoke: CPUParticles3D
var _light: OmniLight3D
var _ring: MeshInstance3D
var _ring_material: StandardMaterial3D
var _flare_left: float = 0.0
var _time: float = 0.0
var _shown: float = 0.0
## Drawn PhotoCraft flames layered over the particles: one on each fist, a ring at the feet when hot.
var _hand_fx: Array[FlipbookFx] = []
var _feet_fx: FlipbookFx

const FLAME: Color = Color(1.0, 0.42, 0.08)

func _ready() -> void:
	_embers = _particles(36, 0.9, Color(1.0, 0.55, 0.15), 0.035)
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.emission_box_extents = Vector3(0.35, 0.8, 0.35)
	_embers.direction = Vector3.UP
	_embers.spread = 25.0
	_embers.initial_velocity_min = 0.8
	_embers.initial_velocity_max = 2.0
	_embers.gravity = Vector3(0.0, 1.5, 0.0)
	_embers.position = Vector3.UP * 1.0
	add_child(_embers)
	_smoke = CPUParticles3D.new()
	_smoke.amount = 24
	_smoke.lifetime = 1.4
	_smoke.local_coords = false
	_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_smoke.emission_sphere_radius = 0.4
	_smoke.direction = Vector3.UP
	_smoke.spread = 20.0
	_smoke.initial_velocity_min = 0.6
	_smoke.initial_velocity_max = 1.4
	_smoke.gravity = Vector3(0.0, 0.6, 0.0)
	var puff := SphereMesh.new()
	puff.radius = 0.18
	puff.height = 0.36
	var smoke_material := StandardMaterial3D.new()
	smoke_material.albedo_color = Color(0.2, 0.19, 0.18, 0.5)
	smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	puff.material = smoke_material
	_smoke.mesh = puff
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.6))
	_smoke.scale_amount_curve = grow
	_smoke.position = Vector3.UP * 1.3
	add_child(_smoke)
	_light = OmniLight3D.new()
	_light.light_color = FLAME
	_light.omni_range = 4.0
	_light.light_energy = 0.0
	_light.position = Vector3.UP * 1.2
	add_child(_light)
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.85
	ring_mesh.outer_radius = 1.0
	ring_mesh.rings = 32
	ring_mesh.ring_segments = 4
	_ring_material = Vfx.glow_material(Color(FLAME, 0.0), 2.0)
	_ring_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mesh.material = _ring_material
	_ring = MeshInstance3D.new()
	_ring.mesh = ring_mesh
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.position = Vector3.UP * 0.05
	add_child(_ring)

func _process(delta: float) -> void:
	_time += delta
	var active := abilities != null and abilities.uses_heat()
	var heat := abilities.get_heat_fraction() if active else 0.0
	var overheated := active and abilities.is_overheated()
	# Ease the visuals so they swell and settle instead of snapping.
	_shown = move_toward(_shown, heat, delta * 1.5)
	_ensure_hands()
	var hand_on := active and not overheated and _shown > 0.12
	for flame in _hands:
		flame.emitting = hand_on
		flame.scale = Vector3.ONE * lerpf(0.5, 1.8, _shown)
		flame.speed_scale = lerpf(0.8, 1.7, _shown)
	for fx in _hand_fx:
		if is_instance_valid(fx):
			fx.visible = hand_on
			fx.scale = Vector3.ONE * lerpf(0.55, 1.4, _shown)
	if _feet_fx == null and is_inside_tree():
		_feet_fx = FlipbookFx.play(&"flame_patch", Vector3.ZERO, 1.7, self)
	if is_instance_valid(_feet_fx):
		_feet_fx.visible = active and not overheated and _shown > 0.65
		_feet_fx.scale = Vector3.ONE * lerpf(0.7, 1.15, inverse_lerp(0.65, 1.0, _shown))
	_embers.emitting = active and not overheated and _shown > 0.4
	_embers.speed_scale = lerpf(0.7, 1.8, _shown)
	_embers.scale = Vector3.ONE * lerpf(0.8, 1.3, _shown)
	_smoke.emitting = overheated
	var flicker := 0.8 + 0.2 * sin(_time * 19.0) + 0.1 * sin(_time * 31.0)
	_light.light_energy = (0.0 if not active or overheated else smoothstep(0.3, 1.0, _shown) * 2.6 * flicker) + (0.6 * flicker if overheated else 0.0)
	_light.light_color = FLAME if not overheated else Color(0.6, 0.25, 0.1)
	# Flares off the shoulders, more often the hotter it runs.
	if active and not overheated and _shown > 0.65:
		_flare_left -= delta
		if _flare_left <= 0.0:
			_flare_left = lerpf(0.9, 0.18, inverse_lerp(0.65, 1.0, _shown))
			var side := 1.0 if randf() < 0.5 else -1.0
			var shoulder := global_position + Vector3.UP * 1.45 + global_basis.x * 0.25 * side
			Vfx.burst(shoulder, FLAME, int(lerpf(6, 16, _shown)), lerpf(2.5, 5.0, _shown), 0.07, 0.4, 2.0, Vector3.UP + global_basis.x * 0.4 * side, 30.0)
			FlipbookFx.play(&"fire_jab", shoulder + Vector3.UP * 0.15, lerpf(0.6, 1.0, _shown))
	elif overheated and randf() < delta * 6.0:
		Vfx.burst(global_position + Vector3.UP * randf_range(0.8, 1.6), Color(1.0, 0.6, 0.2), 4, 3.0, 0.04, 0.3, -8.0, Vector3.UP, 120.0)
	var ring_alpha := smoothstep(0.88, 1.0, _shown) * (0.45 + 0.25 * sin(_time * 9.0)) if active and not overheated else 0.0
	_ring_material.albedo_color.a = ring_alpha
	_ring.scale = Vector3.ONE * (1.0 + 0.08 * sin(_time * 6.0))

## Flames ride the hand bones of whichever model is showing (models swap on element change).
func _ensure_hands() -> void:
	if _skeleton != null and is_instance_valid(_skeleton) and not _hands.is_empty() and is_instance_valid(_hands[0]):
		return
	_hands.clear()
	for fx in _hand_fx:
		if is_instance_valid(fx):
			fx.queue_free()
	_hand_fx.clear()
	_skeleton = null
	if rig == null:
		return
	var skeletons := rig.find_children("*", "Skeleton3D", true, false)
	if skeletons.is_empty():
		return
	_skeleton = skeletons[0] as Skeleton3D
	for bone in ["hand_l", "hand_r"]:
		if _skeleton.find_bone(bone) < 0:
			continue
		var attachment := BoneAttachment3D.new()
		attachment.bone_name = bone
		_skeleton.add_child(attachment)
		var flame := _particles(22, 0.32, FLAME, 0.06)
		flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		flame.emission_sphere_radius = 0.06
		flame.direction = Vector3.UP
		flame.spread = 18.0
		flame.initial_velocity_min = 0.8
		flame.initial_velocity_max = 1.6
		flame.gravity = Vector3(0.0, 2.5, 0.0)
		attachment.add_child(flame)
		_hands.append(flame)
		var drawn := FlipbookFx.play(&"fireball", Vector3.ZERO, 0.42, attachment)
		if drawn != null:
			drawn.visible = false
			_hand_fx.append(drawn)

func _particles(amount: int, lifetime: float, color: Color, size: float) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.local_coords = false
	Vfx.style_glow_particles(particles, color, size)
	particles.emitting = false
	return particles
