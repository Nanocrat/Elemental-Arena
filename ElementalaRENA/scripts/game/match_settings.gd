extends Node
## Autoload "MatchSettings": the choices made on the title screen, the running score
## between rounds (rounds reload the arena scene), and persisted player settings.

signal settings_changed

const SETTINGS_PATH: String = "user://settings.cfg"
## Every playable element, in menu order. Each id has resources/elements/<id>.tres,
## resources/actors/<id>_loadout.tres and resources/abilities/<id>/<id>_basic_combo.tres.
const ELEMENT_IDS: Array[StringName] = [&"fire", &"water", &"earth", &"air", &"lightning", &"shadow", &"steel"]
const ELEMENT_NAMES: Array[String] = ["Fire", "Water", "Earth", "Air", "Lightning", "Shadow", "Steel"]
const ELEMENT_COLORS: Array[Color] = [Color(1.0, 0.42, 0.12), Color(0.2, 0.7, 1.0), Color(0.62, 0.48, 0.28), Color(0.82, 0.95, 1.0), Color(0.68, 0.6, 1.0), Color(0.55, 0.25, 0.85), Color(0.6, 0.7, 0.84)]

static func element_loadout(index: int) -> AbilityLoadout:
	return load("res://resources/actors/%s_loadout.tres" % ELEMENT_IDS[clampi(index, 0, ELEMENT_IDS.size() - 1)]) as AbilityLoadout

static func element_combo(index: int) -> BasicAttackComboDefinition:
	return load("res://resources/abilities/{0}/{0}_basic_combo.tres".format([ELEMENT_IDS[clampi(index, 0, ELEMENT_IDS.size() - 1)]])) as BasicAttackComboDefinition
const RANDOM_ELEMENT: int = -1
const MAP_NAMES: Array[String] = ["Verdant Valley", "Stone Arena", "Cinder Caldera", "Frostbound Harbour", "Grand Dojo"]
const MAP_SCENES: Array[String] = ["res://scenes/arenas/duel_verdant_art.tscn", "res://scenes/arenas/duel_colosseum_art.tscn", "res://scenes/arenas/duel_caldera.tscn",
	"res://scenes/arenas/duel_frostbound_art.tscn", "res://scenes/arenas/duel_dojo_v3.tscn"]

# --- Match setup (title screen) ---
var player_element: int = 0
## Colour picked on element select (0 = default; see ElementDefinition.alt_palettes), kept when
## the element changes. Only the player's own fighter wears it (rivals use their own models).
var player_palette: int = 0
## -1 = random each match.
var rival_element: int = RANDOM_ELEMENT
var rounds_to_win: int = 2
## 0 = Easy, 1 = Normal, 2 = Hard.
var ai_difficulty: int = 1
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Normal", "Hard"]
var free_element_switching: bool = true
var map_index: int = 0
## Developer training mode (main menu TRAINING): always Stone Arena, no rounds, F1 dev panel.
var training_mode: bool = false
const TRAINING_MAP: int = 1
## The lesson being taken (index into ThePath.CHAPTERS), -1 for free training; lessons are held in the Grand Dojo with the
## master (an Earth fighter) as the rival.
var lesson: int = -1
const MASTER_ELEMENT: int = 2
## Lessons finished (index -> true), saved.
var lessons_done: Dictionary = {}

## Offline game modes. DUEL is 1v1; FFA and the team modes put AI bots in the extra seats (every
## map works: the Grand Dojo opens its full map and has authored spawns, the others get computed
## ones). The last three are 1v1 variants (D41):
##  KING_OF_THE_HILL  a shrine in the middle: hold it alone to fill your meter; a full meter or a K.O. takes the round.
##  ELEMENT_DRAFT     both fighters get a new element every round, from a shuffled deck; no switching.
##  GAUNTLET          beat one rival of each element in a row; health partly carries over, rivals get harder, one loss ends the run.
enum GameMode { DUEL, FFA, TEAMS_2V2, TEAMS_3V3, KING_OF_THE_HILL, ELEMENT_DRAFT, GAUNTLET }
const MODE_NAMES: Array[String] = ["Duel", "Free-for-all", "2 vs 2", "3 vs 3", "King of the Hill", "Element Draft", "Gauntlet"]
## One line per mode for the setup screen.
const MODE_HINTS: Array[String] = ["One on one: knock your rival out.", "Four fighters, everyone for themselves.",
	"You and an ally against two.", "You and two allies against three.",
	"Hold the shrine alone to fill your meter, or knock your rival out.",
	"A new element for both of you every round. Adapt.",
	"Beat a rival of every element in a row. One loss ends the run."]
## Gauntlet: one stage per element; health you end a stage with carries over, plus this much healed.
const GAUNTLET_STAGES: int = 7
const GAUNTLET_HEAL: float = 0.35
## Fighters in a free-for-all (you + bots).
const FFA_FIGHTERS: int = 4
const DOJO_MAP: int = 4
var game_mode: int = GameMode.DUEL

## The mode actually played: training and online are always duels.
func active_mode() -> int:
	return GameMode.DUEL if training_mode else game_mode

func is_multi_fighter() -> bool:
	return active_mode() in [GameMode.FFA, GameMode.TEAMS_2V2, GameMode.TEAMS_3V3]

func is_draft() -> bool:
	return active_mode() == GameMode.ELEMENT_DRAFT

func is_gauntlet() -> bool:
	return active_mode() == GameMode.GAUNTLET

func is_king_of_the_hill() -> bool:
	return active_mode() == GameMode.KING_OF_THE_HILL

## Element-key switching mid-fight: off in a draft (the round's element is the point).
func element_switching_allowed() -> bool:
	if is_lesson():
		return false
	return free_element_switching and not is_draft()

## The player's element this round: the draft deck's in Element Draft, else the chosen one.
func player_round_element() -> int:
	if is_draft() and not _draft_player.is_empty():
		return _draft_player[(round_number - 1) % _draft_player.size()]
	return player_element

## The rival AI's difficulty: in the Gauntlet it climbs one step every two stages cleared.
func rival_difficulty() -> int:
	if is_gauntlet():
		return clampi(ai_difficulty + int(player_score / 2.0), 0, 2)
	return ai_difficulty

func is_team_mode() -> bool:
	return active_mode() == GameMode.TEAMS_2V2 or active_mode() == GameMode.TEAMS_3V3

## Fighters in the match, the player included.
func fighter_count() -> int:
	match active_mode():
		GameMode.FFA:
			return FFA_FIGHTERS
		GameMode.TEAMS_2V2:
			return 4
		GameMode.TEAMS_3V3:
			return 6
	return 2

func training_map() -> int:
	return DOJO_MAP if lesson >= 0 else TRAINING_MAP

func is_lesson() -> bool:
	return training_mode and lesson >= 0

func get_map_scene() -> String:
	if training_mode:
		return MAP_SCENES[training_map()]
	return MAP_SCENES[clampi(map_index, 0, MAP_SCENES.size() - 1)]

# --- Running match state ---
var player_score: int = 0
var rival_score: int = 0
var round_number: int = 1
## Ultimate charge carries over between rounds (rounds reload the scene, so it's kept here).
var player_ultimate_charge: float = 0.0
var rival_ultimate_charge: float = 0.0
var _resolved_rival_element: int = -1
## Element Draft / Gauntlet decks: shuffled element indices, one per round or stage.
var _draft_player: Array[int] = []
var _draft_rival: Array[int] = []
## Gauntlet: the fraction of health the player carries into the next stage (1 = full).
var player_carry_health: float = 1.0
## Match totals per fighter node name ("Player", "AIFighter", "Bot2"...): {label, damage, kos}.
## Rounds reload the scene, so they're kept here; reset by start_new_match().
var match_stats: Dictionary = {}

## Adds to a fighter's match totals (`hits`: landed hits that did damage).
func add_stat(fighter_name: String, label: String, damage: float, kos: int, hits: int = 0) -> void:
	var entry: Dictionary = match_stats.get(fighter_name, {"label": label, "damage": 0.0, "kos": 0, "hits": 0})
	entry["label"] = label
	entry["damage"] = float(entry["damage"]) + damage
	entry["kos"] = int(entry["kos"]) + kos
	entry["hits"] = int(entry.get("hits", 0)) + hits
	match_stats[fighter_name] = entry

# --- Player settings (saved) ---
var mouse_sensitivity: float = 0.0025
var controller_look_speed: float = 3.0
var field_of_view: float = 75.0
var invert_y: bool = false
var vibration: bool = true
## Cast placed abilities instantly at the crosshair instead of hold-to-aim.
var quick_cast: bool = false
## The name other players see online (asked for on first launch; editable in Settings).
var player_name: String = ""
## Longest name allowed (also enforced by the host on what clients send).
const NAME_MAX_LENGTH: int = 16
var master_volume: float = 0.9
var music_volume: float = 0.6
var sfx_volume: float = 0.85
# Accessibility: the defaults leave the game looking and feeling as designed.
## Softens screen flashes, the ultimates' screen edges and the white flash on a hit fighter.
var reduce_flashes: bool = false
## Sounds that say when to parry, dodge or strike (TimingCues).
var timing_sounds: bool = true
## Strength of camera shake and pushes (0 = a still camera, 1 = as designed).
var screen_shake: float = 1.0
## Allies and enemies carry a disc or a cross, in colours that also differ in brightness (SquadPlates).
var team_marks: bool = false
## Elements whose training trials are all done (element id -> true), saved with the settings.
var trials_done: Dictionary = {}
## Lifetime record, saved: matches won/played and the best Gauntlet run.
var record: Dictionary = {"wins": 0, "played": 0, "best_gauntlet": 0}

## The last offline match set up from the menu, for "Play again" (empty until there is one).
var last_setup: Dictionary = {}
const SETUP_FIELDS: Array[String] = ["player_element", "player_palette", "rival_element", "rounds_to_win", "ai_difficulty",
	"free_element_switching", "map_index", "game_mode"]

## MainMenu.Screen the menu opens on next ("Change fighter" and "Change map" after a match); it
## goes back to the main screen once read.
var menu_opens_at: int = 0

## Remembers the current setup, writing only that to the settings file.
func remember_setup(path: String = SETTINGS_PATH) -> void:
	last_setup = {}
	for field in SETUP_FIELDS:
		last_setup[field] = get(field)
	var config := ConfigFile.new()
	config.load(path)
	config.set_value("progress", "last_setup", last_setup)
	config.save(path)

func restore_setup() -> void:
	for field in SETUP_FIELDS:
		if last_setup.has(field):
			set(field, last_setup[field])
	player_element = clampi(player_element, 0, ELEMENT_IDS.size() - 1)
	rival_element = clampi(rival_element, RANDOM_ELEMENT, ELEMENT_IDS.size() - 1)
	map_index = clampi(map_index, 0, MAP_NAMES.size() - 1)
	game_mode = clampi(game_mode, 0, MODE_NAMES.size() - 1)

func mark_lesson_done(index: int) -> void:
	if not lessons_done.has(str(index)):
		lessons_done[str(index)] = true
		save_settings()

func mark_trials_done(element_id: StringName) -> void:
	if not trials_done.has(String(element_id)):
		trials_done[String(element_id)] = true
		save_settings()

func has_done_trials(element_id: StringName) -> bool:
	return trials_done.has(String(element_id))

## Counts a finished match into the saved record.
func record_match(player_won: bool) -> void:
	record["played"] = int(record.get("played", 0)) + 1
	if player_won:
		record["wins"] = int(record.get("wins", 0)) + 1
	if is_gauntlet():
		record["best_gauntlet"] = maxi(int(record.get("best_gauntlet", 0)), player_score)
	if DisplayServer.get_name() != "headless":   # tests don't count towards the player's record
		save_settings()

func _ready() -> void:
	load_settings()
	apply_graphics.call_deferred()

## Call when a new match starts (title screen Fight, or Rematch).
func start_new_match() -> void:
	player_score = 0
	rival_score = 0
	round_number = 1
	player_ultimate_charge = 0.0
	rival_ultimate_charge = 0.0
	match_stats.clear()
	player_carry_health = 1.0
	_draft_player = _shuffled_elements()
	_draft_rival = _shuffled_elements()
	_resolved_rival_element = rival_element if rival_element >= 0 else randi() % ELEMENT_IDS.size()

func _shuffled_elements() -> Array[int]:
	var deck: Array[int] = []
	for index in range(ELEMENT_IDS.size()):
		deck.append(index)
	deck.shuffle()
	return deck

func get_rival_element() -> int:
	if (is_draft() or is_gauntlet()) and not _draft_rival.is_empty():
		return _draft_rival[(round_number - 1) % _draft_rival.size()]
	if _resolved_rival_element < 0:
		_resolved_rival_element = rival_element if rival_element >= 0 else randi() % ELEMENT_IDS.size()
	return _resolved_rival_element

## Records a round result. Returns true when the match is decided.
func record_round(player_won: bool) -> bool:
	if is_gauntlet():
		# A run: every win clears a stage, one loss ends it (rival_score marks the loss).
		if player_won:
			player_score += 1
		else:
			rival_score = 1
		round_number += 1
		return is_match_over()
	if player_won:
		player_score += 1
	else:
		rival_score += 1
	round_number += 1
	return is_match_over()

func is_match_over() -> bool:
	if is_gauntlet():
		return rival_score > 0 or player_score >= GAUNTLET_STAGES
	return player_score >= rounds_to_win or rival_score >= rounds_to_win

# --- Graphics (saved; applied to the root viewport and window) ---
const AA_NAMES: Array[String] = ["Off", "FXAA", "MSAA 2x", "MSAA 4x"]
const SHADOW_NAMES: Array[String] = ["Low", "Medium", "High"]
const SCALE_NAMES: Array[String] = ["50%", "67%", "75%", "85%", "100%"]
const SCALE_VALUES: Array[float] = [0.5, 0.67, 0.75, 0.85, 1.0]
var anti_aliasing: int = 3
var shadow_quality: int = 1
var render_scale_index: int = 4
var fullscreen: bool = false
var vsync: bool = true

## Pushes the graphics options to the engine (call after changing them).
func apply_graphics() -> void:
	var viewport := get_tree().root if is_inside_tree() else null
	if viewport != null:
		viewport.msaa_3d = ([Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][clampi(anti_aliasing, 0, 3)] as Viewport.MSAA)
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if anti_aliasing == 1 else Viewport.SCREEN_SPACE_AA_DISABLED
		viewport.scaling_3d_scale = SCALE_VALUES[clampi(render_scale_index, 0, SCALE_VALUES.size() - 1)]
	var atlas: int = [2048, 4096, 8192][clampi(shadow_quality, 0, 2)]
	RenderingServer.directional_shadow_atlas_set_size(atlas, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][clampi(shadow_quality, 0, 2)] as RenderingServer.ShadowQuality))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)

# --- Key bindings (keyboard/mouse only; controller bindings stay as in project.godot) ---
## Custom bindings: action -> ["key", physical keycode] or ["mouse", button index].
var bindings: Dictionary = {}
## Custom controller buttons: action -> joypad button index (sticks and triggers stay as set).
var pad_bindings: Dictionary = {}
const PAD_BUTTON_NAMES: Dictionary = {0: "A", 1: "B", 2: "X", 3: "Y", 4: "BACK", 5: "GUIDE", 6: "START", 7: "LS", 8: "RS",
	9: "LB", 10: "RB", 11: "D-UP", 12: "D-DOWN", 13: "D-LEFT", 14: "D-RIGHT"}

## Replaces the controller button of `action`.
func rebind_pad(action: String, button: int) -> void:
	pad_bindings[action] = button
	_apply_binding(action)

## The controller button for `action` ("A", "RB"), or "—" (also for triggers, which are axes).
func pad_binding_text(action: String) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			return PAD_BUTTON_NAMES.get(int((event as InputEventJoypadButton).button_index), "PAD %d" % (event as InputEventJoypadButton).button_index)
		if event is InputEventJoypadMotion:
			var axis := (event as InputEventJoypadMotion).axis
			if axis == JOY_AXIS_TRIGGER_LEFT:
				return "LT"
			if axis == JOY_AXIS_TRIGGER_RIGHT:
				return "RT"
	return "—"

## Replaces the keyboard/mouse binding of `action` with `event` (one key or mouse button).
func rebind(action: String, event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		bindings[action] = ["key", int(key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode)]
	elif event is InputEventMouseButton:
		bindings[action] = ["mouse", int((event as InputEventMouseButton).button_index)]
	else:
		return
	_apply_binding(action)

## Back to the project's default keys.
func reset_bindings() -> void:
	var actions := bindings.keys() + pad_bindings.keys()
	bindings.clear()
	pad_bindings.clear()
	for action in actions:
		_apply_binding(action)

## The keyboard/mouse input for `action` as shown in menus ("SPACE", "MOUSE 1").
func binding_text(action: String) -> String:
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			return OS.get_keycode_string(code).to_upper()
		if event is InputEventMouseButton:
			return "MOUSE %d" % (event as InputEventMouseButton).button_index
	return "—"

func _apply_binding(action: String) -> void:
	if not InputMap.has_action(action):
		return
	var keep: Array[InputEvent] = []
	var defaults: Variant = ProjectSettings.get_setting("input/" + action)
	var default_events: Array = (defaults as Dictionary).get("events", []) if defaults is Dictionary else []
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadMotion:
			keep.append(event)          # sticks and triggers
	# Controller buttons: the custom one, else the project's.
	if pad_bindings.has(action):
		var pad := InputEventJoypadButton.new()
		pad.button_index = int(pad_bindings[action]) as JoyButton
		pad.device = -1
		keep.append(pad)
	else:
		for event in default_events:
			if event is InputEventJoypadButton:
				keep.append(event)
	var custom: Variant = bindings.get(action)
	var events: Array = []
	if custom == null:
		var setting: Variant = ProjectSettings.get_setting("input/" + action)
		if setting is Dictionary:
			for event in (setting as Dictionary).get("events", []):
				if event is InputEventKey or event is InputEventMouseButton:
					events.append(event)
	elif custom[0] == "key":
		var key := InputEventKey.new()
		key.physical_keycode = int(custom[1]) as Key
		events.append(key)
	else:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = int(custom[1]) as MouseButton
		events.append(mouse)
	InputMap.action_erase_events(action)
	for event in events + keep:
		InputMap.action_add_event(action, event)

## `path` is only given by tests, to stay away from the player's own file.
func load_settings(path: String = SETTINGS_PATH) -> void:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	mouse_sensitivity = float(config.get_value("controls", "mouse_sensitivity", mouse_sensitivity))
	controller_look_speed = float(config.get_value("controls", "controller_look_speed", controller_look_speed))
	invert_y = bool(config.get_value("controls", "invert_y", invert_y))
	vibration = bool(config.get_value("controls", "vibration", vibration))
	quick_cast = bool(config.get_value("controls", "quick_cast", quick_cast))
	player_name = clean_name(str(config.get_value("profile", "name", player_name)))
	field_of_view = float(config.get_value("video", "field_of_view", field_of_view))
	master_volume = float(config.get_value("audio", "master", master_volume))
	music_volume = float(config.get_value("audio", "music", music_volume))
	sfx_volume = float(config.get_value("audio", "sfx", sfx_volume))
	timing_sounds = bool(config.get_value("audio", "timing_sounds", timing_sounds))
	reduce_flashes = bool(config.get_value("accessibility", "reduce_flashes", reduce_flashes))
	screen_shake = clampf(float(config.get_value("accessibility", "screen_shake", screen_shake)), 0.0, 1.0)
	team_marks = bool(config.get_value("accessibility", "team_marks", team_marks))
	anti_aliasing = int(config.get_value("graphics", "anti_aliasing", anti_aliasing))
	shadow_quality = int(config.get_value("graphics", "shadow_quality", shadow_quality))
	render_scale_index = int(config.get_value("graphics", "render_scale", render_scale_index))
	fullscreen = bool(config.get_value("graphics", "fullscreen", fullscreen))
	vsync = bool(config.get_value("graphics", "vsync", vsync))
	trials_done = config.get_value("progress", "trials_done", {})
	lessons_done = config.get_value("progress", "lessons_done", {})
	record = config.get_value("progress", "record", record)
	last_setup = config.get_value("progress", "last_setup", {})
	bindings = config.get_value("input", "bindings", {})
	pad_bindings = config.get_value("input", "pad_bindings", {})
	for action in bindings.keys() + pad_bindings.keys():
		_apply_binding(action)

func save_settings(path: String = SETTINGS_PATH) -> void:
	var config := ConfigFile.new()
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("controls", "controller_look_speed", controller_look_speed)
	config.set_value("controls", "invert_y", invert_y)
	config.set_value("controls", "quick_cast", quick_cast)
	config.set_value("controls", "vibration", vibration)
	config.set_value("profile", "name", player_name)
	config.set_value("video", "field_of_view", field_of_view)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.set_value("audio", "timing_sounds", timing_sounds)
	config.set_value("accessibility", "reduce_flashes", reduce_flashes)
	config.set_value("accessibility", "screen_shake", screen_shake)
	config.set_value("accessibility", "team_marks", team_marks)
	config.set_value("graphics", "anti_aliasing", anti_aliasing)
	config.set_value("graphics", "shadow_quality", shadow_quality)
	config.set_value("graphics", "render_scale", render_scale_index)
	config.set_value("graphics", "fullscreen", fullscreen)
	config.set_value("graphics", "vsync", vsync)
	config.set_value("progress", "trials_done", trials_done)
	config.set_value("progress", "lessons_done", lessons_done)
	config.set_value("progress", "record", record)
	config.set_value("progress", "last_setup", last_setup)
	config.set_value("input", "bindings", bindings)
	config.set_value("input", "pad_bindings", pad_bindings)
	config.save(path)
	settings_changed.emit()

## A display name made safe: trimmed, single line, at most NAME_MAX_LENGTH characters.
static func clean_name(text: String) -> String:
	var single := text.replace(char(10), " ").replace(char(13), " ").replace(char(9), " ").strip_edges()
	return single.substr(0, NAME_MAX_LENGTH)
