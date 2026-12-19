class_name ShowcaseStage
extends Node3D
## Element select's stage: the chosen fighter stands in a place that represents them, instead
## of in a line on the valley meadow. Fire stands in the Cinder Caldera, Water on the Frostbound
## Harbour, Earth in the Stone Arena; Air by the valley's Air shrine in a bright breeze,
## Lightning under the ruined arch in a storm, Shadow at the castle gate at night. Each stage
## has its own ambience (particles, light flashes). Arenas other than the valley are loaded on
## first use and cached; while one is shown the valley is taken out of the tree (taking it back
## doesn't rebuild it), so only one sky, sun and set of colliders is ever live.

const ARENA_SCENES: Dictionary = {
	&"caldera": "res://scenes/arenas/caldera_environment.tscn",
	&"harbor": "res://scenes/arenas/harbor_environment.tscn",
	&"stone": "res://scenes/arenas/arena_environment.tscn",
}
## Per element (MatchSettings.ELEMENT_IDS order): [arena (&"valley" or an ARENA_SCENES key),
## fighter spot (x, z), direction from the fighter to the camera (x, z), mood].
const STAGES: Array = [
	[&"caldera", Vector2(0.0, 6.0), Vector2(0.35, 1.0), &"embers"],
	[&"harbor", Vector2(0.0, 11.0), Vector2(-0.3, 1.0), &"snow"],
	[&"stone", Vector2(0.0, 3.0), Vector2(0.3, 1.0), &"dust"],
	[&"valley", Vector2(-24.0, -27.0), Vector2(0.45, 1.0), &"breeze"],
	[&"valley", Vector2(14.0, 8.0), Vector2(0.15, 1.0), &"storm"],
	[&"valley", Vector2(0.0, -25.0), Vector2(0.0, 1.0), &"night"],
	[&"stone", Vector2(4.0, -3.0), Vector2(-0.3, 1.0), &"dust"],
]
const CAMERA_DISTANCE: float = 5.4
const CAMERA_HEIGHT: float = 1.55
const LOOK_HEIGHT: float = 1.05

var _valley: Node3D
## Lights MainMenu added for the valley (braziers): only shown with the valley.
var _valley_extras: Array[Node3D] = []
var _arenas: Dictionary = {}
var _current_arena: StringName = &"valley"
var _mood: StringName = &""
var _ambience: Node3D
var _valley_saved: Dictionary = {}
var _storm_left: float = 0.0
var _anchor: Vector3 = Vector3.ZERO
var _color: Color = Color.WHITE

func setup(valley: Node3D, valley_extras: Array[Node3D]) -> void:
	_valley = valley
	_valley_extras = valley_extras
	_remember_valley()

## Where element `index` stands and the camera shot for it: [spot, camera position, look-at].
## Brings in the right arena (the fighter must be placed after this returns).
func show_element(index: int, color: Color) -> Array:
	var stage: Array = STAGES[index]
	_color = color
	_use_arena(stage[0])
	_set_mood(stage[3])
	var spot := _ground(Vector3(stage[1].x, 0.0, stage[1].y))
	_anchor = spot
	var toward_camera := Vector3(stage[2].x, 0.0, stage[2].y).normalized()
	var camera := spot + toward_camera * CAMERA_DISTANCE + Vector3.UP * CAMERA_HEIGHT
	var look := spot + Vector3.UP * LOOK_HEIGHT
	_restart_ambience(spot)
	return [spot, camera, look]

## Back to the plain dusk valley (main menu).
func show_valley() -> void:
	_use_arena(&"valley")
	_set_mood(&"")
	if is_instance_valid(_ambience):
		_ambience.queue_free()

## Yaw that turns a fighter at the stage spot to face the camera (fighters face -Z).
static func facing_yaw(index: int) -> float:
	var toward: Vector2 = STAGES[index][2]
	return atan2(-toward.x, -toward.y)

func current_arena() -> StringName:
	return _current_arena

func _use_arena(arena: StringName) -> void:
	if arena == _current_arena:
		return
	var leaving := _arena_node(_current_arena)
	if leaving != null and leaving.is_inside_tree():
		leaving.get_parent().remove_child(leaving)
	var entering := _arena_node(arena)
	if entering != null and not entering.is_inside_tree():
		get_parent().add_child(entering)
	for extra in _valley_extras:
		extra.visible = arena == &"valley"
	_current_arena = arena

func _arena_node(arena: StringName) -> Node3D:
	if arena == &"valley":
		return _valley
	if not _arenas.has(arena):
		_arenas[arena] = (load(ARENA_SCENES[arena]) as PackedScene).instantiate()
	return _arenas[arena]

## Ground height under (x, z) in whichever arena is live (falls back to y = 0).
func _ground(at: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 40.0, at + Vector3.DOWN * 20.0, 1))
	return hit.position if not hit.is_empty() else at

func _exit_tree() -> void:
	# The valley's Environment resource can be shared with the match's valley: put it back.
	if is_instance_valid(_valley):
		_set_mood(&"")
	# Cached arenas that aren't in the tree must be freed by hand.
	for arena in _arenas.values():
		if is_instance_valid(arena) and not (arena as Node).is_inside_tree():
			(arena as Node).queue_free()
	if is_instance_valid(_valley) and not _valley.is_inside_tree():
		_valley.queue_free()

# --- Moods ------------------------------------------------------------------------------

func _remember_valley() -> void:
	var sun := _valley.get_node_or_null("Sun") as DirectionalLight3D
	var fill := _valley.get_node_or_null("SkyFill") as DirectionalLight3D
	var world := _valley.get_node_or_null("WorldEnvironment") as WorldEnvironment
	_valley_saved = {
		"sun": sun.light_energy if sun != null else 1.0,
		"sun_color": sun.light_color if sun != null else Color.WHITE,
		"fill": fill.light_energy if fill != null else 0.0,
		"ambient": world.environment.ambient_light_energy if world != null and world.environment != null else 1.0,
		"background": world.environment.background_energy_multiplier if world != null and world.environment != null else 1.0,
	}

## The valley's light for a mood (other arenas keep their own lighting).
func _set_mood(mood: StringName) -> void:
	_mood = mood
	var sun := _valley.get_node_or_null("Sun") as DirectionalLight3D
	var fill := _valley.get_node_or_null("SkyFill") as DirectionalLight3D
	var world := _valley.get_node_or_null("WorldEnvironment") as WorldEnvironment
	var environment := world.environment if world != null else null
	var sun_scale := 1.0
	var sky_scale := 1.0
	var sun_color: Color = _valley_saved.get("sun_color", Color.WHITE)
	match mood:
		&"breeze":
			sun_scale = 1.35
			sky_scale = 1.25
			sun_color = sun_color.lerp(Color(1.0, 0.97, 0.9), 0.5)
		&"storm":
			sun_scale = 0.22
			sky_scale = 0.4
			sun_color = Color(0.6, 0.65, 1.0)
		&"night":
			sun_scale = 0.18
			sky_scale = 0.35
			sun_color = Color(0.55, 0.45, 0.9)
	if sun != null:
		sun.light_energy = float(_valley_saved.get("sun", 1.0)) * sun_scale
		sun.light_color = sun_color
	if fill != null:
		fill.light_energy = float(_valley_saved.get("fill", 0.0)) * sky_scale
	if environment != null:
		environment.ambient_light_energy = float(_valley_saved.get("ambient", 1.0)) * sky_scale
		environment.background_energy_multiplier = float(_valley_saved.get("background", 1.0)) * sky_scale

func _restart_ambience(spot: Vector3) -> void:
	if is_instance_valid(_ambience):
		_ambience.queue_free()
	_ambience = Node3D.new()
	_ambience.name = "Ambience"
	add_child(_ambience)
	_ambience.global_position = spot
	match _mood:
		&"embers":
			_particles(Vector3(5.0, 0.3, 4.0), Vector3.UP, 1.2, 0.0, Color(1.0, 0.5, 0.15), 0.05, 60, 2.2)
			_light(Color(1.0, 0.45, 0.15), 2.5)
		&"snow":
			_particles(Vector3(6.0, 0.2, 5.0), Vector3.DOWN, 0.8, -1.2, Color(0.9, 0.95, 1.0), 0.04, 90, 3.5, 4.5)
			_light(Color(0.6, 0.85, 1.0), 1.6)
		&"dust":
			_particles(Vector3(5.0, 1.2, 4.0), Vector3.RIGHT, 0.4, 0.05, Color(0.8, 0.65, 0.45), 0.035, 50, 3.0)
			_light(Color(1.0, 0.8, 0.55), 1.4)
		&"breeze":
			_particles(Vector3(6.0, 1.6, 5.0), Vector3(1.0, 0.15, 0.2), 4.5, 0.0, Color(0.95, 1.0, 1.0), 0.03, 70, 1.6)
			_light(Color(0.9, 0.97, 1.0), 1.2)
		&"storm":
			_particles(Vector3(6.0, 0.2, 5.0), Vector3.DOWN, 6.0, -4.0, Color(0.7, 0.75, 1.0), 0.025, 160, 0.9, 5.0)
			_light(_color, 1.5)
			_storm_left = 0.6
		&"night":
			_particles(Vector3(2.5, 0.1, 2.0), Vector3.UP, 0.3, 0.1, Color(0.3, 0.12, 0.5), 0.05, 36, 3.0)
			_light(Color(0.6, 0.3, 1.0), 2.2)

## A slow ambient particle field around the stage.
func _particles(extents: Vector3, direction: Vector3, speed: float, gravity_y: float, color: Color, size: float, amount: int, lifetime: float, height: float = 0.0) -> void:
	var particles := CPUParticles3D.new()
	particles.amount = amount
	particles.lifetime = lifetime
	particles.preprocess = lifetime
	particles.local_coords = false
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = extents
	particles.direction = direction
	particles.spread = 25.0
	particles.initial_velocity_min = speed * 0.6
	particles.initial_velocity_max = speed
	particles.gravity = Vector3(0.0, gravity_y, 0.0)
	Vfx.style_glow_particles(particles, color, size)
	_ambience.add_child(particles)
	particles.position = Vector3.UP * height
	particles.emitting = true

func _light(color: Color, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = energy
	light.omni_range = 5.5
	light.shadow_enabled = false
	_ambience.add_child(light)
	light.position = Vector3(0.0, 2.2, 1.6)

func _process(delta: float) -> void:
	if _mood != &"storm" or not is_instance_valid(_ambience):
		return
	_storm_left -= delta
	if _storm_left > 0.0:
		return
	_storm_left = randf_range(1.2, 2.8)
	# A bolt into the hills behind, a flash, distant thunder.
	var side := -1.0 if randf() < 0.5 else 1.0
	var ground := _anchor + Vector3(side * randf_range(5.0, 11.0), 0.0, -randf_range(6.0, 14.0))
	LightningArc.strike(ground + Vector3(randf_range(-3.0, 3.0), 26.0, 0.0), ground, _color.lightened(0.2), 0.25, 0.09)
	Vfx.flash_light(ground + Vector3.UP * 4.0, _color.lightened(0.3), 9.0, 40.0, 0.18)
	Sound.play(&"thunder", ground, -14.0, 0.2)
