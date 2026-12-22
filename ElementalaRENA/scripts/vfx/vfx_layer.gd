class_name VfxLayer
extends Resource
## One layer of a VfxRecipe: a Blender library mesh, a particle system, a light or a ground decal,
## with its material, placement and timing. VfxPlayer builds and animates it.
##
## Timing: the layer exists from `start` to `start + life` seconds after the effect starts (or loops
## over `life` when `loop`). `scale_curve` scales it over that span (x = 0..1 of its life) and
## `erosion_curve` dissolves it (0 visible -> 1 gone); either may be null (constant 1 / 0).

enum Kind { MESH, PARTICLES, LIGHT, DECAL }
## What the layer is for. BODY layers carry the silhouette and must equal the gameplay hitbox
## (VfxPlayer.body_extent() measures them).
enum Role { CORE, BODY, EDGE, UNDERLAY, ACCENT, PARTICLES, DISTORT, LIGHT, GROUND }

@export var kind: Kind = Kind.MESH
@export var role: Role = Role.BODY
## Mesh name in assets/vfx/shared/vfx_meshes.glb (MESH layers, and the particle draw mesh when
## `particle_draw_mesh` is empty).
@export var mesh_name: StringName = &"Shell_Full"
@export var material: Material
## Placement relative to the effect (scaled by the effect's size).
@export var offset: Transform3D = Transform3D.IDENTITY
@export var start: float = 0.0
@export var life: float = 0.5
@export var scale_curve: Curve
@export var erosion_curve: Curve
@export var spin_degrees_per_second: Vector3 = Vector3.ZERO
@export var loop: bool = false
## How much of the mesh the drawing fills (painted cards leave a margin round the art), so
## VfxPlayer.body_extent() measures what is seen and not the card.
@export var drawn_fill: Vector2 = Vector2.ONE
## The card turns to face the camera: it's as deep as it is wide.
@export var faces_camera: bool = false
## Each play gets its own turn (camera-facing cards), so repeated bursts don't look stamped.
@export var random_roll: bool = false

@export_group("Particles")
@export var particle_amount: int = 16
@export var particle_process: ParticleProcessMaterial
@export var particle_draw_mesh: StringName = &""
@export var particle_lifetime: float = 0.5
@export_range(0.0, 1.0) var explosiveness: float = 1.0
@export var local_coords: bool = false
@export var trail: bool = false
@export var trail_lifetime: float = 0.2

@export_group("Light")
@export var light_color: Color = Color(1.0, 0.6, 0.25)
@export var light_energy: float = 3.0
@export var light_range: float = 5.0

@export_group("Decal")
@export var decal_texture: Texture2D
@export var decal_color: Color = Color.WHITE
@export var decal_radius: float = 1.0

## The layer's scale at `t` (0..1 of its life).
func scale_at(t: float) -> float:
	return scale_curve.sample_baked(clampf(t, 0.0, 1.0)) if scale_curve != null else 1.0

## The layer's erosion at `t` (0..1 of its life).
func erosion_at(t: float) -> float:
	return erosion_curve.sample_baked(clampf(t, 0.0, 1.0)) if erosion_curve != null else 0.0
