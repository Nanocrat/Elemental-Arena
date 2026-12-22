class_name VfxSpawner
extends RefCounted
## Plays VfxRecipes as VfxPlayer nodes (VFX revamp part 1). Effects are capped at MAX_LIVE: the
## oldest is culled first. Library meshes and recipes are loaded once and cached.
##
##   VfxSpawner.play(VfxSpawner.load_recipe("fire/fireball"), transform, size)
##   VfxSpawner.play_on(recipe, fighter, &"hand_r")      # follows the hand bone

const MAX_LIVE: int = 96
const MESH_GLB: String = "res://assets/vfx/shared/vfx_meshes.glb"
const RECIPE_PATH: String = "res://resources/vfx/%s.tres"

## Plays per recipe id, for tests and previews.
static var play_counts: Dictionary = {}
static var _live: Array = []
static var _meshes: Dictionary = {}
static var _recipes: Dictionary = {}
## Finished one-shot players by recipe id, out of the tree and ready to play again.
static var _pool: Dictionary = {}
const POOL_PER_RECIPE: int = 10

## Plays `recipe` at `at` (world space, or local to `parent` when given), `size` times its authored
## size. Returns the player, or null when there's no scene to play in.
static func play(recipe: VfxRecipe, at: Transform3D, size: float = 1.0, parent: Node3D = null) -> VfxPlayer:
	if recipe == null:
		return null
	var root: Node = parent if parent != null else Vfx.scene_root()
	if root == null or not root.is_inside_tree():
		return null
	_prune()
	if _live.size() >= MAX_LIVE:
		_cull_oldest()
	# Loops are held by whoever started them, so only fire-and-forget effects are reused.
	var player := _take(recipe) if parent == null and not recipe.loop else null
	var reused := player != null
	if not reused:
		player = VfxPlayer.new()
		player.name = "Vfx_" + String(recipe.id).replace("/", "_")
		player.pooled = parent == null and not recipe.loop
	root.add_child(player)
	if parent != null:
		player.transform = at
	else:
		player.global_transform = at
	if reused:
		player.replay(size)
	else:
		player.setup(recipe, size)
	_live.append(player)
	play_counts[recipe.id] = int(play_counts.get(recipe.id, 0)) + 1
	return player

## Drops the oldest one-shot; loops (statuses, projectiles, zones) stay until whoever started them
## stops them.
static func _cull_oldest() -> void:
	for index in range(_live.size()):
		var player := _live[index] as VfxPlayer
		if not player.is_looping():
			_live.remove_at(index)
			player.visible = false
			player.queue_free()
			return

## Plays `recipe` attached to `fighter`'s `socket` (VfxSockets), so it follows that bone.
static func play_on(recipe: VfxRecipe, fighter: Node3D, socket: StringName, size: float = 1.0) -> VfxPlayer:
	var node := VfxSockets.resolve(fighter, socket)
	if node == null:
		return null
	return play(recipe, Transform3D.IDENTITY, size, node)

## Plays a recipe by id at a world position facing `direction` (shorthand for executors).
static func play_at(path_id: String, position: Vector3, size: float = 1.0, direction: Vector3 = Vector3.ZERO) -> VfxPlayer:
	var player := play(load_recipe(path_id), Transform3D(Basis(), position), size)
	if player != null and not direction.is_zero_approx():
		player.set_direction(direction)
	return player

## The recipe at resources/vfx/<path_id>.tres (cached), or null.
static func load_recipe(path_id: String) -> VfxRecipe:
	if _recipes.has(path_id):
		return _recipes[path_id]
	var path := RECIPE_PATH % path_id
	var recipe: VfxRecipe = load(path) as VfxRecipe if ResourceLoader.exists(path) else null
	if recipe != null and recipe.id == &"":
		recipe.id = StringName(path_id)
	_recipes[path_id] = recipe
	return recipe

## Whether `path_id` is already loaded (or known missing).
static func is_cached(path_id: String) -> bool:
	return _recipes.has(path_id)

## Drops loaded recipes (tests).
static func forget_cache() -> void:
	_recipes.clear()

## A mesh from the shared effect-mesh library by node name.
static func mesh(mesh_name: StringName) -> Mesh:
	if _meshes.is_empty() and ResourceLoader.exists(MESH_GLB):
		var library := (load(MESH_GLB) as PackedScene).instantiate()
		for node in library.find_children("*", "MeshInstance3D", true, false):
			_meshes[StringName(node.name)] = (node as MeshInstance3D).mesh
		library.free()
	return _meshes.get(mesh_name) as Mesh

## Loads every recipe of the given elements (and the shared ones) and builds one of each one-shot
## for the pool, so nothing is loaded or built mid-fight.
static func warm(elements: Array) -> void:
	mesh(&"Quad_Card")
	# Dust, wind and ice belong to movement and Water, whoever is fighting.
	var folders: Array[String] = ["shared", "earth", "air", "ice"]
	for id: Variant in elements:
		if not String(id) in folders:
			folders.append(String(id))
	for folder in folders:
		for file in ResourceLoader.list_directory("res://resources/vfx/%s" % folder):
			if not file.ends_with(".tres"):
				continue
			var recipe := load_recipe("%s/%s" % [folder, file.trim_suffix(".tres")])
			if recipe == null or recipe.loop or not (_pool.get(recipe.id, []) as Array).is_empty():
				continue
			var player := VfxPlayer.new()
			player.name = "Vfx_" + String(recipe.id).replace("/", "_")
			player.pooled = true
			player.setup(recipe, 1.0)
			player.set_process(false)
			_store(player)

## Takes a finished one-shot out of the scene and keeps it for the next play.
static func retire(player: VfxPlayer) -> void:
	_live.erase(player)
	player.visible = false
	_retire_later.call_deferred(player)

static func _retire_later(player: Variant) -> void:
	if not is_instance_valid(player) or (player as Node).is_queued_for_deletion():
		return
	var node := player as VfxPlayer
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	_store(node)

static func _store(player: VfxPlayer) -> void:
	var waiting: Array = _pool.get_or_add(player.recipe_id, [])
	if waiting.size() >= POOL_PER_RECIPE:
		player.queue_free()
	else:
		waiting.append(player)

static func _take(recipe: VfxRecipe) -> VfxPlayer:
	var waiting: Array = _pool.get(recipe.id, [])
	while not waiting.is_empty():
		var player: Variant = waiting.pop_back()
		if is_instance_valid(player) and (player as VfxPlayer).is_recipe(recipe):
			return player
		if is_instance_valid(player):
			(player as Node).free()
	return null

## Frees the pooled players (they're outside the tree, so nothing else would).
static func drain_pool() -> void:
	for waiting: Array in _pool.values():
		for player: Variant in waiting:
			if is_instance_valid(player):
				(player as Node).free()
	_pool.clear()

## Lets go of everything held in statics (called as the game closes: whatever is still held after
## the renderer shuts down crashes the exit).
static func release() -> void:
	_live.clear()
	drain_pool()
	_recipes.clear()
	_meshes.clear()
	VfxPlayer.forget_scaled()

## Effects currently playing.
static func live_count() -> int:
	_prune()
	return _live.size()

## Removes every live effect (round reloads, tests).
static func clear() -> void:
	for player in _live:
		if is_instance_valid(player):
			(player as Node).queue_free()
	_live.clear()

static func _prune() -> void:
	_live = _live.filter(func(player: Variant) -> bool:
		return is_instance_valid(player) and not (player as Node).is_queued_for_deletion())
