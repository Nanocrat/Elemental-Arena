extends Node
## Renders the element select splash cutouts: every fighter in their splash pose, toon-shaded on a
## transparent background, cropped with a clear border (SplashArt inks the outline at runtime).
## One cutout per colour: <id>.png is colour 0, <id>_alt<n>.png colour n (ElementDefinition.alt_palettes).
## <id>_ink.png is the main menu's silhouette (see _capture_ink).
## <id>.json and <id>_ink.json say where the body is in the two; paint_effects.py paints each element's ink round it.
## Needs a window (no --headless):
##   $GV --path . res://tools/splash_capture/splash_capture.tscn                 -> build/splash/ (preview)
##   $GV --path . res://tools/splash_capture/splash_capture.tscn -- export       -> assets/ui/splash/
##   optional: only=steel,fire  palettes=0,2
## After an export run `$GV --headless --path . --import`.
## The poses are in SPLASH_POSES, in the vocabulary of SplashPose.

const SplashPose: GDScript = preload("res://tools/splash_capture/splash_pose.gd")
const FIGHTER: PackedScene = preload("res://scenes/actors/enemies/ai_fighter.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/actors/player/player.tscn")
const PREVIEW_DIR: String = "res://build/splash/"
const EXPORT_DIR: String = "res://assets/ui/splash/"
const SIZE: Vector2i = Vector2i(1500, 1300)
## Transparent border kept around the cutout so the runtime ink outline isn't clipped.
const PAD: int = 24
## Pixels per metre of the main menu silhouettes (SplashArt.INK_SCALE says how big they are drawn).
const INK_SCALE: float = 500.0
## One pose per fighter: "clip" [animation, how far in (0-1), which way they face in degrees (+ is picture right)] is a frame
## of the game's motion capture, so weight and balance are a real body's; the SplashPose keys then change what the
## picture needs (the face to the viewer, a hand). Also "camera" [from, at, fov], "no_rim" (materials without the toon rim
## light: a wide stance stretches the hips' shading, and the rim turns that into a white patch), "no_glint" (the same for the
## highlight, which looks like a grey stain on broad dark cloth), "ripple" (waves in the cloth, see Ripple), "trim" [mesh, box in its rest
## pose] (leaves that part of the mesh out), "sword" (Steel's greatsword drawn), "ink" (what the main menu's silhouette does differently) and "bottom_pad" (empty space under the
## figure, as a fraction of its height: the art is drawn screen-tall, so this lifts a floating figure off the ground).
const SPLASH_POSES: Dictionary = {
	# A high kick at full stretch, the coat flying out under it.
	&"fire": {
		"clip": [&"mixamo/RoundhouseKick", 0.5, -48.0],
		"look": {"at": Vector3(-0.55, -0.02, 1.0), "tip": 8.0},
		"camera": [Vector3(0.0, 0.6, 4.2), Vector3(0.0, 0.95, 0.0), 38.0],
	},
	# A long low lunge with both hands riding the wave.
	&"water": {
		"clip": [&"mixamo/MeiaLua", 0.15, 12.0],
		"look": {"at": Vector3(-0.6, -0.02, 1.0), "tip": 2.0},
		"hand_l": "soft", "hand_r": "soft",
		"camera": [Vector3(0.0, 0.5, 4.2), Vector3(0.0, 0.9, 0.0), 40.0],
	},
	# A palm driven out of a deep lunge, all the weight behind it.
	&"earth": {
		"clip": [&"mixamo/PalmStrike", 0.45, -70.0],
		"look": {"at": Vector3(-0.75, -0.08, 1.0), "tip": 0.0},
		"hand_l": "fist",
		"no_rim": ["EF_Cloth_Olive"],
		"camera": [Vector3(0.0, 0.5, 4.0), Vector3(0.0, 0.8, 0.0), 38.0],
	},
	# Light on one foot, arms out on the wind.
	&"air": {
		"clip": [&"mixamo/MmaHighKick", 0.2, -30.0],
		"look": {"at": Vector3(-0.2, -0.05, 1.0), "tip": 6.0},
		"camera": [Vector3(0.0, 0.6, 4.2), Vector3(0.0, 0.95, 0.0), 38.0],
	},
	# Driving off the back toes, striking ahead with two fingers: one line from the heel to the fingertips.
	# The trailing elbow must fold towards his front (picture left), the striking one level, across him: any other way
	# wrings the shoulder, and the pauldron with it.
	&"lightning": {
		"clip": [&"Sprint", 0.34, -48.0],
		"spine": Vector3(28.0, -10.0, 0.0),   # the striking shoulder comes round, clear of the neck
		"look": {"at": Vector3(-0.6, -0.11, 1.0), "tip": 0.0},
		"arm_l": [Vector3(0.85, -0.45, -0.25), Vector3(0.75, -0.65, 0.05), Vector3(0.75, -0.65, 0.05), Vector3(-0.3, -0.2, -0.9)], "hand_l": "sword",
		"arm_r": [Vector3(-0.95, 0.06, 0.2), Vector3(-0.93, 0.1, 0.36), Vector3(-0.93, 0.12, 0.34), Vector3(0.1, -0.9, 0.2)], "hand_r": "sword",
		"leg_l": {"thigh": Vector3(0.66, -0.74, -0.1), "calf": Vector3(0.82, -0.56, -0.2), "toes": Vector3(0.42, -0.9, 0.0), "up": Vector3(-0.8, -0.5, 0.2), "ball": 45.0},
		"leg_r": {"thigh": Vector3(-0.92, 0.1, 0.38), "calf": Vector3(0.38, -0.92, -0.05), "toes": Vector3(-0.76, -0.56, 0.32)},
		"no_rim": ["LF_Cloth_Navy", "LF_Cloth_Indigo"],
		"no_glint": ["LF_Cloth_Navy", "LF_Cloth_Indigo", "LF_Leather_Black"],
		"wind": Vector3(2.2, 1.6, 0.4),
		"ripple": {"scarf_a": [14, 12, 4, -10, -18, -14, 4, 16, 18], "scarf_b": [24, 10, 6, 0, -10, -16, -4, 14]},
		"camera": [Vector3(0.0, 0.5, 4.6), Vector3(0.0, 0.8, 0.0), 40.0],
	},
	# On the prowl, coming in low.
	&"shadow": {
		"clip": [&"mixamo/MeiaLua", 0.87, -45.0],
		"look": {"at": Vector3(-0.3, -0.05, 1.0), "tip": -10.0},
		"hand_l": "claw", "hand_r": "open",
		"camera": [Vector3(0.0, 0.5, 4.0), Vector3(0.0, 0.8, 0.0), 38.0],
	},
	# The greatsword drawn back for the thrust, the kasa over his eyes.
	&"steel": {
		"clip": [&"mixamo/GS_Attack", 0.25, 85.0],
		"look": {"at": Vector3(0.25, -0.28, 1.0), "tip": 4.0},
		"sword": true,
		"ink": {"hips": {"turn": Vector3(25.0, 0.0, 0.0)}, "look": {"at": Vector3(0.25, -0.05, 1.0), "tip": 0.0}},   # the blade seen at full length
		"camera": [Vector3(0.0, 0.5, 4.4), Vector3(0.0, 0.95, 0.0), 42.0],
	},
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

func _capture(index: int, palette: int, path: String) -> void:
	var pose: Dictionary = SPLASH_POSES[MatchSettings.ELEMENT_IDS[index]]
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
	fighter.rotation.y = PI   # towards the camera
	# Let spawn effects (landing dust, element-switch bursts) fade before the shot.
	await get_tree().create_timer(1.0).timeout
	var camera: Array = pose["camera"]
	_camera.fov = camera[2]
	_camera.look_at_from_position(camera[0], camera[1])
	var figure: RefCounted = await _strike(fighter, rig, pose)
	await get_tree().create_timer(1.2).timeout   # hanging cloth and hair settle into the pose
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	var used := image.get_used_rect()
	var bottom := PAD + roundi(used.size.y * float(pose.get("bottom_pad", 0.0)))
	var cut := Image.create_empty(used.size.x + PAD * 2, used.size.y + PAD + bottom, false, Image.FORMAT_RGBA8)
	image.convert(Image.FORMAT_RGBA8)
	cut.blit_rect(image, used, Vector2i(PAD, PAD))
	cut.save_png(ProjectSettings.globalize_path(path))
	print("saved ", path, " ", cut.get_size())
	if palette == 0:
		_write_points(fighter, rig, path.get_basename() + ".json", Vector2(used.position) - Vector2(PAD, PAD))
		if pose.has("ink"):
			figure.apply(pose.merged(pose["ink"], true))
		await _capture_ink(path.get_basename() + "_ink.png", fighter, rig)
	fighter.queue_free()
	await get_tree().process_frame

## The main menu's silhouette: the same pose from ground level without perspective, so both feet stand on one
## line. Every fighter is at INK_SCALE, their lowest foot is on the bottom edge and their hips are over the middle.
func _capture_ink(path: String, fighter: CharacterMovement, rig: PlayerAnimationController) -> void:
	_view.size = Vector2i(2000, SIZE.y)   # room for a greatsword at arm's length
	_camera.set_orthogonal(SIZE.y / INK_SCALE, 0.05, 50.0)
	_camera.look_at_from_position(Vector3(0.0, 1.1, 6.0), Vector3(0.0, 1.1, 0.0))
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := _view.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var used := image.get_used_rect()
	var middle := _view.size.x / 2
	var reach := maxi(middle - used.position.x, used.end.x - middle)
	_write_points(fighter, rig, path.get_basename() + ".json", Vector2(middle - reach - PAD, used.position.y - PAD))
	_view.size = SIZE
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	var cut := Image.create_empty((reach + PAD) * 2, used.size.y + PAD * 2, false, Image.FORMAT_RGBA8)
	cut.blit_rect(image, used, Vector2i(used.position.x - middle + reach + PAD, PAD))
	cut.save_png(ProjectSettings.globalize_path(path))
	print("saved ", path, " ", cut.get_size())

## Where the body's joints are in a cutout whose corner is at `corner` of the view, in pixels.
func _write_points(fighter: CharacterMovement, rig: PlayerAnimationController, path: String, corner: Vector2) -> void:
	var skeleton := rig.get_model_skeleton()
	var points: Dictionary = {}
	for bone in ["Head", "spine_03", "pelvis", "upperarm_l", "upperarm_r", "hand_l", "hand_r", "middle_03_l", "middle_03_r", "calf_l", "calf_r", "foot_l", "foot_r", "ball_l", "ball_r"]:
		var at := _camera.unproject_position(skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone(bone)).origin) - corner
		points[bone] = [at.x, at.y]
	var middle := skeleton.global_transform * skeleton.get_bone_global_pose(skeleton.find_bone("pelvis")).origin
	points["metre"] = _camera.unproject_position(middle).distance_to(_camera.unproject_position(middle + _camera.global_basis.y))
	if rig.get_model_element() == &"steel":
		var sword := (fighter.get_node("SteelGreatsword") as SteelGreatsword).get("_sword") as Node3D
		var tip := _camera.unproject_position(sword.global_transform * Vector3(0.0, 1.6, 0.0)) - corner
		points["tip"] = [tip.x, tip.y]
	FileAccess.open(path, FileAccess.WRITE).store_string(JSON.stringify(points))

## Stops the rig on the pose's frame of motion capture, applies the pose's own changes and returns the SplashPose.
func _strike(fighter: CharacterMovement, rig: PlayerAnimationController, pose: Dictionary) -> RefCounted:
	fighter.set_physics_process(false)
	rig.set_process(false)
	rig.set_physics_process(false)
	(rig.get("_animation_tree") as AnimationTree).active = false
	(rig.get("_face") as HeroFace).frozen = true   # no blink in the picture
	fighter.get_node("HeatAura").set_process(false)
	for node in fighter.find_children("*", "", true, false):
		if node is VfxPlayer:
			(node as VfxPlayer).hide()   # loose flames would widen the cutout
	var retarget := rig.get("_retarget_modifier") as RetargetModifier3D
	for child in (rig.get("_source_skeleton") as Skeleton3D).get_children():
		if child is SkeletonModifier3D and child != retarget:
			(child as SkeletonModifier3D).active = false
	var skeleton := rig.get_model_skeleton()
	for child in skeleton.get_children():
		if child is ClothPhysics:
			_blow(child as ClothPhysics, pose.get("wind", Vector3.ZERO))
		elif child is SkeletonModifier3D:
			(child as SkeletonModifier3D).active = false
	var clip: Array = pose["clip"]
	var player := rig.get("_source_player") as AnimationPlayer
	player.play(clip[0])
	player.seek(player.get_animation(clip[0]).length * float(clip[1]), true)
	player.pause()
	for frame in range(4):
		await get_tree().process_frame
	# The retarget lends the visible model its pose only while the skeleton updates: read it there, keep it after.
	var body: Dictionary = {}
	var read := func() -> void:
		for bone in range(skeleton.get_bone_count()):
			if (rig.get("_source_skeleton") as Skeleton3D).find_bone(skeleton.get_bone_name(bone)) >= 0:
				body[bone] = skeleton.get_bone_pose(bone)
	skeleton.skeleton_updated.connect(read, CONNECT_ONE_SHOT)
	await skeleton.skeleton_updated
	await get_tree().process_frame
	retarget.active = false
	for bone: int in body:
		skeleton.set_bone_pose(bone, body[bone])
	for material_name: String in pose.get("no_rim", []):
		_take_light_off(skeleton, material_name, "rim_amount")
	for material_name: String in pose.get("no_glint", []):
		_take_light_off(skeleton, material_name, "spec_amount")
	if pose.has("trim"):
		_trim(skeleton, pose["trim"][0], pose["trim"][1])
	if pose.get("sword", false):
		_draw_sword(fighter)
	if pose.has("ripple"):
		var ripple := Ripple.new()
		ripple.chains = pose["ripple"]
		skeleton.add_child(ripple)   # after ClothPhysics, so it bends what the wind left
	var figure: RefCounted = SplashPose.new(skeleton, float(clip[2]))
	figure.apply(pose)
	return figure

## Waves in streaming cloth: a steady wind pulls a ribbon out as straight as a board.
class Ripple extends SkeletonModifier3D:
	## Per chain (as in cloth_<chain>_<joint>): degrees each joint turns in the picture, + is counterclockwise.
	var chains: Dictionary = {}

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		for chain: String in chains:
			var degrees: Array = chains[chain]
			for joint in range(degrees.size()):
				var bone := skeleton.find_bone("cloth_%s_%d" % [chain, joint])
				var now := skeleton.get_bone_global_pose(bone)
				skeleton.set_bone_global_pose(bone, Transform3D(Basis(Vector3.BACK, deg_to_rad(float(degrees[joint]))) * now.basis, now.origin))

## Leaves the triangles that lie inside `box` (rest pose) out of a mesh.
func _trim(skeleton: Skeleton3D, mesh_name: String, box: AABB) -> void:
	var worn := skeleton.find_children(mesh_name, "MeshInstance3D", true, false)[0] as MeshInstance3D
	var cut := ArrayMesh.new()
	for surface in range(worn.mesh.get_surface_count()):
		var arrays := worn.mesh.surface_get_arrays(surface)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var corners: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var kept := PackedInt32Array()
		for corner in range(0, corners.size(), 3):
			var triangle := corners.slice(corner, corner + 3)
			if not box.has_point((points[triangle[0]] + points[triangle[1]] + points[triangle[2]]) / 3.0):
				kept.append_array(triangle)
		arrays[Mesh.ARRAY_INDEX] = kept
		cut.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		cut.surface_set_material(surface, worn.mesh.surface_get_material(surface))
	var shown: Array[Material] = []
	for surface in range(cut.get_surface_count()):
		shown.append(worn.get_surface_override_material(surface))
	worn.mesh = cut
	for surface in range(shown.size()):
		worn.set_surface_override_material(surface, shown[surface])

func _take_light_off(skeleton: Skeleton3D, material_name: String, light: String) -> void:
	for node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		for surface in range(mesh.mesh.get_surface_count()):
			var worn := mesh.get_active_material(surface) as ShaderMaterial
			if worn != null and mesh.mesh.surface_get_material(surface).resource_name == material_name:
				worn = worn.duplicate() as ShaderMaterial
				worn.set_shader_parameter(light, 0.0)
				mesh.set_surface_override_material(surface, worn)

## Gusts on hanging cloth: they bend each strand's own gravity, each strand a little later than the last,
## so the pieces stream in curves and not as one board.
func _blow(cloth: ClothPhysics, wind: Vector3) -> void:
	var weights: Array[float] = []
	for index in range(cloth.setting_count):
		weights.append(cloth.get_gravity(index))
	var time := 0.0
	while is_instance_valid(cloth) and cloth.is_inside_tree():
		for index in range(cloth.setting_count):
			var gust := 0.75 + 0.45 * sin(time * 9.0 - index * 0.55)
			var pull := Vector3.DOWN * weights[index] + wind * gust + Vector3.UP * 1.2 * sin(time * 7.0 - index * 0.8)
			cloth.set_gravity(index, pull.length())
			cloth.set_gravity_direction(index, pull.normalized())
		await get_tree().physics_frame
		time += 1.0 / Engine.physics_ticks_per_second

## Steel's greatsword in both hands, held as in a match.
func _draw_sword(fighter: CharacterMovement) -> void:
	var greatsword := fighter.get_node("SteelGreatsword") as SteelGreatsword
	greatsword.set_process(false)
	(greatsword.get("_sword") as Node3D).reparent(greatsword, false)
	greatsword.set("_state", SteelGreatsword.State.DRAWN)
	var grip := greatsword.get("_grip_ik") as GreatswordGripIK
	grip.active = true
	grip.influence = 1.0
