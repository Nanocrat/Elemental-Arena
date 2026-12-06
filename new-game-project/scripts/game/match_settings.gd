extends Node
## Autoload "MatchSettings": the choices made on the title screen, the running score
## between rounds (rounds reload the arena scene), and persisted player settings.

signal settings_changed

const SETTINGS_PATH: String = "user://settings.cfg"
const ELEMENT_NAMES: Array[String] = ["Fire", "Water", "Earth", "Air"]
const ELEMENT_COLORS: Array[Color] = [Color(1.0, 0.42, 0.12), Color(0.2, 0.7, 1.0), Color(0.62, 0.48, 0.28), Color(0.82, 0.95, 1.0)]
const RANDOM_ELEMENT: int = -1

# --- Match setup (title screen) ---
var player_element: int = 0
## -1 = random each match.
var rival_element: int = RANDOM_ELEMENT
var rounds_to_win: int = 2
var free_element_switching: bool = true

# --- Running match state ---
var player_score: int = 0
var rival_score: int = 0
var round_number: int = 1
var _resolved_rival_element: int = -1

# --- Player settings (saved) ---
var mouse_sensitivity: float = 0.0025
var controller_look_speed: float = 3.0
var field_of_view: float = 75.0
var invert_y: bool = false

func _ready() -> void:
	load_settings()

## Call when a new match starts (title screen Fight, or Rematch).
func start_new_match() -> void:
	player_score = 0
	rival_score = 0
	round_number = 1
	_resolved_rival_element = rival_element if rival_element >= 0 else randi() % 4

func get_rival_element() -> int:
	if _resolved_rival_element < 0:
		_resolved_rival_element = rival_element if rival_element >= 0 else randi() % 4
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
	field_of_view = float(config.get_value("video", "field_of_view", field_of_view))

func save_settings() -> void:
	var config := ConfigFile.new()
	config.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	config.set_value("controls", "controller_look_speed", controller_look_speed)
	config.set_value("controls", "invert_y", invert_y)
	config.set_value("video", "field_of_view", field_of_view)
	config.save(SETTINGS_PATH)
	settings_changed.emit()
