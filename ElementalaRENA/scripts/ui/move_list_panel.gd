class_name MoveListPanel
extends Control
## The current fighter's moves, on the pause screen: seal and name, then every move with its key
## (following the player's bindings) and what it does, read straight from the loadout, so it
## never goes stale.

const SLOTS: Array = [["secondary", &"rmb"], ["special_ability", &"q"], ["ability_e", &"e"], ["ability_r", &"r"],
	["ability_f", &"f"], ["ability_c", &"c"], ["ultimate", &"x"]]

var _abilities: AbilityController
var _list: VBoxContainer
var _scroll: ScrollContainer
var _head: Control
var _element: ElementDefinition

func setup(abilities: AbilityController) -> void:
	_abilities = abilities

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head = Control.new()
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.size = Vector2(500.0, 60.0)
	_head.draw.connect(_draw_head)
	add_child(_head)
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scroll.offset_top = 72.0
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 11)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)

func fill() -> void:
	for child in _list.get_children():
		child.queue_free()
	_scroll.scroll_vertical = 0
	_element = _abilities.get_element() if _abilities != null else null
	_head.queue_redraw()
	if _element == null:
		return
	_row("", _element.passive_name, _element.passive_description)
	var attack := MatchHud.key_label("basic_attack")
	var combo := _abilities.get_parent().get_node_or_null(^"BasicAttackComboController") as BasicAttackComboController
	var lights := combo.combo_definition if combo != null else null
	if lights != null:
		_row(attack, "Combo", "%s: the last one is the finisher." % ", ".join(lights.attacks.map(func(light: AbilityDefinition) -> String: return light.display_name)))
		for opener: Array in [["Sprint, %s", lights.rush_attack, "Covers ground: opens a fight from a run."], ["Dodge, %s", lights.dodge_attack, "Strikes straight out of a dodge."], ["%s in the air", lights.air_attack, "Keeps you fighting off the ground."]]:
			if opener[1] != null:
				_row(String(opener[0]) % attack, (opener[1] as AbilityDefinition).display_name, opener[2])
		if not lights.air_string.is_empty():
			_row("%s beside a launched enemy" % attack, "Air combo", "%s: the last one sends them back down." % ", ".join(lights.air_string.map(func(blow: AbilityDefinition) -> String: return blow.display_name)))
	var answer := _abilities.get_ability(DuelMoveset.ANSWER)
	if answer != null:
		_row("%s after a last-moment dodge" % attack, answer.display_name, "They all but freeze; you don't. " + answer.description)
	for move: Array in [[DuelMoveset.HEAVY, "Hold %s", "Can't be parried, only dodged or guarded at a price, and it wears down Balance. "], [DuelMoveset.RISE, "%s, then hold", "Launches. Jump right after it to dash up to them. "],
			[DuelMoveset.FALL, "Hold %s in the air", ""], [DuelMoveset.FINISHER, "%s", "On an enemy whose Balance is broken. "]]:
		var strike := _abilities.get_ability(move[0])
		if strike != null:
			_row(String(move[1]) % MatchHud.key_label("basic_attack"), strike.display_name, String(move[2]) + strike.description)
	_row(MatchHud.key_label("catch"), "Guard", "Hold it: blows from the front do a fifth of their damage and can't move you, but each one eats your Balance. Run out and your guard breaks. Let go and it stays down for 2 seconds.")
	_row("", "Parry", "Press guard just as a blow lands and it comes back on them, with a stagger; a shot flies straight back, and you can guard again at once. Red strokes can't be parried: guard them if you must, or dodge.")
	_row("", "Balance", "The thin stroke under a health bar. Heavies, blocked blows and parries wear it down fastest; when it is gone the fighter reels, open to the Final Stroke.")
	_row("", "Flow", "Up to three strokes, from parries, last-moment dodges, Final Strokes and mixing up your moves. One casts an ability that isn't ready yet (its slot turns red). Two break you out of a combo: press %s while being hit." % MatchHud.key_label("catch"))
	for slot in SLOTS:
		var ability := _abilities.get_ability(slot[1])
		if ability != null:
			_row(MatchHud.key_label(slot[0]), ability.display_name, ability.description)
	var aerial := _abilities.get_ability(AbilityController.AIR_ULTIMATE_ID)
	if aerial != null:
		_row("%s in the air" % MatchHud.key_label("ultimate"), aerial.display_name, aerial.description)
	_row("", "Linking", "An ability ties you up until it lands. Press the next one as it lands and it flows straight on, for a little Flow; press far too early and you stumble. Every stun in a row holds them for less.")
	_row(MatchHud.key_label("jump").capitalize(), "Jump", "Again in the air for a double jump; at a wall, to kick off it. Straight out of a dodge it is a long jump.")
	_row(MatchHud.key_label("dodge").capitalize(), "Dodge", "Every fighter has their own step: out of the way, even in the middle of an attack. Knocked down, it rolls you back up, once every 20 seconds. Stunned or launched, it does nothing: break free instead. Run at a low wall and you go over it.")

func rows() -> Array[Node]:
	return _list.get_children()

func _draw_head() -> void:
	if _element == null:
		return
	InkKit.draw_seal(_head, Rect2(0.0, 4.0, 46.0, 46.0), _element.element_id, InkKit.pigment(_element.element_id))
	_head.draw_string(InkKit.title_font(), Vector2(62.0, 42.0), _element.display_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, InkKit.INK)

func _row(key: String, title: String, body: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for part in [[key, 15, 56.0, Color(InkKit.INK, 0.7)], [title, 17, 170.0, InkKit.INK]]:
		var label := InkKit.paragraph(part[0], part[1], part[2], part[3])
		label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(label)
	var text := InkKit.paragraph(body, 15, 200.0, Color(InkKit.INK, 0.82))
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text)
	_list.add_child(row)
