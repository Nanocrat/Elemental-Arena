class_name TrainingDummy
extends StaticBody3D
## Stationary combat target with health feedback and a simple reset.

@export var damage_flash_duration: float = 0.12

@onready var health: HealthComponent = get_node("HealthComponent") as HealthComponent
@onready var health_bar: Node3D = get_node("HealthBar") as Node3D
@onready var health_fill: MeshInstance3D = get_node("HealthBar/Fill") as MeshInstance3D
@onready var health_label: Label3D = get_node("HealthBar/HealthLabel") as Label3D

var _flash_material: StandardMaterial3D
var _body_visuals: Array[MeshInstance3D] = []
var _original_material_overrides: Dictionary = {}
var _flash_generation: int = 0
var _starting_collision_layer: int
var _starting_collision_mask: int
var _last_health_value: float = 0.0

func _ready() -> void:
	_starting_collision_layer = collision_layer
	_starting_collision_mask = collision_mask
	set_process_unhandled_input(true)

	_flash_material = StandardMaterial3D.new()
	_flash_material.albedo_color = Color(1.0, 0.9, 0.55, 1.0)
	_flash_material.emission_enabled = true
	_flash_material.emission = Color(1.0, 0.65, 0.2, 1.0)
	_flash_material.emission_energy_multiplier = 1.5

	for node in find_children("*", "MeshInstance3D", true, false):
		var visual := node as MeshInstance3D
		_body_visuals.append(visual)
		_original_material_overrides[visual] = visual.material_override

	_last_health_value = health.current_health
	health.health_changed.connect(_on_health_changed)
	health.depleted.connect(_on_depleted)
	_on_health_changed(health.current_health, health.maximum_health)

func _process(_delta: float) -> void:
	if health_bar == null:
		return
	var camera := get_viewport().get_camera_3d()
	if camera != null:
		health_bar.look_at(camera.global_position, Vector3.UP, true)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		reset_dummy()

func reset_dummy() -> void:
	collision_layer = _starting_collision_layer
	collision_mask = _starting_collision_mask
	input_ray_pickable = false
	health.reset_to_full()
	print("Training dummy reset to full health.")

func _on_health_changed(current: float, maximum: float) -> void:
	if current < _last_health_value:
		var damage_received := _last_health_value - current
		print("Training dummy received %.1f damage (%d / %d HP)." % [damage_received, roundi(current), roundi(maximum)])
		_flash_on_damage()
	_last_health_value = current
	var fraction := clampf(current / maximum, 0.0, 1.0)
	health_fill.scale.x = fraction
	health_fill.position.x = -0.8 * (1.0 - fraction)
	if current <= 0.0:
		health_label.text = "DEFEATED"
	else:
		health_label.text = "%d / %d" % [roundi(current), roundi(maximum)]

func _on_depleted() -> void:
	collision_layer = 0
	collision_mask = 0
	input_ray_pickable = false
	print("Training dummy defeated. Press T to reset it.")

func _flash_on_damage() -> void:
	_flash_generation += 1
	var this_flash := _flash_generation
	for visual in _body_visuals:
		if is_instance_valid(visual):
			visual.material_override = _flash_material
	await get_tree().create_timer(damage_flash_duration).timeout
	if this_flash != _flash_generation:
		return
	for visual in _body_visuals:
		if is_instance_valid(visual):
			visual.material_override = _original_material_overrides[visual]
