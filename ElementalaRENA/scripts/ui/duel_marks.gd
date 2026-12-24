class_name DuelMarks
extends Control
## The duel (Duelist, D88) on your HUD. FLOW: three brush strokes over the right-hand abilities, painted as
## you earn them. PROMPT: one line under the crosshair when a press would do something special right now
## (finish, throw back, chase, break free).

enum Part { FLOW, PROMPT }

const STROKE: float = 40.0
const GAP: float = 9.0

var part: Part = Part.FLOW
var _fighter: Node3D
var _shown: float = 0.0
## Seconds left of the little bloom when a stroke is gained (or a fourth would be).
var _bloom: float = 0.0
var _text: String = ""
var _alpha: float = 0.0
var _duel: Duelist
## What just happened in words (a parry, Flow spent by an enemy), and the seconds it still shows.
var _news: String = ""
var _news_left: float = 0.0

const NEWS_SECONDS: float = 1.3
const NEWS_RANGE: float = 18.0
const GROUP: StringName = &"duel_marks"

func _init(fighter: Node3D, which: Part) -> void:
	_fighter = fighter
	part = which
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if part == Part.PROMPT:
		add_to_group(GROUP)
	if part == Part.FLOW:
		custom_minimum_size = Vector2(STROKE * 3.0 + GAP * 2.0, 16.0)

func _process(delta: float) -> void:
	if _duel == null:
		_duel = Duelist.of(_fighter) if is_instance_valid(_fighter) else null
		return
	if not is_instance_valid(_duel):
		_duel = null
		return
	if part == Part.FLOW:
		if floori(_duel.flow + 0.001) > floori(_shown + 0.001):
			_bloom = 0.35
		_bloom = maxf(_bloom - delta, 0.0)
		_shown = _duel.flow
	else:
		var wanted := prompt_for(_duel)
		if not wanted.is_empty():
			_text = wanted
		_news_left = maxf(_news_left - delta, 0.0)
		_alpha = move_toward(_alpha, 0.0 if wanted.is_empty() else 1.0, delta * (7.0 if wanted.is_empty() else 14.0))
	queue_redraw()

## One of Duelist's moments on `fighter`, put into words for whoever watches (DuelFx.play, on every machine).
static func announce(kind: StringName, fighter: CharacterMovement) -> void:
	for node in fighter.get_tree().get_nodes_in_group(GROUP):
		var marks := node as DuelMarks
		if marks == null or not is_instance_valid(marks._fighter):
			continue
		var words := news_for(kind, marks._fighter, fighter)
		if words != "":
			marks._news = words
			marks._news_left = NEWS_SECONDS

static func news_for(kind: StringName, viewer: Node3D, fighter: CharacterMovement) -> String:
	var parried := kind in [&"turned", &"hold"]
	if viewer == fighter:
		return "Parried!" if parried else ""
	if viewer.global_position.distance_to(fighter.global_position) > NEWS_RANGE or not DamageService.can_damage(viewer, HealthComponent.find_on(fighter)):
		return ""
	if parried:
		return "Enemy parried"
	return {&"free": "Enemy broke free: 2 Flow", &"overdraw": "Enemy recast: 1 Flow"}.get(kind, "")

func shown_news() -> String:
	return _news if _news_left > 0.0 else ""

func shown_text() -> String:
	return _text if _alpha > 0.0 else ""

## What a press would do right now, most urgent first; "" for nothing special.
static func prompt_for(duel: Duelist) -> String:
	var health := HealthComponent.find_on(duel.fighter)
	if health == null or not health.is_alive():
		return ""
	if duel.guard_wait() > 0.0 and not duel.fighter.is_staggered():
		return "Guard in %.1f" % duel.guard_wait()
	if duel.fighter.is_staggered():
		var free := duel.flow_strokes() >= Duelist.BREAK_FREE_COST and not duel.is_broken() and not duel.fighter.is_knocked_down() and duel.fighter.get_stagger_left() > 0.2
		return "%s  Break free" % MatchHud.key_label("catch") if free else ""
	if duel.can_answer() and not MatchSettings.is_lesson():   # there the task and the sound say it
		return "%s  Answer" % MatchHud.key_label("basic_attack")
	if duel.is_holding():
		return "%s  Throw it back" % MatchHud.key_label("basic_attack")
	if duel.find_finishable() != null and duel.fighter.is_grounded():
		return "%s  Final Stroke" % MatchHud.key_label("basic_attack")
	if duel.can_chase():
		return "%s  Chase" % MatchHud.key_label("jump").capitalize()
	return ""

func _draw() -> void:
	if part == Part.PROMPT:
		if _alpha > 0.0:
			InkKit.text(self, Vector2(0.0, 24.0), _text, 22, true, size.x, HORIZONTAL_ALIGNMENT_CENTER, Color(InkKit.SEAL, _alpha))
		if _news_left > 0.0:
			InkKit.text(self, Vector2(0.0, 52.0), _news, 24, true, size.x, HORIZONTAL_ALIGNMENT_CENTER, Color(InkKit.INK, minf(_news_left * 4.0, 1.0)))
		return
	for index in range(3):
		var from := Vector2(index * (STROKE + GAP), 11.0)
		var full := clampf(_shown - index, 0.0, 1.0)
		InkKit.flick(self, from, from + Vector2(STROKE, -4.0), 9.0, Color(InkKit.PAPER, 0.85))
		InkKit.flick(self, from + Vector2(2.0, 0.0), from + Vector2(STROKE - 2.0, -4.0), 4.5, Color(InkKit.INK, 0.22))
		if full <= 0.02:
			continue
		var whole := full >= 0.999
		var newest := whole and _bloom > 0.0 and index == floori(_shown + 0.001) - 1
		InkKit.flick(self, from, from + Vector2(STROKE, -4.0) * full, 7.0 + (6.0 * _bloom / 0.35 if newest else 0.0), InkKit.INK if whole else Color(InkKit.INK, 0.5))

## An enemy's Flow beside their Balance: three short strokes from `from` along `way`. The ones just spent burn red (`spent`, 1 to 0).
static func draw_flow(canvas: CanvasItem, from: Vector2, way: float, strokes: int, lost: int, spent: float, width: float, length: float) -> void:
	for index in range(3):
		var at := from + Vector2(way * index * (length + 5.0), 0.0)
		var to := at + Vector2(way * length, -2.0)
		InkKit.flick(canvas, at, to, width + 2.5, Color(InkKit.PAPER, 0.8))
		if index < strokes:
			InkKit.flick(canvas, at, to, width, InkKit.INK)
		elif index < strokes + lost and spent > 0.0:
			InkKit.flick(canvas, at, to, width + 5.0 * spent, Color(InkKit.SEAL, minf(spent * 2.0, 1.0)))
		else:
			InkKit.flick(canvas, at, to, width * 0.5, Color(InkKit.INK, 0.22))

## Balance, drawn under a health bar: a thin stroke that shortens from the outside in, red and beating once broken.
static func draw_balance(canvas: CanvasItem, from: Vector2, to: Vector2, fraction: float, broken: bool, width: float, time: float) -> void:
	InkKit.flick(canvas, from, to, width + 3.5, Color(InkKit.PAPER, 0.8))
	if broken:
		var beat := 1.0 if MatchSettings.reduce_flashes else 0.65 + 0.35 * sin(time * 16.0)
		InkKit.flick(canvas, from, to, width + 1.5, Color(InkKit.SEAL, beat))
	elif fraction > 0.02:
		InkKit.flick(canvas, from, from.lerp(to, fraction), width, InkKit.INK if fraction > 0.35 else InkKit.SEAL)
