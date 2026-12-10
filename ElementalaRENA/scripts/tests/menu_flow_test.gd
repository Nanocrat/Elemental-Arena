extends Node
## Headless checks for the front end: element menu data, the shared UI pieces, and the
## main menu → element select → match setup flow with keyboard focus and Esc back.

const MAIN_MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")

var _failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_element_data()
	_test_ui_kit()
	await _test_flow()
	if _failures == 0:
		print("Menu flow tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_element_data() -> void:
	for id in MatchSettings.ELEMENT_IDS:
		var element := load("res://resources/elements/%s.tres" % id) as ElementDefinition
		var stats := [element.stat_offense, element.stat_defense, element.stat_range, element.stat_mobility]
		_check(not element.motto.is_empty() and not element.menu_description.is_empty(), "%s has a motto and description" % id)
		_check(stats.all(func(v: int) -> bool: return v >= 1 and v <= 10), "%s stats are 1-10" % id)

func _test_ui_kit() -> void:
	_check(UiKit.title_font() is FontVariation, "the title font is the Cinzel file")
	var plate := PlateButton.new("TEST")
	plate.accent = UiKit.menu_accent(1)
	_check(plate.accent == UiKit.MENU_ACCENTS[1] and plate.text == "TEST", "a plate keeps its text and new accent")
	plate.free()
	_check(UiKit.plate_fill(UiKit.menu_accent(3)).get_luminance() < 0.4, "Air's pale accent gets a dark plate behind white text")
	var panel := UiKit.facet_panel()
	_check(panel is PanelContainer, "facet_panel builds a panel")
	panel.free()

func _test_flow() -> void:
	MatchSettings.player_element = 0
	var menu := MAIN_MENU.instantiate() as MainMenu
	add_child(menu)
	await _frames(3)
	var entries := (_all(menu, PlateButton)
		.filter(func(b: Node) -> bool: return (b as Control).is_visible_in_tree())
		.map(func(b: Node) -> String: return (b as Button).text))
	_check(entries == ["PLAY", "PLAY ONLINE", "TRAINING", "SETTINGS", "CREDITS", "QUIT"], "main menu lists Play, Play Online, Training, Settings, Credits, Quit %s" % str(entries))
	_check(_focused(menu) == "PLAY", "PLAY has focus on open")
	_press_focused(menu)  # PLAY
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.SELECT, "PLAY opens element select")
	var select := _all(menu, ElementSelectScreen)[0] as ElementSelectScreen
	_check(select.plate_count() == MatchSettings.ELEMENT_IDS.size(), "one element tile per fighter (%d)" % select.plate_count())
	_check(_focused(menu) == "FIRE", "the selected element's tile has focus")
	_key(KEY_RIGHT)
	await _frames(2)
	_check(MatchSettings.player_element == 1 and select.accent == UiKit.menu_accent(1), "moving right selects Water and recolours the screen")
	var names := select.find_children("*", "Label", true, false).map(func(l: Node) -> String: return (l as Label).text)
	_check(names.has("Water") and names.has("Flow. Turn. Drown."), "the detail panel shows Water")
	select.tile(3).mouse_entered.emit()
	await _frames(2)
	_check(MatchSettings.player_element == 3, "hovering an element tile selects it")
	select.tile(4).pressed.emit()
	await _frames(2)
	_check(MatchSettings.player_element == 4, "clicking an element tile selects it")
	var stage := menu.get("_stage") as ShowcaseStage
	var fighters: Array = menu.get("_fighters")
	_check(int(menu.get("_shown")) == 4 and (fighters[4] as Node3D).visible and not (fighters[3] as Node3D).visible, "only the chosen fighter stands on the stage")
	_check(stage.current_arena() == &"valley", "Lightning's stage is in the valley (the storm at the arch)")
	select.select(0, false)
	await _frames(2)
	_check(stage.current_arena() == &"caldera", "Fire's stage is the Cinder Caldera")
	select.select(1, false)
	await _frames(2)
	_check(stage.current_arena() == &"harbor", "Water's stage is the Frostbound Harbour")
	var before := float(menu.call("get_yaw_offset"))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	select.stage_area().gui_input.emit(press)
	var drag := InputEventMouseMotion.new()
	drag.relative = Vector2(120.0, 0.0)
	select.stage_area().gui_input.emit(drag)
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	select.stage_area().gui_input.emit(release)
	await _frames(2)
	_check(float(menu.call("get_yaw_offset")) > before + 0.5, "dragging on the stage turns the fighter")
	_check(select.kit_tiles().size() >= 7, "the kit row shows every ability (%d)" % select.kit_tiles().size())
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.MAIN, "Esc on select goes back to the main menu")
	_press_focused(menu)
	await _frames(2)
	select.confirmed.emit()
	await _frames(2)
	var setup := _all(menu, MatchSetupScreen)[0] as MatchSetupScreen
	_check(menu.screen == MainMenu.Screen.SETUP and setup.visible, "SELECT opens match setup")
	_check(_focused(menu) == "RIVAL", "the Rival picker has focus offline")
	var rival := MatchSettings.rival_element
	_key(KEY_RIGHT)
	_check(MatchSettings.rival_element == rival + 1, "right on Rival changes the rival")
	setup.select_map(2)
	_check(MatchSettings.map_index == 2, "picking a map card stores the map")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.SELECT, "Esc on setup goes back to element select")
	_check(MatchSettings.player_element == 1, "the element choice survives going back")
	_key(KEY_ESCAPE)
	await _frames(2)
	menu.call("_show", MainMenu.Screen.SELECT)
	menu.set("_online_mode", true)
	select.confirmed.emit()
	await _frames(2)
	_check(not (_all(setup, MatchSetupScreen.Picker)[0] as Control).visible and _focused(menu) == "LENGTH", "online setup hides Rival and Difficulty")
	setup.fight.emit()
	await _frames(2)
	var lobby := _all(menu, OnlineLobbyPanel)[0] as Control
	_check(lobby.visible, "online CONTINUE opens the lobby")
	menu.call("_show", MainMenu.Screen.CREDITS)
	await _frames(2)
	_check(_focused(menu) == "BACK", "credits opens with Back focused")
	_key(KEY_ESCAPE)
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.MAIN and _focused(menu) == "CREDITS", "Esc on credits returns to the main menu on Credits")
	menu.queue_free()
	await _frames(2)

func _focused(menu: Node) -> String:
	var owner := menu.get_viewport().gui_get_focus_owner()
	return (owner as Button).text if owner is Button else "<none>"

func _press_focused(menu: Node) -> void:
	(menu.get_viewport().gui_get_focus_owner() as Button).pressed.emit()

func _key(keycode: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	event = event.duplicate() as InputEventKey
	event.pressed = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _all(root: Node, type: Variant) -> Array:
	return root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return is_instance_of(n, type))

func _frames(count: int) -> void:
	for i in range(count):
		await get_tree().process_frame

func _check(condition: bool, message: String) -> void:
	if condition:
		print("ok: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
