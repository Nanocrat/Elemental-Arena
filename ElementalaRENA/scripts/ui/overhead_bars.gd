class_name OverheadBars
extends Control
## Free-for-all / team HUD layer: a small brush stroke of health over every other fighter's head
## (projected from 3D each frame), in the team colour, with a red brush mark above any bot that is
## currently targeting you so you can see who is coming for you in a crowd.

const BAR_SIZE: Vector2 = Vector2(82.0, 13.0)
const HEAD_HEIGHT: float = 2.25
const MAX_DISTANCE: float = 45.0
## Size of a bar at MAX_DISTANCE.
const FAR_SCALE: float = 0.7

var _match: ArenaMatch
## Fighter or shade (instance id) -> its stroke / its MatchHud.HealthTrack.
var _bars: Dictionary = {}
var _tracks: Dictionary = {}
## Where a threat mark goes this frame.
var _threats: Array[Vector2] = []
## [place, ally] of each team mark this frame.
var _marks: Array = []
## [left end, right end, fraction, broken] of each Balance stroke this frame (Duelist).
var _balances: Array = []
var _time: float = 0.0

func setup(arena_match: ArenaMatch) -> void:
	_match = arena_match
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

## How many living enemies are targeting the player right now.
func threats() -> int:
	var count := 0
	for fighter in _match.fighters:
		if fighter != _match.player and _targets_player(fighter):
			count += 1
	return count

func _targets_player(fighter: Node3D) -> bool:
	var brain := fighter.get_node_or_null("AIFighterBrain") as AIFighterBrain
	var health := HealthComponent.find_on(fighter)
	return brain != null and brain.active and brain.target == _match.player and health != null and health.is_alive() \
		and not _match.is_ally(fighter)

## A bar for the living, not over a melded Shadow (Masquerade's shades carry bars like his).
static func shows(fighter: Node3D) -> bool:
	var health := HealthComponent.find_on(fighter)
	return health != null and health.is_alive() and not fighter.get_meta(&"shadow_melded", false)

func _process(delta: float) -> void:
	_time += delta
	_threats.clear()
	_marks.clear()
	_balances.clear()
	var used: Dictionary = {}
	var camera := get_viewport().get_camera_3d()
	if camera != null and _match != null:
		for fighter in _match.fighters:
			if fighter == _match.player or not is_instance_valid(fighter):
				continue
			var id := fighter.get_instance_id()
			if not _tracks.has(id):
				_tracks[id] = MatchHud.HealthTrack.new(fighter)
			var track: MatchHud.HealthTrack = _tracks[id]
			track.step(delta)
			if not shows(fighter):
				continue
			var top := _place(camera, fighter, _match.is_ally(fighter), track.shown, track.trail, track.flash, used)
			if top != Vector2.INF and _targets_player(fighter):
				_threats.append(top)
		# Masquerade shades carry a bar like their Shadow's (it starts at his health).
		for node in get_tree().get_nodes_in_group(&"masquerade_shades"):
			var shade := node as MasqueradeShade
			if shade == null or not is_instance_valid(shade.get_shadow()) or shade.get_shadow() == _match.player:
				continue
			var fraction := shade.get_bar_fraction()
			_place(camera, shade, _match.is_ally(shade.get_shadow()), fraction, fraction, 0.0, used)
	for id: int in _bars.keys():
		if used.has(id):
			continue
		if is_instance_id_valid(id):
			(_bars[id] as InkBar).visible = false
		else:
			(_bars[id] as InkBar).queue_free()
			_bars.erase(id)
			_tracks.erase(id)
	queue_redraw()

## Puts the stroke over `body`; returns its top middle, or INF when it is out of view.
func _place(camera: Camera3D, body: Node3D, ally: bool, fraction: float, trail: float, flash: float, used: Dictionary) -> Vector2:
	var head := PlayerAnimationController.smooth_position_of(body) + Vector3.UP * HEAD_HEIGHT
	var distance := camera.global_position.distance_to(head)
	if camera.is_position_behind(head) or distance > MAX_DISTANCE:
		return Vector2.INF
	var id := body.get_instance_id()
	if not _bars.has(id):
		var fresh := InkBar.new()
		fresh.size = BAR_SIZE
		fresh.track = 1.0
		fresh.wet = 0.5
		fresh.stroke_seed = _bars.size() * 3 + 1
		fresh.show_behind_parent = true
		add_child(fresh)
		_bars[id] = fresh
	used[id] = true
	var bar := _bars[id] as InkBar
	var shrink := lerpf(1.0, FAR_SCALE, clampf(distance / MAX_DISTANCE, 0.0, 1.0))
	var point := camera.unproject_position(head)
	bar.visible = true
	bar.scale = Vector2.ONE * shrink
	bar.position = point - Vector2(BAR_SIZE.x * 0.5 * shrink, 0.0)
	bar.show_values(fraction, trail, flash, SquadPlates.team_color(ally), RekindlePassive.ember_end(body))
	var duel := Duelist.of(body) if body is CharacterMovement else null
	if duel != null:
		var under := bar.position + Vector2(3.0, (BAR_SIZE.y + 3.0) * shrink)
		_balances.append([under, under + Vector2(BAR_SIZE.x * 0.7 * shrink, 0.0), duel.balance_fraction(), duel.is_broken()])
	if MatchSettings.team_marks:
		_marks.append([bar.position + Vector2(-14.0, BAR_SIZE.y * 0.5 * shrink), ally])
	return point

## Two quick strokes meeting in a point, dipping towards whoever is after you.
func _draw() -> void:
	for stroke in _balances:
		DuelMarks.draw_balance(self, stroke[0], stroke[1], stroke[2], stroke[3], 2.5, _time)
	for mark in _marks:
		SquadPlates.draw_mark(self, mark[0], mark[1], 7.0)
	for top in _threats:
		var tip := top + Vector2(0.0, -7.0 + 2.0 * sin(_time * 6.0))
		for pass_index in range(2):
			for side in [-1.0, 1.0]:
				InkKit.flick(self, tip + Vector2(side * 10.0, -12.0), tip, 9.0 if pass_index == 0 else 5.5, InkKit.PAPER if pass_index == 0 else InkKit.SEAL)
