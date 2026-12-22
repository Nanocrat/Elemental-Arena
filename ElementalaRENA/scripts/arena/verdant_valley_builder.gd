class_name VerdantValleyBuilder
extends GreyboxArenaBuilder
## The reworked Verdant Valley: a cliff-ringed bowl with a river, a climbable giant tree and a boulder
## shelf. Greybox stage: `tools/blender/verdant_valley/greybox.py` gives the shapes, collision and
## markers (RIVER_## is the river's course, CLIFF_## the foot of the cliffs).
## It also sets up the valley's hazards (flash flood, breakable log, rockfall, element reactions) and, with
## the art, its wildlife and light shafts.
## Brief: Documentation/03 - Gameplay Systems/Verdant Valley.md.

const GREYBOX: String = "res://assets/environments/verdant_valley/verdant_greybox.glb"
## Draw the finished art over a hidden greybox; off = the plain layout blocks.
@export var show_art: bool = false

## Pool under the waterfall: centre and radii of its water (greybox POOL plus the water margin).
const POOL_CENTRE: Vector2 = Vector2(-5.0, -35.0)
const POOL_RADII: Vector2 = Vector2(8.7, 5.7)

var river: RiverZone
var flood: ValleyFlood
var fallen_log: ValleyLog
var boulders: Array[ValleyBoulder] = []
var elements: ValleyElements
var wildlife: ValleyWildlife
var _art: VerdantArt

func _ready() -> void:
	marker_prefixes.append_array(["RIVER_", "CLIFF_", "GRASS_"])
	_begin(2)
	_load_greybox(GREYBOX, not show_art)
	_build_water()
	_build_cliff_boundary()
	if show_art:
		_build_art()
	_build_hazards()
	if show_art:
		_build_wildlife()
	_bake_navigation.call_deferred(AABB(Vector3(-46.0, -3.0, -46.0), Vector3(92.0, 14.0, 92.0)))

func _build_art() -> void:
	var trunks: Array[Vector3] = []
	for node in _static_root.find_children("GB_TreeTrunk*", "MeshInstance3D", true, false):
		var box := (node as MeshInstance3D).global_transform * (node as MeshInstance3D).get_aabb()
		trunks.append(Vector3(box.get_center().x, box.position.y + 0.4, box.get_center().z))
	var tall_grass: Array[Vector3] = []
	for marker_name in markers("GRASS_"):
		tall_grass.append(marker(marker_name))
	var art := VerdantArt.new()
	art.name = "VerdantArt"
	_static_root.add_child(art)
	art.build(trunks, tall_grass, get_node_or_null(^"../Sun") as DirectionalLight3D)
	_art = art

## Everything here is made in a fixed order with fixed names, so online peers address the same nodes.
func _build_hazards() -> void:
	fallen_log = ValleyLog.new()
	fallen_log.name = "Log"
	_static_root.add_child(fallen_log)
	var halves: Array[Node3D] = []
	if _art != null:
		halves = [_art.piece("HZ_LogHalf_1"), _art.piece("HZ_LogHalf_2")]
	fallen_log.setup(_layout_block("GB_Log"), _look("ART_Log", "GB_Log"), halves, river)
	var stones := _static_root.find_children("GB_Boulder*", "MeshInstance3D", true, false)
	for i in range(stones.size()):
		var boulder := ValleyBoulder.new()
		boulder.name = "Boulder_%02d" % (i + 1)
		_static_root.add_child(boulder)
		var look: Node3D = _art.piece("ART_Boulder_%02d" % (i + 1)) if _art != null else stones[i]
		boulder.setup(stones[i] as MeshInstance3D, look, river)
		boulders.append(boulder)
	flood = ValleyFlood.new()
	flood.name = "Flood"
	flood.river = river
	flood.fallen_log = fallen_log
	elements = ValleyElements.new()
	elements.name = "Elements"
	elements.river = river
	elements.flood = flood
	elements.boulders = boulders
	if _art != null:
		flood.water = _art.shared_material("Verdant_Water")
		flood.fall = _art.shared_material("Verdant_Fall")
		flood.spray = _art.emitter(110, 0.7, Vector3(3.0, 0.3, 1.4), Vector3(0.0, 5.5, 0.0), Color(0.93, 0.99, 1.0, 0.85), 0.13)
		(flood.spray.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -11.0, 0.0)
		flood.spray.preprocess = 0.0
		flood.spray.emitting = false
		flood.add_child(flood.spray)
		elements.water = flood.water
		elements.ice_mesh = _art.piece("HZ_Ice")
	add_child(flood)
	add_child(elements)

func _build_wildlife() -> void:
	wildlife = ValleyWildlife.new()
	wildlife.name = "Wildlife"
	wildlife.river = river
	wildlife.flood = flood
	wildlife.boulders = boulders
	var grass: Array[Vector3] = []
	for marker_name in markers("GRASS_"):
		grass.append(marker(marker_name))
	var high: Array[Vector3] = []
	for node in _static_root.find_children("GB_Rock*", "MeshInstance3D", true, false):
		var rock := node as MeshInstance3D
		high.append((rock.global_transform * rock.get_aabb()).get_center() + Vector3.UP * 5.0)
	var tree := marker("VIEW_Tree")
	for step: Vector3 in [Vector3(-0.8, 2.0, 1.6), Vector3(-0.8, 2.0, -1.6), Vector3(7.4, 2.0, 0.8)]:
		high.append(tree + step)
	for along: float in [-9.0, -6.0, -2.5, 0.5, 4.0, 7.0]:
		high.append(marker("VIEW_Shelf") + Vector3(3.0, 2.0, along))
	for bank: String in ["VIEW_Pool", "VIEW_WestBank"]:
		grass.append(marker(bank))
	wildlife.setup(grass, high)
	wildlife.fish = ValleyFish.new()
	wildlife.fish.name = "Fish"
	wildlife.fish.river = river
	wildlife.fish.flood = flood
	wildlife.fish.setup(_art.plant("LIFE_Fish"), _art.shared_material("Verdant_Fish"))
	add_child(wildlife)
	wildlife.add_child(wildlife.fish)

## A quiet valley for the menu: no floods, and the sun stands still at `hour` (see ValleySun).
func stand_still(hour: float) -> void:
	flood.set_physics_process(false)
	var sun := get_node_or_null(^"../Sun") as ValleySun
	if sun != null:
		sun.set_process(false)
		sun.set_hour(hour)

func _layout_block(block_name: String) -> MeshInstance3D:
	return _static_root.find_children(block_name + "*", "MeshInstance3D", true, false)[0] as MeshInstance3D

## The finished piece if the art is on, else the greybox block itself.
func _look(art_name: String, block_name: String) -> Node3D:
	return _art.piece(art_name) if _art != null else _layout_block(block_name)

## The water sheet carries Water benders only (its own collision layer); everyone else wades the bed.
func _build_water() -> void:
	for sheet in _static_root.find_children("GB_Water*", "MeshInstance3D", true, false):
		for node in sheet.find_children("*", "StaticBody3D", true, false):
			var body := node as StaticBody3D
			body.collision_layer = ValleyBuilder.WATER_SURFACE_LAYER
			body.collision_mask = 0
	var zone := RiverZone.new()
	zone.name = "River"
	zone.course = _course("RIVER_")
	zone.surface_height = marker("RIVER_01").y
	zone.center = POOL_CENTRE
	zone.radii = POOL_RADII
	add_child(zone)
	river = zone
