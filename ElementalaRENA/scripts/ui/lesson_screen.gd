class_name LessonScreen
extends InkScreen
## Training (D91): the lessons of The Path down the left, each with its line and a red stroke once done, and free training.
## `chosen` gives the lesson, or -1 for free training.

signal chosen(lesson: int)
signal back

var _title: InkText
var _back_button: PlateButton
var _rows: Array[PlateButton] = []
var _marks: Array[InkBar] = []
var _hint: Label
var _who: Label
var _picture: InkPicture

func _init() -> void:
	super()
	_back_button = PlateButton.new("Back", 18)
	_back_button.title = false
	_back_button.pressed.connect(func() -> void: back.emit())
	put(_back_button, Rect2(48, 26, 90, 34))
	_title = InkText.new(true, 54)
	_title.text = "The Path"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	put(_title, Rect2(64, 62, 460, 80))
	_who = InkKit.paragraph("Six lessons with Master Oru, in the Grand Dojo. Take them with any fighter you like.", 17, 440.0)
	put(_who, Rect2(66, 146, 440, 50))
	for index in range(ThePath.CHAPTERS.size() + 1):
		var free := index == ThePath.CHAPTERS.size()
		var button := PlateButton.new("Free training" if free else ThePath.CHAPTERS[index][0], 29)
		button.pressed.connect(func() -> void: chosen.emit(-1 if free else index))
		button.focus_entered.connect(func() -> void:
			_hint.text = "Your own time, a rival who does what you say, and the trials." if free else ThePath.CHAPTERS[index][1])
		put(button, Rect2(48, 216 + index * 50 + (20 if free else 0), 330, 46))
		_rows.append(button)
		if not free:
			var mark := InkBar.new()
			mark.track = 0.0
			mark.stroke_seed = index + 3
			mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
			put(mark, Rect2(392, 232 + index * 50, 70, 12))
			_marks.append(mark)
	_picture = InkPicture.new()
	_picture.show_picture(InkPicture.of_map(MatchSettings.DOJO_MAP), 0.0, false)
	put(_picture, Rect2(-650, 130, 590, 380), Vector2(1.0, 0.0))
	_hint = InkKit.label("", 18)
	put(_hint, Rect2(66, -86, 700, 28), Vector2(0.0, 1.0))

func _arrive() -> void:
	_title.write(0.4)
	InkMotion.arrive_all([_back_button, _who], 0.05)
	InkMotion.arrive_all(_rows, 0.1)
	InkMotion.arrive(_hint, 0.4)
	_picture.painted = 0.0
	create_tween().set_ignore_time_scale(true).tween_property(_picture, "painted", 1.0, 0.9).set_delay(0.15)
	for index in range(_marks.size()):
		_marks[index].visible = MatchSettings.lessons_done.has(str(index))
		if _marks[index].visible:
			paint(_marks[index], 0.35, 0.35 + index * 0.06, InkKit.SEAL)

## The first lesson not done yet, or free training.
func focus_next() -> void:
	for index in range(_marks.size()):
		if not MatchSettings.lessons_done.has(str(index)):
			_rows[index].grab_focus()
			return
	_rows[-1].grab_focus()
