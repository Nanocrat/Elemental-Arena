extends Node3D
## Bot-versus-bot duels for balance numbers: plays chosen element pairings on one map with two AIs
## of the same difficulty and appends one JSON line per fight to an output file. It only listens to
## existing signals; it changes no game code. Usually started by `tools/balance/run_batch.py`, which
## splits the work over processes; `tools/balance/aggregate.py` turns the lines into tables.
##
## By hand: $GV --headless --fixed-fps 60 --path . res://tools/balance/balance_duels.tscn -- --pairs=fire:water --fights=4 --out=build/balance/raw/x.jsonl
##   --pairs=a:b,c:d   pairings (default: every pairing of different elements)
##   --fights=N        fights per pairing; multiples of 4 balance spawn side and update order
##   --first=N         index of the first fight (so later batches continue the numbering)
##   --difficulty=0-2  Easy / Normal / Hard for both AIs (default 2)
##   --map=N           index into MatchSettings.MAP_SCENES (default 1, Stone Arena)
##   --limit=S         game seconds before a fight is called a timeout (default 180)
##   --seed=N          base seed; a fight's own seed comes from this, its pairing and its index
##   --out=PATH        output file (appended; fights already in it are skipped)
##   --tag=TEXT        copied into every line
##   --trace           print both positions and healths every 10 physics frames (to compare two runs)
## Damage per ability needs call stacks, which Godot 4.4 only records with the local debugger on:
## start it with `-d` and feed "c" lines to stdin (run_batch.py does). Without `-d` those numbers go
## under "unattributed"; everything else still works.

const AI_SCENE: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
## Goes up when what is recorded changes (2: Air's ultimate told apart from
## its Cyclone; 3: falls through the floor noted, and such a fight ends as "fell").
const TOOL_VERSION: int = 3
## Stack frames that only pass damage along; the first frame outside these dealt it.
const PASS_THROUGH: Array[String] = ["balance_duels.gd", "health_component.gd", "damage_service.gd"]
## Scripts that hurt on behalf of an ability, and the executor script of that ability.
const HELPERS: Dictionary = {"cyclone.gd": "cyclone_executor.gd", "stone_wall.gd": "stone_wall_executor.gd",
	"masquerade_shade.gd": "ultimate_executor.gd"}

## What one fighter did in the current fight.
class Duelist:
	var element: int = 0
	var fighter: CharacterMovement
	var health: HealthComponent
	var abilities: AbilityController
	## Ability key -> {slot, casts, landed, hits, damage, recasts}.
	var book: Dictionary = {}
	## Ability key -> whether its latest cast has hit yet.
	var latest_landed: Dictionary = {}
	## Ability keys that hit while still activating (before ability_started is emitted).
	var early_hits: Dictionary = {}
	## Ability key -> when it was last cast (counts up over the fight).
	var cast_order: Dictionary = {}
	## Damage not dealt by an ability directly (burn, static discharge, overheat...): label -> amount.
	var other_damage: Dictionary = {}
	var dealt: float = 0.0
	var self_damage: float = 0.0
	var environment_damage: float = 0.0
	var healed: float = 0.0
	var previous_health: float = 0.0
	var ultimates: int = 0
	var first_ultimate: float = -1.0
	var dodges: int = 0
	var autos_cut: int = 0
	var controlled_seconds: float = 0.0
	var overheats: int = 0
	## Last position on or above the floor, what happened if it ever fell through, and the last few casts.
	var last_good: Vector3
	var fall: Dictionary = {}
	var recent: Array[String] = []

var _args: Dictionary = {}
var _elapsed: float = 0.0
var _sides: Array[Duelist] = []
var _cast_counter: int = 0
## The map, kept for the whole run.
var _arena: Node3D
## Element index -> {executor script file: [AbilityDefinition...]}.
var _executor_scripts: Dictionary = {}

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		_args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	get_tree().node_added.connect(_on_node_added)
	_run.call_deferred()

func _run() -> void:
	# Silence: the sound pool merges repeats by wall clock and draws a random pitch for the rest,
	# which would make the shared random sequence depend on how fast the machine is.
	Sfx.set("_library", {})
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	var path := str(_args.get("out", "build/balance/raw/manual.jsonl"))
	if path.is_relative_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var done := _finished_fights(path)
	var file := FileAccess.open(path, FileAccess.READ_WRITE if FileAccess.file_exists(path) else FileAccess.WRITE)
	if file == null:
		push_error("Balance: cannot write %s" % path)
		get_tree().quit(1)
		return
	file.seek_end()
	var first := int(_args.get("first", "0"))
	var fights := int(_args.get("fights", "4"))
	# Go through every pairing once per index, so an interrupted run still covers them evenly.
	for index in range(first, first + fights):
		for pair in _pairs():
			var id := "%s:%s:%d" % [MatchSettings.ELEMENT_IDS[pair.x], MatchSettings.ELEMENT_IDS[pair.y], index]
			if done.has(id):
				continue
			var line := await _fight(pair.x, pair.y, index)
			line["id"] = id
			file.store_line(JSON.stringify(line))
			file.flush()
			print("fight %s: %s in %.1f s (%.1f s real)" % [id, line["winner"], line["seconds"], line["real_seconds"]])
	print("BALANCE DONE")
	get_tree().quit(0)

func _pairs() -> Array[Vector2i]:
	var pairs: Array[Vector2i] = []
	var count := MatchSettings.ELEMENT_IDS.size()
	if not _args.has("pairs"):
		for a in range(count):
			for b in range(a + 1, count):
				pairs.append(Vector2i(a, b))
		return pairs
	for text in str(_args["pairs"]).split(",", false):
		var names := text.split(":")
		var pair := Vector2i(MatchSettings.ELEMENT_IDS.find(StringName(names[0])), MatchSettings.ELEMENT_IDS.find(StringName(names[-1])))
		if pair.x < 0 or pair.y < 0:
			push_error("Balance: unknown pairing '%s'" % text)
			continue
		pairs.append(pair)
	return pairs

func _finished_fights(path: String) -> Dictionary:
	var done: Dictionary = {}
	if FileAccess.file_exists(path):
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			var parsed: Variant = JSON.parse_string(line)
			if parsed is Dictionary:
				done[parsed["id"]] = true
	return done

## Plays fight `index` of element `a` against `b`. Over four indices each element gets both spawns
## and, on each, both places in the update order (the fighter added first also thinks first).
func _fight(a: int, b: int, index: int) -> Dictionary:
	var real_start := Time.get_ticks_msec()
	var a_spawn := index % 2
	var a_first := int(index / 2.0) % 2 == 0
	if _arena == null:
		_arena = _build_arena()
		add_child(_arena)
		# The path map bakes on a thread in real time; fights only start once it is there.
		while get_tree().get_first_node_in_group(&"navigation_ready") == null and Time.get_ticks_msec() - real_start < 60000:
			await get_tree().physics_frame
		if get_tree().get_first_node_in_group(&"navigation_ready") == null:
			push_error("Balance: the map never finished its navigation; AIs will not path around walls.")
	var arena := _arena
	var spawns: Array[Transform3D] = [arena.get_meta(&"spawn_0"), arena.get_meta(&"spawn_1")]
	await _restore_arena()
	var fight_seed := hash("%s/%d/%d/%d" % [_args.get("seed", "1"), a, b, index])
	seed(fight_seed)
	GameClock.set("_msec", 0.0)
	_elapsed = 0.0
	_cast_counter = 0
	_sides.clear()
	_sides.append(_make_side(a))
	_sides.append(_make_side(b))
	for slot in ([0, 1] if a_first else [1, 0]):
		_enter(arena, slot, spawns[a_spawn if slot == 0 else 1 - a_spawn])
	var limit := float(_args.get("limit", "180"))
	var distance_sum := 0.0
	var close_frames := 0
	var frames := 0
	var winner := "timeout"
	while _elapsed < limit:
		await get_tree().physics_frame
		var step := get_physics_process_delta_time()
		_elapsed += step
		frames += 1
		var gap := _sides[0].fighter.global_position.distance_to(_sides[1].fighter.global_position)
		distance_sum += gap
		close_frames += 1 if gap < 4.0 else 0
		for side in _sides:
			if side.fighter.is_staggered() or side.fighter.is_launched() or side.fighter.is_knocked_down():
				side.controlled_seconds += step
		for slot in range(2):
			_watch_for_fall(slot)
		if _sides.any(func(side: Duelist) -> bool: return side.fighter.global_position.y < -40.0):
			winner = "fell"   # out of the map for good: not a result of either element
			break
		if _args.has("trace") and frames % 10 == 0:
			print("trace %d %s %s %.2f %.2f" % [frames, _sides[0].fighter.global_position, _sides[1].fighter.global_position, _sides[0].health.current_health, _sides[1].health.current_health])
		var alive := [_sides[0].health.is_alive(), _sides[1].health.is_alive()]
		if not alive[0] or not alive[1]:
			winner = "a" if alive[0] else ("b" if alive[1] else "draw")
			break
	var result := {"a": String(MatchSettings.ELEMENT_IDS[a]), "b": String(MatchSettings.ELEMENT_IDS[b]), "index": index,
		"seed": fight_seed, "a_spawn": a_spawn, "a_first": a_first, "winner": winner, "seconds": snappedf(_elapsed, 0.01),
		"mean_distance": snappedf(distance_sum / maxi(frames, 1), 0.01), "close_share": snappedf(float(close_frames) / maxi(frames, 1), 0.001),
		"difficulty": int(_args.get("difficulty", "2")), "map": int(_args.get("map", "1")), "tag": str(_args.get("tag", "")), "tool": TOOL_VERSION,
		"stacks": not get_stack().is_empty(),
		"at": Time.get_datetime_string_from_system(), "side_a": _summary(_sides[0]), "side_b": _summary(_sides[1])}
	_clear_fight()
	result["real_seconds"] = (Time.get_ticks_msec() - real_start) / 1000.0
	return result

## Notes where and when a fighter drops below the floor, with what both had just done.
func _watch_for_fall(slot: int) -> void:
	var side := _sides[slot]
	var at := side.fighter.global_position
	if at.y > -0.6:
		side.last_good = at
	elif side.fall.is_empty() and at.y < -1.5:
		var state := []
		for each in _sides:
			state.append({"y": snappedf(each.fighter.global_position.y, 0.1), "health": snappedf(each.health.current_health, 0.1),
				"launched": each.fighter.is_launched(), "down": each.fighter.is_knocked_down(), "recent": each.recent.duplicate()})
		side.fall = {"seconds": snappedf(_elapsed, 0.01), "last_good": str(side.last_good.snapped(Vector3.ONE * 0.01)), "at": str(at.snapped(Vector3.ONE * 0.01)), "both": state}

## Everything a fight left behind (fighters, projectiles, walls, hazards) goes; the map stays, so its
## navigation is baked once per run.
func _clear_fight() -> void:
	for side in _sides:
		side.fighter.queue_free()
	for child in get_children():
		if child != _arena:
			child.queue_free()

## Puts broken standing stones back up at full health and lets everything settle before a fight.
func _restore_arena() -> void:
	for node in _arena.find_children("Breakable", "", true, false):
		var breakable := node as DojoBreakable
		if breakable == null:
			continue
		if breakable.broken:
			breakable.set("_regrow_at", 0)
		else:
			(breakable.prop.get_node("HealthComponent") as HealthComponent).reset_to_full()
	for settle in range(60):
		await get_tree().physics_frame

## The map without its own fighters and match script; their spawn points are kept as metas.
func _build_arena() -> Node3D:
	var scene := load(MatchSettings.MAP_SCENES[int(_args.get("map", "1"))]) as PackedScene
	var arena := scene.instantiate() as Node3D
	arena.set_meta(&"spawn_0", (arena.get_node("Player") as Node3D).transform)
	arena.set_meta(&"spawn_1", (arena.get_node("AIFighter") as Node3D).transform)
	for node_name in ["Player", "AIFighter", "ArenaMatch"]:
		var node := arena.get_node(node_name)
		arena.remove_child(node)
		node.free()
	return arena

func _make_side(element: int) -> Duelist:
	var side := Duelist.new()
	side.element = element
	side.fighter = AI_SCENE.instantiate() as CharacterMovement
	if not _executor_scripts.has(element):
		_executor_scripts[element] = _map_executors(element)
	return side

func _enter(arena: Node3D, slot: int, at: Transform3D) -> void:
	var side := _sides[slot]
	side.fighter.name = "Fighter%d" % slot
	arena.add_child(side.fighter)
	side.fighter.transform = at
	side.health = HealthComponent.find_on(side.fighter)
	side.health.team_id = 2 + slot
	side.previous_health = side.health.current_health
	side.abilities = side.fighter.get_node("AbilityController") as AbilityController
	var brain := side.fighter.get_node("AIFighterBrain") as AIFighterBrain
	brain.select_element((side.element + 1) as AIFighterBrain.ElementChoice)
	brain.apply_difficulty(int(_args.get("difficulty", "2")))
	for ability in side.abilities.get_abilities():
		_entry(side, ability)
	var combo := side.fighter.get_node("BasicAttackComboController") as BasicAttackComboController
	combo.wind_up_cut.connect(func(_id: StringName) -> void: side.autos_cut += 1)
	side.fighter.dodged.connect(func(_style: StringName) -> void: side.dodges += 1)
	side.abilities.overheated.connect(func() -> void: side.overheats += 1)
	side.abilities.ability_started.connect(_on_cast.bind(side))
	side.abilities.ability_recast.connect(func(id: StringName, _aim: AimContext) -> void:
		var entry := _entry(side, side.abilities.get_ability(id))
		entry["recasts"] = int(entry["recasts"]) + 1)
	side.abilities.ultimate_cast.connect(func(_ability: AbilityDefinition) -> void:
		side.ultimates += 1
		if side.first_ultimate < 0.0:
			side.first_ultimate = _elapsed)
	side.health.damaged.connect(_on_damaged.bind(slot))
	side.health.health_changed.connect(func(current: float, _maximum: float) -> void:
		side.healed += maxf(current - side.previous_health, 0.0)
		side.previous_health = current)

func _key(ability: AbilityDefinition) -> String:
	return ability.resource_path.get_file().get_basename() if not ability.resource_path.is_empty() else ability.display_name

## The loadout's own version of `ability` (charged shots carry a scaled copy), or null when the
## ability isn't this fighter's: a shot thrown back at its owner.
func _own_version(side: Duelist, ability: AbilityDefinition) -> AbilityDefinition:
	if ability == null:
		return null
	var same_slot: AbilityDefinition = null
	for own in side.abilities.get_abilities():
		if own == ability:
			return own
		if own.ability_id == ability.ability_id and own.display_name == ability.display_name:
			same_slot = own
	return same_slot

func _entry(side: Duelist, ability: AbilityDefinition) -> Dictionary:
	var key := _key(ability)
	if not side.book.has(key):
		side.book[key] = {"slot": String(ability.ability_id), "name": ability.display_name, "auto": ability.basic_attack,
			"casts": 0, "landed": 0, "hits": 0, "damage": 0.0, "recasts": 0}
	return side.book[key]

func _on_cast(ability: AbilityDefinition, side: Duelist) -> void:
	var entry := _entry(side, ability)
	var key := _key(ability)
	entry["casts"] = int(entry["casts"]) + 1
	side.recent.append("%.2f %s" % [_elapsed, key])
	if side.recent.size() > 5:
		side.recent.pop_front()
	_cast_counter += 1
	side.cast_order[key] = _cast_counter
	side.latest_landed[key] = side.early_hits.erase(key)
	if side.latest_landed[key]:
		entry["landed"] = int(entry["landed"]) + 1

# --- Who did that damage ------------------------------------------------------------------

func _on_damaged(raw: float, source: Node, victim_slot: int) -> void:
	var victim := _sides[victim_slot]
	# The signal comes after the health drops but before health_changed: this is the health really lost.
	var amount := victim.previous_health - victim.health.current_health
	if amount <= 0.0:
		amount = 0.0 if raw > 0.0 else raw
	var attacker := _sides[1 - victim_slot]
	var frame := _dealing_frame()
	var file := str(frame.get("source", "")).get_file()
	var dealer := DamageService.find_movement(source) if is_instance_valid(source) else null
	if dealer == victim.fighter:
		victim.self_damage += amount
		return
	if source == null and file in ["dojo_brazier.gd", "lava_zone.gd", "valley_hazard.gd", "dojo_gong.gd"]:
		victim.environment_damage += amount
		return
	attacker.dealt += amount
	var ability := _responsible_ability(attacker, victim, file, str(frame.get("function", "")))
	var own := _own_version(attacker, ability)
	if own == null:
		var label := "unattributed" if file.is_empty() else "%s:%s" % [file.get_basename(), frame.get("function", "")]
		if ability != null:
			label = "returned_shot:%s" % _key(ability)
		attacker.other_damage[label] = float(attacker.other_damage.get(label, 0.0)) + amount
		return
	ability = own
	var entry := _entry(attacker, ability)
	var key := _key(ability)
	entry["hits"] = int(entry["hits"]) + 1
	entry["damage"] = float(entry["damage"]) + amount
	if (attacker.abilities.get("_activating_ids") as Dictionary).has(ability.ability_id):
		attacker.early_hits[key] = true
	elif attacker.latest_landed.get(key, true) == false:
		attacker.latest_landed[key] = true
		entry["landed"] = int(entry["landed"]) + 1

## The innermost script frame that isn't just passing the damage along.
func _dealing_frame() -> Dictionary:
	for frame: Dictionary in get_stack():
		if not str(frame["source"]).get_file() in PASS_THROUGH:
			return frame
	return {}

func _responsible_ability(attacker: Duelist, victim: Duelist, file: String, function: String) -> AbilityDefinition:
	match file:
		"", "status_effects.gd", "ability_controller.gd":
			return null
		"elemental_projectile.gd":
			# The projectile resolving a hit is marked spent but not yet queued for deletion.
			for node in get_tree().get_nodes_in_group(ElementalProjectile.GROUP):
				if bool(node.get("_spent")) and not node.is_queued_for_deletion() and (node as ElementalProjectile).get_owner_node() == attacker.fighter:
					return node.get("_definition") as AbilityDefinition
			return null
		"cyclone.gd":
			# Air's ultimate throws the same whirlwind as Cyclone; only the ultimate's holds its target aloft.
			var storm: Cyclone = null
			for node in get_children():
				var cyclone := node as Cyclone
				if cyclone == null or cyclone.get("_source") != attacker.fighter:
					continue
				if storm == null or cyclone.global_position.distance_to(victim.fighter.global_position) < storm.global_position.distance_to(victim.fighter.global_position):
					storm = cyclone
			if storm != null and (storm.get("_definition") as CycloneDefinition).hold_aloft:
				return attacker.abilities.get_ability(AbilityController.ULTIMATE_ID)
		"steel_shard.gd":
			# The blade that has this victim on its already-hit list and is closest to them.
			var blade: SteelShard = null
			for node in get_tree().get_nodes_in_group(SteelShard.GROUP):
				var shard := node as SteelShard
				if shard == null or shard.owner_fighter != attacker.fighter or not (shard.get("_hit") as Dictionary).has(victim.fighter.get_instance_id()):
					continue
				if blade == null or shard.global_position.distance_to(victim.fighter.global_position) < blade.global_position.distance_to(victim.fighter.global_position):
					blade = shard
			return blade.definition if blade != null else null
		"elemental_hazard.gd":
			return _nearest_hazard_ability(attacker, victim)
	return _latest_cast_of(attacker, HELPERS.get(file, file), function)

## Among this fighter's abilities run by executor script `file`, the one cast most recently.
func _latest_cast_of(side: Duelist, file: String, _function: String) -> AbilityDefinition:
	var best: AbilityDefinition = null
	var best_order := -1
	for ability: AbilityDefinition in (_executor_scripts[side.element] as Dictionary).get(file, []):
		var order := int(side.cast_order.get(_key(ability), 0))
		# Still activating: this is the cast being resolved right now.
		if (side.abilities.get("_activating_ids") as Dictionary).has(ability.ability_id):
			order = _cast_counter + 1
		if order > best_order:
			best_order = order
			best = ability
	return best

## Burning ground is tagged with the ability that made it when it enters the scene.
func _on_node_added(node: Node) -> void:
	if not node is ElementalHazard or _sides.size() < 2:
		return
	var maker := node.get("_source") as Node
	for side in _sides:
		if maker != side.fighter:
			continue
		var stack := get_stack()
		for frame: Dictionary in stack:
			var file := str(frame["source"]).get_file()
			var ability := _responsible_ability(side, side, file, "") if file != "balance_duels.gd" else null
			if ability != null:
				node.set_meta(&"balance_ability", ability)
				return

func _nearest_hazard_ability(attacker: Duelist, victim: Duelist) -> AbilityDefinition:
	var best: AbilityDefinition = null
	var nearest := INF
	for node in get_tree().get_nodes_in_group(&"hazards"):
		var hazard := node as ElementalHazard
		if hazard == null or hazard.get("_source") != attacker.fighter or not hazard.has_meta(&"balance_ability"):
			continue
		var gap := hazard.global_position.distance_to(victim.fighter.global_position)
		if gap < nearest:
			nearest = gap
			best = hazard.get_meta(&"balance_ability") as AbilityDefinition
	return best

func _map_executors(element: int) -> Dictionary:
	var map: Dictionary = {}
	var abilities := MatchSettings.element_loadout(element).get_abilities()
	for ability in abilities:
		if ability.executor_scene == null:
			continue
		var executor := ability.executor_scene.instantiate()
		var script := executor.get_script() as Script
		while script != null:
			var file := script.resource_path.get_file()
			if file != "ability_executor.gd":
				if not map.has(file):
					map[file] = []
				(map[file] as Array).append(ability)
			script = script.get_base_script()
		executor.free()
	return map

func _summary(side: Duelist) -> Dictionary:
	var landed_book := {}
	for key: String in side.book:
		var entry: Dictionary = (side.book[key] as Dictionary).duplicate()
		entry["damage"] = snappedf(float(entry["damage"]), 0.1)
		landed_book[key] = entry
	return {"element": String(MatchSettings.ELEMENT_IDS[side.element]), "health": snappedf(side.health.current_health, 0.1),
		"max_health": side.health.maximum_health, "dealt": snappedf(side.dealt, 0.1), "self_damage": snappedf(side.self_damage, 0.1),
		"environment_damage": snappedf(side.environment_damage, 0.1), "healed": snappedf(side.healed, 0.1),
		"ultimates": side.ultimates, "first_ultimate": snappedf(side.first_ultimate, 0.1), "ultimate_charge": snappedf(side.abilities.ultimate_charge, 0.1),
		"dodges": side.dodges, "autos_cut": side.autos_cut, "overheats": side.overheats, "fall": side.fall, "controlled_seconds": snappedf(side.controlled_seconds, 0.01),
		"abilities": landed_book, "other_damage": side.other_damage}
