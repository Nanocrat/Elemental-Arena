extends Node
## Autoload "MatchSettings": the choices made on the title screen, the running score
## between rounds (rounds reload the arena scene), and persisted player settings.

signal settings_changed

const SETTINGS_PATH: String = "user://settings.cfg"
## Every playable element, in menu order. Each id has resources/elements/<id>.tres,
## resources/actors/<id>_loadout.tres and resources/abilities/<id>_basic_combo.tres.
const ELEMENT_IDS: Array[StringName] = [&"fire", &"water", &"earth", &"air", &"lightning", &"shadow"]
const ELEMENT_NAMES: Array[String] = ["Fire", "Water", "Earth", "Air", "Lightning", "Shadow"]
const ELEMENT_COLORS: Array[Color] = [Color(1.0, 0.42, 0.12), Color(0.2, 0.7, 1.0), Color(0.62, 0.48, 0.28), Color(0.82, 0.95, 1.0), Color(0.68, 0.6, 1.0), Color(0.55, 0.25, 0.85)]

static func element_loadout(index: int) -> AbilityLoadout:
	return load("res://resources/actors/%s_loadout.tres" % ELEMENT_IDS[clampi(index, 0, ELEMENT_IDS.size() - 1)]) as AbilityLoadout

static func element_combo(index: int) -> BasicAttackComboDefinition:
	return load("res://resources/abilities/%s_basic_combo.tres" % ELEMENT_IDS[clampi(index, 0, ELEMENT_IDS.size() - 1)]) as BasicAttackComboDefinition
const RANDOM_ELEMENT: int = -1
const MAP_NAMES: Array[String] = ["Verdant Valley", "Stone Arena", "Cinder Caldera", "Frostbound Harbour"]
const MAP_SCENES: Array[String] = ["res://scenes/arenas/duel_valley.tscn", "res://scenes/arenas/duel_arena.tscn", "res://scenes/arenas/duel_caldera.tscn",
	"res://scenes/arenas/duel_harbor.tscn"]

# --- Match setup (title screen) ---
var player_element: int = 0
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

func get_map_scene() -> String:
	if training_mode:
		return MAP_SCENES[TRAINING_MAP]
	return MAP_SCENES[clampi(map_index, 0, MAP_SCENES.size() - 1)]

# --- Running match state ---
var player_score: int = 0
var rival_score: int = 0
var round_number: int = 1
## Ultimate charge carries over between rounds (rounds reload the scene, so it's kept here).
var player_ultimate_charge: float = 0.0
var rival_ultimate_charge: float = 0.0
var _resolved_rival_element: int = -1

# --- Player settings (saved) ---
var mouse_sensitivity: float = 0.0025
var controller_look_speed: float = 3.0
var field_of_view: float = 75.0
var invert_y: bool = false
## Cast placed abilities instantly at the crosshair instead of hold-to-aim.
var quick_cast: bool = false
var master_volume: float = 0.9
var music_volume: float = 0.6
var sfx_volume: float = 0.85

func _ready() -> void:
	load_settings()

## Call when a new match starts (title screen Fight, or Rematch).
func start_new_match() -> void:
	player_score = 0
	rival_score = 0
	round_number = 1
	player_ultimate_charge = 0.0
	rival_ultimate_charge = 0.0
	_resolved_rival_element = rival_element if rival_element >= 0 else randi() % ELEMENT_IDS.size()

func get_rival_element() -> int:
	if _resolved_rival_element < 0:
		_resolved_rival_element = rival_element if rival_element >= 0 else randi() % ELEMENT_IDS.size()
	return _resolved_rival_element

## Records a round result. Returns true when the match is decided.
func record_round(player_won: bool) -> bool:
	if player_won:
		player_score += 1
	else:
		rival_score += 1
	round_number += 1
	return is_match_over()

func is_match_over() -> bool:
	return player_score >= rounds_to_win or rival_score >= rounds_to_win

func load_settings() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return
	mouse_sensitivity = float(config.get_value("controls", "mouse_sensitivity", mouse_sensitivity))
	controller_look_speed = float(config.get_value("controls", "controller_look_speed", controller_look_speed))
	invert_y = bool(config.get_value("controls", "invert_y", invert_y))
	quick_cast = bool(config.get_value("controls", "quick_cast", quick_cast))
	field_of_view = float(config.get_value("video", "field_of_view", field_of_view))
	master_volume = float(config.get_value("audio", "master", master_volume))
	music_volume = float(config.get_value("audio", "music", music_volume))
	sfx_volume = float(config.get_value("audio", "sfx", sfx_volume))

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("controls", "controller_look_speed", controller_look_speed)
	config.set_value("controls", "invert_y", invert_y)
	config.set_value("controls", "quick_cast", quick_cast)
	config.set_value("video", "field_of_view", field_of_view)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.save(SETTINGS_PATH)
	settings_changed.emit()
