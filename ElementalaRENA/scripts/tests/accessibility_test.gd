extends Node3D
## Headless checks for the accessibility settings: every option changes its effect when it is
## switched, and the defaults leave everything as designed. Saves only to a file of its own.

const TEST_FILE: String = "user://accessibility_test.cfg"
const COLOURS: Dictionary = {
	"normal vision": [Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0)],
	# Machado et al. 2009, full severity, applied to linear RGB (one row per output channel).
	"protanopia": [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)],
	"deuteranopia": [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.011820, 0.042940, 0.968881)],
	"tritanopia": [Vector3(1.255528, -0.076749, -0.178779), Vector3(-0.078411, 0.930809, 0.147602), Vector3(0.004733, 0.691367, 0.303900)]}

var _failures: int = 0

func _ready() -> void:
	var before := [MatchSettings.reduce_flashes, MatchSettings.screen_shake, MatchSettings.team_marks]
	await _run()
	MatchSettings.reduce_flashes = before[0]
	MatchSettings.screen_shake = before[1]
	MatchSettings.team_marks = before[2]
	if _failures == 0:
		print("Accessibility tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	_test_defaults_and_saving()
	_test_colours()
	await _test_panel()
	var arena := await _arena()
	await _test_flashes(arena)
	await _test_shake(arena)
	await _test_marks(arena)
	arena.queue_free()
	await get_tree().process_frame

func _test_defaults_and_saving() -> void:
	var fresh := (MatchSettings.get_script() as GDScript).new() as Node
	_check(not fresh.reduce_flashes and fresh.screen_shake == 1.0 and not fresh.team_marks, "everything is off by default")
	fresh.reduce_flashes = true
	fresh.screen_shake = 0.35
	fresh.team_marks = true
	fresh.save_settings(TEST_FILE)
	var again := (MatchSettings.get_script() as GDScript).new() as Node
	again.load_settings(TEST_FILE)
	_check(again.reduce_flashes and is_equal_approx(again.screen_shake, 0.35) and again.team_marks, "the options are saved and loaded")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_FILE))
	fresh.free()
	again.free()
	_set_options(false, 1.0, false)

func _test_colours() -> void:
	MatchSettings.team_marks = false
	_check(SquadPlates.team_color(true) == SquadPlates.ALLY_COLOR and SquadPlates.team_color(false) == SquadPlates.ENEMY_COLOR, "team colours are the usual ones by default")
	_check(NameTags.side_of([null, "", OnlineDuel.ENEMY_TAG]) == [false, OnlineDuel.ENEMY_TAG]
		and NameTags.side_of([null, "", OnlineDuel.ALLY_TAG]) == [true, OnlineDuel.ALLY_TAG], "and so are the name tags'")
	MatchSettings.team_marks = true
	_check(NameTags.side_of([null, "", OnlineDuel.ENEMY_TAG]) == [false, SquadPlates.MARKED_ENEMY_COLOR], "an enemy's name tag takes the marked colour")
	for sight: String in COLOURS:
		var ally := _brightness(SquadPlates.team_color(true), COLOURS[sight])
		var enemy := _brightness(SquadPlates.team_color(false), COLOURS[sight])
		var contrast := (maxf(ally, enemy) + 0.05) / (minf(ally, enemy) + 0.05)
		_check(contrast >= 3.0, "marked colours differ in brightness with %s (%.1f to 1)" % [sight, contrast])
	MatchSettings.team_marks = false

func _brightness(color: Color, rows: Array) -> float:
	var linear := color.srgb_to_linear()
	var seen := Vector3(linear.r, linear.g, linear.b)
	return Vector3(0.2126, 0.7152, 0.0722).dot(Vector3(clampf(seen.dot(rows[0]), 0.0, 1.0), clampf(seen.dot(rows[1]), 0.0, 1.0), clampf(seen.dot(rows[2]), 0.0, 1.0)))

## The panel opens from Settings and works with the arrow keys, which the pad's D-pad shares. BACK is not
## pressed, because it saves to the player's file.
func _test_panel() -> void:
	var holder := CenterContainer.new()
	add_child(holder)
	var settings := SettingsPanel.new()
	holder.add_child(settings)
	await get_tree().process_frame
	(settings.find_child("Accessibility", true, false) as PlateButton).pressed.emit()
	await get_tree().process_frame
	var panel := holder.get_child(1) as SettingsPanel.AccessibilityPanel
	_check(panel != null and panel.visible and not settings.visible, "ACCESSIBILITY opens its own panel")
	_check(_focus_name() == "ReduceFlashes", "with the first option focused")
	await _press(&"ui_right")
	_check(MatchSettings.reduce_flashes, "right switches Reduce flashes on")
	await _press(&"ui_down")
	_check(_focus_name() == "ScreenShake", "down goes to Screen shake")
	await _press(&"ui_left")
	_check(is_equal_approx(MatchSettings.screen_shake, 0.95), "left turns it down a step (%.2f)" % MatchSettings.screen_shake)
	await _press(&"ui_down")
	_check(_focus_name() == "TeamMarks", "down goes to Team marks")
	await _press(&"ui_right")
	_check(MatchSettings.team_marks, "right switches Team marks on")
	await _press(&"ui_down")
	var focused := get_viewport().gui_get_focus_owner() as Button
	_check(focused != null and focused.text == "BACK", "and down again reaches BACK")
	panel.visible = false
	panel.closed.emit()
	_check(settings.visible and _focus_name() == "Accessibility", "closing it returns to Settings on the same button")
	holder.queue_free()
	_set_options(false, 1.0, false)
	await get_tree().process_frame

func _test_flashes(arena: Node) -> void:
	var rig := arena.get_node("AIFighter/VisualRig") as PlayerAnimationController
	var full := await _flash_peaks(rig)
	MatchSettings.reduce_flashes = true
	var reduced := await _flash_peaks(rig)
	MatchSettings.reduce_flashes = false
	_check(is_equal_approx(full[0], 0.3), "by default a screen flash keeps its strength (%.2f)" % full[0])
	_check(is_equal_approx(reduced[0], 0.3 * GameFeel.REDUCED_FLASH), "reduced, a quarter of it is left (%.3f)" % reduced[0])
	_check(is_equal_approx(full[1], 0.32), "by default an ultimate washes the screen (%.2f)" % full[1])
	_check(is_equal_approx(reduced[1], 0.32 * GameFeel.REDUCED_FLASH), "reduced, faintly (%.3f)" % reduced[1])
	_check(full[2] > 0.95, "by default an ultimate's edges close in fully (%.2f)" % full[2])
	_check(reduced[2] > 0.2 and reduced[2] <= GameFeel.REDUCED_EDGES + 0.001, "reduced, they stay near the border (%.2f)" % reduced[2])
	_check(is_equal_approx(full[3], 0.75), "by default a hit fighter flashes white (%.2f)" % full[3])
	_check(is_equal_approx(reduced[3], PlayerAnimationController.REDUCED_HIT_FLASH), "reduced, only a little (%.2f)" % reduced[3])
	for reduce in [false, true]:
		MatchSettings.reduce_flashes = reduce
		var root := Vfx.scene_root()
		Vfx.flash_light(Vector3.ZERO, Color.WHITE, 4.0)
		var light := root.get_child(root.get_child_count() - 1) as OmniLight3D
		_check(light != null and is_equal_approx(light.light_energy, 4.0 * (GameFeel.REDUCED_FLASH if reduce else 1.0)), "a light flash is %s" % ("softened" if reduce else "at full strength by default"))
	MatchSettings.reduce_flashes = false

## Peaks of [screen flash, ultimate wash, ultimate edges, body flash].
func _flash_peaks(rig: PlayerAnimationController) -> Array[float]:
	var peaks: Array[float] = []
	GameFeel.screen_flash(0.3)
	var rect := GameFeel.get("_flash_rect") as ColorRect
	peaks.append(rect.color.a)
	await get_tree().create_timer(0.3).timeout
	GameFeel.ultimate_moment(Vector3.ZERO, Color.RED)
	peaks.append(rect.color.a)
	GameFeel.ultimate_screen(&"fire", 2.0)
	var edge := (GameFeel.get("_edge_rect") as ColorRect).material as ShaderMaterial
	var highest := 0.0
	var until := Time.get_ticks_msec() + 1000
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		highest = maxf(highest, edge.get_shader_parameter(&"amount"))
	peaks.append(highest)
	rig.call("_flash_hit")
	peaks.append((rig.get("_flash_material") as StandardMaterial3D).albedo_color.a)
	await get_tree().create_timer(0.8).timeout
	return peaks

func _test_shake(arena: Node) -> void:
	var rig := arena.get_node("Player/CameraRig") as ThirdPersonCamera
	var full := _shaken(rig, 1.0)
	var half := _shaken(rig, 0.5)
	var none := _shaken(rig, 0.0)
	_check(full.length() > 0.02, "by default a hit moves the camera (%.3f m)" % full.length())
	_check(half.distance_to(full * 0.5) < 0.005, "at 50%% by half as much (%.3f m)" % half.length())
	_check(none.is_zero_approx(), "at 0% not at all")
	_shaken(rig, 1.0)

## Where one shake and one push have the camera 0.05 s later.
func _shaken(rig: ThirdPersonCamera, amount: float) -> Vector2:
	MatchSettings.screen_shake = amount
	MatchSettings.settings_changed.emit()
	rig.set("_trauma", 0.0)
	rig.set("_noise_time", 0.4)
	rig.set("_nudge", Vector2.ZERO)
	rig.set("_nudge_speed", Vector2.ZERO)
	GameFeel.shake(0.8)
	rig.nudge(rig.global_basis.x, 3.0)
	rig.call("_update_shake", 0.05)
	var camera := rig.get("_camera") as Camera3D
	return Vector2(camera.h_offset, camera.v_offset)

## Plates know their side, and drawing with the marks on runs without errors. How the marks look
## can't be read headless.
func _test_marks(arena: Node) -> void:
	var arena_match := arena.get_node("ArenaMatch") as ArenaMatch
	var hud := arena_match.get_node("HUD") as MatchHud
	var bars := hud.get_node("OverheadBars") as OverheadBars
	var plates := hud.find_children("*", "InkPlate", true, false)
	_check(plates.size() >= 4 and bars != null, "(2 vs 2 has plates and overhead bars)")
	for node in plates:
		var plate := node as InkPlate
		var enemy := plate.get("_fighter") != null and not arena_match.is_ally(plate.get("_fighter"))
		_check(plate.get("_ally") != enemy and plate.get("_mirrored") == enemy, "a plate marks the right side (%s)" % ("enemy" if enemy else "ally"))
	MatchSettings.team_marks = true
	await get_tree().process_frame
	await get_tree().process_frame
	MatchSettings.team_marks = false
	await _test_shrine(arena, arena_match)

## The King of the Hill circle keeps green and red, and takes the marks' colours with the option on.
func _test_shrine(arena: Node, arena_match: ArenaMatch) -> void:
	var rival := arena.get_node("AIFighter") as Node3D
	var hill := HillZone.new()
	hill.setup([rival] as Array[Node3D], arena_match.is_ally)
	arena.add_child(hill)
	hill.global_position = rival.global_position
	var ally := arena_match.is_ally(rival)
	for marks in [false, true]:
		MatchSettings.team_marks = marks
		await get_tree().physics_frame
		await get_tree().physics_frame
		var expected := SquadPlates.team_color(ally) if marks else (MatchHud.PLAYER_GREEN if ally else MatchHud.RIVAL_RED)
		var shown := (hill.get_node("ShrineMotes") as CPUParticles3D).color
		_check(hill.holder == rival and Color(shown, 1.0).is_equal_approx(Color(expected, 1.0)), "the shrine shows its holder's side, marks %s" % ("on" if marks else "off"))
	MatchSettings.team_marks = false
	hill.queue_free()

func _arena() -> Node:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.TEAMS_2V2
	MatchSettings.map_index = 1
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	for brain in arena.find_children("*", "AIFighterBrain", true, false):
		(brain as AIFighterBrain).active = false
	await get_tree().create_timer(0.6).timeout
	return arena

func _set_options(flashes: bool, shake: float, marks: bool) -> void:
	MatchSettings.reduce_flashes = flashes
	MatchSettings.screen_shake = shake
	MatchSettings.team_marks = marks

func _press(action: StringName) -> void:
	for down in [true, false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		get_viewport().push_input(event)
	await get_tree().process_frame

func _focus_name() -> String:
	var focused := get_viewport().gui_get_focus_owner()
	return String(focused.name) if focused != null else ""

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok: ", label)
	else:
		_failures += 1
		push_error("FAILED: " + label)
