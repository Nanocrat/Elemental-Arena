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
	_test_rebinding()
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
	_check(MatchSettings.player_element == 1 and _focused(menu) != "AIR", "hovering another tile doesn't change the pick or take focus")
	select.tile(4).pressed.emit()
	await _frames(2)
	_check(MatchSettings.player_element == 4, "clicking an element tile selects it")
	_check(select.tile(4).is_chosen() and not select.tile(1).is_chosen(), "and only the clicked tile is marked chosen")
	for index in range(select.plate_count()):
		select.tile(index).mouse_entered.emit()
	await _frames(2)
	_check(MatchSettings.player_element == 4, "sweeping the mouse across every tile keeps the clicked fighter")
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
	_check(_focused(menu) == "MODE", "the Mode picker has focus offline")
	_check(MatchSettings.game_mode == MatchSettings.GameMode.DUEL, "the mode starts as Duel")
	_key(KEY_RIGHT)
	_check(MatchSettings.game_mode == MatchSettings.GameMode.FFA, "right on Mode picks Free-for-all")
	setup.select_map(2)
	_check(MatchSettings.map_index == 2, "free-for-all can be played on any map")
	_key(KEY_LEFT)
	_check(MatchSettings.game_mode == MatchSettings.GameMode.DUEL, "left goes back to Duel")
	_key(KEY_DOWN)
	_check(_focused(menu) == "RIVAL", "down moves to the Rival picker")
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

## Key rebinding keeps controller bindings and resets to the project defaults.
func _test_rebinding() -> void:
	var pads_before := InputMap.action_get_events("jump").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton).size()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_K
	MatchSettings.rebind("jump", key)
	_check(MatchSettings.binding_text("jump") == "K", "jump rebinds to K (%s)" % MatchSettings.binding_text("jump"))
	var pads_after := InputMap.action_get_events("jump").filter(func(e: InputEvent) -> bool: return e is InputEventJoypadButton).size()
	_check(pads_after == pads_before, "and keeps its controller button")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_MIDDLE
	MatchSettings.rebind("dodge", mouse)
	_check(MatchSettings.binding_text("dodge") == "MOUSE 3", "dodge rebinds to a mouse button")
	var pad_before := MatchSettings.pad_binding_text("jump")
	MatchSettings.rebind_pad("jump", JOY_BUTTON_Y)
	_check(MatchSettings.pad_binding_text("jump") == "Y" and MatchSettings.binding_text("jump") == "K", "jump's controller button rebinds to Y and keeps the K key")
	MatchSettings.reset_bindings()
	_check(MatchSettings.pad_binding_text("jump") == pad_before, "reset restores the controller button (%s)" % pad_before)
	_check(MatchSettings.binding_text("jump") == "SPACE", "reset brings Space back (%s)" % MatchSettings.binding_text("jump"))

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
