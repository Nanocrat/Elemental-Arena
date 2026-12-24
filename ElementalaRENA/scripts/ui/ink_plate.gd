class_name InkPlate
extends Control
## One fighter on the HUD: element seal, name, a short note and a brush-stroke health bar.
## BIG for you and a duel's rival, SMALL for allies and the other enemies. Mirrored on the
## enemies' side, so the seal is always on the outside.

enum Size { BIG, SMALL }

const NEEDS_HELP: float = 0.25
## How long "Ultimate ready" stays in words before only the small mark is left.
const WORDS_SECONDS: float = 2.0
const BIG_SIZE: Vector2 = Vector2(416.0, 68.0)
const ROW_HEIGHT: float = 47.0
const SEAL: float = 30.0
const ENEMY_BAR: float = 291.0
const ALLY_BAR: float = 234.0
## Room for the health number on a small plate.
const NUMBER_WIDTH: float = 40.0
## The team mark's middle (setting "Team marks"), this far outside the seal.
const MARK_GAP: float = 17.0

var _fighter: Node3D
var _big: bool = false
var _mirrored: bool = false
var _ally: bool = false
var _track: MatchHud.HealthTrack
var _bar: InkBar
var _bar_home: Vector2
## Seconds spent under NEEDS_HELP: the stroke breathes, so danger shows without reading a number.
var _low_for: float = 0.0
var _pigment: Color = InkKit.INK
var _element_id: StringName = &""
var _name: String = ""
var _note: String = ""
var _health: int = 0
var _alive: bool = true
## Seconds since an enemy's ultimate filled up; below 0 while it is not ready.
var _ready_for: float = -1.0
## An enemy's Flow strokes, and the ones they just spent (burning for FLOW_BURN seconds).
const FLOW_BURN: float = 1.5
var _flow: int = 0
var _flow_lost: int = 0
var _flow_burn: float = 0.0

func setup(fighter: Node3D, plate_size: Size, mirrored: bool, ally: bool) -> void:
	_fighter = fighter
	_big = plate_size == Size.BIG
	_mirrored = mirrored
	_ally = ally
	_track = MatchHud.HealthTrack.new(fighter)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_size := Vector2(BIG_SIZE.x, 34.0) if _big else Vector2(ALLY_BAR if ally else ENEMY_BAR, 20.0)
	size = BIG_SIZE if _big else Vector2(bar_size.x + SEAL + 8.0, ROW_HEIGHT)
	_bar = InkBar.new()
	_bar.mirrored = mirrored
	_bar.stroke_seed = fighter.get_index() % 20
	_bar.size = bar_size
	_bar.position = Vector2(0.0 if _big or mirrored else SEAL + 8.0, size.y - bar_size.y - (0.0 if _big else 7.0))
	_bar_home = _bar.position
	_bar.show_behind_parent = true
	add_child(_bar)

func refresh(delta: float, pigment: Color) -> void:
	_pigment = pigment
	if is_instance_valid(_fighter):
		var abilities := _fighter.get_node_or_null("AbilityController") as AbilityController
		var element := abilities.get_element() if abilities != null else null
		_element_id = element.element_id if element != null else &""
		# Online, once: the network forgets the name of a player who quits.
		if _name == "" or not Network.is_online():
			_name = name_of(_fighter)
		_track.step(delta)
		_watch_flow(delta)
		_alive = _track.health == null or _track.health.is_alive()
		_health = ceili(_track.health.current_health) if _track.health != null else 0
		var ready_now := not _ally and _alive and abilities != null and abilities.is_ultimate_ready()
		_ready_for = maxf(_ready_for, 0.0) + delta if ready_now else -1.0
		_note = note(_ally, _alive, _track.shown, ready_now and _ready_for < WORDS_SECONDS)
	else:
		_alive = false   # left the match
		_health = 0
		_ready_for = -1.0
		_note = note(_ally, false, 0.0, false)
		_track.shown = 0.0
		_track.trail = 0.0
	_low_for = _low_for + delta if _alive and _track.shown < NEEDS_HELP else 0.0
	var breath := 0.0 if MatchSettings.reduce_flashes else 0.22 * (0.5 - 0.5 * cos(_low_for * 5.0))
	# Fire's smouldering wound stays on the bar until it is won back or lost (RekindlePassive).
	var ember := RekindlePassive.ember_end(_fighter) if is_instance_valid(_fighter) else 0.0
	_bar.show_values(_track.shown, _track.trail, maxf(_track.flash, breath), pigment, ember)
	# A hit knocks the stroke: a short, quickly settling jolt.
	var jolt := _track.flash * _track.flash * MatchSettings.screen_shake * (5.0 if _big else 3.0)
	_bar.position = _bar_home + Vector2(sin(_track.flash * 21.0), 0.6 * cos(_track.flash * 27.0)) * jolt
	modulate.a = 1.0 if _alive or _big else 0.55
	queue_redraw()

## Who this is: the player's name online, otherwise the element.
static func name_of(fighter: Node3D) -> String:
	if Network.is_online():
		return Network.get_player_name(OnlineDuel.peer_of(fighter))
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController
	var element := abilities.get_element() if abilities != null else null
	return element.display_name if element != null else String(fighter.name)

static func note(ally: bool, alive: bool, health_fraction: float, ultimate_ready: bool) -> String:
	if not alive:
		return "Out"
	if ally:
		return "Needs help" if health_fraction < NEEDS_HELP else ""
	return "Ultimate ready" if ultimate_ready else ""

func shown_name() -> String:
	return _name

func shown_note() -> String:
	return _note

## True while the small mark for a ready ultimate shows.
func shows_ultimate() -> bool:
	return _ready_for >= 0.0

## Balance (Duelist, D88): a thin stroke under the health bar.
func _draw_balance() -> void:
	var duel := Duelist.of(_fighter) if is_instance_valid(_fighter) else null
	if duel == null or not _alive:
		return
	var left := _bar_home.x + 6.0
	var right := left + _bar.size.x * (0.7 if _big else 0.6)
	if _mirrored:
		right = _bar_home.x + _bar.size.x - 6.0
		left = right - _bar.size.x * (0.7 if _big else 0.6)
	var y := _bar_home.y + _bar.size.y + (4.0 if _big else 2.5)
	DuelMarks.draw_balance(self, Vector2(right if _mirrored else left, y), Vector2(left if _mirrored else right, y), \
		duel.balance_fraction(), duel.is_broken(), 5.0 if _big else 3.0, Time.get_ticks_msec() / 1000.0)
	if not _ally:
		var length := _bar.size.x * (0.075 if _big else 0.1)
		DuelMarks.draw_flow(self, Vector2(left - 10.0 if _mirrored else right + 10.0, y), -1.0 if _mirrored else 1.0, _flow, _flow_lost, \
			_flow_burn / FLOW_BURN, 5.0 if _big else 3.0, length)

func _watch_flow(delta: float) -> void:
	var duel := Duelist.of(_fighter)
	var strokes := duel.flow_strokes() if duel != null else 0
	_flow_burn = maxf(_flow_burn - delta, 0.0)
	if strokes < _flow and _alive:
		_flow_lost = _flow - strokes
		_flow_burn = FLOW_BURN
	_flow = strokes

func _draw() -> void:
	_draw_balance()
	if MatchSettings.team_marks:
		SquadPlates.draw_mark(self, Vector2(size.x + MARK_GAP if _mirrored else -MARK_GAP, 17.0 if _big else 7.0 + SEAL * 0.5), _ally, 8.0)
	if _big:
		_draw_big()
	else:
		_draw_small()

func _draw_big() -> void:
	var near := HORIZONTAL_ALIGNMENT_RIGHT if _mirrored else HORIZONTAL_ALIGNMENT_LEFT
	var far := HORIZONTAL_ALIGNMENT_LEFT if _mirrored else HORIZONTAL_ALIGNMENT_RIGHT
	InkKit.draw_seal(self, Rect2(size.x - 34.0 if _mirrored else 0.0, 0.0, 34.0, 34.0), _element_id, _pigment)
	var element := String(_element_id).capitalize()
	var inner := size.x - 43.0
	InkKit.text(self, Vector2(0.0 if _mirrored else 43.0, 28.0), element, 30, true, inner, near)
	var element_width := InkKit.title_font().get_string_size(element, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 12.0
	InkKit.text(self, Vector2(0.0, 28.0), str(_health), 18, false, size.x, far)
	# Who, then what to know, in the room left between the element and the number.
	var who := "You" if _ally else (_name if Network.is_online() else "Rival")
	var room := inner - element_width - 46.0
	var note_text := "" if _ally else _note
	var font := InkKit.body_font()
	if shows_ultimate():
		room -= 22.0
	if note_text != "":
		room -= font.get_string_size(note_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10.0
	who = InkKit.fit(who, font, 16, room)
	var who_width := font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
	var start := 43.0 + element_width
	InkKit.text(self, Vector2(0.0 if _mirrored else start, 28.0), who, 16, false, size.x - start, near)
	start += who_width + 10.0
	if shows_ultimate():
		_draw_ultimate_mark(Vector2(size.x - start - 6.0 if _mirrored else start + 6.0, 22.0))
		start += 20.0
	if note_text != "":
		InkKit.text(self, Vector2(0.0 if _mirrored else start, 28.0), note_text, 14, false, size.x - start, near, _note_color())

func _draw_small() -> void:
	var near := HORIZONTAL_ALIGNMENT_RIGHT if _mirrored else HORIZONTAL_ALIGNMENT_LEFT
	var far := HORIZONTAL_ALIGNMENT_LEFT if _mirrored else HORIZONTAL_ALIGNMENT_RIGHT
	InkKit.draw_seal(self, Rect2(size.x - SEAL if _mirrored else 0.0, 7.0, SEAL, SEAL), _element_id, _pigment)
	var left := _bar.position.x
	var width := _bar.size.x
	var font := InkKit.body_font()
	var room := width
	# Enemies: the number at the far end. Allies: their note there; the bar says enough.
	if not _ally:
		InkKit.text(self, Vector2(left, 16.0), str(_health), 16, false, width, far)
		room -= NUMBER_WIDTH
	var note_width := font.get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10.0 if _note != "" else 0.0
	if shows_ultimate():
		note_width += 22.0
	var shown := InkKit.fit(_name, font, 16, room - note_width)
	InkKit.text(self, Vector2(left, 16.0), shown, 16, false, width, near)
	if _ally:
		InkKit.text(self, Vector2(left, 16.0), _note, 14, false, width, far, _note_color())
		return
	var name_width := font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 10.0
	if shows_ultimate():
		_draw_ultimate_mark(Vector2(left + width - name_width - 6.0 if _mirrored else left + name_width + 6.0, 10.0))
		name_width += 20.0
	if _note != "":
		InkKit.text(self, Vector2(left, 16.0), _note, 14, false, width - name_width, near, _note_color())

## A small copy of your own ultimate's ring: a ready ultimate, breathing slowly.
func _draw_ultimate_mark(at: Vector2) -> void:
	var breath := 0.5 + 0.5 * sin(_ready_for * 2.2)
	draw_circle(at, 7.6, InkKit.PAPER, true, -1.0, true)
	draw_circle(at, 6.0, InkKit.INK, true, -1.0, true)
	draw_circle(at, 4.6, InkKit.PAPER, true, -1.0, true)
	draw_circle(at, 2.4 + breath * 0.9, _pigment, true, -1.0, true)

func _note_color() -> Color:
	if not _alive:
		return InkKit.INK
	return InkKit.SEAL if _ally else Color(InkKit.INK, clampf((WORDS_SECONDS - _ready_for) / 0.4, 0.0, 1.0))
