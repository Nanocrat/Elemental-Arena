class_name TrialsPanel
extends CanvasLayer
## Training's guided trials (D42): a short checklist on the left that teaches the current
## element's kit by doing it: dodge, a full basic combo, every ability, a fast string of hits,
## the ultimate, and a damage total. Each ticks off with a chime; switching element starts the
## list again for the new kit. Elements whose trials are all done are remembered
## (MatchSettings.trials_done) and marked on element select. Hidden while the F1 dev panel is open.

signal trial_completed(trial_id: StringName)
signal all_completed(element_id: StringName)

const ABILITY_IDS: Array[StringName] = [&"q", &"e", &"r", &"f", &"c"]
## "Fast string": this many hits on the rival with no gap longer than STRING_GAP seconds.
const STRING_HITS: int = 6
const STRING_GAP: float = 1.2
const DAMAGE_GOAL: float = 400.0

var _match: ArenaMatch
var _player: CharacterMovement
var _abilities: AbilityController
var _combo: BasicAttackComboController
var _rival_health: HealthComponent
var _list: VBoxContainer
var _title: Label
var _box: PanelContainer
## id -> {text, goal, count}
var _trials: Dictionary = {}
var _order: Array[StringName] = []
var _used_abilities: Dictionary = {}
var _string_hits: int = 0
var _last_hit_msec: int = -100000
var _element_id: StringName = &""

func _init(arena_match: ArenaMatch) -> void:
	_match = arena_match
	layer = 24

func _ready() -> void:
	_player = _match.player as CharacterMovement
	_abilities = _player.get_node_or_null("AbilityController") as AbilityController
	_combo = _player.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if _combo == null:
		for child in _player.find_children("*", "BasicAttackComboController", true, false):
			_combo = child as BasicAttackComboController
	_rival_health = HealthComponent.find_on(_match.opponent)
	_box = UiKit.facet_panel(UiKit.ACCENT)
	_box.name = "Trials"
	_box.offset_left = 12.0
	_box.offset_top = 130.0
	_box.custom_minimum_size = Vector2(330.0, 0.0)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.theme = UiKit.theme()
	add_child(_box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	_box.add_child(column)
	_title = UiKit.label("", 17, UiKit.ACCENT, 4)
	_title.add_theme_font_override("font", UiKit.title_font())
	column.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	column.add_child(_list)
	column.add_child(UiKit.label("F1  dev panel  ·  refill the ultimate there", 12, UiKit.TEXT_DIM, 3))
	_player.dodged.connect(func(_style: StringName) -> void: _advance(&"dodge"))
	if _combo != null:
		_combo.attack_started.connect(func(combo_index: int, _attack: AbilityDefinition) -> void:
			if combo_index >= 3:   # 1-based: the third hit of the string
				_advance(&"combo"))
	if _abilities != null:
		_abilities.ability_started.connect(_on_ability_started)
		_abilities.ultimate_cast.connect(func(_ability: AbilityDefinition) -> void: _advance(&"ultimate"))
		_abilities.loadout_changed.connect(func(_element: ElementDefinition) -> void: _reset())
	if _rival_health != null:
		_rival_health.damaged.connect(_on_rival_damaged)
	_reset()

func _process(_delta: float) -> void:
	var dev := _match.get_children().filter(func(node: Node) -> bool: return node is TrainingPanel)
	_box.visible = dev.is_empty() or not (dev[0] as TrainingPanel).is_open()

## Starts the list over for the current element.
func _reset() -> void:
	var element := _abilities.get_element() if _abilities != null else null
	_element_id = element.element_id if element != null else &""
	_used_abilities.clear()
	_string_hits = 0
	_trials.clear()
	_order.clear()
	_add(&"dodge", "Dodge (Shift) 3 times", 3)
	_add(&"combo", "Land a full 3-hit basic combo", 1)
	var ability_keys: Array[String] = []
	for id in ABILITY_IDS:
		if _abilities != null and _abilities.get_ability(id) != null:
			ability_keys.append(String(id).to_upper())
	_add(&"abilities", "Use every ability (%s)" % " ".join(ability_keys), ability_keys.size())
	_add(&"string", "Hit the rival %d times, no pauses" % STRING_HITS, 1)
	_add(&"ultimate", "Cast your ultimate (X)", 1)
	_add(&"damage", "Deal %d damage" % int(DAMAGE_GOAL), int(DAMAGE_GOAL))
	_title.text = "%s TRIALS" % (element.display_name.to_upper() if element != null else "")
	_redraw()

func _add(id: StringName, text: String, goal: int) -> void:
	_trials[id] = {"text": text, "goal": maxi(goal, 1), "count": 0}
	_order.append(id)

func _on_ability_started(ability: AbilityDefinition) -> void:
	if ability == null or not ABILITY_IDS.has(ability.ability_id) or _used_abilities.has(ability.ability_id):
		return
	_used_abilities[ability.ability_id] = true
	_advance(&"abilities")

func _on_rival_damaged(amount: float, source: Node) -> void:
	if DamageService.find_movement(source) != _player:
		return
	var now := GameClock.now_msec()
	_string_hits = _string_hits + 1 if now - _last_hit_msec <= int(STRING_GAP * 1000.0) else 1
	_last_hit_msec = now
	if _string_hits >= STRING_HITS:
		_advance(&"string")
	_advance(&"damage", int(round(amount)))

func _advance(id: StringName, by: int = 1) -> void:
	if not _trials.has(id):
		return
	var trial: Dictionary = _trials[id]
	if int(trial["count"]) >= int(trial["goal"]):
		return
	trial["count"] = mini(int(trial["count"]) + by, int(trial["goal"]))
	if int(trial["count"]) >= int(trial["goal"]):
		Sound.play(&"ui_click", null, 0.0, 0.0)
		trial_completed.emit(id)
		if is_complete():
			Sound.play(&"victory", null, -6.0, 0.0)
			var settings := get_tree().root.get_node_or_null(^"MatchSettings")
			if settings != null and not _element_id.is_empty():
				settings.call("mark_trials_done", _element_id)
			all_completed.emit(_element_id)
	_redraw()

func is_complete() -> bool:
	for id in _order:
		if int(_trials[id]["count"]) < int(_trials[id]["goal"]):
			return false
	return true

## Progress of one trial as [count, goal] (tests).
func progress(id: StringName) -> Array:
	var trial: Dictionary = _trials.get(id, {"count": 0, "goal": 0})
	return [int(trial["count"]), int(trial["goal"])]

func _redraw() -> void:
	for child in _list.get_children():
		child.queue_free()
	for id in _order:
		var trial: Dictionary = _trials[id]
		var done := int(trial["count"]) >= int(trial["goal"])
		var counter := "" if int(trial["goal"]) <= 1 or done else "  %d/%d" % [trial["count"], trial["goal"]]
		var row := UiKit.label(("◆  " if done else "◇  ") + String(trial["text"]) + counter, 14,
				MatchHud.PLAYER_GREEN if done else UiKit.TEXT, 3)
		_list.add_child(row)
	if is_complete():
		_list.add_child(UiKit.label("ALL TRIALS COMPLETE", 15, UiKit.ACCENT, 4))
