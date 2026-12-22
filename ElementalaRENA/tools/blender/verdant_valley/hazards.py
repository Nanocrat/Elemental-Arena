"""Verdant Valley hazard pieces -> verdant_hazards.glb. Run after art.py (it cuts the finished log):

  blender -b --factory-startup --python tools/blender/verdant_valley/hazards.py -- <project_root> [preview.png]

HZ_LogHalf_1/2  the fallen log snapped in the middle, each with its own origin so it can tumble away
HZ_Ice          a frozen river crossing: x runs bank to bank, the walkable top is flat at y 0
"""

import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import greybox as g  # noqa: E402
import kit as k      # noqa: E402

ICE_LENGTH, ICE_WIDTH, ICE_DEEP = 8.0, 4.6, 0.45


def log_halves(root, rng):
    """Cuts ART_Log at the river's middle with a splintered break."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(root, "assets", "environments", "verdant_valley", "verdant_art.glb"))
    fresh = [o for o in bpy.data.objects if o not in before]
    source = next(o for o in fresh if o.name.startswith("ART_Log")).data.copy()
    for o in fresh:
        bpy.data.objects.remove(o, do_unlink=True)
    source.materials.clear()
    for m in list(bpy.data.materials):                          # else ours would be named Verdant_Bark.001
        bpy.data.materials.remove(m)
    (cx, cz), (dx, dz) = g.river_at_z(13.0)
    middle = k.to_blender(cx, 0.0, cz)
    along = (k.to_blender(cx - dz, 0.0, cz + dx) - middle).normalized()
    out = []
    for i, side in enumerate((-1.0, 1.0), start=1):
        bm = bmesh.new()
        bm.from_mesh(source)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)  # glTF splits vertices along UV seams; the cut must close
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=middle + along * side * 0.35,
                               plane_no=along * -side, clear_outer=True)
        rim = [e for e in bm.edges if e.is_boundary and abs((e.verts[0].co - middle).dot(along) - side * 0.35) < 0.02]
        cap = bmesh.ops.holes_fill(bm, edges=rim)["faces"]
        assert cap, "the log's cut did not close"
        cap = bmesh.ops.triangulate(bm, faces=cap)["faces"]
        for f in cap:
            f.material_index = 1
            f.normal_update()
            if f.normal.dot(along) * side > 0.0:                 # faces the break
                f.normal_flip()
        solid = set(bm.faces)
        # Splinters: long thin wedges standing out of the break.
        for _ in range(11):
            a, r = rng.uniform(0, math.tau), rng.uniform(0.15, 0.95)
            root_at = middle + along * side * 0.5 + Vector((-along.y, along.x, 0.0)) * math.cos(a) * r + Vector((0, 0, -0.32 + math.sin(a) * r))
            tip = root_at - along * side * rng.uniform(0.45, 1.1)
            u, w = Vector((-along.y, along.x, 0.0)) * rng.uniform(0.08, 0.17), Vector((0, 0, rng.uniform(0.07, 0.15)))
            base = [bm.verts.new(root_at + q) for q in (u, w, -u, -w)]
            peak = bm.verts.new(tip)
            for j in range(4):
                bm.faces.new((base[j], base[(j + 1) % 4], peak)).material_index = 1
            bm.faces.new(base[::-1]).material_index = 1
        bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces if f not in solid])
        centre = sum((v.co for v in bm.verts), Vector()) / len(bm.verts)
        bmesh.ops.translate(bm, verts=bm.verts, vec=-centre)
        half = k.new_object("HZ_LogHalf_%d" % i, bm, "Verdant_Bark", smooth=True)
        half.data.materials.append(k.material("Verdant_Splinter"))
        for p in half.data.polygons:                             # crisp broken wood against the round bark
            p.use_smooth = p.material_index == 0
        half.location = centre
        out.append(half)
    return out


def ice(rng):
    """A thick faceted floe with a flat top, ragged long edges and a few frozen shards along them."""
    bm = bmesh.new()
    n = 9
    top, low = [], []
    for side in (-1, 1):
        for i in range(n):
            t = (i / (n - 1) * 2 - 1) * side
            taper = 1.0 - 0.12 * abs(t) ** 3
            z = side * (ICE_WIDTH / 2) * taper * (rng.uniform(0.84, 1.08))
            top.append((t * ICE_LENGTH / 2, 0.0, -z))
    for x, y, z in top:
        low.append((x * 0.97, -ICE_DEEP * rng.uniform(0.8, 1.2), z * 0.86))
    ring_top = [bm.verts.new(k.to_blender(*p)) for p in top]
    ring_mid = [bm.verts.new(k.to_blender(x * 1.012, -0.09, z * 1.03)) for x, _, z in top]
    ring_low = [bm.verts.new(k.to_blender(*p)) for p in low]
    count = len(top)
    bm.faces.new(ring_top)
    bm.faces.new(ring_low[::-1])
    for a, b in ((ring_top, ring_mid), (ring_mid, ring_low)):
        for i in range(count):
            bm.faces.new((a[i], a[(i + 1) % count], b[(i + 1) % count], b[i]))
    for _ in range(12):
        side = rng.choice((-1, 1))
        x, z = rng.uniform(-0.46, 0.46) * ICE_LENGTH, side * ICE_WIDTH * rng.uniform(0.44, 0.52)
        r, h = rng.uniform(0.12, 0.26), rng.uniform(0.3, 0.85)
        lean = (rng.uniform(-0.15, 0.15), side * rng.uniform(0.05, 0.3))
        foot = [bm.verts.new(k.to_blender(x + math.cos(a) * r, -0.12, z + math.sin(a) * r * 0.8)) for a in np.arange(5) / 5 * math.tau]
        neck = [bm.verts.new(k.to_blender(x + lean[0] * 0.6 + math.cos(a) * r * 0.75, h * 0.62, z + lean[1] * 0.6 + math.sin(a) * r * 0.6))
                for a in np.arange(5) / 5 * math.tau]
        tip = bm.verts.new(k.to_blender(x + lean[0], h, z + lean[1]))
        for i in range(5):
            j = (i + 1) % 5
            bm.faces.new((foot[i], foot[j], neck[j], neck[i]))
            bm.faces.new((neck[i], neck[j], tip))
        bm.faces.new(foot[::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for loop in f.loops:
            loop[uv].uv = (loop.vert.co.x, loop.vert.co.y)
    return k.new_object("HZ_Ice", bm, "Verdant_Ice")


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = np.random.default_rng(5)
    pieces = log_halves(args[0], rng) + [ice(rng)]
    k.export(os.path.join(args[0], "assets", "environments", "verdant_valley", "verdant_hazards.glb"), pieces)
    print("HAZARD_REPORT " + json.dumps({o.name: k.triangles([o]) for o in pieces}))


if __name__ == "__main__":
    main()
