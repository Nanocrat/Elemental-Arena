extends Node3D
## Windowed check that every VFX material compiles and draws: shows each preset on a library mesh
## for a few frames, saves a screenshot, then quits. Run without --headless; read the log for
## "SHADER ERROR". Output: build/vfx_preview/kit/shader_check.png.

const MATERIAL_DIR: String = "res://resources/vfx/materials/"
const MESH_GLB: String = "res://assets/vfx/shared/vfx_meshes.glb"

func _ready() -> void:
	var library := (load(MESH_GLB) as PackedScene).instantiate()
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(4.5, 1.5, 7.0)
	camera.look_at(Vector3(4.5, 0.4, 0.0))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.12, 0.12, 0.15)
	env.environment.glow_enabled = true
	env.environment.glow_hdr_threshold = 1.0
	add_child(env)
	var floor_mesh := (library.find_child("Quad_Card") as MeshInstance3D).mesh
	var ground := MeshInstance3D.new()
	ground.mesh = floor_mesh
	ground.scale = Vector3(20, 20, 1)
	ground.rotation_degrees = Vector3(-90, 0, 0)
	ground.position = Vector3(4.5, -0.6, 0)
	var ground_mat := StandardMaterial3D.new()
	ground_mat.albedo_color = Color(0.3, 0.3, 0.32)
	ground.material_override = ground_mat
	add_child(ground)
	var meshes := {"shard_white": "Quad_Card", "fire_flame_card": "Quad_Card", "fire_spark": "Quad_Card",
		"smoke_grey": "Quad_Card", "debris_dark": "Rock_Chunk_A", "fire_haze": "Shell_Full"}
	var index := 0
	for file in DirAccess.get_files_at(MATERIAL_DIR):
		if not file.ends_with(".tres"):
			continue
		var key := file.get_basename()
		var source := library.find_child(String(meshes.get(key, "Shell_Full"))) as MeshInstance3D
		var node := MeshInstance3D.new()
		node.mesh = source.mesh
		node.material_override = load(MATERIAL_DIR + file)
		node.position = Vector3((index % 5) * 2.2, 1.6 - (index / 5) * 2.0, 0)
		node.set_instance_shader_parameter(&"age", 0.3)
		add_child(node)
		var label := Label3D.new()
		label.text = key
		label.position = node.position + Vector3(0, -0.8, 0)
		label.pixel_size = 0.004
		add_child(label)
		index += 1
	library.queue_free()
	for i in range(20):
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/vfx_preview/kit"))
	get_viewport().get_texture().get_image().save_png("res://build/vfx_preview/kit/shader_check.png")
	print("shader check done")
	get_tree().quit()
