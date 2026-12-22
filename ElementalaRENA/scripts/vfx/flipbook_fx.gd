class_name FlipbookFx
extends Node3D
## Plays one of the kit's named effects (splash_hit, thunderclap_ground, zap_arc...). Each is a
## painted recipe (resources/vfx/, tools/vfx/recipes_elements.gd); this node only places, sizes and
## times it. One-shots free themselves; loops run until stop() or `life` runs out.

## name -> [recipe, what `size` means: 1.0 = the effect is `size` metres across, 0.5 = `size` is
## the diameter of a recipe authored by radius, beam (stretched along a direction)].
const EFFECTS: Dictionary = {
	&"zap_arc": ["lightning/zap_arc", 1.0, true],
	&"spark_bolt": ["lightning/spark_bolt", 1.0, false],
	&"jump_zap": ["lightning/jump_zap", 1.0, false],
	&"spark_snap": ["lightning/spark_snap", 1.0, false],
	&"ball_orb": ["lightning/ball_orb", 1.0, false],
	&"ball_detonate": ["lightning/ball_detonate", 1.0, false],
	&"blink_strike": ["lightning/blink_strike", 1.0, false],
	&"blink_arrive": ["lightning/blink_arrive", 1.0, false],
	&"afterimage_crackle": ["lightning/afterimage_crackle", 1.0, false],
	&"thunderclap_ground": ["lightning/thunderclap_ground", 0.5, false],
	&"counter_guard": ["lightning/counter_guard", 1.0, false],
	&"finisher_slash": ["lightning/counter_cross", 1.0, false],
	&"counter_cross": ["lightning/counter_cross", 1.0, false],
	&"overcharge_sparks": ["lightning/overcharge_sparks", 1.0, false],
	&"rail_charge": ["lightning/rail_charge", 1.0, false],
	&"rail_beam": ["lightning/rail_beam", 1.0, true],
	&"rail_muzzle": ["lightning/rail_muzzle", 1.0, false],
	&"storm_cloud": ["lightning/storm_cloud", 1.0, false],
	&"storm_strike": ["lightning/storm_strike", 1.0, false],
	&"storm_marker": ["lightning/storm_marker", 0.5, false],
	&"static_discharge": ["lightning/static_discharge", 1.0, false],
	&"flame_jump": ["fire/flame_jump", 1.0, false],
	&"splash_hit": ["water/splash_hit", 1.0, false],
	&"whip_spray": ["water/whip_spray", 1.0, false],
	&"tidal_crash": ["water/tidal_crash", 1.0, false],
	&"geyser_column": ["water/geyser_column", 0.5, false],
	&"geyser_bubbles": ["water/geyser_bubbles", 0.5, false],
	&"heal_swirl": ["water/heal_swirl", 1.0, false],
	&"surf_wake": ["water/surf_wake", 1.0, false],
	&"wet_drips": ["water/wet_drips", 1.0, false],
	&"water_jump": ["water/water_jump", 1.0, false],
	&"frost_bolt": ["water/frost_bolt", 1.0, true],
	&"ice_burst": ["water/ice_burst", 1.0, false],
	&"icicle_frost": ["water/icicle_frost", 1.0, false],
	&"frost_crust": ["water/frost_crust", 1.0, false],
}
## How many times each effect has started (tests).
static var play_counts: Dictionary = {}

var effect: StringName
## Loops only: seconds before it stops by itself (negative = until stop()).
var life: float = -1.0
var _player: VfxPlayer
var _loop: bool = false
var _seconds: float = 0.5
var _time: float = 0.0
var _width: float = 1.0
var _stopping: bool = false

## Plays `name` at `position`, `size` metres across (for beams: `position` is the middle, `size` the
## width and `direction`'s length the length). Ground-standing effects stand on `position`. With
## `parent` the effect follows it (position is then local). `seconds` replays it faster or slower.
static func play(name: StringName, position: Vector3, size: float, parent: Node3D = null,
		direction: Vector3 = Vector3.ZERO, seconds: float = -1.0) -> FlipbookFx:
	if not EFFECTS.has(name):
		return null
	var host: Node = parent if parent != null else Vfx.scene_root()
	var spec: Array = EFFECTS[name]
	var recipe := VfxSpawner.load_recipe(spec[0])
	if host == null or recipe == null:
		return null
	play_counts[name] = int(play_counts.get(name, 0)) + 1
	var fx := FlipbookFx.new()
	fx.name = "Flipbook_%s" % name
	fx.effect = name
	fx._loop = recipe.loop
	fx._seconds = seconds if seconds > 0.0 else recipe.duration()
	fx._width = size * float(spec[1])
	host.add_child(fx)
	if parent != null:
		fx.position = position
	else:
		fx.global_position = position
	var drawn := fx._width
	if spec[2]:
		fx._orient(direction, direction.length())
		drawn = 1.0
	if parent == null and not recipe.loop:
		# Left to the pool; this node only marks how long it lasts.
		fx._player = VfxSpawner.play(recipe, fx.global_transform, drawn)
	else:
		fx._player = VfxSpawner.play(recipe, Transform3D.IDENTITY, drawn, fx)
	if fx._player != null and not recipe.loop:
		fx._player.speed = recipe.duration() / maxf(fx._seconds, 0.01)
	return fx

## Re-aims a beam: its middle at `middle`, stretched along `direction` (length = its length).
func set_beam(middle: Vector3, direction: Vector3) -> void:
	global_position = middle
	_orient(direction, direction.length())
	if is_instance_valid(_player) and _player.get_parent() != self:
		_player.global_transform = global_transform

## Turns a beam to lie along `direction` without moving it (drawn projectiles follow their flight).
func point_along(direction: Vector3) -> void:
	_orient(direction, global_basis.get_scale().z)

## Beams run along local -Z, scaled (width, width, length).
func _orient(direction: Vector3, length: float) -> void:
	if direction.length() <= 0.001:
		return
	var forward := direction.normalized()
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	global_basis = Basis.looking_at(forward, up) * Basis.from_scale(Vector3(_width, _width, maxf(length, 0.1)))

## Ends a loop with a quick fade (one-shots end on their own).
func stop() -> void:
	if _stopping or not is_inside_tree():
		return
	_stopping = true
	if is_instance_valid(_player):
		_player.stop(0.12)
	get_tree().create_timer(0.15).timeout.connect(queue_free)

func _process(delta: float) -> void:
	_time += delta
	if _loop:
		if life >= 0.0 and _time >= life:
			stop()
	elif _time >= _seconds:
		queue_free()

## The element an effect belongs to.
static func element_of(name: StringName) -> StringName:
	return StringName(String((EFFECTS[name] as Array)[0]).get_slice("/", 0))
