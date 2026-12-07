extends Node3D
## Put on a map's root: converts its meshes to the game's cel-shaded look when it loads,
## with a thin ink outline on smaller props (big floors and walls stay clean).

@export var outline_width: float = 0.0014
## Meshes bigger than this (longest side, metres) skip the outline.
@export var outline_max_size: float = 8.0

func _ready() -> void:
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var size := mesh_instance.get_aabb().size * mesh_instance.global_basis.get_scale()
		var width := outline_width if maxf(size.x, maxf(size.y, size.z)) <= outline_max_size else 0.0
		ToonStyle.apply(mesh_instance, width, ToonStyle.INK, false)
