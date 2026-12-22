class_name CinderBomb
extends Node3D
## One lava bomb of an eruption: a ring shows where it lands, it crashes down and knocks over whoever is there,
## and the hot rock stays as cover until it crumbles. Every peer throws the same one; hits resolve on the host.

const WARNING_SECONDS: float = 1.5
const FLIGHT_SECONDS: float = 0.8
const RADIUS: float = 2.6
const DAMAGE: float = 14.0
const COVER_SECONDS: float = 12.0
const ROCK_RADIUS: float = 1.0
const FROM: Vector3 = Vector3(0.0, 34.0, -16.0)
const COLOUR: Color = Color(1.0, 0.42, 0.1)

var landed: bool = false

var _clock: float = 0.0
var _rock: MeshInstance3D
var _look: ShaderMaterial
var _trail: GPUParticles3D
var _marker: Node3D
var _zone: ValleyHazard

static func throw(parent: Node3D, at: Vector3, art: CalderaArt) -> CinderBomb:
	var bomb := CinderBomb.new()
	if art != null:
		bomb._rock = art.hazard_piece("HZ_Bomb")
		bomb._look = bomb._rock.get_surface_override_material(0).duplicate() as ShaderMaterial
		bomb._rock.set_surface_override_material(0, bomb._look)
	parent.add_child(bomb)
	bomb.global_position = at
	bomb._begin()
	return bomb

func _begin() -> void:
	_marker = Vfx.telegraph(global_position, RADIUS, COLOUR, &"fire")
	_zone = ValleyHazard.make(self, global_position, RADIUS)
	if _rock == null:
		return
	add_child(_rock)
	Vfx.glide(_rock)
	_rock.visible = false
	_look.set_shader_parameter("ember", 1.0)
	_trail = VerdantArt.emitter(40, 0.5, Vector3.ONE * 0.4, Vector3(0.0, 1.0, 0.0), Color(1.0, 0.45, 0.12, 0.9), 0.55)
	_trail.preprocess = 0.0
	_trail.local_coords = false
	_trail.emitting = false
	_rock.add_child(_trail)

func _physics_process(delta: float) -> void:
	_clock += delta
	if not landed:
		var flown := (_clock - WARNING_SECONDS + FLIGHT_SECONDS) / FLIGHT_SECONDS
		if flown > 0.0 and _rock != null:
			_rock.visible = true
			_trail.emitting = true
			_rock.position = FROM * (1.0 - minf(flown, 1.0)) + Vector3.UP * ROCK_RADIUS * 0.45
			_rock.rotation = Vector3(flown * 5.0, flown * 3.0, 0.0)
		if flown >= 1.0:
			_land()
		return
	var left := WARNING_SECONDS + COVER_SECONDS - _clock
	if _look != null:
		_look.set_shader_parameter("ember", clampf(left / COVER_SECONDS, 0.0, 1.0))
	if left <= 0.0:
		Vfx.burst(global_position + Vector3.UP * 0.6, Color(0.3, 0.28, 0.33), 24, 5.0, 0.2, 0.8, -12.0, Vector3.UP, 120.0, true)
		Sound.play(&"rock_crack", global_position, -2.0)
		queue_free()

func _exit_tree() -> void:
	if is_instance_valid(_marker):
		_marker.queue_free()

func _land() -> void:
	landed = true
	_marker.queue_free()
	_zone.queue_free()
	if _trail != null:
		_trail.emitting = false
	Vfx.ring(global_position, RADIUS, COLOUR, 0.4, 0.3, &"fire")
	Vfx.burst(global_position + Vector3.UP * 0.4, COLOUR, 30, 7.0, 0.2, 0.7, -9.0, Vector3.UP, 120.0, true, &"fire")
	Vfx.flash_light(global_position + Vector3.UP, COLOUR, 5.0, 9.0, 0.4)
	Sound.play(&"boulder_impact", global_position, 2.0)
	Sound.play(&"fire_burst", global_position, 0.0)
	ValleyHazard.shake(self, 0.35, global_position)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null:
			continue
		var offset := fighter.global_position - global_position
		var flat := Vector3(offset.x, 0.0, offset.z)
		if flat.length() > RADIUS or absf(offset.y) > 2.2:
			continue
		var away := flat.normalized() if flat.length() > 0.1 else Vector3.RIGHT
		ValleyHazard.strike(fighter, DAMAGE, self, away, 7.0, 4.0, 0.4, COLOUR, 1.0)
		if not fighter.net_puppet and flat.length() < ROCK_RADIUS + 0.6:      # the rock takes the spot
			fighter.global_position += away * (ROCK_RADIUS + 0.6 - flat.length())
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = ROCK_RADIUS
	shape.shape = ball
	shape.position.y = ROCK_RADIUS * 0.45
	body.add_child(shape)
	add_child(body)
