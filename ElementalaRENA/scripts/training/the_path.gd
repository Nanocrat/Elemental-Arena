class_name ThePath
extends LessonDirector
## The Path (D91): six lessons in the Grand Dojo with Master Oru, from the first step to a real bout. Each function below is
## one lesson, top to bottom. Every task is done by the player against the live game rules; nothing is simulated.

## [name, one line for the lesson list and the loading screen]
const CHAPTERS: Array = [
	["First Steps", "Learn to move, jump and dodge."],
	["Open Hand", "Learn to attack, launch and fight in the air."],
	["Still Water", "Learn to block, parry and break a guard."],
	["Flow", "Learn what the three strokes on your screen do."],
	["Your Element", "Try every ability once."],
	["The Bout", "A real fight against Master Oru."],
]

func run() -> void:
	var index := clampi(MatchSettings.lesson, 0, CHAPTERS.size() - 1)
	open_scene()
	stage.fade_to(1.0, 0.0)
	places(7.0)
	await wait(0.15)
	stage.fade_to(0.0, 0.7)
	stage.title_card("Lesson %s" % ["one", "two", "three", "four", "five", "six"][index], CHAPTERS[index][0])
	shot(spot(9.0, 5.0, 10.0), spot(0.0, 1.6, 0.0), spot(6.5, 2.4, 5.0), spot(0.0, 1.2, -1.0), 3.6, 50.0)
	await wait(3.0)
	match index:
		0: await _first_steps()
		1: await _open_hand()
		2: await _still_water()
		3: await _flow()
		4: await _your_element()
		5: await _the_bout()
	MatchSettings.mark_lesson_done(index)
	_finish(index)

func _finish(index: int) -> void:
	open_scene()
	close_up(master, -0.8, 14.0)
	Sound.play(&"colosseum_gong", null, -4.0, 0.0)
	var camera := player.get_node_or_null("CameraRig") as ThirdPersonCamera
	if camera != null:
		camera.capture_on_click = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var last := index == CHAPTERS.size() - 1
	var options: Array[String] = ["Fight someone new" if last else "Next: %s" % CHAPTERS[index + 1][0], "This lesson again", "Main menu"]
	stage.choose("Lesson done", options, func(pick: int) -> void:
		if pick == 2 or (pick == 0 and last):
			arena._go_to_main_menu()
			return
		if pick == 0:
			MatchSettings.lesson = index + 1
		arena._rematch())

func key(action: String) -> String:
	return MatchHud.key_label(action)

# --- 1 ----------------------------------------------------------------------------------

func _first_steps() -> void:
	close_up(master)
	act(master, &"wait")
	await say("Welcome. I'm Oru. I'll teach you how to fight.", &"wait")
	if kit.get_element().element_id == &"earth":
		await _same_face()
	act(player, &"bow")
	wide()
	await say("First we bow. Then we fight.", &"bow")
	await task("Move", "Walk with %s %s %s %s. Look with the mouse. Hold %s to run." % [key("move_forward"), key("move_left"), key("move_back"), key("move_right"), key("sprint")],
		[goal("Look around", &"look", 3), goal("Run", &"sprint", 5)], stand)
	await task("Jump", "Press %s to jump. Press it again in the air to jump higher." % key("jump"),
		[goal("Jump twice in a row", &"air_jump", 2)], stand)
	open_scene()
	places(5.0)
	close_up(master)
	await say("Good. Now dodging. It gets you away from an attack.", &"point")
	await task("Dodge", "Press %s while you move." % key("dodge"), [goal("Dodge", &"dodge", 3)], stand)
	open_scene()
	places(3.4)
	close_up(master, 0.7)
	await say("Now I'll attack you. I flash, and you hear two low knocks. Dodge right then.", &"point")
	await task("Perfect dodge", "Listen for the two knocks, then press %s. I slow down, and you get a free hit with %s." % [key("dodge"), key("basic_attack")],
		[goal("Dodge at the last moment", &"still", 2), goal("Then hit me with %s" % key("basic_attack"), DuelMoveset.ANSWER)], heavy)
	open_scene()
	places(3.4)
	wide()
	await say("Well done. That was the hardest part of today.", &"nod")

## An Earth student and Master Oru are the same man to look at.
func _same_face() -> void:
	close_up(player, 0.8)
	await say("...Why do you have my face?", &"", STUDENT)
	close_up(master, -0.8)
	await say("I've had it for sixty years. Why do you have mine?", &"wait")
	close_up(player, -0.8)
	await say("So who had it first?", &"", STUDENT)
	close_up(master, 0.8)
	await say("Me. You got the good knees.", &"talk")

const STUDENT: String = "You"

# --- 2 ----------------------------------------------------------------------------------

func _open_hand() -> void:
	close_up(master)
	await say("Today you get to hit me. Four quick hits make a combo.", &"wait")
	await task("Combo", "Press %s four times, one after another." % key("basic_attack"),
		[goal("Finish the combo", &"light_4", 2)], stand)
	open_scene()
	places(3.0)
	close_up(master, -0.8)
	await say("Hold the button for a heavy hit. It's slow, but strong.", &"point")
	await task("Heavy hit", "Hold %s." % key("basic_attack"), [goal("Land a heavy hit", DuelMoveset.HEAVY)], stand)
	await task("Launch", "Press %s twice, then hold it. I go flying." % key("basic_attack"), [goal("Launch me", DuelMoveset.RISE)], stand)
	open_scene()
	places(3.0)
	close_up(master, 0.8)
	await say("When I'm in the air, press jump. You'll fly right up to me.", &"beckon")
	var down := DuelMoveset.FALL
	if kit.get_ability(DuelMoveset.FALL) == null:
		var combo := player.get_node("BasicAttackComboController") as BasicAttackComboController
		down = combo.combo_definition.air_charge_attack.ability_id
	await task("Air combo", "Launch me, then press %s to follow. Hit me up there with %s." % [key("jump"), key("basic_attack")],
		[goal("Follow me up", &"chase"), goal("Hit me in the air", &"light_air")], stand)
	await task("Slam", "Press %s twice to jump high, then hold %s to slam down." % [key("jump"), key("basic_attack")],
		[goal("Slam down", &"slam" if down != DuelMoveset.FALL else down)], stand)
	open_scene()
	places(3.4)
	wide()
	await say("Ow. Good. Next time, I hit back.", &"nod")

# --- 3 ----------------------------------------------------------------------------------

func _still_water() -> void:
	close_up(master)
	act(master, &"bend/gd_earth")
	await say("Today I hit you. Hold your guard to block.", &"")
	await task("Block", "Hold %s and look at me. You take much less damage." % key("catch"), [goal("Block a hit", &"blocked", 2)], strike)
	open_scene()
	places(3.0)
	close_up(master, 0.8)
	act(master, &"bend/pr_earth")
	await say("Now the better way: a parry. Press guard just before I hit you, and my hit goes back to me.", &"")
	await task("Parry", "I flash and you hear a ting. Press %s right then." % key("catch"), [goal("Parry a hit", &"parried", 2)], strike_with_cue)
	open_scene()
	places(11.0)
	wide()
	await say("It works on things I throw, too.", &"both")
	await task("Send it back", "Press %s on the ting. The stone flies back to me." % key("catch"), [goal("Parry a stone", &"parried_shot")], throw_stones)
	open_scene()
	places(3.2)
	close_up(master, -0.8)
	await say("One warning. Two low knocks mean you can't parry it. Dodge instead.", &"point")
	await say("Last thing. Under your health is a thin line called Balance. Heavy hits empty it. When mine is empty, finish me.", &"beckon")
	await task("Break my guard", "Hit me with heavy hits (hold %s). When I stumble, step in and press %s." % [key("basic_attack"), key("basic_attack")],
		[goal("Empty my Balance", &"broken"), goal("Finish me", DuelMoveset.FINISHER)], guard_up)
	open_scene()
	places(3.4)
	wide()
	act(player, &"bow")
	await say("Very good. Now help me find my shoe.", &"nod")

# --- 4 ----------------------------------------------------------------------------------

func _flow() -> void:
	close_up(master)
	await say("See the three strokes above your abilities? That is Flow. You fill it by fighting well.", &"wait")
	await task("Fill two strokes", "Hit me with different attacks and abilities. Using the same one again and again gives nothing.",
		[measured("Fill two strokes", 2, func() -> int: return duel.flow_strokes())], strike)
	open_scene()
	places(5.0)
	close_up(master, -0.8)
	await say("One stroke lets you use an ability again before it's ready.", &"point")
	duel.flow = 3.0
	await task("Use it again", "Press %s, then press it again right away." % key("special_ability"), [goal("Use an ability early", &"overdraw")], _keep_flow)
	open_scene()
	places(3.0)
	close_up(master, 0.8)
	await say("Two strokes set you free when you're stuck in a combo. I'll hold you. Break out.", &"beckon")
	duel.flow = 3.0
	await task("Break free", "When you can't move, press %s." % key("catch"), [goal("Break free", &"free")], hold_fast)
	open_scene()
	places(3.4)
	wide()
	await say("Use it to attack, or save it to escape. You choose.", &"nod")

func _keep_flow(delta: float) -> void:
	stand(delta)
	if duel.flow_strokes() < 1:
		duel.flow = 1.0

# --- 5 ----------------------------------------------------------------------------------

## [what the master says, the task's help, its goal, how much, how far along, the drill]
func _passive_lesson() -> Array:
	var passive := ElementPassive.of(player)
	match kit.get_element().element_id:
		&"fire":
			return ["When you're hit, part of your health glows. Hit back fast and you get it back.",
				"Let me hit you. Then hit me before the glow is gone.", "Hit back while it glows", 3, &"smoulder", strike]
		&"water":
			return ["Your tide goes up and down. High tide: you hit harder. Low tide: you heal.",
				"Every ability changes the tide. Use a few.", "Change the tide", 2, &"tide", stand]
		&"earth":
			return ["Stone plates grow on you while you stand on the ground. Each one blocks a heavy hit.",
				"Stay on the ground and let me hit you.", "Block a hit with a plate", 1, &"plate", heavy]
		&"air":
			return ["Hit someone in the air and you can jump again. You never have to land.",
				"Jump, hit me, then jump again.", "Hit me in the air", 2, func() -> int: return (passive as NeverLandPassive).breaths, stand]
		&"lightning":
			return ["Move between your hits. Each hit from a new place strikes twice.",
				"Hit me, move a few steps, hit me again.", "Fill your charge", 3,
				func() -> int: return floori((passive as NeverTwicePassive).charge * 3.0 + 0.05), stand]
		&"shadow":
			return ["You hit much harder from behind.",
				"I won't turn around. Hit me in the back.", "Hit me from behind", 3, &"back", _look_away]
	return ["Fighting heats up your sword. When it glows white, it cuts through a guard.",
		"Hit me, or block my hits, until the sword glows.", "Heat up the sword", 1,
		func() -> int: return 1 if (passive as WhiteHotPassive).is_hot() else 0, strike]

func _your_element() -> void:
	var element := kit.get_element()
	close_up(master)
	if element.element_id == &"earth":
		await say("Earth. Good choice. The best one, if you ask me.", &"talk")
	else:
		await say("%s. Let's see what you can do." % element.display_name, &"talk")
	var lesson := _passive_lesson()
	await say(lesson[0], &"both")
	var first: Dictionary = goal(lesson[2], lesson[4], lesson[3]) if lesson[4] is StringName else measured(lesson[2], lesson[3], lesson[4])
	_watch_passive()
	await task(element.passive_name, lesson[1], [first], lesson[5])
	open_scene()
	places(7.0)
	close_up(master, -0.8)
	await say("Now your abilities. Try each one on me.", &"beckon")
	for slot: StringName in [&"q", &"e", &"r", &"f", &"c", &"rmb"]:
		var move := kit.get_ability(slot)
		if move == null:
			continue
		kit.reset_cooldowns()
		await task(move.display_name, PlainMoves.of(move), [goal("Press %s" % slot_key(slot), StringName("use_%s" % move.ability_id))], _fresh_kit)
	open_scene()
	places(7.0)
	close_up(master, 0.8)
	var last := kit.get_ability(&"x")
	await say("One left: your ultimate. It charges while you fight. In the air, it's a different one.", &"both")
	kit.set_ultimate_charge(AbilityController.ULTIMATE_MAX)
	await task(last.display_name, PlainMoves.of(last), [goal("Press %s" % key("ultimate"), &"ultimate")], stand)
	await wait(2.6)
	open_scene()
	places(3.4)
	wide()
	await say("I'm fine. Give me a moment.", &"wait")

func slot_key(slot: StringName) -> String:
	for action: String in PlayerInput.ABILITY_ACTIONS:
		if PlayerInput.ABILITY_ACTIONS[action] == slot:
			return key(action)
	return String(slot).to_upper()

func _fresh_kit(delta: float) -> void:
	stand(delta)
	_since_fresh += delta
	if _since_fresh > 3.0:
		_since_fresh = 0.0
		kit.reset_cooldowns()

var _since_fresh: float = 0.0

func _look_away(_delta: float) -> void:
	brain.movement.set_move_direction(Vector3.ZERO)
	master.aim_forward = -toward_player
	master.face_direction(-toward_player, 0.3)

## Goals the passives have no signal for: read off the hits and casts as they happen.
func _watch_passive() -> void:
	var passive := ElementPassive.of(player)
	duel.landed.connect(func(_move: AbilityDefinition) -> void:
		if passive is RekindlePassive and (passive as RekindlePassive).smoulder > 0.5:
			note(&"smoulder")
		if UnseenPassive.is_behind(player, master):
			note(&"back"))
	kit.ability_started.connect(func(move: AbilityDefinition) -> void:
		if passive is TidesPassive and not move.basic_attack:
			note(&"tide"))
	if passive is PlatesPassive:
		_plates = (passive as PlatesPassive).plates
		ticked.connect(func() -> void:
			var now := (passive as PlatesPassive).plates
			if now < _plates:
				note(&"plate")
			_plates = now)

var _plates: int = 0

# --- 6 ----------------------------------------------------------------------------------

func _the_bout() -> void:
	close_up(master)
	await say("No more lessons. Today we fight for real.", &"wait")
	act(player, &"bow")
	wide()
	await say("Block, parry, dodge. Use everything you know.", &"bow")
	var won := false
	while not won:
		won = await _fight()
		open_scene()
		places(3.4)
		if won:
			break
		close_up(master)
		await say(["Get up. Watch me first, then attack.", "Again. My heavy hits are slow. Dodge them.", "So close. Wait for my mistake."][_losses % 3], &"beckon")
		_losses += 1
	close_up(master, -0.7)
	await say("You won. I have nothing left to teach you.", &"talk")
	act(player, &"bow")
	wide()
	await say("Now go and fight the others. Good luck.", &"bow")

var _losses: int = 0

func _fight() -> bool:
	close_scene()
	_bout = true
	for body: CharacterMovement in [player, master]:
		var health := HealthComponent.find_on(body)
		health.set_health(health.maximum_health)
	kit.reset_cooldowns()
	brain.apply_difficulty(1 if _losses == 0 else 0)
	brain.active = true
	_plates_off(false)
	var result := {"over": false, "won": false}
	var mine := func() -> void: result.over = true
	var theirs := func() -> void:
		result.over = true
		result.won = true
	HealthComponent.find_on(player).depleted.connect(mine, CONNECT_ONE_SHOT)
	HealthComponent.find_on(master).depleted.connect(theirs, CONNECT_ONE_SHOT)
	while not result.over:
		await ticked
	HealthComponent.find_on(player).depleted.disconnect(mine) if HealthComponent.find_on(player).depleted.is_connected(mine) else null
	HealthComponent.find_on(master).depleted.disconnect(theirs) if HealthComponent.find_on(master).depleted.is_connected(theirs) else null
	while arena.state != ArenaMatch.State.FIGHTING:   # the match gets the fallen one back up
		await ticked
	_bout = false
	brain.active = false
	_plates_off(true)
	return result.won
