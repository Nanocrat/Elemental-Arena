class_name ElementFx
extends RefCounted
## The shared element effect tiers every ability goes through, so all seven elements read the same
## way: CAST (a flare at the caster when an ability starts), WIND-UP (a glow on the casting hand
## until a slow move lands, so the target can see it coming), IMPACT (HitFx, played by
## DamageService on hits), MARK (a ground mark left by heavy hits, fading out) and the ULTIMATE
## moment (a colour wash, camera punch and a big cast). Abilities keep their own bespoke visuals
## on top; these tiers only make sure nothing is missing. Nothing here changes time (no hitstop).

## Each element's colour for flares and glows (bright) and for ground marks (the decal tint).
const FLARE_COLORS: Dictionary = {
	&"fire": Color(1.0, 0.5, 0.15), &"water": Color(0.35, 0.75, 1.0), &"earth": Color(0.8, 0.62, 0.38),
	&"air": Color(0.85, 0.97, 1.0), &"lightning": Color(0.62, 0.6, 1.0), &"shadow": Color(0.62, 0.3, 0.95),
	&"steel": Color(0.62, 0.8, 1.0)}
const MARK_COLORS: Dictionary = {
	&"fire": Color(1.0, 1.0, 1.0, 0.92), &"water": Color(0.45, 0.72, 0.95, 0.6), &"earth": Color(0.2, 0.14, 0.09, 0.85),
	&"air": Color(0.92, 0.97, 1.0, 0.55), &"lightning": Color(0.12, 0.1, 0.2, 0.85), &"shadow": Color(0.16, 0.05, 0.26, 0.85),
	&"steel": Color(0.14, 0.16, 0.2, 0.8)}
## Marks that glow faintly (embers, charge, ink); the rest are flat stains. Fire's mark is painted
## in colour (char with ember cracks, left untinted) and glows only through its glow map.
const MARK_GLOW: Dictionary = {&"fire": 2.2, &"lightning": 0.3, &"shadow": 0.25}
const MARK_PATH: String = "res://assets/vfx/marks/%s_mark.png"
const MARK_GLOW_PATH: String = "res://assets/vfx/marks/%s_mark_glow.png"
## Hits at least this strong leave a mark.
const MARK_MIN_DAMAGE: float = 14.0
## Oldest marks go first past this many, so a long fight never piles up decals.
const MAX_MARKS: int = 24
const MARK_HOLD_SECONDS: float = 6.0
const MARK_FADE_SECONDS: float = 1.5
## Abilities whose hit lands at least this long after the press get a wind-up glow.
const WINDUP_MIN_SECONDS: float = 0.25

static var _marks: Array[Decal] = []
static var _mark_textures: Dictionary = {}

static func color_of(element_id: StringName) -> Color:
	return FLARE_COLORS.get(element_id, Color.WHITE)

## CAST tier (resources/vfx/<element>/cast.tres): energy gathers in a swirl around the hands and a
## ring snaps out at the feet. `big` plays the element's ultimate burst instead.
static func cast(element_id: StringName, user: Node3D, big: bool = false) -> void:
	if user == null or not user.is_inside_tree():
		return
	var id := "%s/%s" % [element_id, "ultimate" if big else "cast"]
	VfxSpawner.play_at(id, user.global_position, 1.0, -user.global_basis.z)

## WIND-UP tier (resources/vfx/<element>/windup.tres): a core grows on the casting hand for
## `seconds`, then fades as the move lands. The player is named WindupGlow.
static func windup(element_id: StringName, user: Node3D, seconds: float, socket: StringName = &"hand_r") -> void:
	if user == null or not user.is_inside_tree() or seconds < WINDUP_MIN_SECONDS:
		return
	var glow := VfxSpawner.play_on(VfxSpawner.load_recipe("%s/windup" % element_id), user, socket)
	if glow == null:
		return
	glow.name = "WindupGlow"
	glow.get_tree().create_timer(seconds).timeout.connect(func() -> void:
		if is_instance_valid(glow):
			glow.stop(0.12))

## MARK tier: a stain of `element_id` on whatever ground is under `position`, fading after a while.
static func mark(element_id: StringName, position: Vector3, radius: float = 1.4) -> void:
	var root := Vfx.scene_root()
	if root == null or not MARK_COLORS.has(element_id):
		return
	var texture := _mark_texture(element_id)
	if texture == null:
		return
	var color: Color = MARK_COLORS[element_id]
	var decal := GroundDecal.make(texture, Vector2.ONE * radius * 2.0, color, float(MARK_GLOW.get(element_id, 0.0)))
	decal.name = "ElementMark"
	decal.size.y = 2.4
	var glow_path := MARK_GLOW_PATH % element_id
	if ResourceLoader.exists(glow_path):
		decal.texture_emission = load(glow_path) as Texture2D
	root.add_child(decal)
	decal.global_position = position
	decal.rotation.y = randf() * TAU
	_prune_marks()
	_marks.append(decal)
	while _marks.size() > MAX_MARKS:
		var oldest: Decal = _marks.pop_front()
		oldest.queue_free()
	var tween := decal.create_tween()
	decal.modulate.a = 0.0
	tween.tween_property(decal, "modulate:a", color.a, 0.08)
	tween.tween_interval(MARK_HOLD_SECONDS)
	tween.tween_property(decal, "modulate:a", 0.0, MARK_FADE_SECONDS)
	tween.tween_callback(decal.queue_free)

## Marks currently on the ground (tests).
static func live_marks() -> int:
	_prune_marks()
	return _marks.size()

## Drops marks that have faded out or left with their scene.
static func _prune_marks() -> void:
	var kept: Array[Decal] = []
	for other: Variant in _marks:
		if is_instance_valid(other) and (other as Decal).is_inside_tree():
			kept.append(other as Decal)
	_marks = kept

## ULTIMATE moment: the big cast, plus the GameFeel colour wash and camera punch.
static func ultimate(element_id: StringName, user: Node3D) -> void:
	cast(element_id, user, true)
	var tree := Engine.get_main_loop() as SceneTree
	var feel := tree.root.get_node_or_null(^"GameFeel") if tree != null else null
	if feel != null and user != null and user.is_inside_tree():
		feel.call("ultimate_moment", user.global_position, color_of(element_id))
	Sound.play(StringName("%s_ultimate" % element_id), user.global_position if user != null else null, 2.0, 0.0)

static func _mark_texture(element_id: StringName) -> Texture2D:
	if not _mark_textures.has(element_id):
		var path := MARK_PATH % element_id
		_mark_textures[element_id] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return _mark_textures[element_id]
