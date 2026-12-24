class_name DojoV3Builder
extends DojoV2Builder
## The Grand Dojo with its life, light and sound pass. Layout, collision and hazards are v2's own greybox and
## DojoBuilder's; only what you see and hear is new: `DojoV3Art` and `DojoV3Life`.
## Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md.

const POND_CENTRE: Vector2 = Vector2(-19.0, 52.0)
const POND_RADII: Vector2 = Vector2(6.1, 5.2)
const POND_SURFACE: float = -1.57

var art: DojoV3Art
var life: DojoV3Life

func _ready() -> void:
	var settings := get_tree().root.get_node_or_null(^"MatchSettings")
	if settings != null and bool(settings.call("is_multi_fighter")):
		play_area = PlayArea.FULL
	_begin(2)
	_load_greybox(FOLDER + "dojo_greybox.glb", show_greybox)
	if not show_greybox:
		art = DojoV3Art.new()
		art.name = "Art"                                          # where DojoBuilder looks for the rack meshes
		_static_root.add_child(art)
		art.build_dojo(get_node_or_null(^"../Sun") as DirectionalLight3D)
		_add_steps(art)
		var pond := WaterZone.new()
		pond.name = "KoiPond"
		pond.surface_height = POND_SURFACE
		pond.center = POND_CENTRE
		pond.radii = POND_RADII
		add_child(pond)
	_add_interactives()
	if art != null:
		life = DojoV3Life.new()
		life.name = "Life"
		life.art = art
		add_child(life)
	_build_box_boundary(HALL_BOUNDS if play_area == PlayArea.CENTRAL else MAP_BOUNDS)
	var full := MAP_BOUNDS.grow(1.0)
	_bake_navigation.call_deferred(AABB(Vector3(full.position.x, -3.0, full.position.y), Vector3(full.size.x, 16.0, full.size.y)))

## For menus and select stages that set their own light: holds the sun at `hour` (0 morning, 1 late).
func stand_still(hour: float = 0.3) -> void:
	var sun := get_node_or_null(^"../Sun") as DojoV3Sun
	if sun != null:
		sun.set_process(false)
		sun.set_hour(hour)
