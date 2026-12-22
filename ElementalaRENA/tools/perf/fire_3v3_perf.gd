extends Node
## Frame-time check for effects work: a 3 vs 3 bot fight on the Grand Dojo with Fire on all six
## (the player stands idle; the five bots fight). Waits `--warmup` seconds, then records every
## frame for `--seconds` and prints average, 95th-percentile and worst frame time.
## `--mixed` gives the five bots Water, Earth, Air, Lightning and Shadow instead of Fire.
## Run windowed (GPU cost counts): $GV --path . --resolution 1280x720 res://tools/perf/fire_3v3_perf.tscn -- --seconds=25

var _args: Dictionary = {}

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		_args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	MatchSettings.game_mode = MatchSettings.GameMode.TEAMS_3V3
	MatchSettings.map_index = MatchSettings.DOJO_MAP
	MatchSettings.player_element = 0
	MatchSettings.rival_element = 0
	MatchSettings.start_new_match()
	var meter := FrameMeter.new()
	meter.mixed = _args.has("mixed")
	meter.warmup = float(_args.get("warmup", "5"))
	meter.seconds = float(_args.get("seconds", "25"))
	get_tree().root.add_child.call_deferred(meter)
	get_tree().change_scene_to_file.call_deferred(MatchSettings.MAP_SCENES[MatchSettings.DOJO_MAP])

class FrameMeter extends Node:
	var mixed: bool = false
	var warmup: float = 5.0
	var seconds: float = 25.0
	var _age: float = 0.0
	var _forced: bool = false
	var _frames: PackedFloat32Array = PackedFloat32Array()

	func _process(delta: float) -> void:
		_age += delta
		if not _forced and _age > 1.0:
			_forced = true
			var index := 0
			for node in get_tree().root.find_children("*", "AIFighterBrain", true, false):
				# ElementChoice: 1 is Fire; a mixed fight gives each bot the next element.
				node.call("select_element", 1 + (index + 1 if mixed else 0))
				index += 1
		if _age < warmup:
			return
		_frames.append(delta * 1000.0)
		if _age >= warmup + seconds:
			_report()

	func _report() -> void:
		var sorted := _frames.duplicate()
		sorted.sort()
		var total := 0.0
		for value in sorted:
			total += value
		var count := sorted.size()
		print("PERF frames=%d avg_ms=%.2f p95_ms=%.2f worst_ms=%.2f fighters=%d" % [count, total / count,
				sorted[int(count * 0.95)], sorted[count - 1], get_tree().get_nodes_in_group(&"fighters").size()])
		get_tree().quit(0)
