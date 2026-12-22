class_name DojoV2Builder
extends DojoBuilder
## The reworked Grand Dojo, laid out like a real one: kamiza in the north, a flat fighting floor, pillared
## tatami aisles under one gallery, and a tall open-timber roof with sun falling through high windows.
## Layout and collision: `tools/blender/grand_dojo_v2/layout.py`. Hazards come from DojoBuilder.
## Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md.

const FOLDER: String = "res://assets/environments/grand_dojo_v2/"
## Hall interior and the whole map (x min, z min, width, depth), in metres.
const HALL_BOUNDS: Rect2 = Rect2(-30.5, -30.5, 61.0, 61.0)
const MAP_BOUNDS: Rect2 = Rect2(-42.5, -31.5, 85.0, 127.0)

func _ready() -> void:
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if settings != null and bool(settings.call("is_multi_fighter")):
		play_area = PlayArea.FULL
	_begin(2)
	_load_greybox(FOLDER + "dojo_greybox.glb", show_greybox)
	if not show_greybox:
		var art := DojoArt.new()
		art.name = "Art"                                          # where DojoBuilder looks for the rack meshes
		_static_root.add_child(art)
		art.build_dojo(get_node_or_null(^"../Sun") as DirectionalLight3D)
		var pond := WaterZone.new()
		pond.name = "KoiPond"
		pond.surface_height = -1.57
		pond.center = Vector2(-19.0, 52.0)
		pond.radii = Vector2(6.1, 5.2)
		add_child(pond)
	_add_interactives()
	_build_box_boundary(HALL_BOUNDS if play_area == PlayArea.CENTRAL else MAP_BOUNDS)
	var full := MAP_BOUNDS.grow(1.0)
	_bake_navigation.call_deferred(AABB(Vector3(full.position.x, -3.0, full.position.y), Vector3(full.size.x, 16.0, full.size.y)))
