extends Node
## Renders the element select splash cutouts: every fighter in their splash pose, toon-shaded on a
## transparent background, cropped with a clear border (SplashArt inks the outline at runtime).
## One cutout per colour: <id>.png is colour 0, <id>_alt<n>.png colour n (ElementDefinition.alt_palettes).
## Needs a window (no --headless):
##   $GV --path . res://tools/splash_capture/splash_capture.tscn                 -> build/splash/ (preview)
##   $GV --path . res://tools/splash_capture/splash_capture.tscn -- export       -> assets/ui/splash/
##   optional: only=steel,fire  palettes=0,2
##   sweep: colour 0 at every 2nd frame of the pose clip -> build/splash/sweep/<id>_<ms>.png (to pick a time)
## After an export run `$GV --headless --path . --import`.
## Restored 2026-12-19 from the 2026-12-13 tool that made the owner-approved poses.

const FIGHTER: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const PREVIEW_DIR: String = "res://build/splash/"
const EXPORT_DIR: String = "res://assets/ui/splash/"
const SIZE: Vector2i = Vector2i(900, 1200)
## Transparent border kept around the cutout so the runtime ink outline isn't clipped.
const PAD: int = 24
const CAMERA_FROM: Vector3 = Vector3(1.6, 1.35, 4.6)
const CAMERA_AT: Vector3 = Vector3(0.0, 1.0, 0.0)
## Owner-approved splash poses: clip, fighter yaw (degrees), seconds into the clip (played through
## the rig as in a match). Optional: "hold" (pose the clip directly at `time`, for single-frame
## poses), "camera" [from, at], "bottom_pad" (empty space under the figure, as a fraction of its
## height: the art is drawn screen-tall, so this keeps a compact pose at the others' scale and
## lifts it above the cards), "planted_sword".
const SPLASH_POSES: Dictionary = {
	# Fire's approved art is his guard stance: in 2026-12-13's run the palm strike had already
	# ended at 0.7 s, so it showed his idle; held here at a fixed frame so every colour matches.
	&"fire": {"clip": &"mixamo/Idle_fire", "yaw": 200.0, "time": 46.0 / 30.0, "hold": true},
	&"water": {"clip": &"bend/guard_water", "yaw": 205.0, "time": 0.35},
	&"earth": {"clip": &"bend/earth_stomp", "yaw": 200.0, "time": 0.2},
	&"air": {"clip": &"mixamo/MmaHighKick", "yaw": 210.0, "time": 0.35},
	&"lightning": {"clip": &"bend/bolt_throw", "yaw": 210.0, "time": 0.2, "hold": true},
	&"shadow": {"clip": &"bend/breath_stance", "yaw": 205.0, "time": 0.35},
	# Owner 2026-12-19: lounging (Mixamo "Male Sitting Pose"), seen from high up so the kasa hides
	# his face, leaning back on his greatsword planted in the ground.
	&"steel": {"clip": &"mixamo/Pose_Lounge", "yaw": 0.0, "time": 0.0, "hold": true,
		"camera": [Vector3(1.435, 4.645, -2.485), Vector3(0.0, 0.55, 0.0)], "bottom_pad": 0.33, "planted_sword": true},
}

var _view: SubViewport
var _camera: Camera3D
var _models: Variant

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out_dir := EXPORT_DIR if args.has("export") else PREVIEW_DIR
	var only: Array = []
	var palettes: Array = []
	for arg in args:
		if arg.begins_with("only="):
			only = Array(arg.trim_prefix("only=").split(","))
		elif arg.begins_with("palettes="):
			palettes = Array(arg.trim_prefix("palettes=").split(",")).map(func(v: String) -> int: return v.to_int())
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var player_rig := PLAYER_SCENE.instantiate()
	_models = (player_rig.get_node("VisualRig") as PlayerAnimationController).element_models
	player_rig.free()
	_build_view()
	for index in range(MatchSettings.ELEMENT_IDS.size()):
		var id := MatchSettings.ELEMENT_IDS[index]
		if not only.is_empty() and not only.has(String(id)):
			continue
		var element := load("res://resources/elements/%s.tres" % id) as ElementDefinition
		if args.has("sweep"):
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW_DIR + "sweep/"))
			var clip_length := _clip_length(SPLASH_POSES[id]["clip"])
			for frame in range(0, int(clip_length * 30.0) + 1, 2):
				await _capture(index, 0, PREVIEW_DIR + "sweep/%s_%04d.png" % [id, frame * 1000 / 30], frame / 30.0)
			continue
		for palette in range(element.alt_palettes.size() + 1):
			if palettes.is_empty() or palettes.has(palette):
				var file_name := "%s.png" % id if palette == 0 else "%s_alt%d.png" % [id, palette]
				await _capture(index, palette, out_dir + file_name)
	get_tree().quit(0)

func _build_view() -> void:
	_view = SubViewport.new()
	_view.size = SIZE
	_view.transparent_bg = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	_camera = Camera3D.new()
	_camera.fov = 30.0
	_view.add_child(_camera)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.3
	_view.add_child(key)
	key.look_at_from_position(Vector3(3, 4, 4), Vector3.ZERO)
	var floor_body := StaticBody3D.new()   # collision only, nothing visible
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	_view.add_child(floor_body)

func _clip_length(clip: StringName) -> float:
	var player := PLAYER_SCENE.instantiate()
	add_child(player)
	var length := ((player.get_node("VisualRig") as PlayerAnimationController).get("_source_player") as AnimationPlayer).get_animation(clip).length
	player.queue_free()
	return length

func _capture(index: int, palette: int, path: String, time: float = -1.0) -> void:
	var pose: Dictionary = SPLASH_POSES[MatchSettings.ELEMENT_IDS[index]].duplicate()
	if time >= 0.0:
		pose["time"] = time
	# A showcase fighter: the rival scene wearing the player's models, AI off.
	var fighter := FIGHTER.instantiate() as CharacterMovement
	var rig := fighter.get_node("VisualRig") as PlayerAnimationController
	rig.element_models = _models
	rig.palette = palette
	_view.add_child(fighter)
	var brain := fighter.get_node("AIFighterBrain") as AIFighterBrain
	brain.active = false
	brain.set_physics_process(false)
	brain.select_element((index + 1) as AIFighterBrain.ElementChoice)
	fighter.global_position = Vector3(0, 0.05, 0)
	fighter.rotation.y = deg_to_rad(float(pose["yaw"]))
	# Let spawn effects (landing dust, element-switch bursts) fade before the shot.
	await get_tree().create_timer(2.0).timeout
	var camera: Array = pose.get("camera", [CAMERA_FROM, CAMERA_AT])
	_camera.look_at_from_position(camera[0], camera[1])
	var tree := rig.get("_animation_tree") as AnimationTree
	if pose.get("hold", false):
		tree.active = false
		var source := rig.get("_source_player") as AnimationPlayer
		source.play(pose["clip"])
		source.seek(float(pose["time"]), true)
		source.pause()
		await get_tree().create_timer(1.0).timeout   # hanging cloth and hair settle into the pose
	else:
		# Step the animation by hand so the pose lands on the exact clip time every run.
		tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		rig.play_action(pose["clip"], 1.0, true)
		for step in range(roundi(float(pose["time"]) * 60.0)):
			tree.advance(1.0 / 60.0)
	await get_tree().process_frame
	var planted: Node3D = _plant_sword(fighter) if pose.get("planted_sword", false) else null
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	var used := image.get_used_rect()
	var bottom := PAD + roundi(used.size.y * float(pose.get("bottom_pad", 0.0)))
	var cut := Image.create_empty(used.size.x + PAD * 2, used.size.y + PAD + bottom, false, Image.FORMAT_RGBA8)
	image.convert(Image.FORMAT_RGBA8)
	cut.blit_rect(image, used, Vector2i(PAD, PAD))
	cut.save_png(ProjectSettings.globalize_path(path))
	print("saved ", path, " ", cut.get_size())
	fighter.queue_free()
	if planted != null:
		planted.queue_free()   # reparented off the fighter, so it isn't freed with it
	await get_tree().process_frame

## Steel's greatsword off his back, planted point-down under him: he sits perched on its pommel,
## the flat of the blade turned to the camera.
func _plant_sword(fighter: CharacterMovement) -> Node3D:
	var greatsword := fighter.get_node_or_null("SteelGreatsword") as SteelGreatsword
	var sword := greatsword.get("_sword") as Node3D if greatsword != null else null
	var skeleton := greatsword.get("_skeleton") as Skeleton3D if greatsword != null else null
	if sword == null or skeleton == null:
		push_warning("No greatsword to plant.")
		return null
	greatsword.set_process(false)
	var pelvis := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("pelvis")).origin
	# Pommel: the mesh point farthest down the sword's -Y (the blade runs along +Y from the grip).
	var pommel := 0.0
	for node in sword.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var aabb := sword.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
		pommel = minf(pommel, aabb.position.y)
	var blade := Vector3.DOWN
	var flat := _camera.global_position - pelvis
	flat.y = 0.0
	flat = flat.normalized()
	var seat := pelvis + Vector3.DOWN * 0.12
	sword.reparent(_view, false)
	sword.global_transform = Transform3D(Basis(blade.cross(flat), blade, flat), seat - blade * pommel)
	return sword
