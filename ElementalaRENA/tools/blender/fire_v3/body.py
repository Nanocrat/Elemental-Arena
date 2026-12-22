"""Fire v3, part 1: the project's CC0 base body (Quaternius Superhero Male, same 65-bone skeleton as every fighter)
turned back into quads and sculpted to the owner's reference: narrow jaw, narrowed eyes, heavy arms, slim waist.
Faces -Y, +X is his left. Loaded by build_fire_v3.py."""
import bpy, bmesh, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

BASE = "assets/characters/Universal Base Characters[Standard]/Base Characters/Godot - UE/Superhero_Male_FullBody.gltf"
EYE = Vector((0.0345, -0.0636, 1.6970))      # his left eyeball
EYE_R = 0.0153

def smooth(t):
    t = max(0.0, min(1.0, t)); return t * t * (3 - 2 * t)

def table(rows, x):
    """Smooth value from (x, value) rows, clamped at the ends."""
    if x <= rows[0][0]: return rows[0][1]
    for (a, u), (b, v) in zip(rows, rows[1:]):
        if x <= b: return u + (v - u) * smooth((x - a) / (b - a))
    return rows[-1][1]

class Brush:
    """Symmetric soft-falloff moves on a list of points: centre and move are given for his left side."""
    def __init__(self, verts): self.v = verts
    def _each(self, c, r):
        c = Vector(c); r = Vector((r, r, r)) if isinstance(r, (int, float)) else Vector(r)
        for v in self.v:
            s = -1.0 if v.co.x < 0 else 1.0
            p = Vector((abs(v.co.x), v.co.y, v.co.z)) - c
            d = math.sqrt((p.x / r.x) ** 2 + (p.y / r.y) ** 2 + (p.z / r.z) ** 2)
            if d < 1.0: yield v, s, p, smooth(1.0 - d)
    def move(self, c, r, d):
        for v, s, p, w in self._each(c, r):
            side = s * (smooth(abs(v.co.x) / 0.004) if c[0] > 0 else 0.0)
            v.co += Vector((d[0] * side, d[1], d[2])) * w
    def scale(self, c, r, k):
        for v, s, p, w in self._each(c, r):
            v.co += Vector((p.x * (k[0] - 1) * s, p.y * (k[1] - 1), p.z * (k[2] - 1))) * w

def load_base():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=BASE)
    for n in ("Eyes", "Eyebrows", "Icosphere"):
        bpy.data.objects.remove(bpy.data.objects[n])
    body = bpy.data.objects["SuperHero_Male"]; arm = bpy.data.objects["Armature"]
    arm.data.pose_position = "REST"
    bm = bmesh.new(); bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.join_triangles(bm, faces=bm.faces, angle_face_threshold=1.0, angle_shape_threshold=1.2)
    bm.to_mesh(body.data); bm.free()
    body.name = "FF_Body"; body.data.name = "FF_Body"
    return body, arm

def face_mask(co):
    """1 on the head, 0 on the neck: split along the jaw line from under the chin to behind the ear."""
    y = co.y
    line = 1.573 + 0.05 * smooth((y + 0.085) / 0.075) + 0.02 * smooth((y - 0.0) / 0.08)
    return smooth((co.z - line + 0.012) / 0.022)

JAW = [(1.570, 0.54), (1.585, 0.62), (1.605, 0.72), (1.625, 0.785), (1.650, 0.86), (1.680, 0.935), (1.710, 0.955), (1.76, 0.97)]

def sculpt_head(body):
    vs = [v for v in body.data.vertices if v.co.z > 1.5 and abs(v.co.x) < 0.14]
    b = Brush(vs)
    for v in vs:                                             # tapered face, small chin
        m = face_mask(v.co)
        if m > 0:
            front = 1.0 - 0.65 * smooth((v.co.y - 0.0) / 0.06)
            v.co.x *= 1.0 + (table(JAW, v.co.z) - 1.0) * m * front
    b.move((0, -0.088, 1.585), (0.03, 0.03, 0.022), (0, -0.0045, -0.0035))      # pointed chin
    b.move((0.050, -0.02, 1.612), (0.03, 0.04, 0.025), (0.001, 0, 0.0015))      # keeps a crisp jaw corner
    b.move((0.046, -0.070, 1.645), (0.022, 0.03, 0.024), (-0.003, 0.0035, 0))   # hollow below the cheekbone
    b.move((0.053, -0.062, 1.674), (0.018, 0.026, 0.013), (0.0015, -0.002, 0))  # cheekbone
    b.scale((0, -0.105, 1.650), (0.027, 0.034, 0.024), (0.74, 1.0, 0.95))       # finer nose
    b.move((0, -0.112, 1.652), (0.016, 0.02, 0.014), (0, 0.0015, 0.0015))
    b.scale((0, -0.093, 1.622), (0.042, 0.03, 0.020), (0.76, 1.0, 1.16))        # smaller, fuller mouth
    b.move((0.021, -0.082, 1.6235), (0.012, 0.02, 0.008), (0, 0.0005, -0.0018))      # corners down
    b.scale((0.0342, -0.076, 1.6965), (0.032, 0.03, 0.024), (1.10, 1.0, 1.04))  # slightly larger eyes
    b.move((0.054, -0.066, 1.700), (0.014, 0.02, 0.011), (0.0005, 0.0, 0.0022)) # outer corner up
    b.move((0.030, -0.083, 1.7035), (0.024, 0.018, 0.0085), (0, -0.0008, -0.0042))   # heavy upper lid
    b.move((0.036, -0.078, 1.6885), (0.022, 0.018, 0.007), (0, -0.0003, 0.0016))    # lower lid up
    b.move((0.022, -0.088, 1.712), (0.022, 0.022, 0.012), (0, -0.0022, -0.0040))     # brow ridge down over the inner eye
    b.move((0.042, -0.076, 1.715), (0.022, 0.024, 0.012), (0, -0.0020, -0.0012))
    b.scale((0.088, 0.008, 1.685), (0.032, 0.05, 0.055), (0.86, 0.9, 0.88))     # smaller ears, closer in
    b.move((0.088, 0.008, 1.685), (0.032, 0.05, 0.055), (-0.006, 0, 0.002))

def sculpt_body(body):
    for v in body.data.vertices:
        c = v.co; s = -1.0 if c.x < 0 else 1.0; x = abs(c.x)
        if c.z > 1.30 and x > 0.20:                          # heavy arms: thicker round the bone, tapering to the wrist
            k = table([(0.20, 1.0), (0.28, 1.24), (0.36, 1.36), (0.44, 1.18), (0.47, 1.16), (0.53, 1.38), (0.59, 1.32), (0.66, 1.12), (0.70, 1.0)], x)
            ay, az = 0.069, 1.450
            c.y = ay + (c.y - ay) * k; c.z = az + (c.z - az) * k
        elif c.z < 1.52:                                     # slim waist under a broad chest
            c.x *= table([(0.95, 1.0), (1.06, 1.06), (1.14, 1.08), (1.24, 1.07), (1.36, 1.05), (1.5, 1.0)], c.z)

SHOULDER, HAND = 0.020, 1.14                                 # wider shoulders (metres a side), bigger hands
def broaden(p):
    """The reference's heroic frame, applied alike to skin and bones: only offsets change, so animations still fit."""
    s = -1.0 if p.x < 0 else 1.0; q = Vector((abs(p.x), p.y, p.z))
    k = 1.0 + (HAND - 1.0) * smooth((q.x - 0.690) / 0.03)
    c = Vector((0.706, 0.065, 1.456)); q = c + (q - c) * k if q.z > 1.2 else q
    q.x += SHOULDER * smooth((q.x - 0.05) / 0.16) * smooth((q.z - 1.22) / 0.14)
    return Vector((q.x * s, q.y, q.z))

def broaden_all(body, arm):
    for v in body.data.vertices: v.co = broaden(v.co)
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
    for b in arm.data.edit_bones:
        if abs(b.tail.x) > 0.15 and b.tail.z > 1.2:
            roll = b.matrix.copy(); h, t = broaden(b.head), broaden(b.tail)
            if b.name.startswith("clavicle"): h = b.head.copy(); t = h + (b.tail - b.head) * 1.0
            t = h + (b.tail - b.head).normalized() * (t - h).length      # keeps every bone's direction exactly
            b.head, b.tail = h, t; b.align_roll(roll.col[2].xyz)
    bpy.ops.object.mode_set(mode="OBJECT")

def subdivide(obj, levels=1):
    mod = obj.modifiers.new("Sub", "SUBSURF"); mod.levels = levels; mod.uv_smooth = "PRESERVE_BOUNDARIES"
    while obj.modifiers[0] != mod:
        bpy.context.view_layer.objects.active = obj; bpy.ops.object.modifier_move_up(modifier=mod.name)
    for m in obj.modifiers:
        if m.type == "ARMATURE": m.show_viewport = False
    new = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    obj.modifiers.remove(mod)
    for m in obj.modifiers: m.show_viewport = True
    old = obj.data; name = old.name; obj.data = new; bpy.data.meshes.remove(old); new.name = name

def material(name, colour, rough=0.8, metal=0.0, emit=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True; m.diffuse_color = (*colour, 1)
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*colour, 1); p.inputs["Roughness"].default_value = rough; p.inputs["Metallic"].default_value = metal
    if emit: p.inputs["Emission Color"].default_value = (*colour, 1); p.inputs["Emission Strength"].default_value = emit
    return m

def new_object(bm, name, mats, arm):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(m)
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    for p in me.polygons: p.use_smooth = True
    o.parent = arm; o.modifiers.new("Armature", "ARMATURE").object = arm
    return o

def rigid(obj, bone):
    obj.vertex_groups.clear(); obj.vertex_groups.new(name=bone).add(range(len(obj.data.vertices)), 1.0, "REPLACE")

def close_mouth(body):
    """Brings the lips together: subdivision shrinks them apart. Measures the gap column by column from the front."""
    t = BVHTree.FromPolygons([v.co.copy() for v in body.data.vertices], [list(p.vertices) for p in body.data.polygons]); gaps = []
    for i in range(23):
        x = 0.001 * i; zs = [1.6135 + 0.0002 * k for k in range(85)]; ys = [t.ray_cast(Vector((x, -0.3, z)), Vector((0, 1, 0)))[0].y for z in zs]
        front = min(ys[:35]); deep = [z for z, y in zip(zs, ys) if y > front + 0.0045 and z < 1.6275]
        gaps.append((min(deep), max(deep)) if deep and x < 0.0205 else None)
    last = [g for g in gaps if g]; assert last, "no mouth gap found"
    for v in body.data.vertices:
        x = abs(v.co.x)
        if x > 0.024 or v.co.y > -0.066 or abs(v.co.z - 1.623) > 0.016: continue
        g = gaps[min(round(x / 0.001), 22)] or last[-1]; mid = (g[0] + g[1]) / 2; half = (g[1] - g[0]) / 2 + 0.0004; d = v.co.z - mid
        v.co.z -= math.copysign(half, d) * (1 - smooth((abs(d) - half) / 0.010)) * (1 - smooth((x - 0.019) / 0.005))

def build_eyes(arm, iris=1.0):
    """Eyeball fronts as rings round the gaze: white, dark limbal ring, iris, pupil, and a small glint."""
    bm = bmesh.new(); N = 20
    rings = [(1.45, 0), (1.0, 0), (0.53, 0), (0.475, 1), (0.36, 2), (0.19, 4), (0.10, 3), (0.0, 3)]   # angle from the gaze, material outside it
    rings = [(a * iris if a < 0.6 else a, m) for a, m in rings]
    for s in (1, -1):
        c = Vector((EYE.x * s, EYE.y, EYE.z)); gaze = Vector((0.015 * s, -1, -0.02)).normalized()
        u = gaze.cross(Vector((0, 0, 1))).normalized(); w = u.cross(gaze)
        prev = None
        for a, mat in rings:
            if a == 0: ring = [bm.verts.new(c + gaze * EYE_R)]
            else: ring = [bm.verts.new(c + (gaze * math.cos(a) + (u * math.cos(t) + w * math.sin(t)) * math.sin(a)) * EYE_R) for t in (k * math.tau / N for k in range(N))]
            if prev:
                for k in range(N):
                    f = bm.faces.new((prev[k], prev[(k + 1) % N], ring[0]) if len(ring) == 1 else (prev[k], prev[(k + 1) % N], ring[(k + 1) % N], ring[k]))
                    f.material_index = mat
            prev = ring
        g = c + (gaze + Vector((-0.17, 0, 0.17))).normalized() * (EYE_R + 0.0004)     # both glints on the same side: one light
        f = bm.faces.new([bm.verts.new(g + (u * math.cos(t) + w * math.sin(t)) * 0.0009) for t in (k * math.tau / 8 for k in range(8))]); f.material_index = 5
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for f in bm.faces:
        if f.normal.y > 0: f.normal_flip()
    o = new_object(bm, "FF_Eyes", [material("face_eye", (0.66, 0.60, 0.56)), material("face_limbal", (0.07, 0.018, 0.010)), material("face_iris_dark", (0.30, 0.075, 0.012)), material("face_pupil", (0.01, 0.006, 0.006)), material("face_iris_ember", (0.62, 0.20, 0.03), emit=0.12),
                                   material("face_glint", (1, 1, 1), emit=1.0)], arm)
    rigid(o, "Head"); return o


def lid_edge(skin, eyes, n=18):
    """His left eye opening seen from the front, as (point on the lid, outward) from the inner corner over the top to the outer
    corner, then back underneath: walks out from the pupil until a ray from the front hits skin instead of eyeball."""
    def first(x, z):
        o = Vector((x, -0.3, z)); d = Vector((0, 1, 0))
        a = skin.ray_cast(o, d); e = eyes.ray_cast(o, d)
        return a[0], (e[0] is None or (a[0] is not None and a[0].y < e[0].y))
    out = []
    for k in range(2 * n):
        t = math.pi - math.pi * k / n; dx, dz = math.cos(t), math.sin(t) * 0.55
        r = 0.002
        while r < 0.03:
            p, covered = first(EYE.x + dx * r, EYE.z + dz * r)
            if covered: break
            r += 0.0003
        out.append((p, Vector((dx, 0, dz)).normalized()))
    return out

BROW = [(0.0095, 1.7030), (0.020, 1.7068), (0.032, 1.7122), (0.044, 1.7160), (0.053, 1.7165), (0.0615, 1.7130)]
def build_lashes_and_brows(body, eyes_obj, arm, left=BROW, right=None, thick=0.0036):
    dg = bpy.context.evaluated_depsgraph_get()
    skin, eyes = BVHTree.FromObject(body, dg), BVHTree.FromObject(eyes_obj, dg)
    n = 18; edge = lid_edge(skin, eyes, n)
    for _ in range(2):                                          # even out the ray steps
        edge = [((edge[i - 1][0] + p * 2 + edge[(i + 1) % len(edge)][0]) / 4, o) for i, (p, o) in enumerate(edge)]
    def on_skin(x, z, lift):
        hit = skin.ray_cast(Vector((x, -0.3, z)), Vector((0, 1, 0)))[0]
        return hit - Vector((0, lift, 0))
    bm = bmesh.new()
    def strip(points, mat, sides=(1, -1)):
        """points: rows of (x, y, z); mirrored to both eyes."""
        for s in sides:
            g = [[bm.verts.new((p.x * s, p.y, p.z)) for p in row] for row in points]
            for a, b in zip(g, g[1:]):
                for i in range(len(a) - 1):
                    f = bm.faces.new((a[i], a[i + 1], b[i + 1], b[i])); f.material_index = mat; f.normal_update()
                    if f.normal.y > 0: f.normal_flip()
    rows = []
    for k in range(1, n + 1):                                   # upper lash line, thicker and winged towards the outer corner
        p, o = edge[k]; u = k / n; w = 0.0009 + 0.0017 * smooth(u * 1.25) * (1 - 0.35 * smooth((u - 0.85) / 0.15))
        rows.append([p - o * 0.0010 - Vector((0, 0.0004, 0)), p + o * w * 0.5 - Vector((0, 0.0011, 0)), on_skin(p.x + o.x * w, p.z + o.z * w, 0.0002)])
    tip = edge[n][0] + Vector((0.0052, 0.004, 0.0030)); rows.append([on_skin(tip.x, tip.z, 0.0004)] * 2 + [on_skin(tip.x, tip.z + 0.0003, 0.0004)])
    strip(rows, 0)
    rows = []
    for k in range(n, 2 * n - 1):                               # thin lower line, outer two thirds
        p, o = edge[k]; u = (k - n) / n; w = 0.0009 * (1 - smooth((u - 0.45) / 0.4)) + 0.0002
        rows.append([p - Vector((0, 0.0003, 0)), on_skin(p.x + o.x * w, p.z + o.z * w, 0.0003)])
    strip(rows, 1)
    # brows: one tapered, slightly raised shape along a straight, angry line that breaks down past its peak
    for side, path in ((1, left),) if right is None else ((1, left), (-1, right)):
        def at(t):
            q = t * (len(path) - 1); i = min(int(q), len(path) - 2); f = q - i
            return Vector((path[i][0] + (path[i + 1][0] - path[i][0]) * f, 0, path[i][1] + (path[i + 1][1] - path[i][1]) * f))
        rows = []; M = 22
        for r in range(M + 1):
            t = r / M; c = at(t); d = at(min(t + 0.05, 1)) - at(max(t - 0.05, 0)); up = Vector((-d.z, 0, d.x)).normalized()
            h = thick * (0.55 + 0.45 * smooth(t * 5)) * (1 - max(0.0, (t - 0.35) / 0.65) ** 1.6) + 0.0001
            rows.append([on_skin((c + up * h * k).x, (c + up * h * k).z, 0.0004 + 0.0010 * (1 - k * k) * (1 - 0.6 * t)) for k in (-1.0, -0.5, 0.0, 0.5, 1.0)])
        strip(rows, 2, (1, -1) if right is None else (side,))
    o = new_object(bm, "FF_Brows", [material("face_lash", (0.018, 0.008, 0.008)), material("face_lash_low", (0.17, 0.065, 0.05)), material("face_brows_fire", (0.16, 0.016, 0.016))], arm)
    rigid(o, "Head"); return o

def lighten(obj, ratio):
    """Collapses a part to `ratio` of its triangles; shapes were sculpted dense, the game doesn't need that."""
    mod = obj.modifiers.new("Dec", "DECIMATE"); mod.ratio = ratio; mod.use_symmetry = False
    bpy.context.view_layer.objects.active = obj
    while obj.modifiers[0] != mod: bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)
