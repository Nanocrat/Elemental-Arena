class_name DuelFx
extends RefCounted
## How the duel mechanics look and sound (Duelist, D88): a brushed character over the fighter at the big
## moments, their clips, and the ink-painting world of a Final Stroke. The same on every machine.

const RED: Color = Color("b3262b")
## Characters stamped over a fighter: what each stands for is in the Combat Architecture note.
const TURNED: String = "返"
const BROKEN: String = "崩"
const STILL: String = "静"
const FREE: String = "破"
const HEAVY: String = "重"
const LAST: String = "終"
const BORROWED: String = "借"
const HELD: String = "止"
const HEAD: float = 2.55

## Plays one of Duelist's moments on `fighter`.
static func play(kind: StringName, fighter: CharacterMovement) -> void:
	if fighter == null or not fighter.is_inside_tree():
		return
	var rig := rig_of(fighter)
	var chest := fighter.global_position + Vector3.UP * 1.15
	var ahead := -fighter.global_basis.z
	DuelMarks.announce(kind, fighter)
	match kind:
		&"catch":
			_act(rig, &"bend/catch_ready", 1.0, true)
			VfxSpawner.play_at("shared/catch_ring", chest + ahead * 0.55, 0.9, ahead)
			Sound.play(&"whoosh", chest, -8.0, 0.1)
		&"guard":
			_draw_sword(fighter, false)
			_act(rig, StringName("bend/gd_%s" % element_id(fighter)), 1.0, false)
			VfxSpawner.play_at("shared/catch_ring", chest + ahead * 0.6, 0.55, ahead)
		&"lower":
			if rig != null:
				rig.end_clip("bend/gd_")
		&"blocked":
			_draw_sword(fighter, false)
			_act(rig, &"bend/gd_hit", 1.0, false)
			_guard_again(fighter)
			VfxSpawner.play_at("shared/hit_medium", chest + ahead * 0.75, 0.7, ahead)
			Sound.play(&"guard_block", chest, 1.0, 0.06)
			_for_player(fighter, func() -> void:
				GameFeel.shake(0.3, chest)
				GameFeel.rumble(0.3, 0.6, 0.1))
		&"turned":
			_draw_sword(fighter, true)
			_act(rig, StringName("bend/pr_%s" % element_id(fighter)), 1.0, true)
			_parried(fighter)
			VfxSpawner.play_at("shared/hit_heavy", chest + ahead * 0.7, 1.5, ahead)
			Vfx.flash_light(chest + ahead, Color.WHITE, 8.0, 8.0, 0.22)
			Sound.play(&"parry_ring", chest, 5.0, 0.03)
			_for_player(fighter, func() -> void:
				GameFeel.ink_world(0.7, 0.16, 1.0)
				GameFeel.shake(0.5, chest)
				GameFeel.fov_kick(-9.0, 0.35)
				GameFeel.rumble(0.7, 0.3, 0.12))
		&"hold":
			_draw_sword(fighter, true)
			_act(rig, StringName("bend/pr_%s" % element_id(fighter)), 1.0, true)
			_parried(fighter)
			_carry_energy(fighter)
			Sound.play(&"parry_ring", chest, 3.0, 0.03)
			_for_player(fighter, func() -> void:
				GameFeel.fov_kick(-4.0, 0.3)
				GameFeel.rumble(0.5, 0.2, 0.15))
		&"rebound":
			_act(rig, &"bend/rebound", 1.0, true)
		&"broken":
			_act(rig, &"bend/reel", 1.0, true)
			stamp(fighter, BROKEN, RED, 1.35, 0.9)
			VfxSpawner.play_at("shared/hit_ultimate", chest, 1.1)
			Sound.play(&"rock_crack", chest, 4.0, 0.0)
			Sound.play(&"nova", chest, -4.0, 0.0)
			_for_player(fighter, func() -> void: GameFeel.shake(0.6, chest))
		&"still":
			stamp(fighter, STILL, InkKit.INK, 1.15)
			_afterimage(fighter)
			Sound.play(&"wind_gust", chest, -2.0, 0.0)
			_for_player(fighter, func() -> void:
				GameFeel.ink_world(0.85, 0.75, 1.0)
				GameFeel.fov_kick(5.0, 0.45))
		&"stilled":
			# Whoever struck at nothing: drained of colour, hanging in their own blow.
			if rig != null:
				rig.wash(Color(0.8, 0.86, 0.9, 0.62), Duelist.STILLED_SECONDS - 0.15, 0.2)
			stamp(fighter, HELD, InkKit.WASH, 1.1, Duelist.STILLED_SECONDS - 0.3)
			Vfx.ring(fighter.global_position, 1.7, InkKit.INK, 0.3, 0.2, &"air")
			Sound.play(&"ice_freeze", chest, -7.0, 0.0)
		&"overdraw":
			stamp(fighter, BORROWED, InkKit.SEAL, 1.4, 0.75)
			_flow_burst(fighter, 1.3)
			Vfx.ring(fighter.global_position, 2.2, InkKit.INK, 0.3, 0.25, &"shadow")
			Sound.play(&"blade_ring", chest, -8.0, 0.0)
		&"free":
			_act(rig, &"bend/burst_out", 1.6, true, 0.2)
			stamp(fighter, FREE, InkKit.SEAL, 1.7, 0.85)
			_flow_burst(fighter, 2.0)
			Vfx.ring(fighter.global_position, Duelist.BREAK_FREE_RADIUS, element_color(fighter), 0.35)
			VfxSpawner.play_at("%s/pop" % element_id(fighter), chest, 1.8)
			Sound.play(&"nova", chest, 0.0, 0.0)
			_for_player(fighter, func() -> void: GameFeel.shake(0.4, chest))
		&"chase":
			_act(rig, &"bend/chase", 1.0, true)
			VfxSpawner.play_at("%s/spray" % element_id(fighter), fighter.global_position + Vector3.UP * 0.2, 1.3, Vector3.UP)
			trail(fighter, PackedStringArray(["foot_l", "foot_r"]), 0.45, element_color(fighter), 0.22)
			Sound.play(&"whoosh", chest, 0.0, 0.1)

## A parry, told apart from a plain guard at a glance: a big stamp and a white ring around the parrier.
static func _parried(fighter: CharacterMovement) -> void:
	stamp(fighter, TURNED, InkKit.INK, 1.6, 0.7)
	Vfx.ring(fighter.global_position, 2.6, Color.WHITE, 0.4, 0.3)

## Flow spent: a red ring and a pillar of it off the fighter, for everyone to see.
static func _flow_burst(fighter: CharacterMovement, size: float) -> void:
	Vfx.ring(fighter.global_position, 1.6 * size, InkKit.SEAL, 0.5, 0.3)
	Vfx.burst(fighter.global_position + Vector3.UP, InkKit.SEAL, roundi(14 * size), 4.5, 0.1, 0.5, -3.0, Vector3.UP, 70.0)

## Steel guards and parries with the greatsword.
static func _draw_sword(fighter: Node3D, swinging: bool) -> void:
	for sword in fighter.find_children("*", "SteelGreatsword", true, false):
		(sword as SteelGreatsword).draw_sword(swinging)

## Back behind the guard once a blocked blow has gone through the arms.
static func _guard_again(fighter: CharacterMovement) -> void:
	var body_ref: WeakRef = weakref(fighter)
	fighter.get_tree().create_timer(0.3).timeout.connect(func() -> void:
		var body := body_ref.get_ref() as CharacterMovement
		var duel := Duelist.of(body) if body != null and body.is_inside_tree() else null
		if duel != null and duel.is_guarding():
			_act(rig_of(body), StringName("bend/gd_%s" % element_id(body)), 1.0, false, 0.08))

## A lesson's warning that a blow is coming: the whole fighter lights up, with a glint (TimingCues makes the sound).
static func forewarn(fighter: CharacterMovement) -> void:
	var rig := rig_of(fighter)
	if rig != null:
		rig.wash(Color(1.0, 0.93, 0.55, 0.45 if MatchSettings.reduce_flashes else 0.9), 0.12, 0.22)
	VfxSpawner.play_at("shared/heavy_glint", fighter.global_position + Vector3.UP * 1.5 - fighter.global_basis.z * 0.4, 1.3)

## A heavy is on its way: the red character over its fighter until it lands. Red means "can't be parried".
static func warn(user: Node3D, seconds: float) -> void:
	stamp(user, HEAVY, RED, 0.8, maxf(seconds - 0.12, 0.1))
	VfxSpawner.play_at("shared/heavy_glint", user.global_position + Vector3.UP * 1.3, 1.0)
	Sound.play(&"blade_ring", user.global_position + Vector3.UP, -9.0, 0.0)

static func return_leaves(user: Node3D, from: Vector3, direction: Vector3) -> void:
	VfxSpawner.play_at("%s/pop" % element_id(user), from, 1.3)
	VfxSpawner.play_at("%s/spray" % element_id(user), from, 1.4, direction)
	Sound.play(&"nova", from, -2.0, 0.05)
	_for_player(user, func() -> void: GameFeel.shake(0.3, from))

static func finisher_begins(user: Node3D, victim: Node3D, seconds: float) -> void:
	stamp(user, LAST, InkKit.INK, 1.5, minf(seconds, 0.8))
	Sound.play(&"blade_ring", user.global_position + Vector3.UP, 3.0, 0.0)
	var show := func() -> void:
		GameFeel.ink_world(1.0, seconds + 0.12, 0.0)
		GameFeel.fov_kick(-11.0, seconds + 0.2)
	_for_player(user, show)
	_for_player(victim, show)

static func finisher_lands(user: Node3D, victim: Node3D, color: Color) -> void:
	var at := victim.global_position if is_instance_valid(victim) else user.global_position - user.global_basis.z * 1.5
	VfxSpawner.play_at("shared/hit_ultimate", at + Vector3.UP, 1.9, -user.global_basis.z)
	Vfx.ring(at, 4.0, color, 0.45, 0.25, element_id(user))
	ElementFx.mark(element_id(user), at, 2.6)
	Sound.play(&"boulder_impact", at, 3.0, 0.0)
	var show := func() -> void:
		GameFeel.shake(0.9, at)
		GameFeel.rumble(1.0, 1.0, 0.35)
	_for_player(user, show)
	_for_player(victim, show)

## The blow bites: the attacker's own clip catches for an instant. Only the pose waits, never the game (D40).
static func bite(user: Node3D, seconds: float, heavy: bool) -> void:
	var rig := rig_of(user)
	if rig != null:
		rig.hold_pose(seconds)
	if heavy:
		_for_player(user, func() -> void:
			GameFeel.rumble(0.6, 0.6, 0.14))

## Draws one effect of a move ({id, s, dir, socket, h, hold...}, see DuelStrikeDefinition.effects) at `at`.
static func draw(user: Node3D, _forward: Vector3, effect: Dictionary, at: Vector3) -> void:
	if effect.has("socket"):
		at = VfxSockets.position_of(user, StringName(effect.socket))
	var id := String(effect.id)
	var size := float(effect.get("s", 1.0))
	if id == "spikes":
		Vfx.rock_spikes(at, size, int(effect.get("n", 5)), Color(0.45, 0.37, 0.28), float(effect.get("h", 1.8)), 0.55)
		return
	if id == "shake":
		GameFeel.shake(size, at)
		return
	var facing := _forward
	match String(effect.get("dir", "f")):
		"u": facing = Vector3.UP
		"b": facing = -_forward
		"n": facing = Vector3.ZERO
	var looping := VfxSpawner.load_recipe(id)
	if looping != null and looping.loop:
		var player := VfxSpawner.play_on(looping, user, StringName(effect.socket), size) if effect.has("socket") else VfxSpawner.play_at(id, at, size, facing)
		if player != null:
			player.create_tween().tween_callback(player.stop.bind(0.2)).set_delay(float(effect.get("hold", 0.45)))
		return
	if effect.has("h"):   # a column: its own width and height
		var recipe := VfxSpawner.load_recipe(id)
		var height := float(effect.h)
		VfxSpawner.play(recipe, Transform3D(Basis.from_scale(Vector3(size, height, size)), at))
		return
	VfxSpawner.play_at(id, at, size, facing)

## A brush stroke in `color` drawn by the named bones for `seconds`.
static func trail(fighter: Node3D, bones: PackedStringArray, seconds: float, color: Color, width: float) -> void:
	var rig := fighter.get_node_or_null("VisualRig")
	var skeletons := rig.find_children("*", "Skeleton3D", true, false) if rig != null else []
	if not skeletons.is_empty():
		InkTrail.follow(skeletons[0] as Skeleton3D, bones, seconds, color, width, element_id(fighter))

## A character brushed over the fighter's head: it lands like a stamp, stays a moment and dries.
static func stamp(fighter: Node3D, character: String, color: Color, size: float = 1.0, hold: float = 0.42) -> void:
	if fighter == null or not fighter.is_inside_tree():
		return
	var old := fighter.get_node_or_null("DuelStamp")
	if old != null:
		old.name = "DuelStampOld"
		old.queue_free()
	var label := Label3D.new()
	label.name = "DuelStamp"
	label.text = character
	label.font = InkKit.character_font()
	label.font_size = 160
	label.outline_size = 44
	label.modulate = color
	label.outline_modulate = InkKit.PAPER
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.pixel_size = 0.0034
	label.no_depth_test = true
	label.render_priority = 12
	label.outline_render_priority = 11
	fighter.add_child(label)
	label.position = Vector3.UP * HEAD
	label.scale = Vector3.ONE * size * 2.1
	var tween := label.create_tween()
	tween.tween_property(label, "scale", Vector3.ONE * size, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "scale", Vector3.ONE * size * 1.06, 0.05)
	tween.tween_property(label, "scale", Vector3.ONE * size, 0.07)
	tween.tween_interval(hold)
	tween.tween_property(label, "modulate:a", 0.0, 0.2)
	tween.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.2)
	tween.tween_callback(label.queue_free)

static func rig_of(fighter: Node3D) -> PlayerAnimationController:
	return fighter.get_node_or_null("VisualRig") as PlayerAnimationController if fighter != null and is_instance_valid(fighter) else null

static func element_id(fighter: Node) -> StringName:
	var abilities := fighter.get_node_or_null("AbilityController") as AbilityController if fighter != null else null
	var element := abilities.get_element() if abilities != null else null
	return element.element_id if element != null else &"air"

static func element_color(fighter: Node) -> Color:
	return ElementFx.color_of(element_id(fighter))

## The caught shot circles in the hand until it is thrown or fades.
static func _carry_energy(fighter: CharacterMovement) -> void:
	var glow := VfxSpawner.play_on(VfxSpawner.load_recipe("%s/windup" % element_id(fighter)), fighter, &"hand_r", 1.8)
	if glow == null:
		return
	glow.name = "HeldEnergy"
	var watch := glow.create_tween().set_loops()
	watch.tween_interval(0.05)
	watch.tween_callback(func() -> void:
		var duel := Duelist.of(fighter)
		if duel == null or not duel.is_holding():
			watch.kill()
			glow.stop(0.12))

## Where the fighter stood a moment ago, left behind as ink.
static func _afterimage(fighter: CharacterMovement) -> void:
	for step in range(4):
		VfxSpawner.play_at("shadow/flick", fighter.global_position + Vector3.UP * (0.4 + 0.4 * step), 0.9)
	VfxSpawner.play_at("shadow/pop", fighter.global_position + Vector3.UP, 1.0)

static func _act(rig: PlayerAnimationController, clip: StringName, speed: float, full: bool, start: float = 0.0) -> void:
	if rig != null:
		rig.play_action(clip, speed, full, start)

## Runs `what` only when `fighter` is the one played on this machine.
static func _for_player(fighter: Node, what: Callable) -> void:
	var body := fighter as CharacterMovement
	if body != null and is_instance_valid(body) and not body.net_puppet and body.get_node_or_null("PlayerInput") != null:
		what.call()
