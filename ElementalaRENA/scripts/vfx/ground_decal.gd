class_name GroundDecal
extends RefCounted
## Ground markers that follow the terrain: a Decal projects the marker onto whatever is under it
## (slopes, steps, ledges) instead of a flat quad that floats or clips. Fighters' meshes live on
## their own render layer so markers never paint onto a fighter standing in them.

## Render layer 2: fighters (still drawn by every camera and light, which see all layers).
const FIGHTER_LAYER: int = 1 << 1
## How far above and below its centre a marker reaches the ground.
const PROJECT_HEIGHT: float = 6.0

## Puts every mesh under `root` (a fighter model) on FIGHTER_LAYER.
static func keep_off(root: Node) -> void:
	for node in root.find_children("*", "VisualInstance3D", true, false):
		(node as VisualInstance3D).layers = FIGHTER_LAYER

## A glowing decal of `texture` covering `size` (x by z metres) in `color`.
static func make(texture: Texture2D, size: Vector2, color: Color, glow: float = 1.2) -> Decal:
	var decal := Decal.new()
	decal.size = Vector3(size.x, PROJECT_HEIGHT, size.y)
	decal.texture_albedo = texture
	decal.texture_emission = texture
	decal.emission_energy = glow
	decal.modulate = color
	decal.albedo_mix = 1.0
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	decal.normal_fade = 0.25   # fades on near-vertical faces instead of smearing down walls
	decal.cull_mask = 0xFFFFF & ~FIGHTER_LAYER & ~VfxPlayer.RENDER_LAYER   # nor on effect cards (it would show their quads)
	return decal
