extends Node
## Films short, slow camera moves through Frostbound Harbour to look for shimmer and flicker; frostbound_motion_check.py
## reads the frames. Particles are hidden: falling snow would drown everything else.
## $GV --path . --fixed-fps 60 --resolution 1600x900 res://tools/frostbound_capture/frostbound_motion.tscn -- --out=<folder> [--only=name,name]

const FRAMES: int = 24
## Name -> [from, to look at, metres moved per frame].
const MOVES: Dictionary[String, Array] = {
	"cliff_sun": [Vector3(-20, 2.4, 14), Vector3(-33, 6.5, 22), Vector3(0.03, 0, 0.06)],
	"cliff_shade": [Vector3(30, 2.4, 13), Vector3(36.5, 6, -10), Vector3(-0.02, 0, -0.07)],
	"quay": [Vector3(-10, 2.6, -14), Vector3(0, 5, -35), Vector3(0.07, 0, 0)],
	"floor": [Vector3(6, 2.6, 16), Vector3(-2, 0.4, -10), Vector3(-0.03, 0, -0.06)],
	"breakwater": [Vector3(1, 2.6, 10), Vector3(7, 5, 35), Vector3(0.07, 0, 0)],
	"ship": [Vector3(9, 2.6, 9), Vector3(24, 4.2, -3), Vector3(0.04, 0, 0.05)],
}

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args: Dictionary = {}
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else "true"
	var stage := (load("res://scenes/arenas/frostbound_art_environment.tscn") as PackedScene).instantiate()
	add_child(stage)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 600.0
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.make_current()
	await get_tree().create_timer(1.0).timeout
	(stage.find_child("Frostbound", true, false) as FrostboundHarbourBuilder).stand_still()
	for particles in stage.find_children("*", "GPUParticles3D", true, false):
		(particles as GPUParticles3D).visible = false
	var wanted: PackedStringArray = (args.get("only", "") as String).split(",", false)
	for move: String in MOVES:
		if not wanted.is_empty() and not move in wanted:
			continue
		var folder := "%s/%s" % [args["out"], move]
		DirAccess.make_dir_recursive_absolute(folder)
		var step: Vector3 = MOVES[move][2]
		camera.look_at_from_position(MOVES[move][0], MOVES[move][1])
		await get_tree().create_timer(0.3).timeout
		for i in FRAMES:
			camera.global_position += step
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%03d.png" % [folder, i])
			await get_tree().process_frame
		print("FILMED ", move)
	get_tree().quit()
