class_name EdgeMarkers
extends Control
## What happens off screen: a brush flick towards each ally you can't see, with name and distance,
## and ink bleeding in from the edge where an enemy you can't see is charging a move.
## Never gives away what is hidden: a melded Shadow, a Shadow behind Masquerade, or anyone while
## you are blinded.

const EASE_IN: float = 0.15
const EASE_OUT: float = 0.25
## Markers on one side keep at least this far apart.
const SPACING: float = 74.0
## How far a warning's ink reaches in from the edge, and up and down along it (px).
const DEPTH: float = 28.0
const REACH: float = 74.0

var _hud: MatchHud
var _match: ArenaMatch
## Warnings on screen, easing in and out: fighter -> {at, text, color, shown, live}.
var _bleeds: Dictionary = {}

func setup(hud: MatchHud, arena_match: ArenaMatch) -> void:
	_hud = hud
	_match = arena_match
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

## Enemies charging a move out of your sight: [{fighter, ability}].
func warnings() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not _player_can_be_told() or StatusEffects.is_blind(_match.player):
		return found
	for fighter in _off_screen():
		var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
		if _match.is_ally(fighter) or abilities == null or abilities.is_melded() or fighter.has_meta(&"masquerade_copies"):
			continue
		var ability := abilities.get_charging_ability()
		if ability != null:
			found.append({"fighter": fighter, "ability": ability})
	return found

## Living allies out of your sight.
func lost_allies() -> Array[Node3D]:
	var found: Array[Node3D] = []
	if _player_can_be_told():
		for fighter in _off_screen():
			if _match.is_ally(fighter):
				found.append(fighter)
	return found

## Where on the left or right edge a marker for `point` goes; Vector2.INF when it is in view.
static func edge_of(camera: Camera3D, point: Vector3, view: Vector2) -> Vector2:
	var local := camera.global_transform.affine_inverse() * point
	var y := view.y * 0.5
	if local.z < 0.0:
		var at := camera.unproject_position(point)
		if Rect2(Vector2.ZERO, view).has_point(at):
			return Vector2.INF
		y = at.y
	return Vector2(view.x if local.x >= 0.0 else 0.0, clampf(y, view.y * 0.3, view.y * 0.75))

func _player_can_be_told() -> bool:
	if _match == null or not is_instance_valid(_match.player):
		return false
	var health := HealthComponent.find_on(_match.player)
	return health == null or health.is_alive()

func _edge(fighter: Node3D) -> Vector2:
	return edge_of(get_viewport().get_camera_3d(), fighter.global_position + Vector3.UP, get_viewport_rect().size)

## Living fighters other than you that the camera doesn't show.
func _off_screen() -> Array[Node3D]:
	var found: Array[Node3D] = []
	if get_viewport().get_camera_3d() == null:
		return found
	for fighter: Variant in _match.fighters:
		if not is_instance_valid(fighter) or fighter == _match.player:
			continue
		var health := HealthComponent.find_on(fighter)
		if health != null and health.is_alive() and _edge(fighter) != Vector2.INF:
			found.append(fighter)
	return found

func _process(delta: float) -> void:
	if _match == null:
		return
	for bleed: Dictionary in _bleeds.values():
		bleed["live"] = false
	for warning in warnings():
		var fighter := warning["fighter"] as Node3D
		var shown: float = _bleeds[fighter]["shown"] if _bleeds.has(fighter) else 0.0
		_bleeds[fighter] = {"at": _edge(fighter), "color": _hud.pigment_of(fighter), "shown": shown, "live": true,
			"words": "%s, %s" % [InkPlate.name_of(fighter), (warning["ability"] as AbilityDefinition).display_name]}
	for fighter: Variant in _bleeds.keys():
		var bleed: Dictionary = _bleeds[fighter]
		bleed["shown"] = move_toward(bleed["shown"], 1.0 if bleed["live"] else 0.0, delta / (EASE_IN if bleed["live"] else EASE_OUT))
		if bleed["shown"] <= 0.0:
			_bleeds.erase(fighter)
	queue_redraw()

func _draw() -> void:
	if _match == null:
		return
	# Warnings take their place first; anything else on that side moves down.
	var taken: Array[Vector2] = []
	for bleed: Dictionary in _bleeds.values():
		_draw_bleed(_free_place(bleed["at"], taken, SPACING * 1.6), bleed)
	for ally in lost_allies():
		_draw_arrow(_free_place(_edge(ally), taken, SPACING), ally)

func _free_place(at: Vector2, taken: Array[Vector2], room: float) -> Vector2:
	for other in taken:
		if other.x == at.x and absf(other.y - at.y) < room:
			at.y = other.y + room
	taken.append(at)
	return at

func _draw_arrow(at: Vector2, ally: Node3D) -> void:
	var inward := 1.0 if at.x == 0.0 else -1.0
	var tip := at + Vector2(inward * 18.0, 0.0)
	var color := _hud.pigment_of(ally)
	InkKit.flick(self, tip + Vector2(inward * 2.0, 3.0), tip + Vector2(inward * 42.0, -22.0), 13.0, color, -3.0 * inward)
	InkKit.flick(self, tip + Vector2(inward * 2.0, -3.0), tip + Vector2(inward * 42.0, 22.0), 13.0, color, 3.0 * inward)
	var words := "%s, %d m" % [InkPlate.name_of(ally), roundi(ally.global_position.distance_to(_match.player.global_position))]
	_words(tip + Vector2(inward * 56.0, 6.0), words, inward, 1.0)

func _draw_bleed(at: Vector2, bleed: Dictionary) -> void:
	var inward := 1.0 if at.x == 0.0 else -1.0
	var shown: float = smoothstep(0.0, 1.0, bleed["shown"])
	for layer in [[3.0, Color(InkKit.PAPER, 0.5 * shown)], [0.0, Color(bleed["color"] as Color, 0.8 * shown)]]:
		var points := PackedVector2Array()
		for step in range(97):
			var t := step / 96.0 * 2.0 - 1.0
			# A soft swell with a torn, slowly creeping edge.
			var torn := 0.80 + 0.14 * sin(t * 5.3 + 1.3) + 0.06 * sin(t * 13.7 + Time.get_ticks_msec() * 0.003) + 0.022 * sin(t * 37.0 + 2.0)
			points.append(at + Vector2(inward * (DEPTH * shown * sqrt(1.0 - t * t) * torn + float(layer[0]) * shown), t * REACH))
		points.append(at + Vector2(-inward * 6.0, REACH))
		points.append(at + Vector2(-inward * 6.0, -REACH))
		draw_colored_polygon(points, layer[1])
	_words(at + Vector2(inward * (DEPTH + 14.0), 5.0), bleed["words"], inward, 0.85 * shown)

func _words(at: Vector2, words: String, inward: float, alpha: float) -> void:
	InkKit.text(self, Vector2(at.x if inward > 0.0 else at.x - 300.0, at.y), words, 15, false, 300.0,
		HORIZONTAL_ALIGNMENT_LEFT if inward > 0.0 else HORIZONTAL_ALIGNMENT_RIGHT, Color(InkKit.INK, alpha))
