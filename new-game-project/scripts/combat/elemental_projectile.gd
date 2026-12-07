class_name ElementalProjectile
extends CharacterBody3D
## Swept, single-hit projectile shared by every elemental shot.

const GROUP: StringName = &"elemental_projectiles"

@export var impact_scale: float = 2.2
@export var impact_sound: StringName = &""
@export var impact_duration: float = 0.16

var _owner_node: Node3D
var _damage: float = 25.0
var _lifetime: float = 5.0
var _gravity: Vector3 = Vector3.ZERO
var _impact_color: Color = Color.WHITE
var _age: float = 0.0
var _spent: bool = false
var _definition: AbilityDefinition
var _launched: bool = true
var _excepted_bodies: Array[PhysicsBody3D] = []

func get_owner_node() -> Node3D:
	return _owner_node if is_instance_valid(_owner_node) else null

## Reflects the projectile: it now belongs to `new_owner` and can hit its previous owner.
func deflect(new_owner: Node3D, new_velocity: Vector3, damage_multiplier: float = 1.0) -> void:
	for body in _excepted_bodies:
		if is_instance_valid(body):
			remove_collision_exception_with(body)
	_excepted_bodies.clear()
	_owner_node = new_owner
	if is_instance_valid(new_owner):
		_add_owner_collision_exceptions(new_owner)
	velocity = new_velocity
	_damage *= damage_multiplier
	_age = 0.0
	_launched = true
	Vfx.burst(global_position, Color(0.85, 0.97, 1.0), 14, 6.0, 0.06, 0.3, 0.0, new_velocity.normalized(), 40.0)

## Hit reaction data (knockback, stun, hit feel) comes from the ability definition.
func configure_reaction(definition: AbilityDefinition) -> void:
	_definition = definition

## Holds the projectile in place (e.g. while a rock rises out of the ground) until launch().
func hold() -> void:
	_launched = false

func launch(initial_velocity: Vector3) -> void:
	velocity = initial_velocity
	_launched = true

func configure(
	projectile_owner: Node3D,
	projectile_damage: float,
	projectile_lifetime: float,
	initial_velocity: Vector3,
	projectile_gravity: Vector3,
	projectile_impact_color: Color
) -> void:
	_owner_node = projectile_owner
	_damage = projectile_damage
	_lifetime = projectile_lifetime
	velocity = initial_velocity
	_gravity = projectile_gravity
	_impact_color = projectile_impact_color

func _ready() -> void:
	add_to_group(GROUP)
	if is_instance_valid(_owner_node):
		_add_owner_collision_exceptions(_owner_node)

func _physics_process(delta: float) -> void:
	if _spent or not _launched:
		return
	_age += delta
	if _age >= _lifetime:
		queue_free()
		return
	velocity += _gravity * delta
	if velocity.length_squared() > 0.001:
		var up_direction := Vector3.UP
		if absf(velocity.normalized().dot(up_direction)) > 0.98:
			up_direction = Vector3.FORWARD
		look_at(global_position + velocity.normalized(), up_direction)
	var collision := move_and_collide(velocity * delta)
	if collision == null:
		return
	var collider := collision.get_collider() as Node
	if _belongs_to_owner(collider):
		return
	_spent = true
	var direct := _apply_damage_to_target(collider)
	_explode(collision.get_position(), direct)
	_spawn_impact(collision.get_position())
	queue_free()

func _belongs_to_owner(collider: Node) -> bool:
	if collider == null or not is_instance_valid(_owner_node):
		return false
	return collider == _owner_node or _owner_node.is_ancestor_of(collider)

func _add_owner_collision_exceptions(node: Node) -> void:
	var owner_body := node as PhysicsBody3D
	if owner_body != null:
		add_collision_exception_with(owner_body)
		_excepted_bodies.append(owner_body)
	for child in node.get_children():
		_add_owner_collision_exceptions(child)

## Returns the fighter that was directly hit (or null).
func _apply_damage_to_target(collider: Node) -> Node:
	var target := collider
	var push := velocity
	while target != null:
		if DamageService.apply_ability_hit(target, _damage, _owner_node, push, _definition, _impact_color):
			if _definition != null and _definition.freeze_seconds > 0.0:
				_freeze(target, _definition.freeze_seconds)
			return target
		target = target.get_parent()
	return null

## Splash damage and lingering hazards (Meteor and friends).
func _explode(position: Vector3, direct: Node) -> void:
	if _definition == null:
		return
	var owner_node := _owner_node if is_instance_valid(_owner_node) else null
	if _definition.explosion_radius > 0.0:
		for target in CombatQuery.targets_in_sphere(self, position + Vector3.UP * 0.5, _definition.explosion_radius, owner_node):
			if target == direct:
				continue
			DamageService.apply_ability_hit(target, _definition.explosion_damage, owner_node, target.global_position - position, _definition, _impact_color)
		Vfx.ring(position, _definition.explosion_radius * 1.3, _impact_color, 0.4, 0.4)
		Vfx.burst(position + Vector3.UP * 0.3, _impact_color, 50, 11.0, 0.14, 0.6, 1.0, Vector3.UP, 85.0)
		Vfx.flash_light(position + Vector3.UP, _impact_color, 7.0, _definition.explosion_radius * 3.0, 0.35)
		Sound.play(&"nova", position, 3.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.45, position)
	if _definition.impact_hazard_damage > 0.0:
		var ground := CombatQuery.ground_below(self, position, owner_node, 1.5, 6.0)
		if not ground.is_empty():
			var hazard := ElementalHazard.new()
			hazard.ignites_grass = _impact_color.r > 0.8 and _impact_color.b < 0.3  # fire-coloured hazards light grass
			hazard.configure(owner_node, _definition.impact_hazard_radius, _definition.impact_hazard_damage, 0.3, _definition.impact_hazard_duration, _impact_color)
			get_tree().current_scene.add_child(hazard)
			hazard.global_position = ground.position

## Encases a fighter in ice: they can't move or act until it shatters.
func _freeze(target: Node, seconds: float) -> void:
	var body := DamageService.find_movement(target)
	if body == null:
		return
	body.velocity = Vector3.ZERO
	body.apply_knockback(Vector3.ZERO, seconds)
	var block := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.0, 2.1, 1.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.7, 0.92, 1.0, 0.45)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.05
	material.metallic = 0.3
	material.emission_enabled = true
	material.emission = Color(0.5, 0.85, 1.0)
	material.emission_energy_multiplier = 0.4
	mesh.material = material
	block.mesh = mesh
	body.add_child(block)
	block.position = Vector3.UP * 1.0
	block.rotation.y = randf() * TAU
	block.scale = Vector3(0.2, 0.2, 0.2)
	Sound.play(&"rock_crack", body.global_position + Vector3.UP, 0.0)
	var tween := block.create_tween()
	tween.tween_property(block, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_interval(maxf(seconds - 0.12, 0.05))
	tween.tween_callback(func() -> void:
		Vfx.burst(block.global_position, Color(0.75, 0.95, 1.0), 24, 6.0, 0.1, 0.6, -12.0, Vector3.UP, 120.0, true)
		Sound.play(&"rock_crack", block.global_position, -2.0))
	tween.tween_callback(block.queue_free)

func _spawn_impact(impact_position: Vector3) -> void:
	var effect := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.2
	mesh.height = 0.4
	effect.mesh = mesh
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = _impact_color
	material.emission_enabled = true
	material.emission = _impact_color
	effect.material_override = material
	get_tree().current_scene.add_child(effect)
	effect.global_position = impact_position
	var size := scale.x
	Sound.play(impact_sound, impact_position, -4.0 + 4.0 * size)
	if size >= 1.3:
		Sound.play(&"boulder_impact", impact_position, 2.0)
	Vfx.burst(impact_position, _impact_color, int(14 * size), 6.0 * size, 0.08 * size, 0.4, -9.0, Vector3.UP, 75.0)
	Vfx.flash_light(impact_position, _impact_color, 3.0 * size, 5.0 * size, 0.18)
	if size >= 1.3:
		Vfx.ring(impact_position, 2.2 * size, _impact_color, 0.3)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.25 * size, impact_position)
	var tween := effect.create_tween()
	tween.set_parallel(true)
	tween.tween_property(effect, "scale", Vector3.ONE * impact_scale, impact_duration)
	tween.tween_property(material, "albedo_color:a", 0.0, impact_duration)
	tween.chain().tween_callback(effect.queue_free)
