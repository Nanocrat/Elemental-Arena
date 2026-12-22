"""Builds the shared VFX effect-mesh library (VFX revamp part 1, task 1).

Every effect in the game is built from these unit-sized meshes, scaled and shaded in Godot by the
VFX shaders (shaders/vfx/). Run headless:

    blender.exe -b --factory-startup --python tools/blender/build_vfx_meshes.py -- \
        --output assets/vfx/shared/vfx_meshes.glb [--preview build/vfx_preview/kit/meshes.png]

Axes (as seen in Godot after the glTF Y-up conversion): flow / forward is Godot -Z (Blender +Y),
up is Godot +Y (Blender +Z). Meshes meant for velocity-aligned particles (shards, tendrils,
tongues) are long along up, because GPUParticles3D aligns a particle's Y axis to its velocity.
UVs: U runs along the flow (or around a ring), V runs across. Solid pieces (shards, rocks) are
faceted; flowing pieces (shells, ribbons, smoke) are smooth.
"""
import math
import random
import sys

import bmesh
import bpy
from mathutils import Vector

TAU = math.tau


def _args() -> dict:
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"output": "assets/vfx/shared/vfx_meshes.glb", "preview": ""}
    for i, token in enumerate(argv):
        if token in ("--output", "--preview") and i + 1 < len(argv):
            out[token[2:]] = argv[i + 1]
    return out


def _material() -> bpy.types.Material:
    mat = bpy.data.materials.get("VFX") or bpy.data.materials.new("VFX")
    mat.use_nodes = True
    return mat


def _object(name: str, bm: bmesh.types.BMesh, smooth: bool, location: Vector) -> bpy.types.Object:
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    for poly in mesh.polygons:
        poly.use_smooth = smooth
    mesh.materials.append(_material())
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj["preview_offset"] = list(location)
    return obj


def _surface(name: str, fn, nu: int, nv: int, smooth: bool = True, wrap_v: bool = False,
             location: Vector = Vector()) -> bpy.types.Object:
    """A parametric surface fn(u, v) -> Vector over u, v in [0, 1], UVs = (u, v)."""
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    rows = []
    for i in range(nu + 1):
        u = i / nu
        rows.append([bm.verts.new(fn(u, j / nv)) for j in range(nv + 1)])
    for i in range(nu):
        for j in range(nv):
            quad = (rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1])
            if len({v.co.to_tuple(5) for v in quad}) < 3:
                continue
            try:
                face = bm.faces.new(quad)
            except ValueError:
                continue
            for loop, (ui, vj) in zip(face.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                loop[uv_layer].uv = (ui / nu, vj / nv)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5) if wrap_v else None
    bmesh.ops.triangulate(bm, faces=bm.faces)
    return _object(name, bm, smooth, location)


def _rock(name: str, seed: int, location: Vector, squash: Vector, subdiv: int = 1,
          jitter: float = 0.22, smooth: bool = False) -> bpy.types.Object:
    """A lumpy icosphere scaled so its longest axis is 1 m, UVs by sphere projection."""
    rng = random.Random(seed)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=0.5)
    for vert in bm.verts:
        vert.co *= 1.0 + rng.uniform(-jitter, jitter)
        vert.co = Vector((vert.co.x * squash.x, vert.co.y * squash.y, vert.co.z * squash.z))
    _normalise(bm)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co.normalized()
            loop[uv_layer].uv = (0.5 + math.atan2(co.y, co.x) / TAU, 0.5 + math.asin(max(-1, min(1, co.z))) / math.pi)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    return _object(name, bm, smooth, location)


def _normalise(bm: bmesh.types.BMesh, target: float = 1.0, keep_origin: bool = True) -> None:
    """Scales the mesh so its longest bounding-box side is `target`."""
    lo = Vector((min(v.co.x for v in bm.verts), min(v.co.y for v in bm.verts), min(v.co.z for v in bm.verts)))
    hi = Vector((max(v.co.x for v in bm.verts), max(v.co.y for v in bm.verts), max(v.co.z for v in bm.verts)))
    longest = max(hi - lo)
    if longest <= 0.0:
        return
    for vert in bm.verts:
        vert.co *= target / longest


def _shard(bm: bmesh.types.BMesh, base: Vector, axis: Vector, length: float, width: float, sides: int,
           rng: random.Random) -> None:
    """A faceted crystal shard (prism with a pointed tip) from `base` along `axis`."""
    axis = axis.normalized()
    side = axis.orthogonal().normalized()
    other = axis.cross(side).normalized()
    ring_low, ring_mid = [], []
    twist = rng.uniform(0, TAU)
    for k in range(sides):
        a = twist + TAU * k / sides
        offset = (side * math.cos(a) + other * math.sin(a)) * width * rng.uniform(0.8, 1.15)
        ring_low.append(bm.verts.new(base + offset * 0.55))
        ring_mid.append(bm.verts.new(base + axis * length * 0.62 + offset))
    tip = bm.verts.new(base + axis * length + side * width * rng.uniform(-0.15, 0.15))
    bottom = bm.verts.new(base - axis * width * 0.2)
    for k in range(sides):
        n = (k + 1) % sides
        bm.faces.new((ring_low[k], ring_low[n], ring_mid[n], ring_mid[k]))
        bm.faces.new((ring_mid[k], ring_mid[n], tip))
        bm.faces.new((ring_low[n], ring_low[k], bottom))


def _faceted(name: str, build, location: Vector) -> bpy.types.Object:
    bm = bmesh.new()
    build(bm)
    _normalise(bm)
    uv_layer = bm.loops.layers.uv.new("UVMap")
    lo_z = min(v.co.z for v in bm.verts)
    hi_z = max(v.co.z for v in bm.verts)
    for face in bm.faces:
        for loop in face.loops:
            co = loop.vert.co
            loop[uv_layer].uv = ((co.z - lo_z) / max(hi_z - lo_z, 1e-5), 0.5 + math.atan2(co.y, co.x) / TAU)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    return _object(name, bm, False, location)


def _join(target: bpy.types.Object, other: bpy.types.Object) -> None:
    """Merges `other`'s geometry into `target` and deletes `other`."""
    bm = bmesh.new()
    bm.from_mesh(target.data)
    bm.from_mesh(other.data)
    bm.to_mesh(target.data)
    bm.free()
    bpy.data.objects.remove(other, do_unlink=True)


def build_all() -> None:
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    spot = iter(Vector(((i % 6) * 1.6, (i // 6) * -1.6, 0.0)) for i in range(64))

    # Shells: the fireball's body (half dome facing forward, open at the back) and full sphere.
    _surface("Shell_Half", lambda u, v: Vector((
        0.5 * math.sin(u * math.pi * 0.5) * math.cos(v * TAU),
        0.5 * math.cos(u * math.pi * 0.5),
        0.5 * math.sin(u * math.pi * 0.5) * math.sin(v * TAU))), 10, 24, location=next(spot))
    _surface("Shell_Full", lambda u, v: Vector((
        0.5 * math.sin(u * math.pi) * math.cos(v * TAU),
        0.5 * math.sin(u * math.pi) * math.sin(v * TAU),
        0.5 * math.cos(u * math.pi))), 12, 24, location=next(spot))
    # Cones: open (breath stream, apex at the emitter) and long thin tail streak.
    _surface("Cone_Open", lambda u, v: Vector((
        0.48 * u * math.cos(v * TAU), u, 0.48 * u * math.sin(v * TAU))), 12, 20, location=next(spot))
    _surface("Cone_Long", lambda u, v: Vector((
        0.16 * (1.0 - u) ** 1.4 * math.cos(v * TAU), u, 0.16 * (1.0 - u) ** 1.4 * math.sin(v * TAU))),
        14, 12, location=next(spot))

    # Crescents: flat swing arcs around the origin (the swing pivot), tapered at both ends.
    def crescent(arc_degrees: float, width: float):
        arc = math.radians(arc_degrees)

        def fn(u: float, v: float) -> Vector:
            a = -arc * 0.5 + arc * u
            taper = math.sin(u * math.pi) ** 0.7
            r = 0.5 - width * taper * v
            return Vector((r * math.sin(a), r * math.cos(a), 0.0))
        return fn
    _surface("Crescent_Thin", crescent(160.0, 0.06), 24, 2, location=next(spot))
    _surface("Crescent_Wide", crescent(160.0, 0.2), 24, 3, location=next(spot))
    _surface("Crescent_Full", crescent(300.0, 0.12), 32, 3, location=next(spot))

    # Swirl ribbon: 1.5 turns rising 1 m (vortex, cyclone, gather swirl).
    _surface("Swirl_Ribbon", lambda u, v: Vector((
        (0.3 + 0.08 * v) * math.cos(u * TAU * 1.5),
        (0.3 + 0.08 * v) * math.sin(u * TAU * 1.5),
        u * 1.0 + 0.12 * v)), 48, 3, location=next(spot))
    # Rings: flat annulus (ground rings) and a short flaring wall (shockwave).
    _surface("Ring_Flat", lambda u, v: Vector((
        (0.4 + 0.1 * v) * math.cos(u * TAU), (0.4 + 0.1 * v) * math.sin(u * TAU), 0.0)), 48, 2,
        location=next(spot))
    _surface("Ring_Shock", lambda u, v: Vector((
        (0.42 + 0.08 * v) * math.cos(u * TAU), (0.42 + 0.08 * v) * math.sin(u * TAU), 0.25 * v)), 48, 4,
        location=next(spot))
    # Tubes: beam (along flow) and open column (up).
    _surface("Beam_Tube", lambda u, v: Vector((
        0.1 * math.cos(v * TAU), u, 0.1 * math.sin(v * TAU))), 12, 12, location=next(spot))
    _surface("Column_Open", lambda u, v: Vector((
        (0.5 - 0.06 * u) * math.cos(v * TAU), (0.5 - 0.06 * u) * math.sin(v * TAU), u)), 8, 32,
        location=next(spot))

    # Faceted solids.
    rng = random.Random(7)
    _faceted("Spike_Shard", lambda bm: _shard(bm, Vector(), Vector((0, 0, 1)), 1.0, 0.12, 5, rng),
             next(spot))

    def cluster(bm: bmesh.types.BMesh) -> None:
        crng = random.Random(11)
        for k in range(8):
            a = TAU * k / 8 + crng.uniform(-0.2, 0.2)
            lean = 0.15 if k == 0 else crng.uniform(0.35, 0.8)
            axis = Vector((math.cos(a) * lean, math.sin(a) * lean, 1.0))
            length = 1.0 if k == 0 else crng.uniform(0.45, 0.8)
            base = Vector((math.cos(a), math.sin(a), 0.0)) * (0.0 if k == 0 else 0.12)
            _shard(bm, base, axis, length, crng.uniform(0.07, 0.12), 5, crng)
    _faceted("Shard_Cluster", cluster, next(spot))
    _rock("Rock_Chunk_A", 21, next(spot), Vector((1.0, 0.8, 0.65)), subdiv=2, jitter=0.18)
    _rock("Rock_Chunk_B", 22, next(spot), Vector((0.7, 1.0, 0.55)), subdiv=2, jitter=0.25)
    _rock("Rock_Chunk_C", 23, next(spot), Vector((0.9, 0.6, 0.9)), subdiv=1, jitter=0.15)
    _rock("Smoke_Puff", 31, next(spot), Vector((1.0, 1.0, 0.85)), subdiv=3, jitter=0.1, smooth=True)

    # Ink tendril: tapering curling tube along up.
    _surface("Ink_Tendril", lambda u, v: Vector((
        0.18 * math.sin(u * math.pi * 1.6) + 0.06 * (1 - u) * math.cos(v * TAU),
        0.06 * (1 - u) * math.sin(v * TAU),
        u)), 16, 8, location=next(spot))

    # Flame tongue: two crossed, curling, tapered ribbons along up (licking flame), one mesh.
    def tongue_plane(plane: int):
        def fn(u: float, v: float) -> Vector:
            width = 0.2 * math.sin(min(u * 1.3, 1.0) * math.pi * 0.5 + 0.25) * (1.0 - u) ** 0.8
            curl = 0.12 * math.sin(u * math.pi * 1.3)
            across = (v - 0.5) * 2.0 * width
            return Vector((across + curl, 0.0, u)) if plane == 0 else Vector((curl, across, u))
        return fn
    tongue_a = _surface("Tongue_Flame", tongue_plane(0), 16, 3, location=next(spot))
    tongue_b = _surface("Tongue_Flame_B", tongue_plane(1), 16, 3)
    _join(tongue_a, tongue_b)
    # Strip: a long flat subdivided strip (whips, tendrils and trails bent in the shader).
    _surface("Strip_Segment", lambda u, v: Vector(((v - 0.5) * 0.2, u, 0.0)), 24, 1, location=next(spot))
    # Card: a 1x1 quad facing Godot +Z (flipbook billboards).
    _surface("Quad_Card", lambda u, v: Vector((u - 0.5, 0.0, v - 0.5)), 1, 1, location=next(spot))

    # Normalise every non-faceted mesh to a 1 m longest side, keeping its origin.
    for obj in bpy.data.objects:
        if obj.type != "MESH":
            continue
        dims = obj.data
        xs = [v.co.x for v in dims.vertices]
        ys = [v.co.y for v in dims.vertices]
        zs = [v.co.z for v in dims.vertices]
        longest = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
        if longest > 0 and abs(longest - 1.0) > 0.02:
            for vert in dims.vertices:
                vert.co *= 1.0 / longest
        # Flip a quad if its normal points away from Godot +Z (Blender -Y) for the card.
    card = bpy.data.objects.get("Quad_Card")
    if card is not None and card.data.polygons and card.data.polygons[0].normal.y > 0:
        bm = bmesh.new()
        bm.from_mesh(card.data)
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
        bm.to_mesh(card.data)
        bm.free()


def export(path: str) -> None:
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_apply=True,
                              export_materials="PLACEHOLDER", export_yup=True)


def preview(path: str) -> None:
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            obj.location = Vector(obj.get("preview_offset", (0, 0, 0)))
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.show_cavity = True
    scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = 10.5
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = Vector((4.0, -11.0, 9.0))
    target = bpy.data.objects.new("CamTarget", None)
    scene.collection.objects.link(target)
    target.location = Vector((4.0, -2.4, 0.3))
    track = cam.constraints.new("TRACK_TO")
    track.target = target
    track.track_axis = "TRACK_NEGATIVE_Z"
    track.up_axis = "UP_Y"
    scene.camera = cam
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = _args()
    build_all()
    export(args["output"])
    if args["preview"]:
        preview(args["preview"])
    print("VFX meshes:", sorted(o.name for o in bpy.data.objects if o.type == "MESH"))
