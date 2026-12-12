class_name FlipbookFx
extends Node3D
## Plays one of the PhotoCraft ability flipbooks (tools/generate_<element>_effects_photocraft.py,
## assets/vfx/<element>/abilities/<name>/): four white 4x4 layers (glow, rim, mid, core) stacked back
## to front and tinted here with the element's Vfx.ELEMENT_TINTS. One-shots free themselves; loops run until stop() or `life` runs out.
## Frames advance on game time, so knockout slow motion slows them like the hit flipbook.

enum Facing { CAMERA, UPRIGHT, GROUND, BEAM }

const SHEET: String = "res://assets/vfx/%s/abilities/%s/%s_%s_%s.png"
const LAYERS: Array[String] = ["glow", "rim", "mid", "core"]
## Storm cloud: soft dark haze, shadowed underside, grey body, pale tops and the lightning inside.
const CLOUD_TINTS: Array[Color] = [Color(0.16, 0.16, 0.26, 0.6), Color(0.11, 0.11, 0.17), Color(0.25, 0.26, 0.36), Color(0.82, 0.85, 1.0)]
## name -> [seconds per pass, loops, facing, draws over what it's on, ground row in px below the cell
## centre, element (default lightning), tint set (default the element's; see TINT_SETS)]. Timings match assets/vfx/<element>/abilities/effects.json
## (what the owner approved in the previews).
const EFFECTS: Dictionary = {
	&"zap_arc": [0.2, false, Facing.BEAM, false, 0.0],
	&"spark_bolt": [0.25, true, Facing.CAMERA, false, 0.0],
	&"jump_zap": [0.35, false, Facing.UPRIGHT, false, -40.0],
	&"spark_snap": [0.3, false, Facing.CAMERA, true, 0.0],
	&"finisher_slash": [0.45, false, Facing.CAMERA, true, 0.0],
	&"ball_orb": [0.6, true, Facing.CAMERA, false, 0.0],
	&"ball_detonate": [0.6, false, Facing.CAMERA, false, 0.0],
	&"blink_strike": [0.4, false, Facing.UPRIGHT, false, 78.0],
	&"blink_arrive": [0.35, false, Facing.CAMERA, false, 0.0],
	&"afterimage_crackle": [0.5, true, Facing.UPRIGHT, false, 0.0],
	&"thunderclap_ground": [0.5, false, Facing.GROUND, false, 0.0],
	&"counter_guard": [0.4, true, Facing.CAMERA, false, 0.0],
	&"counter_cross": [0.4, false, Facing.CAMERA, true, 0.0],
	&"overcharge_sparks": [0.5, true, Facing.UPRIGHT, false, 0.0],
	&"rail_charge": [0.5, true, Facing.CAMERA, false, 0.0],
	&"rail_beam": [0.25, true, Facing.BEAM, false, 0.0],
	&"rail_muzzle": [0.25, false, Facing.BEAM, false, 0.0],
	&"storm_cloud": [1.0, true, Facing.CAMERA, false, 0.0],
	&"storm_strike": [0.45, false, Facing.UPRIGHT, false, 88.0],
	&"storm_marker": [0.8, true, Facing.GROUND, false, 0.0],
	&"static_discharge": [0.6, false, Facing.UPRIGHT, true, 0.0],
	&"fire_jab": [0.3, false, Facing.CAMERA, true, 0.0, &"fire"],
	&"fire_finisher": [0.45, false, Facing.CAMERA, true, 0.0, &"fire"],
	&"breath_stream": [0.3, true, Facing.BEAM, false, 0.0, &"fire"],
	&"heat_vent_ring": [0.5, false, Facing.GROUND, false, 0.0, &"fire"],
	&"flame_patch": [0.6, true, Facing.UPRIGHT, false, 78.0, &"fire"],
	&"inferno_vortex": [0.5, true, Facing.UPRIGHT, false, 90.0, &"fire"],
	&"fireball": [0.3, true, Facing.CAMERA, false, 0.0, &"fire"],
	&"fire_explosion": [0.6, false, Facing.CAMERA, false, 0.0, &"fire"],
	&"sun_orb": [0.8, true, Facing.CAMERA, false, 0.0, &"fire"],
	&"flame_jump": [0.35, false, Facing.UPRIGHT, false, -44.0, &"fire"],
	&"splash_hit": [0.35, false, Facing.CAMERA, true, 0.0, &"water"],
	&"whip_spray": [0.3, false, Facing.CAMERA, false, 0.0, &"water"],
	&"tidal_crash": [0.5, false, Facing.CAMERA, true, 0.0, &"water"],
	&"geyser_column": [0.9, false, Facing.UPRIGHT, false, 92.0, &"water"],
	&"geyser_bubbles": [0.6, true, Facing.GROUND, false, 0.0, &"water"],
	&"heal_swirl": [0.8, true, Facing.UPRIGHT, false, 0.0, &"water"],
	&"surf_wake": [0.4, true, Facing.UPRIGHT, false, 84.0, &"water"],
	&"wave_crest": [0.6, true, Facing.UPRIGHT, false, 0.0, &"water"],
	&"wet_drips": [0.6, true, Facing.UPRIGHT, false, 92.0, &"water"],
	&"water_jump": [0.35, false, Facing.UPRIGHT, false, -44.0, &"water"],
	&"frost_bolt": [0.3, true, Facing.BEAM, false, 0.0, &"water", &"ice"],
	&"ice_burst": [0.5, false, Facing.CAMERA, false, 0.0, &"water", &"ice"],
	&"icicle_frost": [0.5, true, Facing.CAMERA, false, 0.0, &"water", &"ice"],
	&"frost_crust": [0.8, true, Facing.UPRIGHT, false, 92.0, &"water", &"ice"],
}
## Tint sets an effect can ask for instead of its element's (glow, rim, mid, core).
const TINT_SETS: Dictionary = {
	&"ice": [Color(0.6, 0.85, 1.0, 0.5), Color(0.3, 0.55, 0.82), Color(0.74, 0.91, 1.0), Color(1.0, 1.0, 1.0)],
}
static var _textures: Dictionary = {}
## How many times each effect has started (read by lightning_test).
static var play_counts: Dictionary = {}

var effect: StringName
## Loops only: seconds before it stops by itself (negative = until stop()).
var life: float = -1.0
var _seconds: float = 0.5
var _loop: bool = false
var _time: float = 0.0
var _sprites: Array[Sprite3D] = []
var _stopping: bool = false

## Plays `name` at `position`, `size` metres across (for BEAM: `position` is the beam's middle,
## `size` its width and `direction`'s length its length). Ground-anchored upright effects (blink_strike, storm_strike)
## stand on `position`. With `parent` the effect follows it (position is then local).
static func play(name: StringName, position: Vector3, size: float, parent: Node3D = null,
		direction: Vector3 = Vector3.ZERO, seconds: float = -1.0) -> FlipbookFx:
	if not EFFECTS.has(name):
		return null
	var host: Node = parent if parent != null else Vfx.scene_root()
	if host == null:
		return null
	var textures := _load(name)
	if textures.is_empty():
		return null
	play_counts[name] = int(play_counts.get(name, 0)) + 1
	var fx := FlipbookFx.new()
	fx.name = "Flipbook_%s" % name
	fx.effect = name
	var spec: Array = EFFECTS[name]
	fx._seconds = seconds if seconds > 0.0 else spec[0]
	fx._loop = spec[1]
	var tints: Array = CLOUD_TINTS if name == &"storm_cloud" else Vfx.ELEMENT_TINTS[element_of(name)]
	if spec.size() > 6:
		tints = TINT_SETS[spec[6]]
	fx._build(textures, spec[2], spec[3], size, direction, tints)
	host.add_child(fx)
	var lift := Vector3.UP * (float(spec[4]) / 256.0 * size)
	if parent != null:
		fx.position = position + lift
	else:
		fx.global_position = position + lift
	if spec[2] == Facing.BEAM:
		fx._orient(direction)
	return fx

## Re-aims a BEAM effect: its middle at `middle`, stretched along `direction` (length = its length).
func set_beam(middle: Vector3, direction: Vector3) -> void:
	global_position = middle
	_orient(direction)
	var length := maxf(direction.length(), 0.1)
	for sprite in _sprites:
		sprite.scale.x = length * (1.1 if sprite.render_priority == 0 else 1.0)

## Turns a BEAM effect to lie along `direction` without moving it (drawn projectiles follow their flight).
func point_along(direction: Vector3) -> void:
	_orient(direction)

func _orient(direction: Vector3) -> void:
	if direction.length() <= 0.001:
		return
	var forward := direction.normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var side := forward.cross(up).normalized()
	global_basis = Basis(forward, side.cross(forward).normalized(), side)

## Ends a loop with a quick fade (one-shots end on their own).
func stop() -> void:
	if _stopping or not is_inside_tree():
		return
	_stopping = true
	var tween := create_tween()
	for sprite in _sprites:
		tween.parallel().tween_property(sprite, "modulate:a", 0.0, 0.12)
	tween.tween_callback(queue_free)

func _process(delta: float) -> void:
	# Cap the step so a hitch (e.g. the first load of a sheet) can't skip the impact frames.
	_time += minf(delta, 1.0 / 30.0)
	var frame := int(_time / _seconds * 16.0)
	if _loop:
		frame %= 16
		if life >= 0.0 and _time >= life:
			stop()
	elif frame >= 16:
		queue_free()
		return
	for sprite in _sprites:
		sprite.frame = clampi(frame, 0, 15)

func _build(textures: Array, facing: Facing, on_top: bool, size: float, direction: Vector3, tints: Array) -> void:
	# A beam is two crossed planes along its length so it reads from any side.
	var planes: Array[Vector3] = [Vector3.ZERO]
	if facing == Facing.BEAM:
		planes.append(Vector3(PI / 2.0, 0.0, 0.0))
	for plane in planes:
		for index in range(LAYERS.size()):
			var sprite := Sprite3D.new()
			sprite.texture = textures[index]
			sprite.hframes = 4
			sprite.vframes = 4
			sprite.shaded = false
			sprite.double_sided = true
			sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
			sprite.no_depth_test = on_top
			sprite.modulate = tints[index]
			sprite.render_priority = index      # glow behind, core in front
			sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var glow_scale := 1.1 if index == 0 else 1.0
			match facing:
				Facing.CAMERA:
					sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					sprite.pixel_size = size / 256.0 * glow_scale
				Facing.UPRIGHT:
					sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
					sprite.pixel_size = size / 256.0 * glow_scale
				Facing.GROUND:
					sprite.axis = Vector3.AXIS_Y
					sprite.pixel_size = size / 256.0 * glow_scale
					sprite.position.y = 0.04 + index * 0.005
				Facing.BEAM:
					# The sheet's x runs along the beam: 1 px = length/256 along it, width/256 across.
					var length := maxf(direction.length(), 0.1)
					sprite.pixel_size = 1.0 / 256.0
					sprite.scale = Vector3(length, size, 1.0) * glow_scale
					sprite.rotation = plane
			add_child(sprite)
			_sprites.append(sprite)

## The element whose folder and tints an effect uses.
static func element_of(name: StringName) -> StringName:
	var spec: Array = EFFECTS[name]
	return spec[5] if spec.size() > 5 else &"lightning"

static func _load(name: StringName) -> Array:
	if _textures.has(name):
		return _textures[name]
	var textures: Array = []
	for layer in LAYERS:
		var element := element_of(name)
		var path := SHEET % [element, name, element, name, layer]
		if not ResourceLoader.exists(path):
			return []
		textures.append(load(path))
	_textures[name] = textures
	return textures
