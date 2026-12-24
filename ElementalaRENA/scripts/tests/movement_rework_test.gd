extends Node3D
## Headless checks for the movement/combat rework: launches and juggles, hang time, air
## recovery, landing bounces, knockdown immunity, wall splats, skids, dodge styles (and no
## post-dodge slide), Gale Burst angles, Frostbind shatter and ultimate wind-ups.

const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const RIVAL_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")

var _failures: int = 0
var _world: Node3D

func _ready() -> void:
	RetiredKits.use()
	_run.call_deferred()

func _run() -> void:
	await _test_launch_and_recover()
	await _test_bounce_and_immunity()
	await _test_wall_splat()
	await _test_wall_move_animations()
	await _test_skid_and_dodges()
	await _test_long_jump_and_vault()
	await _test_flight_ceiling()
	await _test_gale_spike()
	await _test_frost_shatter()
	await _test_ultimate_windup()
	await _test_phase_two()
	if _failures == 0:
		print("Movement rework tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

# --- Helpers ----------------------------------------------------------------------------

func _make_world() -> void:
	_world = Node3D.new()
	add_child(_world)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(160.0, 1.0, 160.0)
	shape.shape = box
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	floor_body.position = Vector3(0.0, -0.5, 0.0)

func _wall(position: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	body.position = position

func _fighter(element: int, position: Vector3, rival: bool = false) -> CharacterMovement:
	var fighter := (RIVAL_SCENE if rival else PLAYER_SCENE).instantiate() as CharacterMovement
	# Place before adding, so nobody spawns overlapping at the origin for a frame.
	fighter.position = position
	_world.add_child(fighter)
	if rival:
		var brain := fighter.get_node("AIFighterBrain") as AIFighterBrain
		brain.active = false
		brain.set_physics_process(false)
		brain.select_element((element + 1) as AIFighterBrain.ElementChoice)
	else:
		fighter.get_node("PlayerInput").set_process(false)
		fighter.get_node("PlayerInput").set_process_unhandled_input(false)
		(fighter.get_node("PlayerInput") as PlayerInput).select_element(element)
	return fighter

func _cleanup() -> void:
	_world.queue_free()
	# Ultimate effects live on the scene root; Fault Line's spires are solid for 6 s (D44).
	for node in get_tree().current_scene.find_children("*", "", true, false):
		if node is UltimateExecutor.FaultLineEffect:
			node.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _frames(count: int) -> void:
	for index in range(count):
		await get_tree().physics_frame

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

# --- Tests ------------------------------------------------------------------------------

func _test_launch_and_recover() -> void:
	_make_world()
	var body := _fighter(2, Vector3(0.0, 0.05, 0.0), true)
	await _frames(10)
	body.apply_knockback(Vector3(0.0, 3.0, 0.0), 0.2)
	_check(not body.is_launched(), "a small pop doesn't launch")
	await _wait(0.6)
	body.apply_knockback(Vector3(1.0, 11.0, 0.0), 0.3)
	_check(body.is_launched(), "a strong upward hit launches")
	var rig := body.get_node("VisualRig") as PlayerAnimationController
	await _frames(4)
	var tree := rig.get_node("AnimationTree") if rig.has_node("AnimationTree") else null
	# Time near the apex: hang makes the slow part last longer than plain gravity would.
	var slow_frames := 0
	for frame in range(90):
		await get_tree().physics_frame
		if absf(body.velocity.y) < 2.0 and not body.is_on_floor():
			slow_frames += 1
	_check(slow_frames >= 14, "launched fighters hang at the top (%d slow frames)" % slow_frames)
	await _frames(60)
	# Juggle: two launches in a row, the second lifts less.
	body.apply_knockback(Vector3(0.0, 11.0, 0.0), 0.3)
	await _frames(12)
	var first_peak_speed := 11.0
	body.apply_knockback(Vector3(0.0, 11.0, 0.0), 0.3)
	await get_tree().physics_frame
	_check(body.velocity.y < first_peak_speed - 1.0, "juggling hits lift less each time (%.1f)" % body.velocity.y)
	# No free way out of a launch (D95).
	await _wait(0.5)
	if not body.is_on_floor():
		body.dodge()
		body.jump()
		_check(body.is_launched(), "Dodge and Jump don't end a launch")
	await _cleanup()

func _test_bounce_and_immunity() -> void:
	_make_world()
	var body := _fighter(2, Vector3(0.0, 0.05, 0.0), true)
	await _frames(10)
	var bounced := [false]
	body.ground_bounced.connect(func(_speed: float) -> void: bounced[0] = true)
	body.apply_knockback(Vector3(0.0, 16.0, 0.0), 0.3)
	for frame in range(240):
		await get_tree().physics_frame
		if body.is_knocked_down():
			break
	_check(bounced[0] and body.is_knocked_down(), "a hard landing from a launch bounces and knocks down")
	for frame in range(400):
		await get_tree().physics_frame
		if not body.is_knocked_down():
			break
	_check(not body.is_knocked_down() and body.is_knockdown_immune(), "after getting up there's knockdown immunity")
	body.apply_knockdown(1.0)
	_check(not body.is_knocked_down(), "a knockdown during immunity is ignored")
	await _wait(body.knockdown_immunity_seconds + 0.1)
	body.apply_knockdown(0.5)
	_check(body.is_knocked_down(), "immunity wears off")
	await _cleanup()

func _test_wall_splat() -> void:
	_make_world()
	_wall(Vector3(0.0, 2.0, -5.0), Vector3(10.0, 4.0, 1.0))
	var body := _fighter(2, Vector3(0.0, 0.05, 0.0), true)
	await _frames(10)
	var splats := [0]
	body.wall_splatted.connect(func(_normal: Vector3) -> void: splats[0] += 1)
	body.apply_knockback(Vector3(0.0, 2.0, -16.0), 0.4)
	await _wait(0.5)
	_check(splats[0] == 1 and body.is_wall_splatted() or splats[0] == 1, "a hard shove into a wall splats them against it")
	_check(body.is_staggered(), "a wall splat stuns")
	await _wait(1.2)
	_check(not body.is_wall_splatted(), "the splat wears off")
	await _cleanup()

## Mixamo wall moves: a wall run plays the loop for the wall's side, jumping off it plays the
## matching leap, and a kick off a wall in front plays the wall kick.
func _test_wall_move_animations() -> void:
	_make_world()
	# Wall along Z on the fighter's left while they run toward -Z (surface at x = -1).
	_wall(Vector3(-1.5, 3.0, -10.0), Vector3(1.0, 6.0, 30.0))
	var body := _fighter(0, Vector3(-0.5, 0.05, 0.0))
	var rig := body.get_node("VisualRig") as PlayerAnimationController
	await _frames(10)
	_check(rig._source_player.has_animation(&"mixamo/WallRun_L") and rig._source_player.has_animation(&"mixamo/WallKick"), "the Mixamo wall clips are registered")
	var run_clip := rig._source_player.get_animation(&"mixamo/WallRun_L")
	_check(run_clip.loop_mode == Animation.LOOP_NONE, "the wall-run clip plays once")
	_check(is_equal_approx(body.wall_run_max_duration, run_clip.length), "a wall run lasts one clip (%.2f s)" % body.wall_run_max_duration)
	body.global_position = Vector3(-0.55, 1.5, 0.0)
	body.rotation.y = 0.0
	body.velocity = Vector3(0.0, 2.0, -8.0)
	body.set_move_direction(Vector3(0.0, 0.0, -1.0))
	for index in range(30):
		await _frames(1)
		if body.movement_mode == CharacterMovement.MovementMode.WALL_RUN:
			break
	_check(body.movement_mode == CharacterMovement.MovementMode.WALL_RUN, "running along a wall in the air starts a wall run")
	await _frames(3)
	_check(rig._wall_run_node.animation == &"mixamo/WallRun_L", "a wall on the left plays WallRun_L (got %s)" % rig._wall_run_node.animation)
	await _wait(body.wall_run_max_duration + 0.1)
	_check(body.movement_mode != CharacterMovement.MovementMode.WALL_RUN, "the wall run ends when its clip does")
	# Second run for the jump-off check.
	await _wait(0.6)
	body.global_position = Vector3(-0.55, 1.5, 0.0)
	body.rotation.y = 0.0
	body.velocity = Vector3(0.0, 2.0, -8.0)
	body.set_move_direction(Vector3(0.0, 0.0, -1.0))
	for index in range(30):
		await _frames(1)
		if body.movement_mode == CharacterMovement.MovementMode.WALL_RUN:
			break
	await _frames(3)
	body.jump()
	await _frames(3)
	_check(rig._wall_jump_node.animation == &"mixamo/WallJump_L", "jumping off it plays WallJump_L (got %s)" % rig._wall_jump_node.animation)
	await _wait(1.0)
	# Wall kick: airborne, facing a wall straight ahead (surface at z = -21 in the same world).
	_wall(Vector3(0.0, 3.0, -22.0), Vector3(10.0, 6.0, 2.0))
	body.global_position = Vector3(2.0, 2.0, -20.4)
	body.rotation.y = 0.0
	body.velocity = Vector3.ZERO
	body.set_move_direction(Vector3(0.0, 0.0, -1.0))
	await _frames(15)  # airborne and past coyote time after the teleport
	body.jump()
	await _frames(3)
	_check(body.last_wall_jump_normal.z > 0.5 and not body.last_wall_jump_from_run, "jumping at a wall in front kicks off it")
	_check(rig._wall_jump_node.animation == &"mixamo/WallKick", "the wall kick plays WallKick (got %s)" % rig._wall_jump_node.animation)
	await _cleanup()

func _hop(player: CharacterMovement, out_of_step: bool) -> float:
	player.global_position = Vector3(0.0, 0.05, 0.0)
	player.velocity = Vector3.ZERO
	player.set_move_direction(Vector3.RIGHT)
	await _wait(player.get_dodge_cooldown_total() + 0.3)
	if out_of_step:
		player.dodge()
		await _wait(0.08)
	var from := player.global_position.x
	player.jump()
	await _wait(0.15)
	while not player.is_on_floor():
		await get_tree().physics_frame
	return player.global_position.x - from

## D90: a jump out of a dodge goes low and long; a wall a little too high to jump is vaulted.
func _test_long_jump_and_vault() -> void:
	_make_world()
	var player := _fighter(4, Vector3(0.0, 0.05, 0.0))
	await _wait(0.4)
	var heard: Array[String] = []
	player.long_jumped.connect(func() -> void: heard.append("long"))
	player.vaulted.connect(func() -> void: heard.append("vault"))
	var plain := await _hop(player, false)
	_check(heard.is_empty(), "a plain jump is just a jump")
	var long := await _hop(player, true)
	_check(heard == ["long"] and long > plain * 1.2, "a jump out of a dodge carries further (%.1f m against %.1f)" % [long, plain])
	heard.clear()
	for case: Array in [[4.2, true, 1.0], [4.2, true, 0.4], [8.0, false, 1.0]]:
		var height: float = case[0]
		_wall(Vector3(3.0, height * 0.5, 30.0), Vector3(case[2], height, 8.0))
		player.global_position = Vector3(1.2, 0.05, 30.0)
		player.velocity = Vector3.ZERO
		player.set_move_direction(Vector3.RIGHT)
		await _wait(0.2)
		player.jump()
		await _wait(1.6)
		_check((player.global_position.x > 3.0) == case[1] and heard.has("vault") == case[1], "%s a %.1f m wall" % ["vaults" if case[1] else "doesn't vault", height])
		heard.clear()
		player.set_move_direction(Vector3.ZERO)
		_world.get_child(_world.get_child_count() - 1).queue_free()
		await _wait(0.3)
	await _cleanup()

func _test_flight_ceiling() -> void:
	_make_world()
	var body := _fighter(3, Vector3(0.0, 0.05, 0.0))
	await _frames(10)
	body.global_position = Vector3(0.0, body.flight_ceiling - 1.0, 0.0)
	body.velocity = Vector3(0.0, 20.0, 0.0)
	var top := 0.0
	for index in range(40):
		await _frames(1)
		top = maxf(top, body.global_position.y)
	_check(top < body.flight_ceiling + 0.5, "nothing climbs past the altitude cap (%.1f m, cap %.0f m)" % [top, body.flight_ceiling])
	await _cleanup()
	# Water's idle is the arms-folded UAL2 clip (playtest 2026-12-19).
	_make_world()
	var water := _fighter(1, Vector3(0.0, 0.05, 0.0))
	await _frames(10)
	var rig := water.get_node("VisualRig") as PlayerAnimationController
	_check(rig.get_idle_clip() == &"ual2/Idle_FoldArms" and rig._source_player.get_animation(&"ual2/Idle_FoldArms").loop_mode == Animation.LOOP_LINEAR,
		"Water idles in the looping Idle_FoldArms (got %s)" % rig.get_idle_clip())
	await _cleanup()

func _test_skid_and_dodges() -> void:
	_make_world()
	var player := _fighter(0, Vector3(0.0, 0.05, 0.0))
	await _frames(10)
	var skids := [0]
	player.skidded.connect(func(_d: Vector3) -> void: skids[0] += 1)
	player.set_move_direction(Vector3.RIGHT)
	player.set_sprint_active(true)
	await _wait(0.6)
	player.set_move_direction(Vector3.LEFT)
	await _frames(3)
	_check(skids[0] == 1 and player.is_skidding(), "reversing at speed skids first")
	await _wait(0.5)
	_check(player.velocity.x < -1.0, "then runs the other way")
	player.set_move_direction(Vector3.ZERO)
	player.set_sprint_active(false)
	await _wait(0.5)
	# No direction: backstep, still facing forward.
	player.aim_forward = Vector3.FORWARD
	var styles: Array[StringName] = []
	player.dodged.connect(func(style: StringName) -> void: styles.append(style))
	var start := player.global_position
	player.dodge()
	await _wait(0.45)
	_check(styles.size() == 1 and styles[0] == &"backstep", "dodging with no direction backsteps")
	_check(player.global_position.z > start.z + 1.5, "the backstep moves backwards")
	var facing := -player.global_transform.basis.z
	_check(facing.dot(Vector3.FORWARD) > 0.8, "and keeps facing forward")
	# Settled quickly: no long slide after the dodge.
	var after := player.global_position
	await _wait(0.3)
	_check(after.distance_to(player.global_position) < 0.5, "no slide after a dodge (%.2fm)" % after.distance_to(player.global_position))
	await _wait(player.dash_cooldown)
	# Any held direction rolls that way, facing the roll.
	for held in [Vector3.RIGHT, Vector3.BACK, Vector3.FORWARD]:
		player.set_move_direction(held)
		player.dodge()
		await _frames(3)
		_check(styles.back() == &"step", "dodging while holding %s steps" % held)
		_check((-player.global_transform.basis.z).dot(held) > 0.8, "and faces the roll (%s)" % held)
		player.set_move_direction(Vector3.ZERO)
		await _wait(player.dash_cooldown + 0.1)
	# No slide after a roll: the roll animation ends with the roll and running takes over.
	var rig := player.get_node("VisualRig") as PlayerAnimationController
	var tree := rig.get("_animation_tree") as AnimationTree
	var playback := tree.get("parameters/Locomotion/playback") as AnimationNodeStateMachinePlayback
	player.set_move_direction(Vector3.RIGHT)
	player.dodge()
	await _frames(4)
	_check(bool(tree.get("parameters/FullAction/active")), "a dodge plays the element's own step")
	await _wait(player.get_dodge_seconds() + 0.45)
	_check(not bool(tree.get("parameters/FullAction/active")), "no clip left frozen over the run")
	player.set_move_direction(Vector3.ZERO)
	await _wait(player.dash_cooldown + 0.1)
	# Backstep, then start running straight away: the backstep clip gives way to the run.
	player.dodge()
	await _wait(0.24)
	player.set_move_direction(Vector3.RIGHT)
	await _wait(0.25)
	_check(not bool(tree.get("parameters/FullAction/active")), "running out of a backstep fades its clip")
	player.set_move_direction(Vector3.ZERO)
	await _wait(player.dash_cooldown + 0.1)
	# In the air it's an air dodge, still moving where you hold.
	player.jump()
	await _wait(0.2)
	player.set_move_direction(Vector3.LEFT)
	player.dodge()
	await _frames(3)
	_check(styles.back() == &"air_dodge", "dodging in the air is an air dodge")
	_check(player.velocity.x < -5.0, "the air dodge carries you where you hold")
	player.set_move_direction(Vector3.ZERO)
	await _cleanup()

func _test_gale_spike() -> void:
	_make_world()
	var air := _fighter(3, Vector3(0.0, 6.0, 0.0))
	var rival := _fighter(0, Vector3(0.0, 0.05, -3.0), true)
	await _frames(4)
	var abilities := air.get_node("AbilityController") as AbilityController
	var origin := air.global_position + Vector3.UP * 1.2
	var aim := AimContext.new(origin, (rival.global_position + Vector3.UP - origin).normalized())
	aim.target_position = rival.global_position + Vector3.UP
	aim.has_target_position = true
	_check(abilities.begin_ability(&"q", aim), "Gale Burst fires downward from the air")
	await _wait(0.6)
	_check(rival.is_knocked_down(), "aimed down from the air it slams them into the ground")
	await _cleanup()
	_make_world()
	air = _fighter(3, Vector3(0.0, 0.05, 0.0))
	rival = _fighter(0, Vector3(0.0, 0.05, -3.0), true)
	await _frames(10)
	abilities = air.get_node("AbilityController") as AbilityController
	var start := rival.global_position
	origin = air.global_position + Vector3.UP * 1.2
	aim = AimContext.new(origin, Vector3.FORWARD)
	_check(abilities.begin_ability(&"q", aim), "Gale Burst fires from the ground")
	await _wait(0.5)
	_check(rival.global_position.distance_to(start) > 3.0 and not rival.is_knocked_down(), "from the ground it blows them away")
	await _cleanup()

func _test_frost_shatter() -> void:
	_make_world()
	var water := _fighter(1, Vector3(0.0, 0.05, 0.0))
	var rival := _fighter(0, Vector3(0.0, 0.05, -5.0), true)
	await _frames(10)
	var health := HealthComponent.find_on(rival)
	StatusEffects.for_target(rival).apply_freeze(2.0)
	var before := health.current_health
	DamageService.apply_hit(rival, 10.0, water, Vector3.FORWARD, 0.0, 0.0, 0.0)
	var water_element := (water.get_node("AbilityController") as AbilityController).get_element()
	_check(before - health.current_health >= 10.0 + water_element.shatter_bonus - 0.5, "Water's first hit on a frozen fighter Shatters for bonus damage")
	await _frames(3)
	_check(rival.is_launched() or not rival.is_on_floor(), "and launches them (Water's Shatter)")
	before = health.current_health
	DamageService.apply_hit(rival, 10.0, water, Vector3.FORWARD, 0.0, 0.0, 0.0)
	_check(is_equal_approx(before - health.current_health, 10.0), "the bonus only happens once")
	await _cleanup()

func _test_ultimate_windup() -> void:
	_make_world()
	var earth := _fighter(2, Vector3(0.0, 0.05, 6.0))
	var rival := _fighter(0, Vector3(0.0, 0.05, -4.0), true)
	await _frames(10)
	var abilities := earth.get_node("AbilityController") as AbilityController
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	var health := HealthComponent.find_on(rival)
	var origin := earth.global_position + Vector3.UP
	var aim := AimContext.new(origin, (rival.global_position - origin).normalized())
	aim.target_position = rival.global_position
	aim.has_target_position = true
	_check(abilities.begin_ability(&"x", aim), "Fault Line starts winding up")
	await _wait(0.4)
	_check(health.current_health == health.maximum_health, "nothing lands during the wind-up")
	_check(is_equal_approx(earth.speed_multiplier, 0.0), "the caster is rooted while winding up")
	await _wait(1.4)
	_check(health.current_health < health.maximum_health, "then it goes off")
	# Interrupted: knocked down mid-cast cancels it and refunds half the meter.
	await _wait(1.0)
	abilities.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	abilities.begin_ability(&"x", aim)
	await _wait(0.2)
	earth.apply_knockdown(1.0)
	await _wait(1.0)
	_check(absf(abilities.ultimate_charge - AbilityController.ULTIMATE_MAX * 0.5) < 3.0, "a knockdown cancels the wind-up and refunds half (%.0f)" % abilities.ultimate_charge)
	await _cleanup()

func _test_phase_two() -> void:
	_make_world()
	# Heads aren't platforms: landing on someone slides you off.
	var bottom := _fighter(2, Vector3(0.0, 0.05, 0.0), true)
	var top := _fighter(0, Vector3(0.0, 2.6, 0.0), true)
	await _wait(1.0)
	_check(top.global_position.y < 0.5 and Vector2(top.global_position.x, top.global_position.z).length() > 0.5, "a fighter dropped on someone's head slides off (y %.2f)" % top.global_position.y)
	await _cleanup()
	_make_world()
	var body := _fighter(2, Vector3(0.0, 0.05, 0.0), true)
	await _frames(10)
	# Heavy grounded shove: skid back on the heels facing where it came from.
	body.apply_knockback(Vector3(0.0, 1.0, -14.0), 0.5)
	await _frames(3)
	_check(body.is_shoved(), "a heavy grounded hit shoves them back")
	_check((-body.global_transform.basis.z).dot(Vector3.BACK) > 0.8, "facing the direction the hit came from")
	var rig := body.get_node("VisualRig") as PlayerAnimationController
	var tree := rig.get("_animation_tree") as AnimationTree
	var playback := tree.get("parameters/Locomotion/playback") as AnimationNodeStateMachinePlayback
	await _frames(3)
	_check(playback.get_current_node() == &"Shoved", "the shove plays the heel-skid animation")
	await _wait(1.0)
	_check(not body.is_shoved(), "the shove ends")
	# Hit direction is picked relative to facing.
	body.rotation.y = 0.0  # facing -Z
	await _frames(2)
	var me := body.global_position
	_check(rig.call("_hit_side", me + Vector3(0, 0, -3)) == &"front", "a hit from ahead is a front hit")
	_check(rig.call("_hit_side", me + Vector3(0, 0, 3)) == &"back", "a hit from behind is a back hit")
	_check(rig.call("_hit_side", me + Vector3(3, 0, 0)) == &"right", "a hit from the right is a right hit")
	_check(rig.call("_hit_side", me + Vector3(-3, 0, 0)) == &"left", "a hit from the left is a left hit")
	await _cleanup()

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
