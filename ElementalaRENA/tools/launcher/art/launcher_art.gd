extends "res://tools/splash_capture/splash_capture.gd"
## Paints the launcher's pictures with the menus' own ink: the mountain scroll with Fire on the hill, seen from behind,
## feet planted wide and fists low; the progress stroke; and the Play seal in its three states.
## Needs a window (no --headless). Writes next to this file; build.sh puts them in the launcher:
##   $GV --path . res://tools/launcher/art/launcher_art.tscn
## Places are in the menus' 1280 x 720; Launcher.cs uses the same numbers.

## SplashPose's vocabulary: posed facing the viewer, then seen from the back, so picture right is his right (-X).
const STANCE: Dictionary = {
	"clip": [&"Idle", 0.0, 0.0],
	"hips": {"move": Vector3(0.0, -0.05, 0.0)},
	"spine": Vector3(0.0, 4.0, 0.0),
	"look": {"at": Vector3(-1.0, -0.10, 0.0), "tip": 0.0},
	"arm_l": [Vector3(0.72, -0.70, -0.06), Vector3(0.24, -0.95, 0.2), Vector3(0.0, -1.0, 0.1), Vector3(-1.0, 0.0, -0.3)], "hand_l": "fist",
	"arm_r": [Vector3(-0.72, -0.70, -0.06), Vector3(-0.24, -0.95, 0.2), Vector3(0.0, -1.0, 0.1), Vector3(1.0, 0.0, -0.3)], "hand_r": "fist",
	"leg_l": {"ankle": Vector3(0.36, 0.10, 0.0), "knee": Vector3(0.45, 0.0, 1.0), "toes": Vector3(0.55, 0.0, 1.0)},
	"leg_r": {"ankle": Vector3(-0.36, 0.10, 0.0), "knee": Vector3(-0.45, 0.0, 1.0), "toes": Vector3(-0.55, 0.0, 1.0)},
	"ripple": {"scarf_cape0": [38, 0, -4, -8], "scarf_cape1": [34, 0, -4, -8], "scarf_cape2": [30, 0, -4]},   # the cape hangs across his right fist otherwise
}
const DIR: String = "res://tools/launcher/art/"
const PIXELS: float = 1.5   # per menu pixel: sharp on a screen scaled to 200 %
const FIGURE_HEIGHT: float = 246.0
const SHEET: Rect2 = Rect2(66, 292, 500, 226)
const STROKE: Rect2 = Rect2(66, 592, 560, 16)
const PLAY: Vector2 = Vector2(160, 116)
const PLAY_MARGIN: float = 14.0

func _photograph() -> Image:
	var player_rig := PLAYER_SCENE.instantiate()
	_models = (player_rig.get_node("VisualRig") as PlayerAnimationController).element_models
	player_rig.free()
	_build_view()
	var fighter := FIGHTER.instantiate() as CharacterMovement
	var rig := fighter.get_node("VisualRig") as PlayerAnimationController
	rig.element_models = _models
	_view.add_child(fighter)
	var brain := fighter.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	brain.set_physics_process(false)
	brain.select_element(1 as AIFighterBrain.ElementChoice)
	fighter.global_position = Vector3(0, 0.05, 0)
	fighter.rotation.y = PI
	await get_tree().create_timer(1.0).timeout
	_camera.set_orthogonal(SIZE.y / INK_SCALE, 0.05, 50.0)
	_camera.look_at_from_position(Vector3(0.0, 1.1, -6.0), Vector3(0.0, 1.1, 0.0))
	await _strike(fighter, rig, STANCE)
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	var cut := Image.create_empty(used.size.x + PAD * 2, used.size.y + PAD * 2, false, Image.FORMAT_RGBA8)
	cut.blit_rect(image, used, Vector2i(PAD, PAD))
	fighter.queue_free()
	return cut

func _ready() -> void:
	var figure := await _photograph()
	var scene := _canvas(Vector2(1280, 720), false)
	var land := InkLandscape.new()
	land.pigment = InkKit.pigment(&"fire")
	land.set("_time", 18.0)   # no birds across the title
	_put(scene, land, Rect2(0, 0, 1280, 720))
	await get_tree().create_timer(2.5).timeout
	land.set_process(false)   # the hill stays where it is measured
	_stand(scene, figure, await _shot(scene))
	for line in [["Elemental", 30.0], ["Arena", 126.0]]:
		_put(scene, InkKit.label(line[0], 104, true), Rect2(62.0, line[1], 620.0, 150.0))
	var sheet := InkKit.sheet()
	var paper := InkKit.sheet_style()
	paper.bg_color = InkKit.GROUND   # solid: the launcher writes on it in this colour
	sheet.add_theme_stylebox_override("panel", paper)
	_put(scene, sheet, SHEET)
	_put_stroke(scene, STROKE, 0.0, 0.5)
	(await _shot(scene)).save_jpg(ProjectSettings.globalize_path(DIR + "background.jpg"), 0.95)

	var bleed := Vector2.ONE * InkBar.BLEED
	var stroke := _canvas(STROKE.size + bleed * 2.0, true)
	_put_stroke(stroke, Rect2(bleed, STROKE.size), 1.0, 0.0)
	(await _shot(stroke)).save_png(ProjectSettings.globalize_path(DIR + "stroke.png"))

	for state: String in ["play", "play_lit", "play_off"]:
		var stamp := _canvas(PLAY + Vector2.ONE * PLAY_MARGIN * 2.0, true)
		stamp.draw.connect(_draw_play.bind(stamp, state))
		(await _shot(stamp)).save_png(ProjectSettings.globalize_path(DIR + state + ".png"))
	get_tree().quit()

func _canvas(size: Vector2, clear: bool) -> Control:
	var view := SubViewport.new()
	view.size = Vector2i(size * PIXELS)
	view.size_2d_override = Vector2i(size)
	view.size_2d_override_stretch = true
	view.transparent_bg = clear
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var root := Control.new()
	root.size = size
	root.theme = InkKit.theme()
	view.add_child(root)
	return root

func _put(parent: Control, node: Control, place: Rect2) -> void:
	parent.add_child(node)
	node.set_deferred("position", place.position)
	node.set_deferred("size", place.size)

func _put_stroke(parent: Control, place: Rect2, filled: float, track: float) -> void:
	var stroke := InkBar.new()
	stroke.track = track
	stroke.stroke_seed = 3
	_put(parent, stroke, place)
	stroke.show_values(filled, filled, 0.0, InkKit.INK)

func _shot(canvas: Control) -> Image:
	for frame in range(3):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	return canvas.get_viewport().get_texture().get_image()

## Puts the figure where the hill is most even under both soles, just deep enough that neither shows a gap.
func _stand(scene: Control, figure: Image, painted: Image) -> void:
	var size := FIGURE_HEIGHT / (figure.get_height() - PAD * 2)
	var sole := figure.get_height() - PAD - 1
	var feet: Array[float] = []   # where the soles touch, in menu pixels from the picture's left
	for x in range(figure.get_width()):
		if figure.get_pixel(x, sole - 4).a > 0.5:
			feet.append(x * size)
	var best := INF
	var at := Vector2.ZERO
	for left in range(780, 880):
		var top := INF
		var low := -INF
		for foot in feet:
			var ground := _hill(painted, left + foot)
			top = minf(top, ground)
			low = maxf(low, ground)
		if low - top < best:
			best = low - top
			at = Vector2(left, low + 1.0 - (sole + 1) * size)
	print("the hill differs by %.1f px under the feet, figure at %s" % [best, at])
	var shown := TextureRect.new()
	shown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shown.texture = ImageTexture.create_from_image(figure)
	var brush := ShaderMaterial.new()
	brush.shader = SplashArt.FIGHTER_SHADER
	brush.set_shader_parameter("silhouette", 1.0)
	brush.set_shader_parameter("rim", 0.0)
	brush.set_shader_parameter("breath_px", 0.0)
	brush.set_shader_parameter("width", 0.8 / size)
	shown.material = brush
	_put(scene, shown, Rect2(at, Vector2(figure.get_size()) * size))

## The top of the black hill at `x`.
func _hill(painted: Image, x: float) -> float:
	for y in range(roundi(500 * PIXELS), painted.get_height()):
		if painted.get_pixel(roundi(x * PIXELS), y).get_luminance() < 0.12:
			return y / PIXELS
	return 720.0

func _draw_play(canvas: Control, state: String) -> void:
	var box := Rect2(Vector2.ONE * PLAY_MARGIN, PLAY)
	var shape := absi(hash("Play"))
	if state == "play_lit":
		InkKit.draw_stamp(canvas, Rect2(box.position + Vector2(4, 6), box.size), shape, Color(InkKit.INK, 0.16))
		InkKit.draw_stamp(canvas, box.grow(4.0), shape, InkKit.INK)
	InkKit.draw_stamp(canvas, box, shape, InkKit.WASH if state == "play_off" else InkKit.SEAL)
