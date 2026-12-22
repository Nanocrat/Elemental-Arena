extends Node3D
## Headless checks for the Verdant Valley's wildlife, sun and sounds (finished look).

const DUEL: PackedScene = preload("res://scenes/arenas/duel_verdant_art.tscn")

var _failures: int = 0
var _valley: VerdantValleyBuilder
var _player: CharacterMovement
var _ai: CharacterMovement

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.start_new_match()
	var arena := DUEL.instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	_valley = arena.get_node("VerdantArtEnvironment/Verdant") as VerdantValleyBuilder
	_player = arena.get_node("Player") as CharacterMovement
	_ai = arena.get_node("AIFighter") as CharacterMovement
	(_ai.get_node("AIFighterBrain") as AIFighterBrain).active = false
	_player.get_node("PlayerInput").set_process(false)
	await _wait(1.0)
	await _test_birds()
	await _test_fish()
	_test_sun(arena.get_node("VerdantArtEnvironment/Sun") as ValleySun)
	for sound: String in ["river_loop", "waterfall_loop", "leaves_loop", "bird_song", "bird_flutter", "fish_plop", "flood_roar", "wood_crack"]:
		_check(Sfx.has_sound(StringName(sound)), "the sound %s exists" % sound)
	if _failures == 0:
		print("Verdant Valley life tests passed.")
	get_tree().quit(0 if _failures == 0 else 1)

func _test_birds() -> void:
	var life := _valley.wildlife
	_check(life.perches.size() >= 14, "birds have places to stand (%d)" % life.perches.size())
	_check(life.birds.size() == ValleyWildlife.BIRDS, "%d birds live here" % life.birds.size())
	var space := get_world_3d().direct_space_state
	for spot in life.perches:
		var at := Vector3(spot.x, spot.y, spot.z)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN * 0.3, 1)).is_empty():
			_check(false, "perch %s is on something solid" % at)
		if at.y >= 9.0:
			_check(false, "perch %s is not up in the leaves" % at)
	# Send the fighters to a far corner, so every bird sits still first.
	for fighter: CharacterMovement in [_player, _ai]:
		fighter.global_position = _valley.marker("VIEW_Pool") + Vector3.UP
	await _wait(1.0)
	var bird := _perched(life.birds)
	var far: ValleyPercher = null
	for other in life.birds:
		if other.mode == ValleyPercher.Mode.PERCHED and other.global_position.distance_to(bird.global_position) > 20.0:
			far = other
	var perch := bird.global_position
	_player.global_position = perch + Vector3(1.0, 1.0, 0.0)
	await _wait(0.6)
	_check(bird.mode == ValleyPercher.Mode.FLYING, "a bird flies up when a fighter comes close")
	_check(far == null or far.mode == ValleyPercher.Mode.PERCHED, "birds across the valley stay put")
	await _wait(2.0)
	_check(bird.global_position.y > perch.y + 2.0, "it climbs away (%.1f m up)" % (bird.global_position.y - perch.y))
	_player.global_position = _valley.marker("VIEW_Pool") + Vector3.UP
	bird.set("_air_for", 0.0)
	var waited := 0.0
	var widest := 0.0
	while bird.mode != ValleyPercher.Mode.PERCHED and waited < 20.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
		widest = maxf(widest, Vector2(bird.global_position.x, bird.global_position.z).length())
	_check(bird.mode == ValleyPercher.Mode.PERCHED and bird.global_position.distance_to(bird.perch) < 0.01, "it settles on a perch again (%.1f s)" % waited)
	_check(widest < 38.0, "it stays inside the cliffs (%.1f m out)" % widest)
	# Casting an ability puts up birds further away than walking does.
	bird = _perched(life.birds)
	(_player.get_node("AbilityController") as AbilityController).ability_cast.emit(&"q", null)
	life.startle(bird.global_position + Vector3(8.0, 0.0, 0.0), ValleyWildlife.ALARM)
	await _wait(0.6)
	_check(bird.mode == ValleyPercher.Mode.FLYING, "a fight nearby puts birds up")

func _perched(birds: Array[ValleyPercher]) -> ValleyPercher:
	for bird in birds:
		if bird.mode == ValleyPercher.Mode.PERCHED:
			return bird
	return birds[0]

func _test_fish() -> void:
	var fish := _valley.wildlife.fish
	var river := _valley.river
	var stray := 0
	for one in fish.shoal:
		var at := fish.where(one)
		if not river.contains(at) or at.y > river.surface_height:
			stray += 1
	_check(stray == 0, "every fish is under water in the river")
	var near := fish.shoal[5]
	var spot := fish.where(near)
	_player.global_position = spot + Vector3.UP * 0.6
	await _wait(1.6)
	_check(fish.where(near).distance_to(spot) > 2.5, "a fish darts away from a wader (%.1f m)" % fish.where(near).distance_to(spot))
	_player.global_position = _valley.marker("VIEW_Tree") + Vector3.UP
	_valley.flood.begin()
	await _wait(2.4)
	_check(near.depth > 1.0, "fish hide from the flood (%.1f m deep)" % near.depth)

func _test_sun(sun: ValleySun) -> void:
	var before := sun.global_basis.z
	sun.set_process(false)
	var lowest := 90.0
	for i in range(21):
		sun.set_hour(i / 20.0)
		lowest = minf(lowest, rad_to_deg(asin(sun.global_basis.z.y)))
	_check(lowest > 35.0, "the sun never drops so low that the cliffs shade the bowl (%.0f degrees)" % lowest)
	sun.set_hour(0.18)
	_check(before.angle_to(sun.global_basis.z) > 0.02, "the sun moves during a match")

func _check(condition: bool, description: String) -> void:
	if condition:
		print("  ok: %s" % description)
		return
	_failures += 1
	push_error("Verdant life check failed: %s" % description)

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
