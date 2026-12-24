class_name ResultsScreen
extends InkScreen
## The end of a match: one broad stroke of the winner's pigment with the verdict and the score,
## what everyone did as brush strokes (damage) and counts (hits, knockouts), the player's
## fighter, and what to do next.

signal rematch
signal chosen(what: StringName)

const GROUND: float = 112.0

var note_label: Label
var rematch_button: SealButton
var menu_button: PlateButton

var _band: InkBar
var _title: InkText
var _score: InkText
var _record: Label
var _table: Array[Control] = []
var _damage: Array = []   # [bar, share, pigment]
var _ground: InkBar
var _fighter: TextureRect
var _brush: ShaderMaterial = ShaderMaterial.new()
var _choices: Array[Control] = []
var _band_color: Color

## `rows`: {label, element (StringName or empty), damage, hits, kos, mine}, best first.
func _init(headline: String, score: String, note: String, record: String, pigment: Color, rows: Array, choices: Array) -> void:
	super()
	theme = InkKit.theme()
	_band_color = pigment
	_band = InkBar.new()
	_band.track = 0.0
	_band.wet = 0.55
	_band.stroke_seed = 21
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)
	_band.anchor_right = 1.0
	_band.offset_left = -60.0
	_band.offset_right = 120.0
	_band.offset_top = 52.0
	_band.offset_bottom = 262.0
	_band.rotation = -0.035
	var ink := InkKit.lettering_on(pigment)
	var words := 132
	while words > 50 and InkKit.title_font().get_string_size(headline, HORIZONTAL_ALIGNMENT_LEFT, -1, words).x > 560.0:
		words -= 4
	_title = InkText.new(true, words, ink)
	_title.add_theme_constant_override("outline_size", 0)
	_title.text = headline
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	put(_title, Rect2(66, 56, 640, 176))
	_score = InkText.new(true, 54, ink)
	_score.add_theme_constant_override("outline_size", 0)
	_score.text = score
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_score.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	put(_score, Rect2(700, 76, 380, 140))
	note_label = InkKit.label(note, 17, false, InkKit.SEAL)
	note_label.name = "Note"
	note_label.visible = not note.is_empty()
	put(note_label, Rect2(68, 262, 760, 48))
	_build_table(rows)
	_fighter = TextureRect.new()
	_fighter.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fighter.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_fighter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fighter.texture = SplashArt.art(MatchSettings.player_round_element(), MatchSettings.player_palette)
	_brush.shader = SplashArt.FIGHTER_SHADER
	if _fighter.texture != null:
		_brush.set_shader_parameter("width", 2.2 * _fighter.texture.get_height() / 540.0)
	_fighter.material = _brush
	put(_fighter, Rect2(-420, 62, 400, 540), Vector2(1.0, 0.0))
	_ground = put_ground(GROUND)
	var x := 48.0
	for choice in choices:
		var button := PlateButton.new(choice[0], 25)
		button.accent = pigment
		button.pressed.connect(func() -> void: chosen.emit(choice[1]))
		var wide := button.words_width() + PlateButton.INSET * 2.0 + 10.0
		put(button, Rect2(x, -78, wide, 44), Vector2(0.0, 1.0))
		x += wide + 14.0
		_choices.append(button)
		menu_button = button   # the main menu is always the last choice
	_record = InkKit.label(record, 15, false, Color(InkKit.INK, 0.72))
	_record.name = "Record"
	_record.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	put(_record, Rect2(-560, -66, 390, 24), Vector2.ONE)
	rematch_button = SealButton.new("Rematch", 22)
	rematch_button.name = "Rematch"
	rematch_button.pressed.connect(func() -> void: rematch.emit())
	put(rematch_button, Rect2(-148, -100, 84, 84), Vector2.ONE)

func _build_table(rows: Array) -> void:
	if rows.is_empty():
		return
	var tall := minf(258.0 / rows.size(), 54.0)
	for heading in [["Damage", 262.0, 100.0], ["Hits", 640.0, 60.0], ["Knockouts", 712.0, 90.0]]:
		var label := InkKit.label(heading[0], 15, false, Color(InkKit.INK, 0.72))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if heading[0] == "Damage" else HORIZONTAL_ALIGNMENT_RIGHT
		put(label, Rect2(heading[1], 306, heading[2], 22))
		_table.append(label)
	var most := maxf(float(rows[0]["damage"]), 1.0)
	var elements: Array[StringName] = []
	for row: Dictionary in rows:
		elements.append(row["element"])
	var pigments := InkKit.assign_pigments(elements)
	for index in range(rows.size()):
		var row: Dictionary = rows[index]
		var line := Control.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		put(line, Rect2(66, 332 + index * tall, 740, tall))
		_table.append(line)
		var pigment := pigments[index]
		var element: StringName = row["element"]
		var middle := tall * 0.5
		line.draw.connect(func() -> void:
			if not element.is_empty():
				InkKit.draw_seal(line, Rect2(0.0, middle - 16.0, 32.0, 32.0), element, pigment))
		var label := InkKit.label(InkKit.fit(String(row["label"]), InkKit.body_font(), 19, 140.0), 19)
		label.position = Vector2(46.0, middle - 14.0)
		line.add_child(label)
		if row["mine"]:
			label.draw.connect(func() -> void: InkKit.flick(label, Vector2(0.0, 27.0), Vector2(label.size.x + 6.0, 26.0), 5.0, pigment, 1.0))
		var bar := InkBar.new()
		bar.track = 0.0
		bar.wet = 0.35
		bar.stroke_seed = index * 5 + 2
		bar.position = Vector2(196.0, middle - 11.0)
		bar.size = Vector2(300.0, 22.0)
		line.add_child(bar)
		bar.show_values(0.0, 0.0, 0.0, pigment)
		var share := float(row["damage"]) / most
		var amount := InkKit.label("%d" % roundi(float(row["damage"])), 17)
		amount.position = Vector2(208.0 + 300.0 * share, middle - 13.0)
		line.add_child(amount)
		_damage.append([bar, share, pigment, amount, float(row["damage"])])
		for count in [["hits", 574.0, 60.0], ["kos", 646.0, 90.0]]:
			var number := InkKit.label("%d" % int(row[count[0]]), 19)
			number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			number.position = Vector2(count[1], middle - 14.0)
			number.size.x = count[2]
			line.add_child(number)

func _arrive() -> void:
	paint(_band, 0.55, 0.05, _band_color)
	_title.slam(0.34, 0.30, func() -> void:
		InkSplash.throw(self, Vector2(330.0, 150.0), InkKit.INK, 460.0, 22))
	_score.write(0.35, 0.6)
	InkMotion.arrive(note_label, 0.6)
	InkMotion.arrive_all(_table, 0.6)
	var fill := func(f: float) -> void:
		for index in range(_damage.size()):
			var entry: Array = _damage[index]
			var done := clampf(f * (1.0 + _damage.size() * 0.15) - index * 0.15, 0.0, 1.0)
			(entry[0] as InkBar).show_values(float(entry[1]) * done, 0.0, 0.0, entry[2])
			(entry[3] as Label).text = "%d" % roundi(float(entry[4]) * done)
			(entry[3] as Label).position.x = 208.0 + 300.0 * float(entry[1]) * done
	fill.call(0.0)
	var tween := create_tween().set_ignore_time_scale(true).set_parallel(true)
	tween.tween_method(fill, 0.0, 1.0, 0.9).set_delay(0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_brush.set_shader_parameter("arrived", 0.0)
	tween.tween_property(_brush, "shader_parameter/arrived", 1.0, 0.9).set_delay(0.35)
	paint(_ground, 0.8, 0.2)
	InkMotion.arrive_all(_choices, 0.7, Vector2(0.0, 26.0))
	InkMotion.arrive(_record, 0.9, Vector2(0.0, 16.0))
	InkMotion.arrive(rematch_button, 0.8, Vector2(0.0, 30.0))
