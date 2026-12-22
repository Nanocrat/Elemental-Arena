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
	# No name yet: the first-launch prompt asks for one.
	var saved_name := MatchSettings.player_name
	MatchSettings.player_name = ""
	var first := MAIN_MENU.instantiate() as MainMenu
	add_child(first)
	await _frames(3)
	var prompt := first.find_child("NameField", true, false) as LineEdit
	_check(prompt != null and prompt.is_visible_in_tree() and _focused(first) == "<none>" and first.get_viewport().gui_get_focus_owner() == prompt,
		"first launch asks for a player name")
	first.queue_free()
	await _frames(2)
	MatchSettings.player_name = saved_name if not saved_name.is_empty() else "Tester"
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
	var valley := stage.get("_valley") as Node3D
	_check(not (valley.get_node("Verdant") as VerdantValleyBuilder).flood.is_physics_processing() and not valley.get_node("Sun").is_processing(),
		"no floods in the menu and the sun stands still")
	var fighters: Array = menu.get("_fighters")
	_check(int(menu.get("_shown")) == 4 and (fighters[4] as Node3D).visible and not (fighters[3] as Node3D).visible, "only the chosen fighter stands on the stage")
	_check(stage.current_arena() == &"valley", "Lightning's stage is in the valley (the storm on the meadow)")
	select.select(0, false)
	await _frames(2)
	_check(stage.current_arena() == &"caldera", "Fire's stage is the Cinder Caldera")
	select.select(1, false)
	await _frames(2)
	_check(stage.current_arena() == &"harbor", "Water's stage is the Frostbound Harbour")
	var splash := select.splash()
	_check(splash.is_visible_in_tree() and splash.index == 1, "the splash shows the chosen fighter (Water)")
	_check(splash.hero().texture != null and splash.hero().texture.resource_path.ends_with("splash/water.png"), "with Water's splash art")
	var shown_clicks := [0]
	select.stage_clicked.connect(func() -> void: shown_clicks[0] += 1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = splash.hero().get_rect().get_center()
	splash.call("_gui_input", click)
	await _frames(2)
	_check(shown_clicks[0] >= 1, "clicking the fighter makes them show off")
	select.select(2, false)
	await _frames(2)
	_check(splash.index == 2 and splash.hero().texture.resource_path.ends_with("splash/earth.png"), "picking Earth swaps the splash art")
	# Alternate colours (owner 2026-12-19): one swatch per colour; splash, cards and 3D fighter follow.
	_check(select.swatches().size() == 4 and select.swatches()[0].is_chosen(), "four colour swatches, the first picked")
	select.swatches()[2].pressed.emit()
	await _frames(2)
	_check(MatchSettings.player_palette == 2 and select.swatches()[2].is_chosen() and not select.swatches()[0].is_chosen(), "clicking a swatch picks that colour")
	_check(splash.hero().texture.resource_path.ends_with("splash/earth_alt2.png") and select.tile(2).art().resource_path.ends_with("splash/earth_alt2.png"),
		"the splash and the card show that colour")
	var earth_rig := (fighters[2] as Node).get_node("VisualRig") as PlayerAnimationController
	var earth := load("res://resources/elements/earth.tres") as ElementDefinition
	var cloth: Color = earth.alt_palettes[1]["EF_Cloth_Forest"]
	var worn := earth_rig.find_children("*", "MeshInstance3D", true, false).any(func(mesh: MeshInstance3D) -> bool:
		for surface in range(mesh.get_surface_override_material_count()):
			var toon := mesh.get_surface_override_material(surface) as ShaderMaterial
			if toon != null and toon.get_shader_parameter("albedo") == cloth:
				return true
		return false)
	_check(earth_rig.palette == 2 and worn, "the 3D fighter wears it (tunic recoloured)")
	select.select(1, false)
	await _frames(2)
	_check(MatchSettings.player_palette == 2 and splash.hero().texture.resource_path.ends_with("splash/water_alt2.png"), "the colour carries over to the next fighter")
	select.set_palette(0)
	await _frames(2)
	_check(splash.hero().texture.resource_path.ends_with("splash/water.png"), "colour 1 is the default art")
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
	# PLAY ONLINE: Host / Join first, then (host) setup → select → lobby.
	menu.call("_show", MainMenu.Screen.MAIN)
	await _frames(2)
	var online_button := _all(menu, PlateButton).filter(func(b: Node) -> bool: return (b as Button).text == "PLAY ONLINE")[0] as PlateButton
	online_button.pressed.emit()
	await _frames(2)
	var connect := _all(menu, OnlineConnectPanel)[0] as OnlineConnectPanel
	_check(connect.visible and connect.step == OnlineConnectPanel.Step.CHOICE and _focused(menu) == "HOST A MATCH", "PLAY ONLINE asks Host or Join")
	connect.hosted.emit()
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.SETUP and not (_all(setup, MatchSetupScreen.Picker)[0] as Control).visible and _focused(menu) == "LENGTH",
		"hosting opens match setup (online: no Rival or Difficulty)")
	setup.fight.emit()
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.SELECT, "the host's CONTINUE goes on to element select")
	select.confirmed.emit()
	await _frames(2)
	var lobby := _all(menu, OnlineLobbyPanel)[0] as OnlineLobbyPanel
	_check(lobby.visible, "picking a fighter opens the lobby room")
	lobby.change_fighter.emit()
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.SELECT and not lobby.visible, "CHANGE FIGHTER goes back to element select")
	connect.joined.emit()
	await _frames(2)
	_check(menu.screen == MainMenu.Screen.SELECT, "joining goes straight to element select")
	menu.set("_online_mode", false)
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
