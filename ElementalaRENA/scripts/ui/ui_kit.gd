class_name UiKit
extends RefCounted
## Shared look for every menu, overlay and the HUD, built in code so all screens match:
## dark slate glass panels with a thin gold edge, a condensed display face for headings,
## and each element's colour as its accent.

const PANEL_COLOR: Color = Color(0.055, 0.065, 0.095, 0.9)
const PANEL_EDGE: Color = Color(0.95, 0.75, 0.42, 0.35)
const ACCENT: Color = Color(1.0, 0.78, 0.4)
const TEXT: Color = Color(0.94, 0.94, 0.96)
const TEXT_DIM: Color = Color(0.66, 0.69, 0.76)
const ELEMENT_IDS: Array[StringName] = [&"fire", &"water", &"earth", &"air", &"lightning", &"shadow", &"steel"]
const ELEMENT_COLORS: Array[Color] = [Color(1.0, 0.45, 0.15), Color(0.25, 0.7, 1.0), Color(0.72, 0.56, 0.34), Color(0.78, 0.93, 0.98), Color(0.68, 0.6, 1.0), Color(0.6, 0.3, 0.92), Color(0.62, 0.74, 0.88)]

static var _display: Font
static var _body: Font
static var _theme: Theme

## Bold condensed face for titles, numbers and the HUD (Bahnschrift on Windows, else the default).
static func display_font() -> Font:
	if _display == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Roboto Condensed", "Arial Narrow"])
		font.font_weight = 700
		font.font_stretch = 85
		var variation := FontVariation.new()
		variation.base_font = font
		variation.spacing_glyph = 1
		_display = variation
	return _display

static func body_font() -> Font:
	if _body == null:
		var font := SystemFont.new()
		font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "Roboto", "Arial"])
		font.font_weight = 400
		_body = font
	return _body

static func element_color(element_id: StringName) -> Color:
	var index := ELEMENT_IDS.find(element_id)
	return ELEMENT_COLORS[index] if index >= 0 else ACCENT

## Theme for any Control tree: put it on a screen's root Control.
static func theme() -> Theme:
	if _theme != null:
		return _theme
	var result := Theme.new()
	result.default_font = body_font()
	result.default_font_size = 18
	result.set_color("font_color", "Label", TEXT)
	result.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	for type in ["Button", "OptionButton", "CheckBox", "MenuButton"]:
		result.set_font("font", type, display_font())
		result.set_color("font_color", type, TEXT)
		result.set_color("font_hover_color", type, Color.WHITE)
		result.set_color("font_focus_color", type, Color.WHITE)
		result.set_color("font_pressed_color", type, Color.WHITE)
		result.set_color("font_disabled_color", type, Color(TEXT_DIM, 0.5))
	for type in ["Button", "OptionButton", "MenuButton"]:
		result.set_stylebox("normal", type, box_style(Color(0.11, 0.12, 0.17, 0.95), 4, Color(PANEL_EDGE, 0.25), 1))
		result.set_stylebox("hover", type, box_style(Color(0.17, 0.18, 0.25, 0.97), 4, CRIMSON, 1))
		result.set_stylebox("pressed", type, box_style(Color(CRIMSON.darkened(0.6), 0.97), 4, CRIMSON, 1))
		result.set_stylebox("focus", type, box_style(Color(0, 0, 0, 0), 4, CRIMSON, 2))
		result.set_stylebox("disabled", type, box_style(Color(0.08, 0.09, 0.12, 0.8), 4, Color(1, 1, 1, 0.05), 1))
	result.set_stylebox("panel", "PanelContainer", panel_style())
	result.set_stylebox("panel", "PopupMenu", box_style(Color(0.07, 0.08, 0.11, 0.98), 4, PANEL_EDGE, 1))
	result.set_stylebox("hover", "PopupMenu", box_style(Color(CRIMSON.darkened(0.55), 0.95), 3))
	result.set_color("font_color", "PopupMenu", TEXT)
	result.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	result.set_font("font", "PopupMenu", body_font())
	result.set_stylebox("normal", "LineEdit", box_style(Color(0.03, 0.035, 0.05, 0.95), 4, Color(1, 1, 1, 0.1), 1))
	result.set_stylebox("focus", "LineEdit", box_style(Color(0, 0, 0, 0), 4, CRIMSON, 2))
	result.set_color("font_color", "LineEdit", TEXT)
	result.set_color("caret_color", "LineEdit", CRIMSON)
	var track := box_style(Color(0.03, 0.035, 0.05, 0.95), 3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	result.set_stylebox("slider", "HSlider", track)
	var filled := box_style(Color(CRIMSON, 0.85), 3)
	filled.content_margin_top = 3
	filled.content_margin_bottom = 3
	result.set_stylebox("grabber_area", "HSlider", filled)
	result.set_stylebox("grabber_area_highlight", "HSlider", filled)
	result.set_icon("grabber", "HSlider", _dot_texture(16, Color.WHITE))
	result.set_icon("grabber_highlight", "HSlider", _dot_texture(18, CRIMSON))
	result.set_color("font_color", "CheckBox", TEXT)
	_theme = result
	return result

static func label(text: String, size: int = 18, color: Color = TEXT, outline: int = 6) -> Label:
	var result := Label.new()
	result.text = text
	if size >= 24:
		result.add_theme_font_override("font", display_font())
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", color)
	result.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	result.add_theme_constant_override("outline_size", outline)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

## Small spaced-out caps used above groups of options ("CHOOSE YOUR ELEMENT").
static func caption(text: String, color: Color = ACCENT) -> Label:
	var result := label(text.to_upper(), 15, color, 0)
	result.add_theme_font_override("font", display_font())
	return result

static func box_style(color: Color, radius: int = 6, border: Color = Color.TRANSPARENT, border_width: int = 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(border_width)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	style.anti_aliasing = true
	return style

static func panel_style() -> StyleBoxFlat:
	var style := box_style(PANEL_COLOR, 8, PANEL_EDGE, 1)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	style.shadow_color = Color(0, 0, 0, 0.45)
	style.shadow_size = 18
	return style

static func button(text: String, accent: Color = CRIMSON, size: int = 22) -> Button:
	var result := Button.new()
	result.text = text
	result.focus_mode = Control.FOCUS_ALL
	result.add_theme_font_override("font", title_font())
	result.add_theme_font_size_override("font_size", size)
	result.add_theme_color_override("font_color", TEXT)
	result.add_theme_color_override("font_hover_color", Color.WHITE)
	result.add_theme_color_override("font_focus_color", Color.WHITE)
	var normal := box_style(Color(0.11, 0.12, 0.17, 0.95), 4, Color(accent, 0.3), 1)
	normal.border_width_bottom = 3
	var hover := box_style(Color(0.17, 0.18, 0.25, 0.97), 4, accent, 1)
	hover.border_width_bottom = 3
	result.add_theme_stylebox_override("normal", normal)
	result.add_theme_stylebox_override("hover", hover)
	result.add_theme_stylebox_override("focus", box_style(Color(0, 0, 0, 0), 4, accent, 2))
	result.add_theme_stylebox_override("pressed", box_style(Color(accent.darkened(0.55), 0.97), 4, accent, 1))
	result.add_theme_stylebox_override("disabled", box_style(Color(0.08, 0.09, 0.12, 0.8), 4, Color(1, 1, 1, 0.05), 1))
	result.pressed.connect(func() -> void: Sound.play(&"ui_click"))
	result.mouse_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))
	result.focus_entered.connect(func() -> void: Sound.play(&"ui_hover", null, -6.0, 0.0))
	return result

## The main call-to-action: filled with the accent colour.
static func primary_button(text: String, accent: Color = ACCENT, size: int = 28) -> Button:
	var result := button(text, accent, size)
	result.add_theme_color_override("font_color", Color(0.08, 0.06, 0.04))
	result.add_theme_color_override("font_hover_color", Color(0.05, 0.04, 0.02))
	result.add_theme_color_override("font_focus_color", Color(0.05, 0.04, 0.02))
	result.add_theme_color_override("font_pressed_color", Color(0.05, 0.04, 0.02))
	var normal := box_style(accent, 4)
	normal.border_width_bottom = 4
	normal.border_color = accent.darkened(0.35)
	var hover := box_style(accent.lightened(0.15), 4)
	hover.border_width_bottom = 4
	hover.border_color = accent.darkened(0.2)
	result.add_theme_stylebox_override("normal", normal)
	result.add_theme_stylebox_override("hover", hover)
	result.add_theme_stylebox_override("pressed", box_style(accent.darkened(0.15), 4))
	result.add_theme_stylebox_override("focus", box_style(Color(0, 0, 0, 0), 4, Color.WHITE, 2))
	return result

static func panel(min_width: float = 0.0) -> PanelContainer:
	var result := PanelContainer.new()
	result.add_theme_stylebox_override("panel", panel_style())
	result.custom_minimum_size.x = min_width
	return result

## A thin gold rule used to separate sections.
static func divider(width: float = 0.0) -> Control:
	var line := ColorRect.new()
	line.color = Color(PANEL_EDGE, 0.5)
	line.custom_minimum_size = Vector2(width, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line

# --- Menu look (owner concept, 2026-12-09) -----------------------------------------------
# Dark faceted slate, carved serif headings, diamond bullets, angled glowing plates.
# Crimson outside element select; there the accent follows the chosen element.

const CRIMSON: Color = Color(0.86, 0.16, 0.2)
const SLATE: Color = Color(0.085, 0.08, 0.11, 0.94)
const SLATE_EDGE: Color = Color(0.32, 0.3, 0.38, 0.9)
## Menu accents in MatchSettings.ELEMENT_IDS order (deeper than ELEMENT_COLORS, which the HUD uses).
const MENU_ACCENTS: Array[Color] = [Color(0.86, 0.16, 0.2), Color(0.2, 0.56, 0.9), Color(0.78, 0.55, 0.18), Color(0.76, 0.9, 0.95), Color(0.6, 0.52, 1.0), Color(0.5, 0.22, 0.78), Color(0.42, 0.55, 0.72)]

static var _title: Font

static func menu_accent(index: int) -> Color:
	return MENU_ACCENTS[clampi(index, 0, MENU_ACCENTS.size() - 1)]

## Fill behind text drawn on an accent plate; pale accents (Air) get a steel plate so white text reads.
static func plate_fill(accent: Color) -> Color:
	return Color(0.24, 0.33, 0.38) if accent.get_luminance() > 0.7 else accent.darkened(0.45)

## Carved serif for titles and headings (Cinzel, SIL OFL); falls back to the display face.
static func title_font() -> Font:
	if _title == null:
		var file := load("res://assets/ui/fonts/Cinzel.ttf") as FontFile
		if file == null:
			_title = display_font()
		else:
			var variation := FontVariation.new()
			variation.base_font = file
			variation.variation_opentype = {"wght": 600}
			variation.spacing_glyph = 2
			_title = variation
	return _title

## Dark slate panel with chamfered corners and a faint accent edge.
static func facet_panel(accent: Color = CRIMSON) -> PanelContainer:
	# Minimal (2026-12-10 polish): a flat, see-through dark panel with a faint accent hairline.
	var style := box_style(Color(0.035, 0.035, 0.05, 0.74), 8, Color(accent, 0.25), 1)
	style.content_margin_left = 26
	style.content_margin_right = 26
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	var result := PanelContainer.new()
	result.add_theme_stylebox_override("panel", style)
	return result

## Diamond bullet plus spaced serif caps ("◇ SELECT YOUR ELEMENT").
static func header(text: String, accent: Color = CRIMSON, size: int = 20) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var diamond := Diamond.new(accent, 9.0)
	diamond.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(diamond)
	var title := label(text.to_upper(), size, TEXT, 4)
	title.add_theme_font_override("font", title_font())
	title.add_theme_constant_override("outline_size", 4)
	row.add_child(title)
	return row

## Bottom-corner key hints: pairs of [key, action], e.g. [["E", "Select"], ["Esc", "Back"]].
static func key_hints(pairs: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for pair in pairs:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 8)
		var key := PanelContainer.new()
		var key_style := box_style(Color(0, 0, 0, 0.35), 2, Color(TEXT_DIM, 0.7), 1)
		key_style.content_margin_left = 6
		key_style.content_margin_right = 6
		key_style.content_margin_top = 1
		key_style.content_margin_bottom = 1
		key.add_theme_stylebox_override("panel", key_style)
		key.add_child(label(String(pair[0]), 13, TEXT, 0))
		item.add_child(key)
		item.add_child(label(String(pair[1]), 15, TEXT_DIM, 0))
		row.add_child(item)
	return row

## A small outlined diamond (rotated square).
class Diamond extends Control:
	var color: Color
	var _radius: float

	func _init(diamond_color: Color, radius: float) -> void:
		color = diamond_color
		_radius = radius
		custom_minimum_size = Vector2(radius * 2.0 + 2.0, radius * 2.0 + 2.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		var r := _radius
		draw_polyline(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)]), color, 1.5, true)

static func slider_row(title: String, minimum: float, maximum: float, step: float, value: float, format: String) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var name_label := label(title, 18)
	name_label.custom_minimum_size.x = 230
	row.add_child(name_label)
	var slider := HSlider.new()
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(260, 24)
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_ALL
	row.add_child(slider)
	var value_label := label(format % value, 18, TEXT)
	value_label.custom_minimum_size.x = 70
	row.add_child(value_label)
	slider.value_changed.connect(func(new_value: float) -> void: value_label.text = format % new_value)
	return [row, slider]

static func _dot_texture(size: int, color: Color) -> Texture2D:
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size, size) * 0.5
	for y in range(size):
		for x in range(size):
			var distance := Vector2(x + 0.5, y + 0.5).distance_to(center)
			var alpha := clampf(size * 0.5 - distance, 0.0, 1.0)
			image.set_pixel(x, y, Color(color, alpha))
	return ImageTexture.create_from_image(image)

# --- Vector emblems and ability glyphs ---------------------------------------------------

## Draws an element's emblem (flame, droplet, peaks, swirl) centred in a circle of `radius`.
static func draw_emblem(canvas: CanvasItem, element_id: StringName, center: Vector2, radius: float, color: Color) -> void:
	match element_id:
		&"fire":
			# A main tongue of flame with two smaller ones, and a hot core.
			canvas.draw_colored_polygon(_teardrop(center + Vector2(-radius * 0.38, radius * 0.25), radius * 0.32, radius * 0.95, -0.45), color.darkened(0.15))
			canvas.draw_colored_polygon(_teardrop(center + Vector2(radius * 0.38, radius * 0.25), radius * 0.32, radius * 0.95, 0.45), color.darkened(0.15))
			canvas.draw_colored_polygon(_teardrop(center + Vector2(0, radius * 0.3), radius * 0.45, radius * 1.65, 0.0), color)
			canvas.draw_colored_polygon(_teardrop(center + Vector2(0, radius * 0.42), radius * 0.22, radius * 0.75, 0.0), color.lightened(0.6))
		&"water":
			var drop := PackedVector2Array()
			for index in range(21):
				var angle := lerpf(-PI * 0.15, PI * 1.15, float(index) / 20.0)
				drop.append(center + Vector2(cos(angle), sin(angle)) * radius * 0.55 + Vector2(0, radius * 0.25))
			drop.append(center + Vector2(0, -radius * 0.9))
			canvas.draw_colored_polygon(drop, color)
			canvas.draw_arc(center + Vector2(radius * 0.05, radius * 0.3), radius * 0.3, PI * 0.1, PI * 0.75, 10, color.lightened(0.6), radius * 0.09, true)
		&"lightning":
			var bolt := PackedVector2Array([center + Vector2(radius * 0.15, -radius * 0.95), center + Vector2(-radius * 0.5, radius * 0.08),
				center + Vector2(-radius * 0.05, radius * 0.08), center + Vector2(-radius * 0.25, radius * 0.95),
				center + Vector2(radius * 0.55, -radius * 0.15), center + Vector2(radius * 0.08, -radius * 0.15), center + Vector2(radius * 0.35, -radius * 0.95)])
			canvas.draw_colored_polygon(bolt, color)
			canvas.draw_polyline(PackedVector2Array([bolt[0], bolt[1], bolt[2], bolt[3]]), color.lightened(0.6), radius * 0.06, true)
		&"earth":
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(-radius * 0.85, radius * 0.6), center + Vector2(-radius * 0.25, -radius * 0.55),
				center + Vector2(0.0, -radius * 0.2), center + Vector2(radius * 0.3, -radius * 0.8),
				center + Vector2(radius * 0.85, radius * 0.6)]), color)
			canvas.draw_colored_polygon(PackedVector2Array([
				center + Vector2(radius * 0.3, -radius * 0.8), center + Vector2(radius * 0.47, -radius * 0.45),
				center + Vector2(radius * 0.18, -radius * 0.5)]), color.lightened(0.5))
		&"steel":
			# A greatsword point-down over a magnet arc.
			canvas.draw_arc(center + Vector2(0, radius * 0.25), radius * 0.62, PI * 0.05, PI * 0.95, 16, Color(color, 0.55), radius * 0.14, true)
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-radius * 0.14, -radius * 0.55), center + Vector2(radius * 0.14, -radius * 0.55),
				center + Vector2(radius * 0.11, radius * 0.6), center + Vector2(0, radius * 0.95), center + Vector2(-radius * 0.11, radius * 0.6)]), color)
			canvas.draw_line(center + Vector2(0, -radius * 0.5), center + Vector2(0, radius * 0.75), color.lightened(0.6), radius * 0.05, true)
			canvas.draw_rect(Rect2(center + Vector2(-radius * 0.45, -radius * 0.62), Vector2(radius * 0.9, radius * 0.14)), color.darkened(0.2))
			canvas.draw_rect(Rect2(center + Vector2(-radius * 0.06, -radius * 0.95), Vector2(radius * 0.12, radius * 0.34)), color.darkened(0.45))
		&"shadow":
			# An eclipse: a dark disc sliding over a bright crescent, with a faint corona.
			canvas.draw_circle(center, radius * 0.78, Color(color, 0.25))
			canvas.draw_circle(center, radius * 0.62, color.lightened(0.35))
			canvas.draw_circle(center + Vector2(radius * 0.2, -radius * 0.12), radius * 0.58, Color(0.04, 0.02, 0.07))
		_:
			for index in range(3):
				var r := radius * (0.85 - index * 0.25)
				var start := PI * (0.9 + index * 0.35)
				canvas.draw_arc(center + Vector2(index * radius * 0.06, 0), r, start, start + PI * 1.25, 18, color, radius * 0.12, true)

## A drop shape: round bottom at `base`, a point `height` above it, leaning by `lean` radians.
static func _teardrop(base: Vector2, width: float, height: float, lean: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for index in range(17):
		var angle := lerpf(0.0, PI, float(index) / 16.0)
		points.append(Vector2(cos(angle) * width, sin(angle) * width))
	for index in range(1, 9):
		var t := float(index) / 9.0
		points.append(Vector2(-width * (1.0 - t) * (1.0 - t * 0.3), -height * t))
	points.append(Vector2(0, -height))
	for index in range(8, 0, -1):
		var t := float(index) / 9.0
		points.append(Vector2(width * (1.0 - t) * (1.0 - t * 0.3), -height * t))
	var rotated := PackedVector2Array()
	for point in points:
		rotated.append(base + point.rotated(lean))
	return rotated

## Picks a glyph for an ability from what it does (its definition type).
static var _icons: Dictionary = {}

## The painted icon for an ability (assets/ui/icons/<element>/<resource name>.png), or null if it has none.
static func icon_for(ability: AbilityDefinition) -> Texture2D:
	if ability == null or ability.resource_path.is_empty():
		return null
	var key := ability.resource_path.get_file().get_basename()
	if not _icons.has(key):
		var path := "res://assets/ui/icons/%s/%s.png" % [key.get_slice("_", 0), key]
		_icons[key] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _icons[key]

static func glyph_for(ability: AbilityDefinition) -> StringName:
	if ability == null:
		return &"none"
	if ability is UltimateDefinition or ability.ability_id == AbilityController.ULTIMATE_ID:
		return &"ultimate"
	if ability is FlameStreamDefinition:
		return &"stream"
	if ability is FlameSpinDefinition:
		return &"swirl"
	if ability is SinkholeDefinition:
		return &"sinkhole"
	if ability is LightningDefinition and ability.executor_scene != null:
		var exe := ability.executor_scene.resource_path.get_file()
		if exe.begins_with("rail"):
			return &"rail"
		if exe.begins_with("chain"):
			return &"chain"
		if exe.begins_with("blink"):
			return &"blink"
		if exe.begins_with("ball"):
			return &"ball"
		if exe.begins_with("counter"):
			return &"counter"
		return &"power"
	if ability is SteelDefinition and ability.executor_scene != null:
		const STEEL_GLYPHS: Dictionary = {"shrapnel": &"burst", "wrecking": &"roller", "razor": &"swirl", "anvil": &"rock",
			"tether": &"chain", "sword": &"dash", "forge": &"ultimate"}
		var steel_exe := ability.executor_scene.resource_path.get_file()
		for prefix in STEEL_GLYPHS:
			if steel_exe.begins_with(prefix):
				return STEEL_GLYPHS[prefix]
	if ability is ChargeShotDefinition:
		return &"charge"
	if ability is GuardDefinition:
		return &"rock" if (ability as GuardDefinition).look == GuardDefinition.Look.BOULDER else &"shield"
	if ability is VacuumDefinition:
		return &"vacuum"
	if ability is DashStrikeDefinition:
		return &"dash"
	if ability is AreaBurstDefinition:
		return &"launch" if (ability as AreaBurstDefinition).leap_up > 0.0 else &"burst"
	if ability is LaunchDefinition:
		return &"launch"
	if ability is StoneWallDefinition:
		return &"wall"
	if ability is BarrierDefinition:
		return &"shield"
	if ability is HealDefinition:
		return &"heal"
	if ability is LashDefinition:
		return &"lash"
	if ability is CycloneDefinition:
		return &"swirl"
	if ability is RollerDefinition:
		return &"roller"
	if ability is GaleBurstDefinition:
		return &"gust"
	if ability is RockThrowDefinition or ability is EarthAttackDefinition:
		return &"rock"
	if ability.freeze_seconds > 0.0:
		return &"frost"
	return &"orb"

static func draw_glyph(canvas: CanvasItem, glyph: StringName, center: Vector2, radius: float, color: Color) -> void:
	var light := color.lightened(0.5)
	var width := maxf(radius * 0.13, 2.0)
	match glyph:
		&"orb":
			canvas.draw_circle(center + Vector2(radius * 0.25, -radius * 0.2), radius * 0.38, color)
			canvas.draw_circle(center + Vector2(radius * 0.32, -radius * 0.27), radius * 0.16, light)
			for index in range(3):
				var offset := Vector2(-radius * (0.2 + index * 0.25), radius * (0.15 + index * 0.2))
				canvas.draw_circle(center + offset, radius * (0.16 - index * 0.04), Color(color, 0.8 - index * 0.2))
		&"frost":
			for index in range(3):
				var direction := Vector2.from_angle(PI / 3.0 * index) * radius * 0.75
				canvas.draw_line(center - direction, center + direction, light, width, true)
			canvas.draw_circle(center, radius * 0.18, color)
		&"stream":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-radius * 0.8, 0), center + Vector2(radius * 0.8, -radius * 0.55),
				center + Vector2(radius * 0.95, 0), center + Vector2(radius * 0.8, radius * 0.55)]), color)
			canvas.draw_circle(center + Vector2(-radius * 0.55, 0), radius * 0.2, light)
		&"dash":
			for index in range(3):
				var x := -radius * 0.6 + index * radius * 0.45
				canvas.draw_polyline(PackedVector2Array([center + Vector2(x, -radius * 0.5), center + Vector2(x + radius * 0.35, 0), center + Vector2(x, radius * 0.5)]),
					Color(color, 0.5 + index * 0.25), width * 1.3, true)
		&"burst":
			for index in range(8):
				var direction := Vector2.from_angle(TAU * index / 8.0)
				canvas.draw_line(center + direction * radius * 0.35, center + direction * radius * 0.85, color, width, true)
			canvas.draw_circle(center, radius * 0.25, light)
		&"launch":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(0, -radius * 0.85), center + Vector2(radius * 0.55, -radius * 0.1),
				center + Vector2(radius * 0.2, -radius * 0.1), center + Vector2(radius * 0.2, radius * 0.75),
				center + Vector2(-radius * 0.2, radius * 0.75), center + Vector2(-radius * 0.2, -radius * 0.1), center + Vector2(-radius * 0.55, -radius * 0.1)]), color)
		&"wall":
			for row in range(3):
				for column in range(2 + row % 2):
					var x := -radius * 0.75 + column * radius * 0.55 + (radius * 0.27 if row % 2 == 0 else 0.0)
					var y := -radius * 0.6 + row * radius * 0.42
					canvas.draw_rect(Rect2(center + Vector2(x, y), Vector2(radius * 0.48, radius * 0.34)), color if (row + column) % 2 == 0 else color.darkened(0.2))
		&"shield":
			var shield := PackedVector2Array()
			for index in range(13):
				var angle := lerpf(PI * 1.1, PI * 1.9, float(index) / 12.0)
				shield.append(center + Vector2(cos(angle), sin(angle)) * radius * 0.8 + Vector2(0, radius * 0.2))
			shield.append(center + Vector2(0, radius * 0.85))
			canvas.draw_colored_polygon(shield, color)
			canvas.draw_line(center + Vector2(0, -radius * 0.45), center + Vector2(0, radius * 0.6), light, width, true)
		&"heal":
			canvas.draw_rect(Rect2(center - Vector2(radius * 0.18, radius * 0.7), Vector2(radius * 0.36, radius * 1.4)), color)
			canvas.draw_rect(Rect2(center - Vector2(radius * 0.7, radius * 0.18), Vector2(radius * 1.4, radius * 0.36)), color)
		&"lash":
			var points := PackedVector2Array()
			for index in range(16):
				var t := float(index) / 15.0
				points.append(center + Vector2(lerpf(-radius * 0.8, radius * 0.8, t), sin(t * TAU * 1.2) * radius * 0.4))
			canvas.draw_polyline(points, color, width * 1.4, true)
			canvas.draw_circle(points[points.size() - 1], radius * 0.18, light)
		&"swirl":
			draw_emblem(canvas, &"air", center, radius, color)
		&"roller":
			canvas.draw_circle(center, radius * 0.62, color)
			canvas.draw_arc(center, radius * 0.62, 0.0, TAU, 24, color.darkened(0.3), width * 0.7, true)
			for index in range(3):
				canvas.draw_line(center + Vector2(-radius * (0.75 + index * 0.1), -radius * 0.3 + index * radius * 0.3), center + Vector2(-radius * 0.95 - index * 0.1, -radius * 0.3 + index * radius * 0.3), light, width * 0.7, true)
		&"gust":
			for index in range(3):
				var y := -radius * 0.45 + index * radius * 0.45
				canvas.draw_line(center + Vector2(-radius * 0.8, y), center + Vector2(radius * (0.35 - index * 0.1), y), color, width, true)
				canvas.draw_arc(center + Vector2(radius * (0.35 - index * 0.1), y - radius * 0.18), radius * 0.18, PI * 0.5, PI * 2.0, 10, color, width, true)
		&"rock":
			canvas.draw_colored_polygon(PackedVector2Array([center + Vector2(-radius * 0.65, radius * 0.2), center + Vector2(-radius * 0.3, -radius * 0.55),
				center + Vector2(radius * 0.45, -radius * 0.6), center + Vector2(radius * 0.75, radius * 0.05), center + Vector2(radius * 0.3, radius * 0.65),
				center + Vector2(-radius * 0.4, radius * 0.6)]), color)
			canvas.draw_line(center + Vector2(-radius * 0.1, -radius * 0.3), center + Vector2(radius * 0.15, radius * 0.25), color.darkened(0.35), width * 0.7, true)
		&"sinkhole":
			for index in range(3):
				var r := radius * (0.85 - index * 0.25)
				canvas.draw_arc(center, r, PI * (0.2 + index * 0.4), PI * (1.6 + index * 0.4), 16, Color(color, 1.0 - index * 0.2), width, true)
			canvas.draw_circle(center, radius * 0.14, light)
		&"rail":
			canvas.draw_line(center + Vector2(-radius * 0.85, radius * 0.1), center + Vector2(radius * 0.9, -radius * 0.1), color, width * 1.6, true)
			canvas.draw_line(center + Vector2(-radius * 0.85, radius * 0.1), center + Vector2(radius * 0.9, -radius * 0.1), light, width * 0.6, true)
			canvas.draw_circle(center + Vector2(-radius * 0.8, radius * 0.1), radius * 0.2, light)
		&"chain":
			var pts := PackedVector2Array([center + Vector2(-radius * 0.85, -radius * 0.5), center + Vector2(-radius * 0.2, radius * 0.1),
				center + Vector2(-radius * 0.35, -radius * 0.25), center + Vector2(radius * 0.35, radius * 0.45), center + Vector2(radius * 0.2, radius * 0.05), center + Vector2(radius * 0.85, radius * 0.6)])
			canvas.draw_polyline(pts, color, width * 1.2, true)
			for index in [0, 3, 5]:
				canvas.draw_circle(pts[index], radius * 0.14, light)
		&"blink":
			canvas.draw_arc(center + Vector2(-radius * 0.35, 0), radius * 0.35, 0.0, TAU, 16, Color(color, 0.45), width * 0.8, true)
			canvas.draw_circle(center + Vector2(radius * 0.4, 0), radius * 0.35, color)
			for index in range(3):
				canvas.draw_line(center + Vector2(-radius * 0.1 + index * 0.0, -radius * 0.3 + index * radius * 0.3), center + Vector2(radius * 0.05, -radius * 0.3 + index * radius * 0.3), light, width * 0.6, true)
		&"ball":
			canvas.draw_circle(center, radius * 0.4, color)
			canvas.draw_circle(center, radius * 0.2, light)
			for index in range(5):
				var direction := Vector2.from_angle(TAU * index / 5.0 + 0.3)
				var mid := center + direction * radius * 0.65 + direction.orthogonal() * radius * 0.12
				canvas.draw_polyline(PackedVector2Array([center + direction * radius * 0.42, mid, center + direction * radius * 0.9]), color, width * 0.6, true)
		&"counter":
			var shield := PackedVector2Array()
			for index in range(13):
				var angle := lerpf(PI * 1.1, PI * 1.9, float(index) / 12.0)
				shield.append(center + Vector2(cos(angle), sin(angle)) * radius * 0.85 + Vector2(0, radius * 0.2))
			shield.append(center + Vector2(0, radius * 0.9))
			canvas.draw_polyline(shield + PackedVector2Array([shield[0]]), color, width, true)
			draw_emblem(canvas, &"lightning", center + Vector2(0, radius * 0.05), radius * 0.5, light)
		&"power":
			draw_emblem(canvas, &"lightning", center, radius * 0.8, color)
			canvas.draw_arc(center, radius * 0.9, 0.0, TAU, 24, Color(light, 0.7), width * 0.6, true)
		&"charge":
			canvas.draw_circle(center, radius * 0.45, color)
			canvas.draw_circle(center, radius * 0.22, light)
			for index in range(6):
				var direction := Vector2.from_angle(TAU * index / 6.0)
				canvas.draw_line(center + direction * radius * 0.6, center + direction * radius * 0.85, color, width * 0.8, true)
		&"vacuum":
			for index in range(3):
				canvas.draw_arc(center, radius * (0.85 - index * 0.22), PI * index * 0.5, PI * index * 0.5 + PI * 1.4, 18, Color(color, 1.0 - index * 0.2), width * 0.8, true)
			canvas.draw_circle(center, radius * 0.16, Color(0.1, 0.12, 0.18))
			canvas.draw_arc(center, radius * 0.16, 0.0, TAU, 12, light, width * 0.5, true)
		&"ultimate":
			var star := PackedVector2Array()
			for index in range(10):
				var r := radius * (0.85 if index % 2 == 0 else 0.38)
				star.append(center + Vector2.from_angle(-PI * 0.5 + PI * index / 5.0) * r)
			canvas.draw_colored_polygon(star, color)
		_:
			canvas.draw_circle(center, radius * 0.3, color)
