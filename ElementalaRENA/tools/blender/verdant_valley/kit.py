"""Modelling helpers shared by the Verdant Valley art scripts. Coordinates are Godot metres (x, y up, z)."""

import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import greybox as g  # noqa: E402

to_blender = g.to_blender
_mats = {}


def material(name):
    """An empty named material: the name is the contract with VerdantArt (Godot), which supplies the shader."""
    if name not in _mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.use_backface_culling = name not in ("Verdant_Leaves", "Verdant_Ivy", "Verdant_Fern", "Verdant_Grass", "Verdant_Flower")
        _mats[name] = m
    return _mats[name]


def new_object(name, bm, mat, smooth=False):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material(mat))
    if smooth:
        me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def colour_corners(me, values):
    """Vertex colours (linear, per corner) as the active colour attribute."""
    layer = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    layer.data.foreach_set("color", np.asarray(values, np.float32).ravel())
    me.color_attributes.active_color = layer


def corner_positions(me):
    """Godot-space position of every face corner."""
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    index = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", index)
    p = co.reshape(-1, 3)[index]
    return np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1)


def join(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    if len(objects) > 1:
        bpy.ops.object.join()
    objects[0].name = objects[0].data.name = name
    return objects[0]


def apply_modifiers(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def loft(rings, mat="Verdant_Bark", name="loft"):
    """Closed solid through rings of equal point count (Godot points)."""
    bm = bmesh.new()
    rows = [[bm.verts.new(to_blender(*p)) for p in ring] for ring in rings]
    n = len(rows[0])
    for a, b in zip(rows, rows[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_object(name, bm, mat)


def spline(points, steps=6):
    """Catmull-Rom through (x, y, z, radius) points."""
    p = [np.asarray(q, float) for q in points]
    p = [2 * p[0] - p[1]] + p + [2 * p[-1] - p[-2]]
    out = []
    for i in range(1, len(p) - 2):
        a, b, c, d = p[i - 1:i + 3]
        for k in range(steps):
            t = k / steps
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out + [p[-2]]


def tube(points, sides=9, rng=None, wobble=0.0):
    """Limb through (x, y, z, radius) samples; returns the object."""
    rings = []
    side = None
    for i, q in enumerate(points):
        a, b = points[max(i - 1, 0)][:3], points[min(i + 1, len(points) - 1)][:3]
        axis = (b - a) / (np.linalg.norm(b - a) + 1e-9)
        ref = side if side is not None else np.array([1.0, 0, 0]) if abs(axis[0]) < 0.8 else np.array([0, 0, 1.0])
        u = ref - axis * np.dot(ref, axis)
        u /= np.linalg.norm(u)
        side = u
        v = np.cross(axis, u)
        ring = []
        for k in range(sides):
            ang = math.tau * k / sides
            r = max(q[3], 0.02) * (1 + (rng.uniform(-wobble, wobble) if rng is not None else 0.0))
            ring.append(tuple(q[:3] + (u * math.cos(ang) + v * math.sin(ang)) * r))
        rings.append(ring)
    return loft(rings)


def fuse(objects, name, voxel, smooth, faces):
    """Welds overlapping limbs into one skin with soft joints, then reduces it to `faces` triangles."""
    ob = join(objects, name)
    m = ob.modifiers.new("remesh", "REMESH")
    m.mode, m.voxel_size = "VOXEL", voxel
    m = ob.modifiers.new("smooth", "SMOOTH")
    m.factor, m.iterations = 0.5, smooth
    apply_modifiers(ob)
    m = ob.modifiers.new("reduce", "DECIMATE")
    m.ratio = min(1.0, faces / max(1, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
    apply_modifiers(ob)
    return ob


def limb_uv(ob, limbs, scale=2.4):
    """Bark UVs that follow each limb: v runs along it, u goes round a whole number of times (no seam)."""
    me = ob.data
    pos = corner_positions(me)
    segs, info = [], []
    for limb in limbs:
        run = 0.0
        mean = float(np.mean([q[3] for q in limb]))
        turns = max(1, round(math.tau * mean / scale))
        for a, b in zip(limb, limb[1:]):
            length = float(np.linalg.norm(b[:3] - a[:3]))
            segs.append((a, b))
            info.append((run, length, turns))
            run += length
    A = np.array([s[0] for s in segs])
    B = np.array([s[1] for s in segs])
    D = B[:, :3] - A[:, :3]
    L2 = (D * D).sum(1) + 1e-9
    uv = np.zeros((len(pos), 2), np.float32)
    for poly in me.polygons:
        idx = list(poly.loop_indices)
        c = pos[idx].mean(0)
        t = np.clip(((c - A[:, :3]) * D).sum(1) / L2, 0, 1)
        near = np.linalg.norm(A[:, :3] + D * t[:, None] - c, axis=1) - (A[:, 3] + (B[:, 3] - A[:, 3]) * t)
        k = int(np.argmin(near))
        axis = D[k] / math.sqrt(L2[k])
        ref = np.array([1.0, 0, 0]) if abs(axis[0]) < 0.8 else np.array([0, 0, 1.0])
        u = ref - axis * np.dot(ref, axis)
        u /= np.linalg.norm(u)
        v = np.cross(axis, u)
        run, length, turns = info[k]
        face = np.cross(pos[idx[1]] - pos[idx[0]], pos[idx[2]] - pos[idx[0]])
        if abs(np.dot(face, axis)) > 0.75 * np.linalg.norm(face):    # a face across the limb (platform, cut end): lay the bark flat
            for i in idx:
                d = pos[i] - A[k, :3]
                uv[i] = (np.dot(d, u) / scale, np.dot(d, v) / (scale * 1.9))
            continue
        first = None
        for i in idx:
            d = pos[i] - A[k, :3]
            ang = math.atan2(np.dot(d, v), np.dot(d, u)) / math.tau
            if first is None:
                first = ang
            ang += round(first - ang)
            uv[i] = (ang * turns, (run + np.dot(d, axis)) / (scale * 1.9))
    layer = me.uv_layers.get("UVMap") or me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", uv.ravel())


# ------------------------------------------------------------------ rock

def chunk(centre, size, yaw, rng, bevel=0.3, jitter=0.12, tilt=0.0):
    """One fractured block: a jittered box with its edges knocked off. Returns a bmesh in Blender space."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[2], v.co.z * size[1]))
        v.co += Vector([rng.uniform(-jitter, jitter) * s for s in (size[0], size[2] * 0.5, size[1] * 0.6)])
    edges = [e for e in bm.edges if rng.random() < 0.85]
    bmesh.ops.bevel(bm, geom=edges, offset=bevel * rng.uniform(0.6, 1.3), segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.transform(Matrix.Translation(to_blender(*centre)) @ Matrix.Rotation(-yaw, 4, "Z") @ Matrix.Rotation(rng.uniform(-tilt, tilt), 4, "Y") @ Matrix.Rotation(rng.uniform(-tilt, tilt) * 0.5, 4, "X"))
    return bm


def boulder(rng, cuts=16, flat=0.0):
    """Unit boulder (radius ~1, base at y 0..): a block cut by random planes, so every face is broad and flat."""
    planes = []
    for i in range(cuts):
        z = 1 - 2 * (i + 0.5) / cuts
        a = i * 2.399963 + rng.uniform(-0.4, 0.4)
        planes.append((Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z)).normalized(), rng.uniform(0.74, 0.92)))
    if flat:
        planes.append((Vector((0, 0, 1)), flat))
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    for n, d in planes:
        cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=n * d, plane_no=n, clear_outer=True)
        rim = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        if rim:
            bmesh.ops.contextual_create(bm, geom=rim)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.03)
    if cuts > 12:                                                # big stones get worn edges that catch the light
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.035, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def merge(name, parts, mat, colours):
    """Joins (bmesh, colour) parts into one flat-shaded object with a colour per part."""
    out = bmesh.new()
    layer = out.loops.layers.float_color.new("Col")
    for bm, colour in zip(parts, colours):
        table = {v: out.verts.new(v.co) for v in bm.verts}
        for f in bm.faces:
            nf = out.faces.new([table[v] for v in f.verts])
            for loop in nf.loops:
                loop[layer] = colour
        bm.free()
    ob = new_object(name, out, mat)
    ob.data.color_attributes.active_color_index = 0
    return ob


# ------------------------------------------------------------------ foliage cards

class Cards:
    """Collects textured quads with their own shading normals."""

    def __init__(self):
        self.verts, self.uvs, self.normals, self.colours = [], [], [], []

    def quad(self, centre, right, up, normal, colour, uv=(0, 0, 1, 1), colour_top=None):
        c, r, u = (np.asarray(q, float) for q in (centre, right, up))
        self.verts += [c - r - u, c + r - u, c + r + u, c - r + u]
        self.uvs += [(uv[0], uv[1]), (uv[2], uv[1]), (uv[2], uv[3]), (uv[0], uv[3])]
        self.normals += [normal] * 4 if np.ndim(normal) == 1 else list(normal)
        self.colours += [colour] * 2 + [colour_top or colour] * 2

    def build(self, name, mat):
        me = bpy.data.meshes.new(name)
        verts = [to_blender(*v) for v in self.verts]
        me.from_pydata(verts, [], [(i, i + 1, i + 2, i + 3) for i in range(0, len(verts), 4)])
        me.materials.append(material(mat))
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.asarray(self.uvs, np.float32).ravel())
        colour_corners(me, self.colours)
        me.shade_smooth()
        me.normals_split_custom_set([to_blender(*n).normalized() for n in self.normals])
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def random_basis(normal, rng, tilt=0.5):
    """Two axes for a card facing roughly along `normal`, tilted and rolled at random."""
    n = np.asarray(normal, float) + rng.normal(0, tilt, 3)
    n /= np.linalg.norm(n)
    r = np.cross(n, rng.normal(0, 1, 3))
    r /= np.linalg.norm(r)
    return r, np.cross(n, r)


def foliage(blobs, rng, density, card, name, crown=None):
    """Leafy masses: (x, y, z, radius) blobs become a dark core plus a shell of leaf cards shaded as one round form."""
    cards = Cards()
    core = bmesh.new()
    blobs = [np.asarray(b, float) for b in blobs]
    centre = np.mean([b[:3] for b in blobs], 0) if crown is None else np.asarray(crown, float)
    low, high = min(b[1] - b[3] for b in blobs), max(b[1] + b[3] for b in blobs)
    for b in blobs:
        part = bmesh.new()
        bmesh.ops.create_icosphere(part, subdivisions=2, radius=b[3] * 0.66)
        for v in part.verts:
            v.co *= rng.uniform(0.88, 1.08)
            v.co.z *= 0.85
            v.co += to_blender(*b[:3])
        table = {v: core.verts.new(v.co) for v in part.verts}
        for f in part.faces:
            core.faces.new([table[v] for v in f.verts])
        part.free()
        count = int(density * b[3] ** 2)
        for i in range(count):
            y = 1 - 2 * (i + 0.5) / count
            a = i * 2.399963 + rng.uniform(-0.3, 0.3)
            d = np.array([math.cos(a) * math.sqrt(1 - y * y), y, math.sin(a) * math.sqrt(1 - y * y)])
            p = b[:3] + d * np.array([1, 0.85, 1]) * b[3] * rng.uniform(0.74, 1.06)
            if any(np.linalg.norm((p - o[:3]) / np.array([1, 0.85, 1])) < o[3] * 0.7 for o in blobs if o is not b):
                continue                                        # buried in a neighbour: never seen
            size = card * rng.uniform(0.7, 1.25)
            r, u = random_basis(d, rng, 0.62)
            out = p - centre
            n = d * 0.65 + out / (np.linalg.norm(out) + 1e-6) * 0.35
            light = float(np.clip((p[1] - low) / (high - low), 0, 1)) * 0.65 + 0.35 * (d[1] * 0.5 + 0.5)
            cards.quad(p, r * size / 2, u * size / 2, n / np.linalg.norm(n), (light, rng.random(), rng.random(), 1.0))
    return cards.build(name, "Verdant_Leaves"), new_object(name + "_Core", core, "Verdant_LeafCore", smooth=True)


def export(path, objects):
    for o in objects:
        if o.type == "MESH" and len(o.data.color_attributes):      # "ACTIVE" export needs both of these set
            o.data.color_attributes.active_color = o.data.color_attributes[0]
            o.data.color_attributes.render_color_index = 0
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=True, use_selection=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False)


def triangles(objects):
    return sum(len(p.vertices) - 2 for o in objects if o.type == "MESH" for p in o.data.polygons)
