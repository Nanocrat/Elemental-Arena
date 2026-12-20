extends Node
## Captures the element select screen to build/select/: the intro mid-rise, then per fighter
## just after picking (shine, burst) and settled, then the last fighter in each colour. Needs a window (no --headless):
## $GV --path . res://tools/select_capture/select_capture.tscn

const MAIN_MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const OUT: String = "res://build/select/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	MatchSettings.player_element = 0
	var menu := MAIN_MENU.instantiate() as MainMenu
	add_child(menu)
	await get_tree().create_timer(0.5).timeout
	menu.call("_show", MainMenu.Screen.SELECT)
	await get_tree().create_timer(0.18).timeout
	await _shot("select_0_intro.png")
	var select := menu.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is ElementSelectScreen)[0] as ElementSelectScreen
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		select.select(index, true)
		await get_tree().create_timer(0.25).timeout
		await _shot("select_%d_%s_pick.png" % [index + 1, MatchSettings.ELEMENT_IDS[index]])
		await get_tree().create_timer(1.5).timeout
		await _shot("select_%d_%s.png" % [index + 1, MatchSettings.ELEMENT_IDS[index]])
	# The last fighter in every colour (COLOUR swatches).
	for colour in range(1, select.swatches().size()):
		select.set_palette(colour)
		await get_tree().create_timer(0.6).timeout
		await _shot("select_colour_%d.png" % colour)
	select.set_palette(0)
	get_tree().quit(0)

func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + file_name))
	print("saved ", OUT + file_name, "  picked: ", MatchSettings.ELEMENT_IDS[MatchSettings.player_element])
