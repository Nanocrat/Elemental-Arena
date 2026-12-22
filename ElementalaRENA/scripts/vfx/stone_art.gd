class_name StoneArt
extends RefCounted
## Earth's solid stone: the rock meshes of the effect library (assets/vfx/shared/vfx_meshes.glb,
## built in Blender) fitted to exact sizes with the toon rock material, so a wall, pillar or
## boulder looks like the collider it is.

const CHUNKS: Array[StringName] = [&"Rock_Chunk_A", &"Rock_Chunk_B", &"Rock_Chunk_C"]
## How much of the spike mesh lies below its widest point.
const SPIRE_SUNK: float = 0.55
static var _materials: Dictionary = {}

## The shared toon rock material for `color`.
static func material(color: Color) -> Material:
	if not _materials.has(color):
		var source := StandardMaterial3D.new()
		source.albedo_color = color
		source.roughness = 0.95
		_materials[color] = ToonStyle.to_toon(source, 0.0035, ToonStyle.INK, false)
	return _materials[color]

## A rock filling `size` metres, centred on its node. `variant` picks the mesh.
static func rock(size: Vector3, color: Color, variant: int = 0) -> MeshInstance3D:
	return fitted(CHUNKS[posmod(variant, CHUNKS.size())], size, material(color))

## Library mesh `mesh_name` scaled to fill `size` and centred on the returned node.
static func fitted(mesh_name: StringName, size: Vector3, surface: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = VfxSpawner.mesh(mesh_name)
	node.material_override = surface
	if node.mesh != null:
		var box := node.mesh.get_aabb()
		var fit := size / box.size
		node.transform = Transform3D(Basis.from_scale(fit), -box.get_center() * fit)
	return node

## A spire `height` tall standing on its node's origin, `radius` wide at the foot: the crystal
## mesh sunk to its widest point, so it tapers up out of the ground.
static func spire(radius: float, height: float, color: Color) -> MeshInstance3D:
	var node := fitted(&"Spike_Shard", Vector3(radius * 2.0, height / (1.0 - SPIRE_SUNK), radius * 2.0), material(color))
	node.position.y += height * (0.5 - SPIRE_SUNK) / (1.0 - SPIRE_SUNK)
	return node
