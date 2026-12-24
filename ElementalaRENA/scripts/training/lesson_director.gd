class_name LessonDirector
extends Node
## Runs a lesson (D91): scenes with their own camera and the master's words, and tasks the player has to do with the
## master as partner. A lesson is one long function that awaits `say`, `shot` and `task` (see ThePath). Everything waits on
## this node's own `ticked`, so nothing is left hanging when the arena goes away. ArenaMatch adds it.

signal ticked

const MASTER: String = "Master Oru"
## The master is an Earth fighter in his own colours.
const MASTER_PALETTE: int = 2
const SHOT: String = "res://resources/abilities/earth/earth_rock_1.tres"

var arena: ArenaMatch
var stage: LessonStage
var player: CharacterMovement
var master: CharacterMovement
var kit: AbilityController
var duel: Duelist
var master_kit: AbilityController
var master_duel: Duelist
var brain: AIFighterBrain
## Middle of the floor the lesson uses, and the way from the master to the player.
var middle: Vector3
var toward_player: Vector3 = Vector3.BACK
## Tests: words and scenes pass at once.
var hurried: bool = false

var _camera: Camera3D
var _view: Dictionary = {}
var _view_age: float = 0.0
var _advance: bool = false
var _skip: bool = false
var _goals: Array = []
var _drill: Callable
var _drill_wait: float = 1.0
var _shot_out: ElementalProjectile
var _in_scene: bool = false
var _bout: bool = false
var _looked: float = 0.0
var _last_view: Vector3
var _hidden: Array = []

func _init(match_node: ArenaMatch) -> void:
	arena = match_node
	process_mode = Node.PROCESS_MODE_PAUSABLE

func _ready() -> void:
	player = arena.player as CharacterMovement
	master = arena.opponent as CharacterMovement
	kit = player.get_node("AbilityController") as AbilityController
	master_kit = master.get_node("AbilityController") as AbilityController
	brain = master.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	stage = LessonStage.new()
	add_child(stage)
	_camera = Camera3D.new()
	add_child(_camera)
	middle = (player.global_position + master.global_position) * 0.5
	toward_player = player.global_position - master.global_position
	toward_player.y = 0.0
	toward_player = toward_player.normalized()
	_begin.call_deferred()

func _begin() -> void:
	await ticked
	await ticked
	duel = Duelist.of(player)
	master_duel = Duelist.of(master)
	(DuelFx.rig_of(master)).set_palette(MASTER_PALETTE)
	DuelFx.rig_of(master).own_idle = &"bend/ms_wait"
	brain.aim_provider.target = player
	if arena._hud != null:   # the lesson says which keys to press, one at a time
		arena._hud._help.visible = false
	_plates_off(true)
	_listen()
	await run()

## The master's stone plates would swallow the very blows being taught; he keeps them for the bout.
func _plates_off(off: bool) -> void:
	var passive := ElementPassive.of(master)
	if passive != null:
		passive.reset()
		passive.set_process(not off)
		if off and passive is PlatesPassive:
			(passive as PlatesPassive)._show_plates()

## The lesson itself.
func run() -> void:
	pass

func _process(delta: float) -> void:
	_view_age += delta
	if _in_scene and not _view.is_empty():
		var t := smoothstep(0.0, 1.0, clampf(_view_age / float(_view.secs), 0.0, 1.0))
		_camera.global_position = (_view.from as Vector3).lerp(_view.to, t)
		_camera.look_at((_view.look as Vector3).lerp(_view.look_to, t), Vector3.UP)
	if not _bout:
		brain.active = false
		_keep_alive()
	if not _in_scene and _drill.is_valid():
		_drill.call(delta)
	_watch_player(delta)
	ticked.emit()

## Nobody falls in a lesson: health comes back before it runs out.
func _keep_alive() -> void:
	for body: CharacterMovement in [player, master]:
		var health := HealthComponent.find_on(body)
		if health != null and health.is_alive() and health.current_health < health.maximum_health * 0.4:
			health.set_health(health.maximum_health * 0.8)

func _input(event: InputEvent) -> void:
	if not _in_scene or stage.is_choosing():
		return
	if event.is_action_pressed("basic_attack") or event.is_action_pressed("jump") or event.is_action_pressed("ui_accept"):
		_advance = true
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and (event as InputEventKey).physical_keycode == KEY_TAB \
			or event is InputEventJoypadButton and event.pressed and (event as InputEventJoypadButton).button_index == JOY_BUTTON_BACK:
		_skip = true
		get_viewport().set_input_as_handled()

func wait(seconds: float) -> void:
	var left := 0.0 if hurried else seconds
	while left > 0.0 and not _skip:
		await ticked
		left -= get_process_delta_time()

# --- Scenes -----------------------------------------------------------------------------

## The player lets go, the HUD goes, the bars close in.
func open_scene() -> void:
	_in_scene = true
	_skip = false
	_view = {}
	_give_control(false)
	stage.hide_task()
	stage.letterbox(true)
	_show_hud(false)
	for body: CharacterMovement in [player, master]:
		body.shake_off()
		body.set_move_direction(Vector3.ZERO)
	duel.release_guard()
	master_duel.release_guard()

func close_scene() -> void:
	stage.hush()
	stage.letterbox(false)
	_show_hud(true)
	var camera := player.get_node_or_null("CameraRig/SpringArm3D/Camera3D") as Camera3D
	if camera != null:
		camera.make_current()
	_in_scene = false
	_skip = false
	_give_control(true)

func _give_control(on: bool) -> void:
	var input := player.get_node_or_null("PlayerInput")
	if input != null:
		input.set_process(on)
		input.set_process_unhandled_input(on)
	var combo := player.get_node_or_null("BasicAttackComboController") as BasicAttackComboController
	if combo != null:
		combo.listen_for_player_input = on
		combo._holding = false
		combo._pressed = false
	if not on:
		player.set_move_direction(Vector3.ZERO)
		player.set_sprint_active(false)

func _show_hud(on: bool) -> void:
	if arena._hud != null:
		arena._hud.visible = on

## Points in the lesson's own frame: x to the master's left, y up, z toward the player, from the middle of the floor.
func spot(x: float, y: float, z: float) -> Vector3:
	return middle + toward_player.cross(Vector3.UP) * -x + Vector3.UP * y + toward_player * z

## The camera glides from one place to another over `seconds` while people talk.
func shot(from: Vector3, look: Vector3, to: Vector3, look_to: Vector3, seconds: float, fov: float = 45.0) -> void:
	_view = {"from": from, "to": to, "look": look, "look_to": look_to, "secs": maxf(seconds, 0.05)}
	_view_age = 0.0
	_camera.fov = fov
	_camera.global_position = from
	_camera.make_current()

## A close view of `body` from its front, a little to the side.
func close_up(body: CharacterMovement, side: float = 0.9, seconds: float = 9.0) -> void:
	var front := toward_player if body == master else -toward_player
	var across := front.cross(Vector3.UP)
	var face := body.global_position + Vector3.UP * 1.5
	var low := face + Vector3.DOWN * 0.3   # looks a little low, so the words don't cover them
	shot(face + front * 2.6 + across * side, low, face + front * 2.2 + across * side * 0.6, low, seconds, 38.0)

## Over the shoulder of `body` at the other one.
func over_shoulder(body: CharacterMovement, seconds: float = 9.0) -> void:
	var other := master if body == player else player
	var way := (body.global_position - other.global_position).normalized()
	var across := way.cross(Vector3.UP)
	shot(body.global_position + way * 2.4 + across * 0.95 + Vector3.UP * 1.75, other.global_position + Vector3.UP * 0.55,
		body.global_position + way * 2.0 + across * 0.8 + Vector3.UP * 1.7, other.global_position + Vector3.UP * 0.55, seconds, 42.0)

func wide(seconds: float = 9.0) -> void:
	var far := maxf(_gap() * 0.95, 4.2)
	shot(spot(far + 0.9, 1.8, 1.0), spot(0.0, 0.35, 0.0), spot(far, 1.6, -0.5), spot(0.0, 0.35, 0.0), seconds, 46.0)

## Someone speaks; waits until the player goes on.
func say(words: String, gesture: StringName = &"talk", speaker: String = MASTER) -> void:
	if _skip:
		return
	if gesture != &"" and speaker == MASTER:
		act(master, gesture)
	stage.speak(speaker, words, "Click")
	_advance = false
	while not _skip and not hurried:
		await ticked
		if _advance:
			_advance = false
			if stage.is_written():
				return
			stage.write_all()

func act(body: CharacterMovement, gesture: StringName, speed: float = 1.0) -> void:
	var rig := DuelFx.rig_of(body)
	if rig != null:
		rig.play_action(StringName("bend/ms_%s" % gesture) if not String(gesture).contains("/") else gesture, speed, true)

## Both on their marks, `gap` metres apart, facing each other.
func places(gap: float) -> void:
	for body: CharacterMovement in [player, master]:
		var front := 1.0 if body == player else -1.0
		body.velocity = Vector3.ZERO
		body.shake_off()
		body.global_position = _floor_at(middle + toward_player * gap * 0.5 * front)
		body.reset_physics_interpolation()
		body.look_at(body.global_position - toward_player * front, Vector3.UP)
		body.aim_forward = -toward_player * front
	var rig := player.get_node_or_null("CameraRig") as ThirdPersonCamera
	if rig != null:
		rig._yaw = atan2(toward_player.x, toward_player.z)
		rig.global_position = player.global_position + rig._offset

func _floor_at(at: Vector3) -> Vector3:
	var ground := CombatQuery.ground_below(player, at + Vector3.UP * 2.0, null, 0.0, 20.0)
	return (ground.position as Vector3) + Vector3.UP * 0.03 if not ground.is_empty() else at

# --- Tasks ------------------------------------------------------------------------------

func goal(text: String, event: StringName, need: int = 1) -> Dictionary:
	return {"text": text, "event": event, "need": need, "got": 0}

## A goal read from the game each frame instead of an event: `get` returns how far it is.
func measured(text: String, need: int, get_it: Callable) -> Dictionary:
	return {"text": text, "event": &"", "need": need, "got": 0, "get": get_it}

## The player does it, with the master doing `drill` meanwhile. Returns when every goal is met.
func task(title: String, help: String, goals: Array, drill: Callable = Callable()) -> void:
	if _in_scene:
		close_scene()
	_goals = goals
	_drill = drill
	_drill_wait = 1.2
	stage.show_task(title, help, goals)
	while _goals.any(func(one: Dictionary) -> bool: return int(one.got) < int(one.need)):
		await ticked
		for one: Dictionary in _goals:
			if one.has("get"):
				_reach(one, mini(int((one.get as Callable).call()), int(one.need)))
	_drill = Callable()
	_goals = []
	_ears(true)
	master_duel.release_guard()
	brain.movement.set_move_direction(Vector3.ZERO)
	Sound.play(&"dojo_chime", null, -3.0, 0.0)
	await wait(0.9)
	stage.hide_task()

func _reach(one: Dictionary, got: int) -> void:
	if got <= int(one.got):
		return
	one.got = got
	Sound.play(&"ui_click", null, -2.0, 0.0)

## Something the player did.
func note(event: StringName, count: int = 1) -> void:
	for one: Dictionary in _goals:
		if one.event == event and int(one.got) < int(one.need):
			_reach(one, mini(int(one.got) + count, int(one.need)))

func _listen() -> void:
	player.jumped.connect(note.bind(&"jump"))
	player.air_jump_started.connect(note.bind(&"air_jump"))
	player.dodged.connect(func(_style: StringName) -> void: note(&"dodge"))
	player.long_jumped.connect(note.bind(&"long_jump"))
	kit.ability_started.connect(func(move: AbilityDefinition) -> void: note(StringName("use_%s" % move.ability_id)))
	kit.ability_recast.connect(func(id: StringName, _aim: AimContext) -> void: note(StringName("again_%s" % id)))
	kit.ultimate_cast.connect(func(_move: AbilityDefinition) -> void: note(&"ultimate"))
	duel.landed.connect(_on_landed)
	duel.blocked.connect(func(_from: Node3D) -> void: note(&"blocked"))
	duel.caught.connect(func(_from: Node3D, energy: bool) -> void: note(&"parried_shot" if energy else &"parried"))
	duel.stillness_entered.connect(note.bind(&"still"))
	duel.chased.connect(func(_target: Node3D) -> void: note(&"chase"))
	duel.broke_free.connect(note.bind(&"free"))
	duel.flow_spent.connect(func(strokes: int) -> void:
		if strokes == 1:
			note(&"overdraw"))
	master_duel.balance_broken.connect(note.bind(&"broken"))

func _on_landed(move: AbilityDefinition) -> void:
	note(&"hit")
	var id := String(move.ability_id)
	for ending: String in ["light_4", "light_rush", "light_dodge", "light_air"]:
		if id.ends_with(ending):
			note(StringName(ending))
	if DuelMoveset.IDS.has(move.ability_id) or move.ability_id == DuelMoveset.ANSWER:
		note(move.ability_id)
	var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
	if combo.combo_definition != null and combo.combo_definition.air_string.has(move):
		note(&"light_air")
	if combo.combo_definition != null and move == combo.combo_definition.air_charge_attack:
		note(&"light_air")   # Steel has one blow for both, tapped or held
		note(&"slam")

## Distance run, time sprinted and how far the view has turned.
func _watch_player(delta: float) -> void:
	if _in_scene or _goals.is_empty():
		return
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	_run_left += flat * delta
	if _run_left >= 1.0:
		_run_left -= 1.0
		note(&"metre")
	if flat > player.base_speed * 1.15 and Input.is_action_pressed("sprint"):
		_sprinted += delta
		if _sprinted >= 0.25:
			_sprinted = 0.0
			note(&"sprint")
	var forward := player.aim_forward
	if _last_view != Vector3.ZERO:
		_looked += _last_view.angle_to(forward)
	_last_view = forward
	if _looked >= 0.8:
		_looked -= 0.8
		note(&"look")

var _run_left: float = 0.0
var _sprinted: float = 0.0

# --- What the master does meanwhile ------------------------------------------------------

## Knocked this far from the middle he walks back: nobody practises on the stairs.
const STRAY: float = 9.0
var _strayed: bool = false

func stand(_delta: float) -> void:
	var home := (middle - master.global_position) * Vector3(1.0, 0.0, 1.0)
	_strayed = home.length() > (3.0 if _strayed else STRAY)
	if _strayed and not master.is_staggered():
		brain.movement.set_move_direction(home.normalized())
		master.face_direction(home.normalized(), 0.15)
		return
	brain.movement.set_move_direction(Vector3.ZERO)
	_face_player()

func _face_player() -> void:
	var way := player.global_position - master.global_position
	way.y = 0.0
	if way.length_squared() > 0.01:
		master.aim_forward = way.normalized()
		master.face_direction(way.normalized(), 0.15)

func _gap() -> float:
	return Vector2(player.global_position.x - master.global_position.x, player.global_position.z - master.global_position.z).length()

## Walks up to the player; true once there and ready to act.
func _close_in(delta: float, reach: float) -> bool:
	_face_player()
	_drill_wait -= delta
	var busy := master.is_staggered() or master_kit.next_impact() != INF or master_duel.is_broken()
	var far := _gap() > reach
	brain.movement.set_move_direction(master.aim_forward if far and not busy else Vector3.ZERO)
	return not far and not busy and _drill_wait <= 0.0 and not player.is_staggered()

## Seconds from the flash and its sound to the blow they warn of: time to notice and press.
const WARNING: float = TimingCues.LEAD
var _blow_after: float = -1.0
var _cue_after: float = -1.0

## The player's own warning sounds, off while a drill gives them itself (a light blow's wind-up is shorter than the warning).
func _ears(on: bool) -> void:
	var cues := TimingCues.of(player)
	if cues != null:
		cues.muted = not on

## Seconds until the drill's blow or stone arrives (INF: none on its way). The tests press by it.
func arrives_in() -> float:
	if _cue_after > 0.0:
		return _cue_after
	if is_instance_valid(_shot_out) and _shot_out.get_owner_node() == master:
		return _shot_out.global_position.distance_to(player.global_position + Vector3.UP) / maxf(_shot_out.velocity.length(), 1.0)
	return master_kit.next_impact()

## He lights up, and the blow lands WARNING seconds later.
func _forewarn_light(delta: float) -> void:
	_cue_after -= delta
	if _blow_after >= 0.0:
		_face_player()
		_blow_after -= delta
		if _blow_after < 0.0:
			brain.combo.request_attack()
	elif _close_in(delta, 2.1):
		_drill_wait = 2.6
		DuelFx.forewarn(master)
		TimingCues.sound(&"cue_parry")
		var attacks := brain.combo.combo_definition.attacks
		var next := attacks[brain.combo.get_next_combo_index() % attacks.size()]
		var delay := (next as TechniqueDefinition).first_blow() if next is TechniqueDefinition else next.impact_delay()
		_blow_after = maxf(WARNING - maxf(delay, 0.0), 0.0)
		_cue_after = WARNING

## One light blow every couple of seconds.
func strike(delta: float) -> void:
	if _close_in(delta, 2.1):
		_drill_wait = 2.3
		brain.combo.request_attack()

## The same with a flash and a ting before every blow: the moment to press the guard.
func strike_with_cue(delta: float) -> void:
	_ears(false)
	_forewarn_light(delta)

func heavy(delta: float) -> void:
	if _close_in(delta, 2.6):
		_drill_wait = 2.8
		brain.combo.request_heavy(DuelMoveset.HEAVY)
	var due := master_kit.next_impact()
	if due < WARNING and not _flashed:
		DuelFx.forewarn(master)
	_flashed = due < WARNING

var _flashed: bool = false

## A stone from across the room.
func throw_stones(delta: float) -> void:
	_face_player()
	_drill_wait -= delta
	if _drill_wait <= 0.0:
		_drill_wait = 2.6
		act(master, &"bend/return_throw")
		_loose_stone.call_deferred()

func _loose_stone() -> void:
	var left := 0.19
	while left > 0.0:
		await ticked
		left -= get_process_delta_time()
	var definition := load(SHOT) as AbilityDefinition
	var stone := definition.projectile_scene.instantiate() as ElementalProjectile
	var from := VfxSockets.position_of(master, &"hand_r")
	var way := (player.global_position + Vector3.UP - from).normalized()
	stone.configure(master, 9.0, 3.0, way * 15.0, Vector3.ZERO, definition.impact_color)
	stone.configure_reaction(definition)
	arena.get_parent().add_child(stone)
	stone.global_position = from + way * 0.6
	_shot_out = stone

func guard_up(_delta: float) -> void:
	_face_player()
	master_duel.raise_guard()

## Holds the player fast now and then, so there is something to break out of.
func hold_fast(delta: float) -> void:
	if duel.flow < 2.0:
		duel.flow = 3.0
	if _close_in(delta, 2.1):
		_drill_wait = 3.4
		brain.combo.request_attack()
		player.apply_knockback(Vector3.ZERO, 1.8)
