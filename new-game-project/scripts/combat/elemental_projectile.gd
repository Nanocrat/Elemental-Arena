class_name ElementalProjectile
extends CharacterBody3D
## Swept, single-hit projectile shared by every elemental shot.

@export var impact_scale: float = 2.2
@export var impact_duration: float = 0.16

var _owner_node: Node3D
var _damage: float = 25.0
var _lifetime: float = 5.0
var _gravity: Vector3 = Vector3.ZERO
var _impact_color: Color = Color.WHITE
var _age: float = 0.0
var _spent: bool = false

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
	if is_instance_valid(_owner_node):
		_add_owner_collision_exceptions(_owner_node)

func _physics_process(delta: float) -> void:
	if _spent:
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
	_apply_damage_to_target(collider)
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
	for child in node.get_children():
		_add_owner_collision_exceptions(child)

func _apply_damage_to_target(collider: Node) -> void:
	var target := collider
	while target != null:
		if DamageService.apply_damage(target, _damage, _owner_node):
			return
		target = target.get_parent()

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
	var tween := effect.create_tween()
	tween.set_parallel(true)
	tween.tween_property(effect, "scale", Vector3.ONE * impact_scale, impact_duration)
	tween.tween_property(material, "albedo_color:a", 0.0, impact_duration)
	tween.chain().tween_callback(effect.queue_free)
