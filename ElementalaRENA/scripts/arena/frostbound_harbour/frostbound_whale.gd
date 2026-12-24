class_name FrostboundWhale
extends Node3D
## The bowhead under Frostbound Harbour, and the clock that runs the map. About once a minute its shadow glides
## under the ice to a thin sheet, the lighthouse beam swings there, the ice cracks, and it bursts through: whoever
## stands on it is hurt and thrown clear. The opposite sheet breaks with it, without a hit. The squall follows
## while the water is open. The host picks the sheet; every peer plays the same breach.

signal warned(at: Vector3)

enum Stage { CALM, WARNING, BREACH }

const FIRST_AFTER: float = 25.0
const WARNING_SECONDS: float = 3.0
const BREACH_SECONDS: float = 3.2
## Calm from the end of one breach to the next warning: the water's 18 s and about 35 s of quiet.
const CALM_SECONDS: Vector2 = Vector2(47.0, 54.0)
const SQUALL_AFTER: float = 8.0
## Earth can call it at most this often.
const CALL_EVERY: float = 20.0
const DAMAGE: float = 14.0
const THROW_UP: float = 9.0
const THROW_OUT: float = 5.0
## Its head comes out this high: fighters above it are clear.
const REACH: float = 3.2
const SHADOW_RUN: float = 26.0
const CROWN_SECONDS: float = 1.5
const COLOUR: Color = Color(0.72, 0.88, 0.96)

var sheets: Dictionary[String, FrostboundSheet] = {}
var squall: FrostboundSquall
var art: FrostboundArt
var stage: Stage = Stage.CALM
## The sheet it is coming through.
var target: String = ""

var _clock: float = 0.0
var _calm_for: float = FIRST_AFTER
var _since_called: float = CALL_EVERY
var _squall_in: float = INF
var _last_pair: String = ""
var _body: MeshInstance3D
var _crown: MeshInstance3D
var _way: Vector3 = Vector3.RIGHT
var _sprayed: bool = false

func _ready() -> void:
	if art != null:
		_body = art.hazard_piece("HZ_Whale", self)
		_body.visible = false
		_body.extra_cull_margin = 6.0
		Vfx.glide(_body)
		_crown = art.hazard_piece("HZ_Crown", self)
		_crown.visible = false

static func opposite(sheet: String) -> String:
	return sheet.left(2) + ("2" if sheet.ends_with("1") else "1")

## Starts the warning on every peer (host or offline only).
func begin(sheet: String) -> void:
	if stage == Stage.CALM and multiplayer.is_server():
		_warn.rpc(sheet)

## Earth: the next breach comes now, at the sheet nearest the quake. True if it answered.
func call_to(at: Vector3) -> bool:
	if stage != Stage.CALM or _since_called < CALL_EVERY or not multiplayer.is_server() or not is_physics_processing():
		return false
	var nearest := ""
	for sheet in sheets:
		if nearest == "" or sheets[sheet].global_position.distance_to(at) < sheets[nearest].global_position.distance_to(at):
			nearest = sheet
	if sheets[nearest].stage != FrostboundSheet.Stage.SOLID:
		return false
	_since_called = 0.0
	begin(nearest)
	return true

@rpc("authority", "call_local", "reliable")
func _warn(sheet: String) -> void:
	stage = Stage.WARNING
	_clock = 0.0
	target = sheet
	_last_pair = sheet.left(1)
	_sprayed = false
	var at := sheets[sheet].global_position
	# From under the open middle, where both fighters can see it pass.
	_way = Vector3(at.x, 0.0, at.z).normalized()
	for broken: String in [sheet, opposite(sheet)]:
		sheets[broken].crack(WARNING_SECONDS)
	if art != null:
		art.hold_beam(at)
	Sound.play(&"frostbound_whale_song", at, 3.0, 0.03)
	Sound.play(&"frostbound_groan", null, -4.0, 0.03)
	warned.emit(at)

func _physics_process(delta: float) -> void:
	_clock += delta
	_since_called += delta
	if _squall_in < INF:
		_squall_in -= delta
		if _squall_in <= 0.0:
			_squall_in = INF
			squall.begin()
	match stage:
		Stage.CALM:
			if _clock >= _calm_for and multiplayer.is_server():
				begin(("B" if _last_pair == "A" else "A") + ("_1" if randf() < 0.5 else "_2"))
		Stage.WARNING:
			var t := _clock / WARNING_SECONDS
			if art != null:
				var at := sheets[target].global_position - _way * SHADOW_RUN * (1.0 - smoothstep(0.0, 1.0, t))
				art.cast_whale(at, _way, minf(t * 4.0, 1.0))
			if t >= 1.0:
				_breach()
		Stage.BREACH:
			_rise(_clock)
			if _clock >= BREACH_SECONDS:
				_go()

func _breach() -> void:
	stage = Stage.BREACH
	_clock = 0.0
	_squall_in = SQUALL_AFTER
	var sheet := sheets[target]
	var at := sheet.global_position
	if art != null:
		art.cast_whale(at, _way, 0.0)
		_body.visible = true
		_rise(0.0)
		_body.reset_physics_interpolation()
	_throw_water(sheet)
	Vfx.burst(at + Vector3.UP * 0.4, COLOUR, 34, 9.0, 0.16, 0.9, -12.0, Vector3.UP, 100.0, false, &"ice")
	Sound.play(&"frostbound_breach", at, 5.0, 0.03)
	ValleyHazard.shake(self, 0.8, at)
	for node in get_tree().get_nodes_in_group(&"fighters"):
		var fighter := node as CharacterMovement
		if fighter == null or not sheet.contains(fighter.global_position, 0.3) or fighter.global_position.y > REACH:
			continue
		var out := fighter.global_position - at
		out.y = 0.0
		ValleyHazard.strike(fighter, DAMAGE, self, out.normalized() if out.length() > 0.2 else -_way, THROW_OUT, THROW_UP, 0.35, COLOUR)

## A torn crown of water round the whale and heavy drops out of it.
func _throw_water(sheet: FrostboundSheet) -> void:
	if _crown == null:
		ValleyHazard.splash(self, sheet.global_position, 4.2)
		return
	_crown.global_position = sheet.global_position + Vector3.UP * FrostboundSheet.WATER_Y
	_crown.scale = Vector3(sheet.radii.x * 0.62, 4.6, sheet.radii.y * 0.62)
	_crown.visible = true
	var look := _crown.get_surface_override_material(0) as ShaderMaterial
	var tween := create_tween()
	tween.tween_method(func(age: float) -> void: look.set_shader_parameter("age", age), 0.0, 1.0, CROWN_SECONDS)
	tween.tween_callback(_crown.hide)
	var drops := VerdantArt.emitter(110, 1.3, Vector3(sheet.radii.x * 0.4, 0.1, sheet.radii.y * 0.4), Vector3(0.0, 10.0, 0.0), Color(0.86, 0.94, 0.98, 0.9), 0.13)
	(drops.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -14.0, 0.0)
	drops.one_shot = true
	drops.explosiveness = 0.85
	drops.preprocess = 0.0
	add_child(drops)
	drops.global_position = sheet.global_position
	drops.emitting = true
	drops.finished.connect(drops.queue_free)

## Nose first out of the hole, a breath of spray at the top, then it leans back and slides under.
func _rise(seconds: float) -> void:
	if _body == null:
		return
	var up := sin(clampf(seconds / 0.75, 0.0, 1.0) * PI * 0.5)
	var down := smoothstep(1.35, BREACH_SECONDS, seconds)
	var height := lerpf(-8.5, -0.2, up) - 9.5 * down * down
	var lean := deg_to_rad(lerpf(80.0, 62.0, up) - 34.0 * down)
	var side := _way.cross(Vector3.UP)
	var nose := _way * cos(lean) + Vector3.UP * sin(lean)
	_body.global_transform = Transform3D(Basis(nose, side.cross(nose), side) * Basis(Vector3.RIGHT, 0.5 * up + 0.35 * down),
		sheets[target].global_position + Vector3.UP * height - _way * (1.2 + 1.5 * down))
	(_body.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter("bend", lerpf(-0.45, 0.35, down))
	if not _sprayed and seconds > 0.8:
		_sprayed = true
		var blow := _body.global_transform * Vector3(1.7, 1.6, 0.0)
		var spray := VerdantArt.emitter(90, 1.4, Vector3(0.12, 0.1, 0.12), Vector3(-_way.x * 1.5, 8.0, -_way.z * 1.5), Color(0.86, 0.91, 0.97, 0.30), 0.5)
		spray.one_shot = true
		spray.explosiveness = 0.7
		spray.preprocess = 0.0
		(spray.process_material as ParticleProcessMaterial).gravity = Vector3(0.0, -7.0, 0.0)
		(spray.process_material as ParticleProcessMaterial).spread = 14.0
		add_child(spray)
		spray.global_position = blow
		spray.emitting = true
		spray.finished.connect(spray.queue_free)
		Sound.play(&"frostbound_blow", blow, 2.0, 0.04)

func _go() -> void:
	stage = Stage.CALM
	_clock = 0.0
	_calm_for = randf_range(CALM_SECONDS.x, CALM_SECONDS.y)
	if _body != null:
		_body.visible = false
		ValleyHazard.splash(self, sheets[target].global_position, 1.8)
	if art != null:
		art.hold_beam(Vector3.INF)
