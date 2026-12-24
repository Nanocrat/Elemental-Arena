extends Node3D
## Headless checks for game feel and the shared ElementFx tiers (D40): hits never change time
## (no hitstop), the hit fighter squashes, abilities flare on cast, slow moves glow while winding
## up, heavy hits leave capped ground marks, and ultimates wash the screen without slowing time.

var _failures: int = 0

func _ready() -> void:
	await _run()
	if _failures == 0:
		print("Feel tests passed.")
	get_tree().quit(1 if _failures > 0 else 0)

func _run() -> void:
	MatchSettings.training_mode = false
	MatchSettings.game_mode = MatchSettings.GameMode.DUEL
	MatchSettings.map_index = 1
	MatchSettings.start_new_match()
	var arena := (load(MatchSettings.get_map_scene()) as PackedScene).instantiate()
	(arena.get_node("ArenaMatch") as ArenaMatch).countdown_enabled = false
	add_child(arena)
	await get_tree().create_timer(0.6).timeout
	var player := arena.get_node("Player") as Node3D
	var rival := arena.get_node("AIFighter") as Node3D
	(rival.get_node("AIFighterBrain") as AIFighterBrain).active = false
	rival.global_position = player.global_position + player.global_transform.basis.z * -3.0
	await get_tree().physics_frame

	# A heavy hit: no time change, the victim squashes, a mark is left on the ground.
	var marks_before := ElementFx.live_marks()
	DamageService.apply_hit(rival, 24.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "a heavy hit leaves time alone (no hitstop)")
	var rig := rival.get_node("VisualRig") as Node3D
	await get_tree().create_timer(0.04).timeout  # the squash eases in over 0.05 s
	_check(rig.scale.y < 0.99, "the hit fighter squashes (scale y %.2f)" % rig.scale.y)
	_check(ElementFx.live_marks() > marks_before, "a heavy hit leaves the element's mark on the ground")
	var light_marks := ElementFx.live_marks()
	DamageService.apply_hit(rival, 6.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 1.0)
	_check(ElementFx.live_marks() == light_marks, "light hits leave no mark")
	var light_impacts := int(VfxSpawner.play_counts.get(&"shared/hit_light", 0))
	DamageService.apply_hit(rival, 4.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0, Color.WHITE, 1.0)
	_check(int(VfxSpawner.play_counts.get(&"shared/hit_light", 0)) > light_impacts, "even a 4-damage hit plays an impact")
	# One hit, one picture (D98): the impact alone for a fighter's blow, a plain burst for a hazard's.
	VfxSpawner.play_counts.clear()
	DamageService.apply_hit(rival, 4.0, player, Vector3.FORWARD, 0.0, 0.0, 0.0, Color(1.0, 0.45, 0.1), 1.0)
	_check(VfxSpawner.play_counts.size() == 2, "a blow draws its star and accent, nothing else (%s)" % [VfxSpawner.play_counts.keys()])
	VfxSpawner.play_counts.clear()
	DamageService.apply_hit(rival, 4.0, null, Vector3.FORWARD, 0.0, 0.0, 0.0, Color(1.0, 0.45, 0.1), 1.0)
	_check(VfxSpawner.play_counts.has(&"fire/pop"), "a hazard's hit still bursts (%s)" % [VfxSpawner.play_counts.keys()])
	await _test_stroke_length(player)
	for index in range(ElementFx.MAX_MARKS + 6):
		ElementFx.mark(&"fire", player.global_position + Vector3(index * 0.3, 0.0, 0.0))
	_check(ElementFx.live_marks() <= ElementFx.MAX_MARKS, "marks are capped at %d" % ElementFx.MAX_MARKS)
	for element in MatchSettings.ELEMENT_IDS:
		_check(ResourceLoader.exists(ElementFx.MARK_PATH % element), "%s has a ground mark texture" % element)

	# Cast flare and wind-up glow.
	var root := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var nodes_before := root.get_child_count()
	var casts_before := int(VfxSpawner.play_counts.get(&"fire/cast", 0))
	ElementFx.cast(&"fire", player)
	_check(root.get_child_count() > nodes_before, "a cast flares at the caster")
	_check(int(VfxSpawner.play_counts.get(&"fire/cast", 0)) == casts_before + 1, "the cast plays the fire cast recipe")
	ElementFx.windup(&"fire", player, 0.4)
	var glow := player.find_child("WindupGlow", true, false)
	_check(glow is VfxPlayer, "a slow move glows on the caster while it winds up")
	_check(glow != null and glow.get_parent() == VfxSockets.resolve(player, &"hand_r"), "the wind-up glow rides the casting hand")
	await get_tree().create_timer(1.2).timeout
	_check(player.find_child("WindupGlow", true, false) == null, "and the glow is gone once the move has landed")
	ElementFx.windup(&"fire", player, 0.1)
	_check(player.find_child("WindupGlow", true, false) == null, "fast moves get no wind-up glow")

	# Ultimate: colour wash, no slow motion.
	var abilities := player.get_node("AbilityController") as AbilityController
	abilities.set_ultimate_charge(1000.0)
	var cast := abilities.begin_ability(&"x", AimContext.new())
	_check(cast, "the ultimate goes off")
	var flash := GameFeel.get_node_or_null("ScreenFlash/ColorRect") as ColorRect
	if flash == null:
		for child in GameFeel.find_children("*", "ColorRect", true, false):
			flash = child as ColorRect
	_check(flash != null and flash.color.a > 0.05, "an ultimate washes the screen in its colour")
	_check(is_equal_approx(Engine.time_scale, 1.0), "an ultimate never slows time")
	arena.queue_free()
	await get_tree().process_frame

## A limb's brush stroke stays short even when its fighter dashes across the arena.
func _test_stroke_length(player: Node3D) -> void:
	var skeleton := player.get_node("VisualRig").find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var stroke := InkTrail.follow(skeleton, PackedStringArray(["hand_r"]), 0.4, Color.WHITE, 0.3, &"air")
	var home := player.global_position
	var longest := 0.0
	for step in range(10):
		player.global_position += Vector3(0.5, 0.0, 0.0)
		await get_tree().process_frame
		longest = maxf(longest, InkTrail.length_of(stroke._points[0]))
	player.global_position = home
	stroke.queue_free()
	_check(longest > 0.5 and longest <= InkTrail.MAX_LENGTH, "a dash paints a short stroke (%.1f m of 5)" % longest)

func _check(condition: bool, label: String) -> void:
	if condition:
		print("ok   ", label)
	else:
		_failures += 1
		print("FAIL ", label)
