class_name OverheadBars
extends Control
## Free-for-all / team HUD layer: a small health bar over every other fighter's head (projected
## from 3D each frame), in the team colour, with a red chevron above any bot that is
## currently targeting you so you can see who is coming for you in a crowd.

const BAR_SIZE: Vector2 = Vector2(64.0, 7.0)
const HEAD_HEIGHT: float = 2.25
const MAX_DISTANCE: float = 45.0

var _match: ArenaMatch

func setup(arena_match: ArenaMatch) -> void:
	_match = arena_match
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)

func _process(_delta: float) -> void:
	queue_redraw()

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

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null or _match == null:
		return
	for fighter in _match.fighters:
		if fighter == _match.player or not is_instance_valid(fighter):
			continue
		if not shows(fighter):
			continue
		var health := HealthComponent.find_on(fighter)
		var head := PlayerAnimationController.smooth_position_of(fighter) + Vector3.UP * HEAD_HEIGHT
		if camera.is_position_behind(head) or camera.global_position.distance_to(head) > MAX_DISTANCE:
			continue
		var point := camera.unproject_position(head)
		var bar := Rect2(point - Vector2(BAR_SIZE.x * 0.5, 0.0), BAR_SIZE)
		var fraction := clampf(health.current_health / maxf(health.maximum_health, 1.0), 0.0, 1.0)
		_draw_bar(bar, fraction, _match.is_ally(fighter))
		if _targets_player(fighter):
			var tip := point + Vector2(0.0, -6.0)
			draw_colored_polygon(PackedVector2Array([tip + Vector2(0, 3), tip + Vector2(-11, -11), tip + Vector2(11, -11)]), InkKit.PAPER)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-7, -9), tip + Vector2(7, -9)]), InkKit.SEAL)
	# Masquerade shades carry a bar like their Shadow's (it starts at his health).
	for node in get_tree().get_nodes_in_group(&"masquerade_shades"):
		var shade := node as MasqueradeShade
		if shade == null or not is_instance_valid(shade.get_shadow()) or shade.get_shadow() == _match.player:
			continue
		var head := PlayerAnimationController.smooth_position_of(shade) + Vector3.UP * HEAD_HEIGHT
		if camera.is_position_behind(head) or camera.global_position.distance_to(head) > MAX_DISTANCE:
			continue
		var point := camera.unproject_position(head)
		var bar := Rect2(point - Vector2(BAR_SIZE.x * 0.5, 0.0), BAR_SIZE)
		_draw_bar(bar, shade.get_bar_fraction(), _match.is_ally(shade.get_shadow()))

## The team's colour on a strip of paper with an ink edge; with "Team marks" on, the mark beside it.
func _draw_bar(bar: Rect2, fraction: float, ally: bool) -> void:
	draw_rect(bar.grow(2.5), Color(InkKit.INK, 0.85))
	draw_rect(bar.grow(1.5), InkKit.PAPER)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fraction, bar.size.y)), SquadPlates.team_color(ally))
	if MatchSettings.team_marks:
		SquadPlates.draw_mark(self, Vector2(bar.position.x - 13.0, bar.get_center().y), ally, 7.0)
