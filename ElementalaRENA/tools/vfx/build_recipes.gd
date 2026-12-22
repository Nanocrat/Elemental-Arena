extends Node
## Rebuilds every VFX recipe and material variant from tools/vfx/recipes_*.gd into resources/vfx/.
##   "$GV" --headless --path . res://tools/vfx/build_recipes.tscn

const MODULES: Array[String] = [
	"res://tools/vfx/recipes_shared.gd",
	"res://tools/vfx/recipes_hit_accents.gd",
	"res://tools/vfx/recipes_element_tiers.gd",
	"res://tools/vfx/recipes_elements.gd",
	"res://tools/vfx/recipes_fire.gd",
	"res://tools/vfx/recipes_shadow.gd",
]

func _ready() -> void:
	for path in MODULES:
		(load(path) as GDScript).call(&"build")
		print("built ", path.get_file())
	print("VFX recipes built.")
	get_tree().quit()
