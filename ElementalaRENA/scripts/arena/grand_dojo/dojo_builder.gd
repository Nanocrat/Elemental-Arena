class_name DojoBuilder
extends GreyboxArenaBuilder
## The Grand Dojo. Two GLBs from Blender: the **greybox** (`tools/blender/grand_dojo/greybox.py`,
## `dojo_greybox.glb`) is the gameplay truth (its blocks give the trimesh collision and its empties the
## markers SPAWN_*, HAZARD_*, INTERACT_*, VIEW_*), drawn hidden; the **art** (`assemble_dojo.py`,
## `dojo_art.glb`: the architecture kit and props placed on the greybox layout) is what you see.
## This also adds the play-area boundary, the navigation bake and the interactive hazards.
## Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md.
##
## 1v1 plays in the central hall (floor, aisles, altar, balconies); FULL also opens the training
## halls and the courtyard for the planned free-for-all and team modes.

enum PlayArea { CENTRAL, FULL }

const GREYBOX: String = "res://assets/environments/grand_dojo/dojo_greybox.glb"
const ART: String = "res://assets/environments/grand_dojo/dojo_art.glb"
const TEXTURE_DIR: String = "res://assets/materials/textures/grand_dojo/"
## Hall interior (x min, z min, width, depth) and the whole playable map, in metres.
const CENTRAL_BOUNDS: Rect2 = Rect2(-32.0, -38.0, 64.0, 68.0)
## Layout v3: the whole map runs out through the courtyard's rear gate to the overlook terrace (z 94).
const FULL_BOUNDS: Rect2 = Rect2(-44.5, -39.0, 89.0, 135.0)

@export var play_area: PlayArea = PlayArea.CENTRAL
## Debug: draw the greybox blocks instead of the art.
@export var show_greybox: bool = false


func _ready() -> void:
	# Free-for-all and team matches use the whole map (halls, courtyard, overlook).
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if settings != null and bool(settings.call("is_multi_fighter")):
		play_area = PlayArea.FULL
	_begin(2)
	_load_greybox(GREYBOX, show_greybox)
	if not show_greybox:
		_load_art()
	_add_interactives()
	var bounds := CENTRAL_BOUNDS if play_area == PlayArea.CENTRAL else FULL_BOUNDS
	_build_box_boundary(bounds)
	var full := FULL_BOUNDS.grow(1.0)
	_bake_navigation.call_deferred(AABB(Vector3(full.position.x, -3.0, full.position.y), Vector3(full.size.x, 16.0, full.size.y)))

## The owner's interactive hazards: a fire zone at every HAZARD_Brazier_## marker, the ringing gong at
## INTERACT_Gong_01, and breakable training-hall racks (GB_Break_Rack_## meshes).
func _add_interactives() -> void:
	var interactives := Node3D.new()
	interactives.name = "Interactives"
	add_child(interactives)
	for marker_name in markers("HAZARD_Brazier_"):
		var brazier := DojoBrazier.new()
		brazier.name = marker_name
		interactives.add_child(brazier)
		brazier.global_position = marker(marker_name)
	if marker("INTERACT_Gong_01") != Vector3.INF:
		var gong := DojoGong.new()
		gong.name = "Gong"
		interactives.add_child(gong)
		gong.global_position = marker("INTERACT_Gong_01")
	var art := _static_root.get_node_or_null("Art")
	for node in _static_root.find_children("GB_Break_Rack_*", "MeshInstance3D", true, false):
		var rack := String(node.name).trim_prefix("GB_")   # Break_Rack_01 -> DOJO_Break_Rack_01 in the art
		var rack_art := art.find_child("DOJO_" + rack, true, false) as Node3D if art != null else null
		var rack_broken := art.find_child("DOJO_%s_Broken" % rack, true, false) as Node3D if art != null else null
		DojoBreakable.attach(node as MeshInstance3D, rack_art, rack_broken)

## Warm practical lights at the LIGHT_* empties exported with the art (hanging lanterns, pedestal
## braziers), plus a soft fill over the fighting floor so it stays the best-lit, most readable area.
func _add_lights(art: Node3D) -> void:
	var lights := Node3D.new()
	lights.name = "Lights"
	add_child(lights)
	for node in art.find_children("LIGHT_*", "Node3D", true, false):
		var marker := node as Node3D
		var lantern := String(marker.name).begins_with("LIGHT_Lantern")
		var light := OmniLight3D.new()
		light.name = String(marker.name)
		light.light_color = Color(1.0, 0.74, 0.46) if lantern else Color(1.0, 0.6, 0.3)
		light.light_energy = 1.3 if lantern else 1.5
		light.omni_range = 15.0 if lantern else 9.0
		light.light_volumetric_fog_energy = 0.6
		lights.add_child(light)
		light.global_position = marker.global_position
	for spot in [Vector2(-11.0, -11.0), Vector2(11.0, -11.0), Vector2(-11.0, 11.0), Vector2(11.0, 11.0)]:
		var fill := OmniLight3D.new()   # over each quarter of the fighting floor: the brightest, calmest area
		fill.name = "FloorFill"
		fill.light_color = Color(1.0, 0.95, 0.88)
		fill.light_energy = 1.7
		fill.omni_range = 30.0
		fill.omni_attenuation = 0.7
		lights.add_child(fill)
		fill.global_position = Vector3(spot.x, 11.0, spot.y)
	# Soft warm bounce up into the coffered ceiling so it doesn't read as a black void.
	for spot in [Vector2(-12.0, 0.0), Vector2(12.0, 0.0)]:
		var bounce := OmniLight3D.new()
		bounce.name = "CeilingBounce"
		bounce.light_color = Color(1.0, 0.8, 0.62)
		bounce.light_energy = 0.9
		bounce.omni_range = 22.0
		bounce.omni_attenuation = 1.2
		bounce.shadow_enabled = false
		lights.add_child(bounce)
		bounce.global_position = Vector3(spot.x, 15.0, spot.y)

## The visible map (kit + props on the greybox layout). Painted textures go through ToonStyle. The roofs
## cast shadows, so inside the hall the light comes from the lanterns and braziers (see _add_lights).
func _load_art() -> void:
	var root := _load_art_scene(ART, TEXTURE_DIR, "Dojo_")
	if root != null:
		_add_lights(root)
