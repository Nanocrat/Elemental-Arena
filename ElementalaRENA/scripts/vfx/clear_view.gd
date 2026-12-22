class_name ClearView
extends RefCounted
## Tells the effect shaders (shaders/vfx/vfx_clear_view.gdshaderinc) where the local player and the
## enemies stand, so effects in front of them tear open and the player sees whether they hit.
## Fighters nobody could plainly see (CombatQuery.visible_enemies) never get an opening.

const ENEMY_PARAMETERS: Array[StringName] = [&"clear_view_enemy_0", &"clear_view_enemy_1", &"clear_view_enemy_2"]
const REACH: float = 40.0
## Middle of a fighter's body above their feet.
const BODY_MIDDLE: float = 0.95

## Enemies with an opening right now (tests).
static var open_for: Array[Node3D] = []
## Whose eyes the fight is seen through; null while another camera shows it.
static var viewer: Node3D

## Whether the local player is `fighter` or on their team.
static func is_on_side_of(fighter: Node3D) -> bool:
	if fighter == null or not is_instance_valid(viewer):
		return false
	if viewer == fighter:
		return true
	var own := HealthComponent.find_on(viewer)
	var other := HealthComponent.find_on(fighter)
	return own != null and other != null and own.team_id != 0 and own.team_id == other.team_id

## Follows `watcher` and the enemies they could plainly see. Called every frame by the player's camera.
static func follow(watcher: Node3D) -> void:
	viewer = watcher
	open_for = []
	if not StatusEffects.is_blind(viewer):
		open_for = CombatQuery.visible_enemies(viewer, REACH).slice(0, ENEMY_PARAMETERS.size())
	for index in range(ENEMY_PARAMETERS.size()):
		_write(ENEMY_PARAMETERS[index], open_for[index] if index < open_for.size() else null)
	_write(&"clear_view_self", viewer)

## Closes every opening (another camera is showing the fight).
static func close() -> void:
	viewer = null
	open_for = []
	for parameter in ENEMY_PARAMETERS:
		_write(parameter, null)
	_write(&"clear_view_self", null)

static func _write(parameter: StringName, body: Node3D) -> void:
	var value := Vector4.ZERO
	if body != null:
		var middle := PlayerAnimationController.smooth_position_of(body) + Vector3.UP * BODY_MIDDLE
		value = Vector4(middle.x, middle.y, middle.z, 1.0)
	RenderingServer.global_shader_parameter_set(parameter, value)
