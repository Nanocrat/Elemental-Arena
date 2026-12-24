class_name TechniqueProps
extends RefCounted
## Solid things the second kit throws, raises and drops (D90): from technique_props.glb (tools/blender/technique_props.py),
## Steel's props and Earth's rocks. Pivots are at the base; blades point down.

const SCENE: String = "res://assets/vfx/shared/technique_props.glb"
static var _library: Dictionary = {}

static func make(kind: StringName, size: float) -> Node3D:
	var holder := Node3D.new()
	var node: Node3D
	match kind:
		&"Rock":
			node = StoneArt.rock(Vector3.ONE * size, Color(0.45, 0.37, 0.28), randi())
			size = 1.0
		&"Greatsword", &"Shard":
			node = SteelShard.make_prop(kind)
		_:
			node = _from_library(kind)
	if node != null:
		holder.add_child(node)
		node.scale *= size
	return holder

static func _from_library(kind: StringName) -> Node3D:
	if not _library.has(kind) and ResourceLoader.exists(SCENE):
		var root := (load(SCENE) as PackedScene).instantiate()
		for child in root.find_children("*", "MeshInstance3D", true, false):
			var mesh := (child as MeshInstance3D).mesh.duplicate() as Mesh
			for surface in range(mesh.get_surface_count()):
				var toon := ToonStyle.to_toon(mesh.surface_get_material(surface), 0.012)
				if String(child.name) in ["IcePane", "Icicle"]:   # opens for the player standing behind it
					toon = load("res://resources/vfx/materials/el_toon_ice_clear.tres") as Material
				if toon != null:
					mesh.surface_set_material(surface, toon)
			_library[StringName(child.name)] = mesh
		root.free()
	if not _library.has(kind):
		return null
	var instance := MeshInstance3D.new()
	instance.mesh = _library[kind]
	return instance

## Shows a prop at `at` that travels from `from_u` to `to_u` metres above it, waits, and sinks away again.
static func perform(kind: StringName, at: Vector3, size: float, facing: Vector3, beat: Dictionary) -> Node3D:
	var root := Vfx.scene_root()
	if root == null:
		return null
	var prop := make(kind, size)
	root.add_child(prop)
	prop.global_position = at + Vector3.UP * float(beat.get("from_u", -2.0))
	facing.y = 0.0
	if facing.length_squared() > 0.001:
		prop.look_at(prop.global_position + facing, Vector3.UP)
	prop.rotate_object_local(Vector3.RIGHT, deg_to_rad(float(beat.get("tilt", 0.0))))
	prop.rotate_object_local(Vector3.BACK, deg_to_rad(float(beat.get("roll", 0.0))))
	var tween := prop.create_tween()
	var end := at + Vector3.UP * float(beat.get("to_u", 0.0)) + facing.normalized() * float(beat.get("travel", 0.0))
	tween.tween_property(prop, "global_position", end, float(beat.get("secs", 0.2))).set_trans(Tween.TRANS_QUART) \
			.set_ease(Tween.EASE_IN if float(beat.get("from_u", -2.0)) > float(beat.get("to_u", 0.0)) else Tween.EASE_OUT)
	if beat.has("to_tilt"):
		tween.parallel().tween_property(prop, "rotation:x", prop.rotation.x + deg_to_rad(float(beat.to_tilt)), float(beat.get("secs", 0.2)))
	if beat.has("clap"):   # the second half of a pair: waits, then slams across
		tween.tween_interval(float(beat.get("wait", 0.2)))
		tween.tween_property(prop, "global_position", end + facing.normalized() * float(beat.clap), 0.09).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)
	tween.tween_interval(float(beat.get("hold", 0.6)))
	tween.tween_property(prop, "scale", Vector3.ONE * 0.01, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	tween.tween_callback(prop.queue_free)
	return prop

## The fighter's own shape, left standing in shadow for `seconds`.
static func decoy(body: Node3D, seconds: float) -> void:
	var rig := body.get_node_or_null("VisualRig")
	var skeletons := rig.find_children("*", "Skeleton3D", true, false) if rig != null else []
	var root := Vfx.scene_root()
	if skeletons.is_empty() or root == null:
		return
	var source := skeletons[0] as Skeleton3D
	var copy := source.duplicate(0) as Skeleton3D
	root.add_child(copy)
	copy.global_transform = source.global_transform
	for bone in range(source.get_bone_count()):
		copy.set_bone_pose(bone, source.get_bone_pose(bone))
	for node in copy.find_children("*", "", true, false):
		var mesh := node as GeometryInstance3D
		if mesh != null:
			mesh.material_override = ShadowFx.shadow_material()
			mesh.transparency = 0.0
		elif not node is Node3D:
			node.queue_free()
	copy.create_tween().tween_callback(copy.queue_free).set_delay(seconds)
