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
## The trial finished just now: its row is struck through as you watch.
var _just_done: StringName = &""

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
	_box = InkKit.sheet()
	_box.name = "Trials"
	_box.offset_left = 12.0
	_box.offset_top = 142.0
	_box.custom_minimum_size = Vector2(330.0, 0.0)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 4)
	_box.add_child(column)
	_title = InkKit.label("", 24, true)
	column.add_child(_title)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 2)
	column.add_child(_list)
	column.add_child(InkKit.label("F1 opens the tools; you can fill your ultimate there.", 13, false, Color(InkKit.INK, 0.72)))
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
	_add(&"dodge", "Dodge (Alt) 3 times", 3)
	_add(&"combo", "Land a full 4-hit basic combo", 1)
	var ability_keys: Array[String] = []
	for id in ABILITY_IDS:
		if _abilities != null and _abilities.get_ability(id) != null:
			ability_keys.append(String(id).to_upper())
	_add(&"abilities", "Use every ability (%s)" % " ".join(ability_keys), ability_keys.size())
	if _duel() != null:
		_add(&"heavy", "Hold attack and land a heavy", 1)
		_add(&"catch", "Parry a blow or a shot (%s, just in time)" % MatchHud.key_label("catch"), 1)
		_add(&"chase", "Attack, hold attack, then jump to chase", 1)
		_add(&"finish", "Break their Balance and land the Final Stroke", 1)
	_add(&"string", "Hit the rival %d times, no pauses" % STRING_HITS, 1)
	_add(&"ultimate", "Cast your ultimate (X)", 1)
	_add(&"damage", "Deal %d damage" % int(DAMAGE_GOAL), int(DAMAGE_GOAL))
	_title.text = "%s trials" % (element.display_name if element != null else "")
	_redraw()

var _listening: bool = false

## The player's Duelist; it joins the tree a moment after the fighter, so its signals are hooked up here.
func _duel() -> Duelist:
	var duel := Duelist.of(_player)
	if duel == null:
		if is_inside_tree():
			get_tree().process_frame.connect(_reset, CONNECT_ONE_SHOT)
		return null
	if not _listening:
		_listening = true
		duel.caught.connect(func(_from: Node3D, _energy: bool) -> void: _advance(&"catch"))
		duel.chased.connect(func(_target: Node3D) -> void: _advance(&"chase"))
		duel.landed.connect(func(move: AbilityDefinition) -> void:
			if move.ability_id == DuelMoveset.HEAVY:
				_advance(&"heavy")
			elif move.ability_id == DuelMoveset.FINISHER:
				_advance(&"finish"))
	return duel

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
		_just_done = id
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
		_list.add_child(TrialRow.new(String(trial["text"]) + counter, done, id == _just_done))
	_just_done = &""
	if is_complete():
		_list.add_child(InkKit.label("All trials complete", 20, true, InkKit.SEAL))


## A trial: once done, a brush stroke is drawn through it.
class TrialRow extends Label:
	var _drawn: float = 0.0

	func _init(value: String, done: bool, fresh: bool) -> void:
		text = value
		add_theme_font_override("font", InkKit.body_font())
		add_theme_font_size_override("font_size", 15)
		add_theme_color_override("font_color", Color(InkKit.INK, 0.6 if done else 1.0))
		_drawn = 1.0 if done and not fresh else 0.0
		if fresh:
			ready.connect(func() -> void:
				create_tween().tween_method(_strike, 0.0, 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT))

	func _strike(to: float) -> void:
		_drawn = to
		queue_redraw()

	func _draw() -> void:
		if _drawn > 0.0:
			var width := InkKit.body_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 8.0
			InkKit.flick(self, Vector2(-4.0, size.y * 0.56), Vector2(-4.0 + width * _drawn, size.y * 0.50), 4.0, Color(InkKit.SEAL, 0.85), 1.0)
