class_name HillZone
extends Node3D
## King of the Hill (D41): a shrine circle in the middle of the arena. A fighter standing in it
## alone fills their meter; two fighters in it contest it and nothing fills. A full meter wins the
## round (ArenaMatch listens to `captured`). The circle is a terrain-following decal tinted by
## whoever holds it, with rising motes while it's being taken. Meters only fill, never drain, so
## leaving the shrine costs time, not progress.

signal captured(fighter: Node3D)

const RADIUS: float = 4.0
## How high above or below the shrine a fighter can be and still count as on it.
const HEIGHT_TOLERANCE: float = 2.5
## Seconds of holding the shrine alone to win the round.
const CAPTURE_SECONDS: float = 18.0
const NEUTRAL_COLOR: Color = Color(1.0, 0.85, 0.5)

## The fighters that can take the shrine, set by setup().
var fighters: Array[Node3D] = []
## Capture progress 0..1 per fighter.
var progress: Dictionary = {}
## The fighter filling their meter right now (null when empty or contested).
var holder: Node3D
var contested: bool = false
## Set by ArenaMatch: true while the round is being fought.
var active: bool = false
var _ally_check: Callable
var _decal: Decal
var _motes: CPUParticles3D
var _done: bool = false
var _hud: HillMeter

## `ally_check(fighter) -> bool` colours the shrine green for your side, red for the other.
func setup(contenders: Array[Node3D], ally_check: Callable) -> void:
	fighters = contenders
	_ally_check = ally_check
	for fighter in fighters:
		progress[fighter] = 0.0

func _ready() -> void:
	_decal = GroundDecal.make(PlacementIndicator._texture(PlacementIndicator.SHAPE_CIRCLE), Vector2.ONE * RADIUS * 2.0, Color(NEUTRAL_COLOR, 0.75), 1.4)
	_decal.name = "ShrineCircle"
	add_child(_decal)
	_motes = CPUParticles3D.new()
	_motes.name = "ShrineMotes"
	_motes.amount = 40
	_motes.lifetime = 1.6
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_motes.emission_ring_axis = Vector3.UP
	_motes.emission_ring_radius = RADIUS * 0.95
	_motes.emission_ring_inner_radius = RADIUS * 0.7
	_motes.emission_ring_height = 0.1
	_motes.direction = Vector3.UP
	_motes.spread = 8.0
	_motes.initial_velocity_min = 1.2
	_motes.initial_velocity_max = 2.2
	_motes.gravity = Vector3.ZERO
	Vfx.style_glow_particles(_motes, NEUTRAL_COLOR, 0.08)
	add_child(_motes)
	_motes.emitting = true

## The shrine's meter on `hud` (call once the HUD exists).
func show_meter(hud: CanvasLayer, player: Node3D) -> void:
	_hud = HillMeter.new()
	_hud.name = "HillMeter"
	_hud.zone = self
	_hud.player = player
	hud.add_child(_hud)

func is_on_shrine(fighter: Node3D) -> bool:
	var health := HealthComponent.find_on(fighter)
	if health == null or not health.is_alive():
		return false
	var offset := fighter.global_position - global_position
	return Vector2(offset.x, offset.z).length() <= RADIUS and absf(offset.y) <= HEIGHT_TOLERANCE

func _physics_process(delta: float) -> void:
	if _done:
		return
	var inside: Array[Node3D] = []
	for fighter in fighters:
		if is_instance_valid(fighter) and is_on_shrine(fighter):
			inside.append(fighter)
	contested = inside.size() > 1
	holder = inside[0] if inside.size() == 1 else null
	var color := NEUTRAL_COLOR
	if contested:
		color = Color(1.0, 1.0, 1.0)
	elif holder != null:
		var ally: bool = _ally_check.call(holder)
		color = MatchHud.PLAYER_GREEN if ally else MatchHud.RIVAL_RED
		if MatchSettings.team_marks:
			color = SquadPlates.team_color(ally)
		# Only count time while the fight is on (not during countdowns and K.O.s).
		if active:
			progress[holder] = minf(float(progress.get(holder, 0.0)) + delta / CAPTURE_SECONDS, 1.0)
			if float(progress[holder]) >= 1.0:
				_done = true
				captured.emit(holder)
	_decal.modulate = _decal.modulate.lerp(Color(color, 0.85 if holder != null or contested else 0.6), 1.0 - exp(-8.0 * delta))
	_motes.color = Color(color, 1.0 if holder != null else 0.4)

## Fills/emptiness for one fighter (0..1).
func progress_of(fighter: Node3D) -> float:
	return float(progress.get(fighter, 0.0))


## Top-centre meter under the score: your fill on the left (green), the best rival's on the right
## (red), "CONTESTED" when both of you stand in the circle.
class HillMeter extends Control:
	const BAR: Vector2 = Vector2(180, 18)
	var zone: HillZone
	var player: Node3D
	## Yours paints from the middle to the left, the leading rival's to the right.
	var _mine: InkBar = InkBar.new()
	var _theirs: InkBar = InkBar.new()

	func _ready() -> void:
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mine.mirrored = true
		_theirs.stroke_seed = 3
		for bar in [_mine, _theirs]:
			bar.size = BAR
			add_child(bar)

	func _process(_delta: float) -> void:
		var hud := get_parent() as MatchHud
		if zone == null or hud == null:
			return
		var leader: Node3D = null
		var best := 0.0
		for fighter: Variant in zone.fighters:
			if is_instance_valid(fighter) and fighter != player and zone.progress_of(fighter) >= best:
				leader = fighter
				best = zone.progress_of(fighter)
		var middle := Vector2(get_viewport_rect().size.x * 0.5, 96.0)
		_mine.position = middle + Vector2(-BAR.x - 12.0, 0.0)
		_theirs.position = middle + Vector2(12.0, 0.0)
		_mine.show_values(zone.progress_of(player), 0.0, 0.0, hud.pigment_of(player))
		_theirs.show_values(best, 0.0, 0.0, hud.pigment_of(leader) if leader != null else InkKit.INK)
		queue_redraw()

	func _draw() -> void:
		if zone == null:
			return
		var caption := "Contested" if zone.contested else ("You hold the shrine" if zone.holder == player else "Shrine")
		InkKit.text(self, Vector2(get_viewport_rect().size.x * 0.5 - 150.0, 134.0), caption, 16, false, 300.0, HORIZONTAL_ALIGNMENT_CENTER,
			InkKit.SEAL if zone.contested else InkKit.INK)
