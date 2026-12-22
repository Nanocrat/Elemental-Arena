"""The four stone giants that carry the Hollow Colosseum's roof, carved from flat-faced blocks.

One shared body (kilt, belt, bare chest, arms braced overhead) and one head per element, each with its
own silhouette: Fire a crest of flame points, Water a long wave beard and swept hair, Earth a square
mountain crown and slab beard, Air a hood with feather wings. Local frame: x right, y up, +z towards the
arena, feet at y 0, palms at y PALM_Y; metres.

Preview: blender -b --factory-startup --python tools/blender/hollow_colosseum/giants.py -- <out.png>
"""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "verdant_valley"))
import kit as k  # noqa: E402

PALM_Y = 16.4
HEAD = (0.0, 13.0, 0.75)                                         # centre of the skull
STONE, DARK, GLOW = "Colo_Sandstone", "Colo_Slate", "Colo_Glow"


class Carving:
    """Collects convex blocks as (material, bmesh, colour); colour r = tone, g = random, b = grime."""

    def __init__(self, seed):
        self.rng = np.random.default_rng(seed)
        self.parts = []

    def hull(self, points, tone=0.5, mat=STONE, bevel=0.07, mirror=False, move=None, grime=0.0):
        for side in ((1, -1) if mirror else (1,)):
            bm = bmesh.new()
            for p in points:
                x, y, z = p
                q = Vector((x * side, y, z))
                bm.verts.new(q if move is None else move(q))
            bmesh.ops.convex_hull(bm, input=bm.verts)
            loose = [v for v in bm.verts if not v.link_faces]
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
            bmesh.ops.dissolve_limit(bm, angle_limit=0.02, verts=bm.verts, edges=bm.edges)
            if bevel:
                bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
            bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            self.parts.append((mat, bm, (tone + self.rng.uniform(-0.05, 0.05), self.rng.random(), grime, 1.0)))

    def box(self, lo, hi, taper=1.0, **options):
        """Axis box from lo to hi; the top is scaled by `taper` about its middle."""
        cx, cz = (lo[0] + hi[0]) / 2, (lo[2] + hi[2]) / 2
        low = [(x, lo[1], z) for x in (lo[0], hi[0]) for z in (lo[2], hi[2])]
        high = [(cx + (x - cx) * taper, hi[1], cz + (z - cz) * taper) for x, _, z in low]
        self.hull(low + high, **options)

    def limb(self, a, b, ra, rb, sides=7, squash=1.0, **options):
        a, b = Vector(a), Vector(b)
        axis = (b - a).normalized()
        u = axis.cross(Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((0, 1, 0))).normalized()
        v = axis.cross(u)
        pts = []
        for c, r in ((a, ra), (b, rb)):
            for i in range(sides):
                t = math.tau * (i + 0.5) / sides
                pts.append(tuple(c + u * math.cos(t) * r + v * math.sin(t) * r * squash))
        self.hull(pts, **options)


def body(c):
    # Kilt: a heavy tapered block with standing pleats and a front panel.
    c.hull([(x * s, y, z) for x, y, z in ((3.5, 0, 1.5), (3.6, 0, -1.6), (2.1, 6.2, 1.15), (2.1, 6.2, -1.3)) for s in (1, -1)], tone=0.36, grime=0.25)
    for i in range(9):
        t = (i - 4) / 4.0
        foot, top = 3.35 * t, 2.0 * t
        out = 1.62 - 0.35 * abs(t)
        c.hull([(foot - 0.34, 0, out - 0.2), (foot + 0.34, 0, out - 0.2), (foot, 0, out + 0.42),
                (top - 0.2, 6.1, 0.9), (top + 0.2, 6.1, 0.9), (top, 6.1, 1.42 - 0.2 * abs(t))], tone=0.5 - 0.06 * (i % 2), bevel=0.04, grime=0.2)
    c.hull([(x * s, y, z) for x, y, z in ((1.25, 0.5, 2.15), (0.0, -0.1, 2.3), (0.95, 6.0, 1.55), (1.25, 0.5, 1.7), (0.95, 6.0, 1.0)) for s in (1, -1)], tone=0.62)
    for y in (1.5, 2.6, 3.7):                                    # chevrons cut on the panel
        c.hull([(x * s, y + dy, 2.32 - 0.13 * y + dz) for x, dy, dz in ((0.8, 0.42, -0.1), (0.8, 0.12, -0.1), (0.0, -0.05, 0.1), (0.0, -0.35, 0.1), (0.4, 0.0, -0.2)) for s in (1, -1)], tone=0.3, mat=DARK, bevel=0.03)
    for s in (1, -1):                                            # toes
        for i in range(4):
            c.box((s * 1.95 + (i - 2) * 0.5, -0.02, 1.4), (s * 1.95 + (i - 2) * 0.5 + 0.46, 0.55 - 0.05 * i, 2.35 - 0.12 * i), taper=0.85, tone=0.55)
    # Belt with a round buckle (the element's light).
    c.box((-2.35, 5.85, -1.5), (2.35, 6.75, 1.62), tone=0.3, mat=DARK, bevel=0.1)
    c.limb((0, 6.3, 1.4), (0, 6.3, 2.0), 0.95, 0.8, sides=8, tone=0.55, mat=DARK)
    c.limb((0, 6.3, 1.95), (0, 6.3, 2.1), 0.5, 0.42, sides=6, tone=0.5, mat=GLOW, bevel=0.03)
    # Waist, stomach blocks, chest, collar.
    c.hull([(x * s, y, z) for x, y, z in ((1.95, 6.6, 1.1), (1.9, 6.6, -1.2), (2.35, 9.0, 1.2), (2.4, 9.0, -1.4)) for s in (1, -1)], tone=0.42)
    for row, y in enumerate((6.95, 7.85)):
        c.box((0.04, y - 0.04, 0.9), (1.28 + row * 0.1, y + 0.88, 1.36 + row * 0.12), taper=0.97, tone=0.54, mirror=True, bevel=0.13)
    c.hull([(1.3, 7.0, 1.25), (2.1, 7.2, 0.8), (2.5, 8.8, 0.95), (1.35, 8.6, 1.45), (2.2, 7.6, 0.2)], tone=0.47, mirror=True)
    c.hull([(x * s, y, z) for x, y, z in ((2.3, 8.7, 1.1), (2.4, 8.7, -1.5), (3.2, 10.3, 0.9), (3.2, 10.4, -1.5), (1.6, 11.6, 0.4), (1.6, 11.6, -1.2)) for s in (1, -1)], tone=0.45)
    c.hull([(0.08, 8.75, 1.35), (0.08, 10.45, 1.55), (1.9, 8.75, 1.5), (2.75, 9.4, 1.15), (2.85, 10.5, 0.95), (1.0, 9.2, 2.1), (1.6, 10.0, 1.95), (0.3, 10.9, 1.2)], tone=0.6, mirror=True)
    c.hull([(0.0, 10.75, 1.45), (0.0, 11.25, 1.2), (2.8, 11.15, 0.7), (2.7, 11.5, 0.2), (1.2, 10.8, 1.55)], tone=0.52, mirror=True)
    # Arms: shoulder caps, raised upper arms, braced forearms, flat hands under the load.
    for s in (1, -1):
        c.limb((s * 2.6, 10.6, -0.2), (s * 3.95, 11.5, -0.1), 1.25, 1.2, sides=8, tone=0.58)
        c.limb((s * 3.5, 10.9, -0.1), (s * 4.75, 13.5, 0.5), 1.12, 0.98, sides=7, tone=0.48)
        c.limb((s * 3.75, 11.6, 0.55), (s * 4.55, 13.2, 1.05), 0.6, 0.55, sides=6, tone=0.6)      # biceps
        c.limb((s * 4.72, 12.9, 0.45), (s * 4.3, 15.4, 0.15), 1.02, 0.72, sides=7, tone=0.54)
        for y in (14.35, 14.95):                                                                 # arm rings
            c.limb((s * (4.72 - 0.17 * (y - 12.9)), y, 0.24), (s * (4.68 - 0.17 * (y - 12.9)), y + 0.32, 0.2), 1.0, 0.97, sides=8, tone=0.45, mat=DARK, bevel=0.04)
        c.box((s * 4.25 - 1.15, 15.45, -1.0), (s * 4.25 + 1.15, 16.1, 1.05), taper=1.12, tone=0.55)
        for i in range(4):
            x = s * 4.25 + (i - 1.5) * 0.6
            c.hull([(x - 0.27, 15.65, 0.9), (x + 0.27, 15.65, 0.9), (x - 0.27, 16.3, 0.9), (x + 0.27, 16.3, 0.9),
                    (x - 0.24, 15.85, 1.95), (x + 0.24, 15.85, 1.95), (x - 0.24, 16.35, 1.85), (x + 0.24, 16.35, 1.85)], tone=0.5 + 0.05 * (i % 2), bevel=0.05)
    c.limb((0, 10.9, -0.1), (0, 12.2, 0.35), 1.15, 0.95, sides=8, tone=0.4)


def head(c, element):
    """A calm, heavy face tipped down towards the fighters."""
    turn = Matrix.Translation(Vector(HEAD)) @ Matrix.Rotation(math.radians(13), 4, "X")

    def at(q):
        return turn @ q

    def h(points, **options):
        c.hull(points, move=at, **options)

    s2 = (1, -1)
    # Skull and jaw: behind the face plane, so eyes sit in shadow under the brow.
    h([(x * s, y, z) for x, y, z in ((1.12, 1.5, 0.75), (1.3, 0.3, 0.6), (1.2, 0.4, -1.3), (0.9, 1.9, -1.0), (0.75, 1.95, 0.4), (1.0, -0.9, -0.9), (1.1, -0.6, 0.45)) for s in s2], tone=0.45)
    h([(x * s, y, z) for x, y, z in ((1.12, -0.35, 0.6), (0.95, -1.25, 0.75), (0.42, -1.85, 1.12), (0.42, -1.45, 1.3), (0.8, -0.6, 1.02), (0.9, -1.0, -0.4)) for s in s2], tone=0.52)
    h([(x * s, y, z) for x, y, z in ((0.95, 0.72, 0.95), (0.9, 1.45, 0.88), (0.3, 1.6, 1.0), (0.3, 0.75, 1.2)) for s in s2], tone=0.58)      # forehead
    h([(0.1, 0.42, 1.36), (0.1, 0.78, 1.38), (1.12, 0.72, 0.92), (1.12, 0.98, 0.88), (0.6, 0.5, 1.3), (0.6, 0.82, 1.24), (0.3, 0.6, 0.8), (1.1, 0.8, 0.5)], tone=0.64, mirror=True, bevel=0.04)      # brow
    h([(x * s, y, z) for x, y, z in ((0.17, 0.55, 1.3), (0.15, 0.6, 0.9), (0.22, -0.2, 1.62), (0.34, -0.42, 1.25), (0.3, -0.38, 1.0), (0.12, -0.42, 1.6)) for s in s2], tone=0.66, bevel=0.035)      # nose
    h([(0.42, -0.02, 1.12), (0.98, 0.18, 0.92), (1.14, -0.1, 0.6), (0.85, -0.62, 0.9), (0.42, -0.45, 1.15), (0.8, -0.1, 1.2)], tone=0.6, mirror=True, bevel=0.04)      # cheekbones
    h([(x * s, y, z) for x, y, z in ((0.5, -0.78, 1.16), (0.0, -0.66, 1.4), (0.0, -0.88, 1.42), (0.46, -0.9, 1.15), (0.3, -0.8, 0.8)) for s in s2], tone=0.55, bevel=0.025)      # lips
    h([(x * s, y, z) for x, y, z in ((0.4, -0.95, 1.14), (0.0, -0.95, 1.36), (0.0, -1.17, 1.34), (0.32, -1.16, 1.15), (0.2, -1.0, 0.8)) for s in s2], tone=0.6, bevel=0.025)
    h([(0.28, 0.12, 1.02), (0.28, 0.33, 1.08), (0.84, 0.2, 0.98), (0.84, 0.38, 0.98), (0.55, 0.06, 1.1), (0.55, 0.4, 1.12), (0.5, 0.2, 0.7)], tone=0.5, mirror=True, mat=GLOW, bevel=0.0)      # eyes
    h([(1.2, 0.45, 0.2), (1.2, -0.4, 0.15), (1.42, 0.6, -0.15), (1.42, -0.2, -0.1), (1.2, 0.4, -0.3), (1.2, -0.45, -0.2)], tone=0.5, mirror=True, bevel=0.04)      # ears

    if element == "Fire":
        for x, y, z, tall, lean in ((0.0, 1.55, 0.35, 2.3, 0.0), (0.48, 1.5, 0.3, 1.75, 0.35), (0.92, 1.25, 0.2, 1.3, 0.65), (0.25, 1.5, -0.5, 1.9, 0.15), (0.8, 1.2, -0.6, 1.4, 0.55), (1.15, 0.6, -0.4, 1.15, 0.8)):
            h([(x - 0.33, y - 0.5, z - 0.35), (x + 0.33, y - 0.5, z - 0.35), (x - 0.33, y - 0.5, z + 0.4), (x + 0.33, y - 0.5, z + 0.4), (x - 0.25 + lean * 0.3, y + tall * 0.4, z + 0.15),
               (x + 0.35 + lean * 0.3, y + tall * 0.35, z), (x + lean, y + tall, z - 0.45)], tone=0.42 + 0.1 * (x % 0.5), mirror=x > 0.05, bevel=0.04)
        h([(x * s, y, z) for x, y, z in ((1.22, 1.15, 0.85), (1.22, 1.5, 0.75), (0.0, 1.45, 1.2), (0.0, 1.05, 1.28), (1.3, 1.2, -0.2)) for s in s2], mat=DARK, tone=0.5)
        for x in (0.0, 0.42):
            h([(x - 0.24, -1.35, 0.95), (x + 0.24, -1.35, 0.95), (x - 0.2, -1.45, 1.35), (x + 0.2, -1.45, 1.35), (x * 0.7, -2.5 + x * 0.9, 1.3)], tone=0.42, mirror=x > 0, bevel=0.03)
    elif element == "Water":
        for i, (x, w) in enumerate(((0.0, 0.42), (0.55, 0.36), (0.98, 0.3))):            # beard in long falling waves
            drop = 3.7 - 1.0 * i
            h([(x - w, -0.95 + 0.4 * i, 1.0 - 0.3 * i), (x + w, -0.95 + 0.4 * i, 0.95 - 0.35 * i), (x, -1.2, 1.55 - 0.35 * i), (x - w * 0.8, -drop * 0.6, 1.5 - 0.2 * i), (x + w * 1.05, -drop * 0.6, 1.4 - 0.25 * i), (x + 0.12, -drop, 1.15 - 0.1 * i)], tone=0.58 - 0.08 * i, mirror=i > 0, bevel=0.05)
        for i in range(4):                                                               # hair swept back like a breaker
            h([(0.05 + 0.32 * i, 1.75 - 0.18 * i, 0.95 - 0.12 * i), (0.4 + 0.32 * i, 1.5 - 0.22 * i, 0.9 - 0.15 * i), (0.1 + 0.36 * i, 2.35 - 0.25 * i, -0.2), (0.5 + 0.36 * i, 2.0 - 0.3 * i, -0.3), (0.3 + 0.4 * i, 1.0 - 0.6 * i, -1.7), (0.6 + 0.4 * i, 0.4 - 0.6 * i, -1.6)], tone=0.4 + 0.07 * (i % 2), mirror=True, bevel=0.05)
        h([(1.12, 0.9, 0.55), (1.5, 0.7, 0.1), (1.2, 0.9, -0.6), (1.35, -1.6, 0.35), (1.7, -1.4, -0.1), (1.4, -2.3, 0.0)], tone=0.42, mirror=True)
    elif element == "Earth":
        h([(x * s, y, z) for x, y, z in ((1.36, 1.0, 1.05), (1.36, 1.0, -1.35), (1.55, 1.75, 1.15), (1.55, 1.75, -1.45)) for s in s2], mat=DARK, tone=0.45, bevel=0.08)
        for x, tall, w in ((0.0, 1.75, 0.6), (0.98, 1.1, 0.5)):                          # crown of three peaks
            for z in (0.55, -0.7):
                h([(x - w, 1.7, z - 0.6), (x + w, 1.7, z - 0.6), (x - w, 1.7, z + 0.6), (x + w, 1.7, z + 0.6), (x - 0.12, 1.75 + tall, z - 0.1), (x + 0.16, 1.7 + tall * 0.93, z + 0.12)], tone=0.6 if z > 0 else 0.4, mirror=x > 0, bevel=0.05)
        h([(x * s, y, z) for x, y, z in ((1.12, -0.55, 0.85), (0.6, -1.15, 1.35), (1.15, -2.3, 0.95), (0.72, -2.55, 1.25), (1.0, -0.6, 0.2), (0.9, -2.3, 0.4)) for s in s2], tone=0.42, bevel=0.07)
        for x in (0.0, 0.56):
            h([(x - 0.22, -1.25, 1.3), (x + 0.22, -1.25, 1.28), (x - 0.24, -2.65 + x * 0.3, 1.25), (x + 0.24, -2.65 + x * 0.3, 1.2), (x, -1.9, 1.52)], tone=0.6, mirror=x > 0, bevel=0.04)
    else:
        h([(x * s, y, z) for x, y, z in ((1.45, 0.9, 1.0), (0.75, 2.05, 1.12), (0.0, 2.45, 1.05), (1.35, 0.9, -1.4), (0.6, 2.2, -1.5), (0.0, 1.6, 0.9), (0.95, 1.2, 0.8)) for s in s2], tone=0.46, bevel=0.07)      # hood
        h([(1.2, 1.0, 1.1), (1.6, 0.9, 0.7), (1.3, -1.7, 1.0), (1.75, -1.9, 0.5), (1.3, 1.0, -0.8), (1.5, -1.9, -0.6)], tone=0.4, mirror=True, bevel=0.07)
        for i in range(4):                                                               # a wing of feathers each side
            h([(1.35, 0.75 + 0.28 * i, 0.55 - 0.1 * i), (1.42, 1.15 + 0.3 * i, 0.5 - 0.1 * i), (1.6, 0.95 + 0.3 * i, 0.2 - 0.1 * i), (2.25 + 0.12 * i, 1.6 + 0.62 * i, -0.65 - 0.12 * i), (2.0 + 0.1 * i, 1.95 + 0.62 * i, -0.75 - 0.12 * i)], tone=0.66 - 0.05 * i, mirror=True, bevel=0.03)
        h([(x * s, y, z) for x, y, z in ((0.28, 1.75, 1.18), (0.0, 2.15, 1.2), (0.0, 1.35, 1.25), (0.0, 1.75, 1.32)) for s in s2], mat=GLOW, bevel=0.02)


def carve(element, seed=3):
    c = Carving(seed)
    body(c)
    head(c, element)
    return c.parts


def to_mesh(parts, name, matrix):
    """One object per material, placed by `matrix` (Godot frame)."""
    made = []
    swap = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))      # Godot (x, y, z) -> Blender (x, -z, y)
    for mat in (STONE, DARK, GLOW):
        chosen = [(bm, colour) for m, bm, colour in parts if m == mat]
        for bm, _ in chosen:
            bm.transform(swap @ matrix)
        made.append(k.merge("%s_%s" % (name, mat[5:]), [bm for bm, _ in chosen], mat, [colour for _, colour in chosen]))
    return made


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    made = []
    for i, element in enumerate(("Fire", "Water", "Earth", "Air")):
        made += to_mesh(carve(element), "Giant_" + element, Matrix.Translation((i * 13.0, 0, 0)))
    colours = {STONE: (0.67, 0.53, 0.38, 1), DARK: (0.33, 0.37, 0.37, 1), GLOW: (0.3, 1.0, 0.6, 1)}
    for name, c in colours.items():
        k.material(name).diffuse_color = c
    print("TRIS", k.triangles(made) // 4, "each")
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    s = scene.display.shading
    s.light, s.color_type, s.show_shadows, s.show_cavity, s.show_object_outline = "STUDIO", "MATERIAL", True, True, True
    s.shadow_intensity = 0.5
    scene.render.resolution_x, scene.render.resolution_y = 2000, 1400
    out = sys.argv[sys.argv.index("--") + 1]
    for shot, (loc, target, lens) in {"all": ((19.5, 3, 46), (19.5, 8.2, 0), 32), "faces_1": ((6.5, 7.5, 22), (6.5, 13.0, 0), 42), "faces_2": ((32.5, 7.5, 22), (32.5, 13.0, 0), 42)}.items():
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        cam.data.lens = lens
        scene.collection.objects.link(cam)
        cam.location = k.to_blender(*loc)
        cam.rotation_euler = (k.to_blender(*target) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = cam
        scene.render.filepath = out.replace(".png", "_%s.png" % shot)
        bpy.ops.render.render(write_still=True)
