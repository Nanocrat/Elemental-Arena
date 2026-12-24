class_name DojoBreakable
extends Node
## Makes a map prop breakable (Grand Dojo weapon racks GB_Break_Rack_##, Stone Arena standing stones
## GB_Break_Monolith_##; the name is historical): attacks damage
## it through the normal damage pipeline (it owns a HealthComponent and sits in the "structures"
## group, so hits on it charge no ultimate and apply no status effects), and when its health runs out
## the prop shatters: its mesh and collision go away. Online the host decides the break and tells
## every peer (the node path is the same on both, the maps are built deterministically).
## With `regrow_seconds` > 0 the prop rises back out of the ground that long after breaking (game
## time), once no fighter stands where it would grow.

const MAX_HEALTH: float = 40.0
## How long the regrow rise takes, in seconds.
const RISE_SECONDS: float = 0.6

## The prop's greybox mesh; its StaticBody3D children are its collision.
var prop: MeshInstance3D
## The prop's art (hidden on break) and its broken art (shown on break), if the map has them.
var art: Node3D
var broken_art: Node3D
var broken: bool = false
## Seconds after breaking until the prop regrows; 0 = stays broken.
var regrow_seconds: float = 0.0
## Shatter debris colours (wood for racks; stone props pass their own).
var debris_colors: Array[Color] = [Color(0.55, 0.32, 0.2), Color(0.75, 0.2, 0.15)]

var _was_visible: bool = true
var _layers: Dictionary = {}
var _regrow_at: int = 0

## Adds the breakable behaviour to `mesh` (call from the arena builder after its collision exists).
static func attach(mesh: MeshInstance3D, art_node: Node3D = null, broken_node: Node3D = null,
		max_health: float = MAX_HEALTH, regrow: float = 0.0) -> DojoBreakable:
	var breakable := DojoBreakable.new()
	breakable.regrow_seconds = regrow
	breakable.name = "Breakable"
	breakable.prop = mesh
	breakable.art = art_node
	breakable.broken_art = broken_node
	if broken_node != null:
		broken_node.visible = false
	var health := HealthComponent.new()
	health.name = "HealthComponent"
	health.maximum_health = max_health
	mesh.add_child(health)
	mesh.add_child(breakable)
	mesh.add_to_group(&"structures")
	health.depleted.connect(breakable._on_depleted)
	return breakable

func _on_depleted() -> void:
	# Depletion only happens where damage resolves (offline or the host).
	_shatter.rpc()

@rpc("authority", "call_local", "reliable")
func _shatter() -> void:
	if broken or prop == null:
		return
	broken = true
	_was_visible = prop.visible
	_regrow_at = GameClock.now_msec() + int(regrow_seconds * 1000.0)
	prop.visible = false
	if art != null:
		art.visible = false
	if broken_art != null:
		broken_art.visible = true
	for body in prop.find_children("*", "StaticBody3D", true, false):
		var solid := body as StaticBody3D
		_layers[solid] = Vector2i(solid.collision_layer, solid.collision_mask)
		solid.collision_layer = 0
		solid.collision_mask = 0
	var centre := prop.global_transform * prop.get_aabb().get_center()
	Vfx.burst(centre, debris_colors[0], 24, 7.0, 0.14, 0.6, -14.0, Vector3.UP, 120.0, false)
	Vfx.burst(centre, debris_colors[1], 10, 5.0, 0.1, 0.5, -14.0, Vector3.UP, 120.0, false)
	Sound.play(&"hit_heavy", centre, -4.0, 0.15)

func _process(_delta: float) -> void:
	# Regrowth is decided where damage resolves (offline or the host) and sent to every peer.
	if not broken or regrow_seconds <= 0.0 or not multiplayer.is_server():
		return
	if GameClock.now_msec() >= _regrow_at and _is_clear():
		_regrow.rpc()

## No fighter stands inside the prop's footprint (grown a little), so it can rise without trapping one.
func _is_clear() -> bool:
	var box := prop.global_transform * prop.get_aabb()
	box = box.grow(0.6)
	for fighter in get_tree().get_nodes_in_group(&"fighters"):
		var spot := (fighter as Node3D).global_position + Vector3.UP * 0.9
		if box.has_point(spot):
			_regrow_at = GameClock.now_msec() + 500
			return false
	return true

@rpc("authority", "call_local", "reliable")
func _regrow() -> void:
	if not broken or prop == null:
		return
	broken = false
	for solid: StaticBody3D in _layers:
		if is_instance_valid(solid):
			solid.collision_layer = (_layers[solid] as Vector2i).x
			solid.collision_mask = (_layers[solid] as Vector2i).y
	_layers.clear()
	var health := prop.get_node_or_null("HealthComponent") as HealthComponent
	if health != null:
		health.reset_to_full()
	prop.visible = _was_visible
	if art != null:
		art.visible = true
	if broken_art != null:
		broken_art.visible = false
	# Rise out of the ground (the floor hides the part still below it).
	var box := prop.global_transform * prop.get_aabb()
	var base := Vector3(box.get_center().x, box.position.y, box.get_center().z)
	for piece: Node3D in [prop, art]:   # the collision block and its art rise together
		if piece == null:
			continue
		var rest := piece.position
		piece.position = rest - Vector3.UP * box.size.y
		piece.create_tween().tween_property(piece, "position", rest, RISE_SECONDS).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	Vfx.burst(base, debris_colors[0], 18, 4.0, 0.12, 0.5, -10.0, Vector3.UP, 160.0, false)
	Sound.play(&"stone_slide", base, -6.0, 0.1)
