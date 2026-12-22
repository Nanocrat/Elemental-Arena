class_name GrassFire
extends Node3D
## Spreading grass fires on flammable terrain. Each burning cell hurts whoever stands in it, tries to
## ignite neighbouring grass, then burns out into a scorched patch that can't reignite this round.
## Terrain opts in by adding a node to the "flammable_terrain" group with is_flammable(Vector3) and
## ground_height(x, z). A terrain that draws its own burning grass (Verdant Valley) also has
## grass_lit(cell, seconds) and grass_out(cell, burnt); the flames, embers and scorch here are then left out.

const CELL: float = 1.6
const MAX_BURNING: int = 70
const BURN_SECONDS: float = 5.0
const SPREAD_INTERVAL: float = 0.9
const SPREAD_CHANCE: float = 0.7
## Each patch passes the fire on at most this many times...
const SPREADS_PER_CELL: int = 2
## ...and only this many hops away from where it was lit, so fires grow and then die out.
const MAX_GENERATION: int = 4
const DAMAGE_INTERVAL: float = 0.35
const DAMAGE: float = 3.0
const FIRE_COLOR: Color = Color(1.0, 0.42, 0.08)

class Cell:
	var key: Vector2i
	var position: Vector3
	var time_left: float = BURN_SECONDS
	var spread_left: float = SPREAD_INTERVAL
	var source: Node
	var flames: CPUParticles3D
	var embers: MeshInstance3D
	var generation: int = 0
	var spreads_left: int = SPREADS_PER_CELL
	## Seeded by spread_seed and the cell, so a fire lit in the same place spreads alike on every online peer.
	var rng := RandomNumberGenerator.new()

## Changes each round (the same on every peer), so no spot is a dud in every match.
var spread_seed: int = MatchSettings.round_number

var _terrain: Node
var _burning: Dictionary = {}   # Vector2i -> Cell
var _burnt: Dictionary = {}     # Vector2i -> true
var _damage_left: float = 0.0
var _rng := RandomNumberGenerator.new()

## The scene's grass-fire manager (created on first use).
static func get_for(tree: SceneTree) -> GrassFire:
	var existing := tree.get_first_node_in_group(&"grass_fire") as GrassFire
	if existing != null:
		return existing
	var created := GrassFire.new()
	created.name = "GrassFire"
	created.add_to_group(&"grass_fire")
	var root := tree.current_scene if tree.current_scene != null else tree.root
	root.add_child(created)
	return created

## Lights grass at a world position (no-op on rock, sand, water or non-flammable maps).
static func ignite_at(tree: SceneTree, position: Vector3, source: Node) -> bool:
	if tree.get_first_node_in_group(&"flammable_terrain") == null:
		return false
	return get_for(tree).ignite(position, source)

## Puts out burning grass in a radius (water abilities).
static func extinguish_at(tree: SceneTree, position: Vector3, radius: float) -> int:
	var existing := tree.get_first_node_in_group(&"grass_fire") as GrassFire
	return existing.extinguish(position, radius) if existing != null else 0

func _ready() -> void:
	_terrain = get_tree().get_first_node_in_group(&"flammable_terrain")
	_rng.randomize()

## Centres of burning patches (the AI steers around them).
func burning_positions() -> Array[Vector3]:
	var positions: Array[Vector3] = []
	for key in _burning:
		positions.append((_burning[key] as Cell).position)
	return positions

func burning_count() -> int:
	return _burning.size()

func burnt_count() -> int:
	return _burnt.size()

func ignite(position: Vector3, source: Node) -> bool:
	var key := Vector2i(floori(position.x / CELL), floori(position.z / CELL))
	return _ignite_cell(key, source, 0)

func extinguish(position: Vector3, radius: float) -> int:
	var count := 0
	for key in _burning.keys():
		var cell: Cell = _burning[key]
		if Vector2(cell.position.x - position.x, cell.position.z - position.z).length() <= radius:
			Vfx.burst(cell.position + Vector3.UP * 0.4, Color(0.85, 0.88, 0.9), 8, 2.5, 0.12, 0.8, 2.0, Vector3.UP, 30.0)
			_burn_out(key, false)
			count += 1
	if count > 0:
		Sound.play(&"water_splash", position, -6.0)
	return count

func _ignite_cell(key: Vector2i, source: Node, generation: int) -> bool:
	if _terrain == null or _burning.has(key) or _burnt.has(key) or _burning.size() >= MAX_BURNING:
		return false
	var x := (key.x + 0.5) * CELL
	var z := (key.y + 0.5) * CELL
	var y: float = _terrain.call("ground_height", x, z)
	var position := Vector3(x, y, z)
	if not bool(_terrain.call("is_flammable", position)):
		return false
	var cell := Cell.new()
	cell.key = key
	cell.position = position
	cell.source = source
	cell.generation = generation
	cell.rng.seed = hash([spread_seed, key])
	cell.time_left = BURN_SECONDS * cell.rng.randf_range(0.8, 1.2)
	cell.spread_left = SPREAD_INTERVAL * cell.rng.randf_range(0.5, 1.2)
	if _terrain.has_method(&"grass_lit"):
		_terrain.call(&"grass_lit", key, cell.time_left)
	else:
		cell.flames = _make_flames()
		add_child(cell.flames)
		cell.flames.global_position = position + Vector3.UP * 0.15
		cell.embers = _make_embers()
		add_child(cell.embers)
		cell.embers.global_position = position + Vector3.UP * 0.04
		cell.embers.rotation.y = _rng.randf() * TAU
	_burning[key] = cell
	Sound.play(&"fire_burst", position, -12.0, 0.2)
	return true

func _physics_process(delta: float) -> void:
	if _burning.is_empty():
		return
	for key in _burning.keys():
		var cell: Cell = _burning[key]
		cell.time_left -= delta
		cell.spread_left -= delta
		if cell.spread_left <= 0.0 and cell.spreads_left > 0 and cell.generation < MAX_GENERATION:
			cell.spread_left = SPREAD_INTERVAL
			if cell.rng.randf() < SPREAD_CHANCE:
				cell.spreads_left -= 1
				var neighbour: Vector2i = (key as Vector2i) + Vector2i(cell.rng.randi_range(-1, 1), cell.rng.randi_range(-1, 1))
				_ignite_cell(neighbour, cell.source if is_instance_valid(cell.source) else null, cell.generation + 1)
		if cell.time_left <= 0.0:
			_burn_out(key, true)
	_damage_left -= delta
	if _damage_left > 0.0:
		return
	_damage_left = DAMAGE_INTERVAL
	var hit: Dictionary = {}
	for key in _burning:
		var cell: Cell = _burning[key]
		var source := cell.source if is_instance_valid(cell.source) else null
		for target in CombatQuery.targets_in_sphere(self, cell.position + Vector3.UP * 0.6, CELL * 0.6, source):
			if hit.has(target.get_instance_id()):
				continue
			hit[target.get_instance_id()] = true
			DamageService.apply_hit(target, DAMAGE, source, Vector3.ZERO, 0.0, 0.0, 0.0, FIRE_COLOR, 0.0)

func _burn_out(key: Vector2i, scorch: bool) -> void:
	var cell: Cell = _burning[key]
	_burning.erase(key)
	_burnt[key] = true
	if is_instance_valid(cell.flames):
		cell.flames.emitting = false
		get_tree().create_timer(0.8, false).timeout.connect(cell.flames.queue_free)
	if is_instance_valid(cell.embers):
		cell.embers.queue_free()
	if _terrain.has_method(&"grass_out"):
		_terrain.call(&"grass_out", key, scorch)
	else:
		_add_scorch(cell.position, 1.0 if scorch else 0.6)

func _make_flames() -> CPUParticles3D:
	var flames := CPUParticles3D.new()
	flames.amount = 26
	flames.lifetime = 0.75
	flames.local_coords = false
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(CELL * 0.45, 0.05, CELL * 0.45)
	flames.direction = Vector3.UP
	flames.spread = 12.0
	flames.initial_velocity_min = 1.6
	flames.initial_velocity_max = 3.2
	flames.gravity = Vector3(0.0, 2.0, 0.0)
	flames.damping_min = 1.0
	flames.damping_max = 2.0
	Vfx.style_glow_particles(flames, FIRE_COLOR, 0.2)
	flames.emitting = true
	return flames

## Glowing ember bed under a burning patch so the ground itself reads as on fire.
func _make_embers() -> MeshInstance3D:
	return _ground_card("fire_ember_bed", CELL * 1.25)

## A painted card (resources/vfx/materials/<material_name>.tres) `width` metres across, lying flat.
func _ground_card(material_name: String, width: float) -> MeshInstance3D:
	var card := MeshInstance3D.new()
	card.mesh = VfxSpawner.mesh(&"Quad_Card")
	card.material_override = load("res://resources/vfx/materials/%s.tres" % material_name) as Material
	card.layers = VfxPlayer.RENDER_LAYER
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.basis = Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3.ONE * width)
	return card

func _add_scorch(position: Vector3, darkness: float) -> void:
	var mark := _ground_card("fire_scorch", CELL * _rng.randf_range(1.1, 1.45))
	mark.set_instance_shader_parameter(&"instance_erosion", (1.0 - darkness) * 0.5)
	add_child(mark)
	mark.global_position = position + Vector3.UP * 0.03
	mark.rotate_y(_rng.randf() * TAU)
