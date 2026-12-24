class_name SealButton
extends PlateButton
## The one thing to do next on a screen, as a red seal: "Begin", "Fight". It lifts off the paper
## when focused and is stamped down when pressed.

var _seed: int

func _init(label_text: String, text_size: int = 26) -> void:
	super(label_text, text_size, InkKit.SEAL)
	centered = true
	_seed = absi(hash(label_text))
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	pressed.connect(func() -> void:
		if is_inside_tree() and is_visible_in_tree():
			InkSplash.throw(get_parent() as Control, position + size * 0.5, InkKit.SEAL, size.x * 1.1, 16))

func _least_size() -> Vector2:
	return Vector2(88.0, 88.0)

func _fit_stroke() -> void:
	_stroke.visible = false

func _process(delta: float) -> void:
	super(delta)
	var lift := _lit * (1.0 - _press)
	scale = Vector2.ONE * (1.0 + 0.07 * lift - 0.07 * _press)
	rotation = -0.05 * lift
	if _lit > 0.0:
		queue_redraw()

func _draw() -> void:
	var box := Rect2(Vector2.ZERO, size)
	if _lit > 0.0 and not disabled:
		# Lifted: a soft shadow under it, and an edge of ink that breathes.
		var breath := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		InkKit.draw_stamp(self, Rect2(box.position + Vector2(4.0, 6.0) * _lit, box.size), _seed, Color(InkKit.INK, 0.16 * _lit))
		InkKit.draw_stamp(self, box.grow(3.0 + 1.5 * breath), _seed, Color(InkKit.INK, _lit))
	InkKit.draw_stamp(self, box, _seed, InkKit.WASH if disabled else InkKit.SEAL.lightened(0.05 * _lit))
	var face := font()
	var shown := font_size
	while shown > 13 and face.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, shown).x > size.x - 14.0:
		shown -= 1
	draw_string(face, Vector2(0.0, size.y * 0.5 + shown * 0.34), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, shown, InkKit.PAPER)
