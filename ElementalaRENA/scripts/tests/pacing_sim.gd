extends Node3D
## AI-vs-AI pacing simulation (Phase 3 tuning tool, not a pass/fail suite). Plays every element
## pairing on Stone Arena with two Hard AIs and prints round length, damage, ultimates and
## winners, so pacing changes are measured instead of guessed.
## Run fast with: $GV --headless --fixed-fps 60 --path . res://scenes/tests/pacing_sim.tscn -- --rounds=2
## (`--fixed-fps` makes each frame step 1/60 s however fast the machine is.)

const ARENA: PackedScene = preload("res://scenes/arenas/duel_arena.tscn")
const AI_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
## A round still going after this long (game seconds) is called a draw.
const ROUND_LIMIT: float = 180.0

var _rounds_per_pair: int = 2
## `--only=<element id>`: play just that element's pairings (quicker tuning runs).
var _only: int = -1
## `--shard=<i>/<n>`: play every n-th pairing from the i-th, so n runs side by side cover them all once.
var _shard: int = 0
var _shards: int = 1
var _results: Array = []

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rounds="):
			_rounds_per_pair = maxi(int(arg.trim_prefix("--rounds=")), 1)
		if arg.begins_with("--only="):
			_only = MatchSettings.ELEMENT_IDS.find(StringName(arg.trim_prefix("--only=")))
		if arg.begins_with("--shard="):
			_shard = int(arg.trim_prefix("--shard=").get_slice("/", 0))
			_shards = maxi(int(arg.get_slice("/", 1)), 1)
	MatchSettings.training_mode = false
	var pairing := -1
	var names := MatchSettings.ELEMENT_NAMES
	for a in range(names.size()):
		for b in range(a, names.size()):
			if _only >= 0 and a != _only and b != _only:
				continue
			pairing += 1
			if pairing % _shards != _shard:
				continue
			for round_index in range(_rounds_per_pair):
				# Alternate sides so spawn position doesn't favour one element.
				var swap := round_index % 2 == 1
				await _play(b if swap else a, a if swap else b)
	_report()
	get_tree().quit(0)

## One round: element `left` vs element `right`. Appends a result dictionary.
func _play(left: int, right: int) -> void:
	var arena := ARENA.instantiate()
	var spawn_a := (arena.get_node("Player") as Node3D).transform
	var spawn_b := (arena.get_node("AIFighter") as Node3D).transform
	for node_name in ["Player", "AIFighter", "ArenaMatch"]:
		var node := arena.get_node(node_name)
		arena.remove_child(node)
		node.free()
	add_child(arena)
	var fighters: Array[CharacterMovement] = []
	var stats: Array = []
	for side in range(2):
		var fighter := AI_SCENE.instantiate() as CharacterMovement
		fighter.name = "Sim%d" % side
		arena.add_child(fighter)
		fighter.transform = spawn_a if side == 0 else spawn_b
		var health := HealthComponent.find_on(fighter)
		health.team_id = 2 + side
		var brain := fighter.get_node("AIFighterBrain") as AIFighterBrain
		brain.select_element(((left if side == 0 else right) + 1) as AIFighterBrain.ElementChoice)
		brain.apply_difficulty(2)
		brain.active = true
		var entry := {"element": left if side == 0 else right, "dealt": 0.0, "ults": 0, "ult_first": -1.0}
		stats.append(entry)
		fighters.append(fighter)
	var start := _now(0.0)
	for side in range(2):
		var other := stats[1 - side] as Dictionary
		HealthComponent.find_on(fighters[side]).damaged.connect(func(amount: float, _source: Node) -> void:
			other["dealt"] = float(other["dealt"]) + amount)
		var own := stats[side] as Dictionary
		(fighters[side].get_node("AbilityController") as AbilityController).ultimate_cast.connect(func(_ability: AbilityDefinition) -> void:
			own["ults"] = int(own["ults"]) + 1
			if float(own["ult_first"]) < 0.0:
				own["ult_first"] = _elapsed)
	# SIM_BREAKDOWN: credit each hit to the move its attacker started most recently.
	var breakdown := [{}, {}]
	var last_move := ["?", "?"]
	if OS.get_environment("SIM_BREAKDOWN") != "":
		for side in range(2):
			var s_side := side
			(fighters[side].get_node("AbilityController") as AbilityController).ability_started.connect(func(a: AbilityDefinition) -> void: last_move[s_side] = a.display_name)
			(fighters[side].get_node("BasicAttackComboController") as BasicAttackComboController).attack_started.connect(func(_i: int, a: AbilityDefinition) -> void: last_move[s_side] = "auto " + a.display_name)
			HealthComponent.find_on(fighters[1 - side]).damaged.connect(func(amount: float, _source: Node) -> void:
				var book: Dictionary = breakdown[s_side]
				book[last_move[s_side]] = float(book.get(last_move[s_side], 0.0)) + amount)
	_elapsed = 0.0
	var winner := -1
	while _elapsed < ROUND_LIMIT:
		await get_tree().physics_frame
		_elapsed += get_physics_process_delta_time()
		if OS.get_environment("SIM_TRACE") != "" and int(_elapsed * 60.0) % 300 == 0:
			for f in fighters:
				var b := f.get_node("AIFighterBrain") as AIFighterBrain
				print("  t=%.0f %s pos %s floor %s lev %s target %s dist %.1f" % [_elapsed, f.name, f.global_position.snapped(Vector3.ONE * 0.1), f.is_on_floor(), f.is_levitating(), b.target.name if b.target else "none", f.global_position.distance_to(fighters[0].global_position if f == fighters[1] else fighters[1].global_position)])
		var alive := [HealthComponent.find_on(fighters[0]).is_alive(), HealthComponent.find_on(fighters[1]).is_alive()]
		if not alive[0] or not alive[1]:
			winner = 0 if alive[0] else (1 if alive[1] else -1)
			break
	if OS.get_environment("SIM_BREAKDOWN") != "":
		print("  breakdown L: ", breakdown[0], "  breakdown R: ", breakdown[1])
	_results.append({"left": stats[0], "right": stats[1], "seconds": _elapsed, "winner": winner})
	print("round %s vs %s: %.1f s, winner %s, dealt %.0f / %.0f, ults %d / %d" % [MatchSettings.ELEMENT_NAMES[left], MatchSettings.ELEMENT_NAMES[right], _elapsed,
		"draw" if winner < 0 else MatchSettings.ELEMENT_NAMES[left if winner == 0 else right], stats[0]["dealt"], stats[1]["dealt"], stats[0]["ults"], stats[1]["ults"]])
	arena.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

var _elapsed: float = 0.0

func _now(_unused: float) -> float:
	return _elapsed

func _report() -> void:
	var names := MatchSettings.ELEMENT_NAMES
	var total_seconds := 0.0
	var decided := 0
	var per: Dictionary = {}
	for index in range(names.size()):
		per[index] = {"rounds": 0, "wins": 0, "dealt": 0.0, "seconds": 0.0, "ults": 0, "ult_first": 0.0, "ult_rounds": 0}
	for result in _results:
		total_seconds += float(result["seconds"])
		decided += 1 if int(result["winner"]) >= 0 else 0
		for side in ["left", "right"]:
			var entry: Dictionary = result[side]
			var row: Dictionary = per[int(entry["element"])]
			row["rounds"] += 1
			row["dealt"] += float(entry["dealt"])
			row["seconds"] += float(result["seconds"])
			row["ults"] += int(entry["ults"])
			if float(entry["ult_first"]) >= 0.0:
				row["ult_first"] += float(entry["ult_first"])
				row["ult_rounds"] += 1
		if int(result["winner"]) >= 0:
			var winner_entry: Dictionary = result["left" if int(result["winner"]) == 0 else "right"]
			per[int(winner_entry["element"])]["wins"] += 1
	print("\n=== PACING SUMMARY (%d rounds, %d decided) ===" % [_results.size(), decided])
	print("average round: %.1f s" % (total_seconds / maxf(_results.size(), 1.0)))
	print("element     rounds  win%%   DPS   ults/round  first ult (s)")
	for index in range(names.size()):
		var row: Dictionary = per[index]
		var rounds := maxi(int(row["rounds"]), 1)
		print("%-10s  %6d  %4.0f  %5.1f  %10.2f  %12s" % [names[index], int(row["rounds"]), 100.0 * float(row["wins"]) / rounds,
			float(row["dealt"]) / maxf(float(row["seconds"]), 0.01), float(row["ults"]) / rounds,
			"-" if int(row["ult_rounds"]) == 0 else "%.1f" % (float(row["ult_first"]) / int(row["ult_rounds"]))])
