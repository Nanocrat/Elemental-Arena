extends Node3D
## Plays each downloaded parkour GLB on its own imported rig, without retargeting.

const SOURCE_SCENES: Array[PackedScene] = [
	preload("res://assets/animations/Wall_Parkour/Move_-_wall_run_left.glb"),
	preload("res://assets/animations/Wall_Parkour/Move_-_wall_run_right.glb"),
	preload("res://assets/animations/Wall_Parkour/Jump_-_off_a_wall_left.glb"),
	preload("res://assets/animations/Wall_Parkour/Jump_-_off_a_wall_right.glb"),
]
const LABELS: Array[String] = ["Wall Run Left", "Wall Run Right", "Wall Jump Left", "Wall Jump Right"]

@onready var _title: Label = $UI/Title
@onready var _camera: Camera3D = $PreviewCamera
var _current_index := -1
var _source: Node3D
var _skeleton: Skeleton3D

func _process(_delta: float) -> void:
	# Keep root-motion clips framed while inspecting their own authored motion.
	if not is_instance_valid(_skeleton):
		return
	var pelvis_index := _skeleton.find_bone("pelvis")
	if pelvis_index < 0:
		return
	var pelvis_world := _skeleton.global_transform * _skeleton.get_bone_global_pose(pelvis_index)
	var focus := pelvis_world.origin + Vector3.UP * 0.85
	_camera.global_position = focus + Vector3(0.0, 0.0, 6.0)
	_camera.look_at(focus, Vector3.UP)

func _ready() -> void:
	# The automatic rotation gives each original clip time on screen; keys 1-4
	# keep each one independently inspectable and Space pauses the current clip.
	_show_clip(0)
	_cycle_clips()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode >= KEY_1 and event.keycode <= KEY_4:
		_show_clip(event.keycode - KEY_1)
	elif event.keycode == KEY_SPACE and _source != null:
		var player := _source.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if player != null:
			if player.is_playing():
				player.pause()
			else:
				player.play()

func _cycle_clips() -> void:
	while is_inside_tree():
		await get_tree().create_timer(8.0).timeout
		_show_clip((_current_index + 1) % SOURCE_SCENES.size())

func _show_clip(index: int) -> void:
	if index < 0 or index >= SOURCE_SCENES.size():
		return
	_current_index = index
	if is_instance_valid(_source):
		_source.queue_free()
	_skeleton = null
	_source = SOURCE_SCENES[index].instantiate() as Node3D
	if _source == null:
		_title.text = "%s: instantiate failed" % LABELS[index]
		push_error("Could not instantiate original GLB: " + LABELS[index])
		return
	_source.name = "OriginalGLB_" + LABELS[index].replace(" ", "")
	add_child(_source)
	var skeleton := _source.find_child("Skeleton3D", true, false) as Skeleton3D
	var player := _source.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var meshes := _source.find_children("*", "MeshInstance3D", true, false)
	if skeleton == null or player == null or player.get_animation_list().is_empty():
		_title.text = "%s: missing skeleton or animation" % LABELS[index]
		push_error("Original GLB is missing its skeleton or animation: " + LABELS[index])
		return
	_skeleton = skeleton
	var clip_name := player.get_animation_list()[0]
	var clip := player.get_animation(clip_name)
	var skinned_meshes := 0
	for node in meshes:
		var mesh := node as MeshInstance3D
		if mesh.skin != null:
			skinned_meshes += 1
	player.play(clip_name)
	_title.text = "%s  |  %s\nOriginal GLB rig: %d bones, %d meshes (%d skinned), %d tracks\n1-4 select   Space pause/play   Automatic rotation every 8 seconds" % [LABELS[index], clip_name, skeleton.get_bone_count(), meshes.size(), skinned_meshes, clip.get_track_count()]
	print("ORIGINAL_GLB name=%s clip=%s bones=%d meshes=%d skinned_meshes=%d tracks=%d duration=%.3f playing=%s" % [
		LABELS[index], clip_name, skeleton.get_bone_count(), meshes.size(), skinned_meshes,
		clip.get_track_count(), clip.length, str(player.is_playing())
	])
