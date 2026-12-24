class_name ElementalProjectile
extends CharacterBody3D
## Swept, single-hit projectile shared by every elemental shot.

const GROUP: StringName = &"elemental_projectiles"

@export var impact_sound: StringName = &""
## The painted recipe that draws the projectile (resources/vfx/<id>.tres). Its body is sized to the
## hitbox (collider diameter, times the node's scale); the scene's own meshes are hidden.
@export var vfx_recipe: StringName = &""
## The recipe played where it bursts (times the node's scale).
@export var impact_recipe: StringName = &""
## Drawn for a splash explosion, sized to explosion_radius (authored at a 1 m radius); empty
## keeps the element's plain ring and burst.
@export var explosion_recipe: StringName = &""
## A solid rock of this colour filling the hitbox (Earth's throws); transparent = none.
@export var stone_color: Color = Color(0, 0, 0, 0)
var _visual: VfxPlayer
var _stone: Node3D
## Where it was launched from (set on its first physics step, before it moves; tests).
var start_position: Vector3 = Vector3.INF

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

## The damage this projectile deals on a direct hit.
func get_damage() -> float:
	return _damage

func get_owner_node() -> Node3D:
	return _owner_node if is_instance_valid(_owner_node) else null

## Homing (D45): the fighter it curves after and its turn rate (radians per second).
var _home_target: Node3D
var _home_rate: float = 0.0

## Curves after `target` at up to `degrees_per_second` until it dodges or is passed (then flies straight).
func home_on(target: Node3D, degrees_per_second: float) -> void:
	_home_target = target
	_home_rate = deg_to_rad(degrees_per_second)

## The fighter it is still homing on (null once the lock is lost).
func get_home_target() -> Node3D:
	return _home_target if is_instance_valid(_home_target) else null

func _steer(delta: float) -> void:
	if not is_instance_valid(_home_target) or AutoAim.is_dodging(_home_target):
		_home_target = null   # a dodge shakes it off for good
		return
	var speed := velocity.length()
	if speed < 0.1:
		return
	var to_target := _home_target.global_position + Vector3.UP * 1.0 - global_position
	var heading := velocity / speed
	if heading.dot(to_target) <= 0.0:
		_home_target = null   # flew past
		return
	var desired := to_target.normalized()
	var angle := heading.angle_to(desired)
	if angle < 0.0001:
		return
	velocity = heading.slerp(desired, minf(_home_rate * delta / angle, 1.0)) * speed

## Reflects the projectile: it now belongs to `new_owner` and can hit its previous owner.
func deflect(new_owner: Node3D, new_velocity: Vector3, damage_multiplier: float = 1.0) -> void:
	for body in _excepted_bodies:
		if is_instance_valid(body):
			remove_collision_exception_with(body)
	_excepted_bodies.clear()
	_owner_node = new_owner
	_home_target = null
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
	Vfx.glide(self)
	if vfx_recipe != &"":
		for child in get_children():
			if child is Node3D and not child is CollisionShape3D:
				(child as Node3D).visible = false
		_visual = VfxSpawner.play(VfxSpawner.load_recipe(String(vfx_recipe)), Transform3D.IDENTITY, hitbox_diameter(), self)
	if stone_color.a > 0.0:
		_stone = Node3D.new()
		_stone.add_child(StoneArt.rock(Vector3.ONE * hitbox_diameter() * 1.1, stone_color, randi()))
		add_child(_stone)
	if is_instance_valid(_owner_node):
		_add_owner_collision_exceptions(_owner_node)

func _physics_process(delta: float) -> void:
	if _spent or not _launched:
		return
	if start_position == Vector3.INF:
		start_position = global_position
	_age += delta
	if _stone != null:
		_stone.rotate_object_local(Vector3.RIGHT, -delta * 9.0)
	if _age >= _lifetime:
		# Out of range: puff out rather than blink away.
		if impact_recipe != &"":
			VfxSpawner.play_at(String(impact_recipe), global_position, scale.x * 0.6, -global_basis.z)
			_release_visual()
		else:
			Vfx.burst(global_position, _impact_color, 10, 2.5, 0.09, 0.3, 1.0, Vector3.UP, 180.0)
		queue_free()
		return
	if _home_target != null:
		_steer(delta)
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
	match _met_duelist(collider):
		Duelist.Meet.CAUGHT:
			_spent = true
			_release_visual()
			queue_free()
			return
		Duelist.Meet.SLIPPED:
			return
	_spent = true
	var direct := _apply_damage_to_target(collider)
	if direct != null and _definition != null and _definition.chain_count > 0:
		_chain_from(direct)
	_explode(collision.get_position(), direct)
	_spawn_impact(collision.get_position())
	queue_free()

func is_catchable() -> bool:
	return _definition == null or _definition.catchable

## A fighter may catch this out of the air, or slip past it with a last-moment dodge (Duelist, D88).
func _met_duelist(collider: Node) -> Duelist.Meet:
	var body := DamageService.find_movement(collider)
	var duel := Duelist.of(body) if body != null else null
	var shooter := DamageService.find_movement(get_owner_node())
	if duel == null or shooter == null or not DamageService.can_damage(shooter, HealthComponent.find_on(body)):
		return Duelist.Meet.HIT
	var met := duel.meet_shot(shooter, _damage, _definition == null or _definition.catchable, not shooter.net_puppet)
	if met == Duelist.Meet.SLIPPED:
		add_collision_exception_with(body)
	return met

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
	if not is_instance_valid(_owner_node):
		_owner_node = null
	var target := collider
	var push := velocity
	while target != null:
		var freeze := _definition.freeze_seconds if _definition != null else 0.0
		if DamageService.apply_ability_hit(target, _damage, _owner_node, push, _definition, _impact_color, 1.0, freeze):
			return target
		target = target.get_parent()
	return null

## Lightning autos and the like: after a direct hit, arc on to more enemies nearby.
func _chain_from(first: Node) -> void:
	var hit: Array[Node] = [first]
	var from := (first as Node3D).global_position + Vector3.UP if first is Node3D else global_position
	var damage := _damage
	var owner_node := _owner_node if is_instance_valid(_owner_node) else null
	for jump in range(_definition.chain_count):
		damage *= _definition.chain_damage_scale
		var next: Node3D = null
		var best := INF
		for target in CombatQuery.targets_in_sphere(self, from, _definition.chain_range, owner_node):
			if target in hit:
				continue
			var distance := from.distance_to(target.global_position)
			if distance < best:
				best = distance
				next = target
		if next == null:
			return
		var to := next.global_position + Vector3.UP
		LightningArc.strike(from, to, _impact_color, 0.2, 0.04)
		DamageService.apply_ability_hit(next, damage, owner_node, to - from, _definition, _impact_color, 0.6)
		hit.append(next)
		from = to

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
		if explosion_recipe != &"":
			VfxSpawner.play_at(String(explosion_recipe), position, _definition.explosion_radius)
		else:
			Vfx.ring(position, _definition.explosion_radius, _impact_color, 0.4)
			VfxSpawner.play_at("%s/pop" % Vfx.element_for(_impact_color), position + Vector3.UP * 0.3, _definition.explosion_radius * 0.8)
			Vfx.flash_light(position + Vector3.UP, _impact_color, 7.0, _definition.explosion_radius * 3.0, 0.35)
		Sound.play(_definition.explosion_sound, position, 3.0)
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.45, position)
	if _definition.impact_hazard_damage > 0.0:
		var ground := CombatQuery.ground_below(self, position, owner_node, 1.5, 6.0)
		if not ground.is_empty():
			var hazard := ElementalHazard.new()
			hazard.ignites_grass = _definition.impact_hazard_ignites_grass and _impact_color.r > 0.8 and _impact_color.b < 0.3  # fire-coloured hazards light grass
			hazard.configure(owner_node, _definition.impact_hazard_radius, _definition.impact_hazard_damage, 0.3, _definition.impact_hazard_duration, _impact_color)
			get_tree().current_scene.add_child(hazard)
			hazard.global_position = ground.position

func _spawn_impact(impact_position: Vector3) -> void:
	if impact_recipe != &"":
		VfxSpawner.play_at(String(impact_recipe), impact_position, scale.x, -global_basis.z)
		_release_visual()
		_impact_feedback(impact_position)
		return
	Vfx.burst(impact_position, _impact_color, 14, 6.0 * scale.x, 0.08, 0.4)
	_impact_feedback(impact_position)

## The burst's sound, light and (for big shots) shake.
func _impact_feedback(impact_position: Vector3) -> void:
	var size := scale.x
	Sound.play(impact_sound, impact_position, -4.0 + 4.0 * size)
	if size >= 1.3:
		Sound.play(&"boulder_impact", impact_position, 2.0)
	Vfx.flash_light(impact_position, _impact_color, 3.0 * size, 5.0 * size, 0.18)
	if size >= 1.3:
		var feel := get_tree().root.get_node_or_null(^"GameFeel")
		if feel != null:
			feel.call("shake", 0.25 * size, impact_position)

## The collider's diameter in local units (the recipe's body size; the node's scale applies on top).
func hitbox_diameter() -> float:
	for child in get_children():
		var shape := child as CollisionShape3D
		if shape != null and shape.shape is SphereShape3D:
			return (shape.shape as SphereShape3D).radius * 2.0
	return 0.5

## Hands the recipe visual to the scene so its trail and embers fade out instead of vanishing
## with the projectile.
func _release_visual() -> void:
	if not is_instance_valid(_visual):
		return
	var root := Vfx.scene_root()
	var at := _visual.global_transform
	remove_child(_visual)
	root.add_child(_visual)
	_visual.global_transform = at
	_visual.stop(0.12)
	_visual = null
