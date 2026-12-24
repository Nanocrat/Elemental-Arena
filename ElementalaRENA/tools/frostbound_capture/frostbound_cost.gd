extends Node
## GPU and script time of Frostbound Harbour next to Verdant Valley in one run: same window, same two fighters,
## comparable cameras (both spawns, the middle, high above), the pair measured twice in turn.
## $GV --path . --resolution 2558x1438 res://tools/frostbound_capture/frostbound_cost.tscn

const MAPS: Dictionary[String, String] = {"harbour": "res://scenes/arenas/frostbound_art_environment.tscn", "valley": "res://scenes/arenas/verdant_art_environment.tscn"}
const VIEWS: Dictionary[String, Array] = {
	"south spawn": [Vector3(1.2, 2.6, 22.3), Vector3(0, 1.7, 0)], "north spawn": [Vector3(-1.2, 2.6, -22.3), Vector3(0, 1.7, 0)],
	"middle": [Vector3(6, 2.8, 6), Vector3(-6, 0, -5)], "above": [Vector3(-33, 27, 43), Vector3(4, 0, -6)]}

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	MatchSettings.start_new_match()
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	print("COST window %s, 3D scale %.2f" % [DisplayServer.window_get_size(), get_viewport().scaling_3d_scale])
	for turn in 2:
		for map: String in MAPS:
			var stage := Node3D.new()
			add_child(stage)
			stage.add_child((load(MAPS[map]) as PackedScene).instantiate())
			for path: Array in [["res://scenes/actors/player/player.tscn", 17.0], ["res://scenes/actors/enemies/ai_fighter.tscn", -17.0]]:
				var fighter := (load(path[0]) as PackedScene).instantiate() as CharacterMovement
				fighter.position = Vector3(0.0, 0.5, path[1])
				stage.add_child(fighter)
				var brain := fighter.get_node_or_null("AIFighterBrain") as AIFighterBrain
				if brain != null:
					brain.active = false
				else:
					fighter.get_node("PlayerInput").set_process(false)
			for layer in get_tree().root.find_children("*", "CanvasLayer", true, false):
				(layer as CanvasLayer).visible = false
			var camera := Camera3D.new()
			camera.far = 600.0
			camera.fov = 70.0
			stage.add_child(camera)
			await get_tree().create_timer(3.0).timeout
			for view: String in VIEWS:
				camera.look_at_from_position(VIEWS[view][0], VIEWS[view][1])
				camera.make_current()
				await get_tree().create_timer(0.7).timeout
				var gpu: Array[float] = []
				var process: Array[float] = []
				var physics: Array[float] = []
				for i in 60:
					await get_tree().process_frame
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
					process.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
					physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
				gpu.sort()
				process.sort()
				physics.sort()
				print("COST %d %-8s %-12s gpu %.1f ms, frame %.1f ms, physics %.2f ms" % [turn + 1, map, view, gpu[30], process[30], physics[30]])
			stage.queue_free()
			await get_tree().create_timer(0.5).timeout
	get_tree().quit()
