"""Fire Fighter (Meshy reconstruction) modelling kit. Runs inside Blender.
Outlines are read off the reference screenshots as pixels; `ref_cameras.json` holds the solved cameras of
those screenshots (view 1 front, 2 side, 6/7 three-quarter, 3/9/8 head close-ups, 12 back), so a pixel can be put
back in 3D by triangulation (T), at a known depth (F, S) or on a body surface (Surf.hit)."""
import bpy, bmesh, json, math, os
import numpy as np
from mathutils import Vector, Matrix
from mathutils.geometry import delaunay_2d_cdt

HERE = os.path.dirname(os.path.abspath(__file__)) if "__file__" in globals() else FM_DIR
CFG = globals().get("CFG", {})      # another fighter's settings (its build.py): prefix, name, refs, palette, stance. Empty = Fire
PFX, CHAR = CFG.get("prefix", "FF_"), CFG.get("name", "Fire_Fighter")
_J = json.load(open(CFG.get("refs", os.path.join(HERE, "ref_cameras.json"))))
FOC = _J["foc"]
ORIGIN = _J.get("origin", (0.012, 0.047, 0.96))      # the screenshots' origin relative to the game skeleton's
SIZE = {int(v): tuple(s) for v, s in _J["size"].items()} if "size" in _J else {1: (836, 948), 2: (600, 1035), 3: (717, 632), 6: (702, 937), 7: (518, 965), 8: (750, 629), 9: (570, 574), 12: (861, 1061)}
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))

def _cam(v):
    yaw, pit, d, cx, cy = _J["cams"][str(v)]
    f = Vector((-math.sin(yaw) * math.cos(pit), math.cos(yaw) * math.cos(pit), -math.sin(pit)))
    r = Vector((math.cos(yaw), math.sin(yaw), 0))
    return Vector(ORIGIN) - f * d, r, r.cross(f), f, cx, cy
CAM = {v: _cam(v) for v in SIZE}

def ray(v, px, py):
    pos, r, u, f, cx, cy = CAM[v]
    return pos, (f + r * ((px - cx) / FOC) - u * ((py - cy) / FOC)).normalized()
def F(px, py, y, v=1):
    """Pixel of a front view at world depth y."""
    o, d = ray(v, px, py); return o + d * ((y - o.y) / d.y)
def S(px, py, x, v=2):
    """Pixel of the side view at world x."""
    o, d = ray(v, px, py); return o + d * ((x - o.x) / d.x)
def T(**views):
    """Triangulate: T(v1=(px,py), v6=(px,py), ...)."""
    A = np.zeros((3, 3)); b = np.zeros(3)
    for k, p in views.items():
        o, d = ray(int(k[1:]), *p); m = np.eye(3) - np.outer(d, d); A += m; b += m @ np.array(o)
    return Vector(np.linalg.solve(A, b))
def pix(v, p):
    pos, r, u, f, cx, cy = CAM[v]; d = p - pos; z = d.dot(f)
    return cx + FOC * d.dot(r) / z, cy - FOC * d.dot(u) / z

def lerp(a, b, t): return a + (b - a) * t
def smooth(t): t = max(0.0, min(1.0, t)); return t * t * (3 - 2 * t)
def mir(p): return Vector((-p[0], p[1], p[2]))

class Surf:
    """A tube-like body surface: rows (h, cx, cy, rx, front, back, power) along local z of `frame`.
    az = 0 is the front (-Y), +90 the character's left (+X)."""
    def __init__(self, rows, frame=None):
        self.rows = sorted(rows); self.M = frame or Matrix(); self.I = self.M.inverted()
    def row(self, h):
        R = self.rows
        if h <= R[0][0]: return R[0][1:]
        for a, b in zip(R, R[1:]):
            if h <= b[0]:
                t = (h - a[0]) / (b[0] - a[0]); return tuple(lerp(p, q, t) for p, q in zip(a[1:], b[1:]))
        return R[-1][1:]
    def radius(self, az, h):
        cx, cy, rx, rf, rb, n = self.row(h); a = math.radians(az)
        s, c = abs(math.sin(a)), math.cos(a); ry = rf if c > 0 else rb
        return ((s / rx) ** n + (abs(c) / ry) ** n) ** (-1.0 / n)
    def at(self, az, h, off=0.0):
        cx, cy = self.row(h)[:2]; r = self.radius(az, h) + off; a = math.radians(az)
        return self.M @ Vector((cx + r * math.sin(a), cy - r * math.cos(a), h))
    def uv(self, p):
        q = self.I @ p; cx, cy = self.row(q.z)[:2]
        dx, dy = q.x - cx, q.y - cy
        return math.degrees(math.atan2(dx, -dy)), q.z, math.hypot(dx, dy)
    def hit(self, v, px, py, off=0.0):
        """(az, h) where the ray through a reference pixel first meets the surface (closest approach if it misses)."""
        o, d = ray(v, px, py); c = (self.M @ Vector((*self.row(sum(r[0] for r in self.rows) / len(self.rows))[:2], self.rows[len(self.rows) // 2][0])) - o).dot(d)
        best = None
        for i in range(401):
            p = o + d * (c - 0.5 + i * 0.0025); az, h, r = self.uv(p); g = r - self.radius(az, h) - off
            if g <= 0: return az, h
            if best is None or g < best[0]: best = (g, az, h)
        return best[1:]

# ---------------------------------------------------------------- mesh building
def new_obj(name, bm, mats, coll, angle=32, doubles=True):
    name = name.replace("FF_", PFX, 1)          # shared pieces are written with Fire's prefix
    old = bpy.data.objects.get(name)
    if old: bpy.data.meshes.remove(old.data)
    if name in bpy.data.meshes: bpy.data.meshes.remove(bpy.data.meshes[name])
    if doubles: bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    for m in mats: me.materials.append(mat(m))
    ob = bpy.data.objects.new(name, me); collection(coll).objects.link(ob)
    for p in me.polygons: p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(angle))
    return ob

PALETTE = CFG.get("palette") or {"Skin": "c98f6b", "Black": "231a1c", "Trouser": "2b2022", "Red": "a3222b", "DarkRed": "6d1a22", "Orange": "d8622b",
           "Leather": "46332f", "Gold": "b98a58", "Glove": "2a2023", "Hair": "3a2320", "Boot": "2a1f22", "Sole": "7d1f26", "face_eyes": "ff8a2b"}
GLOW = CFG.get("glow") or {"face_eyes": 2.0}
def tint(n, code):
    m = bpy.data.materials[n if n.startswith("face") else PFX + n]; c = [int(code[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [x / 12.92 if x < .04045 else ((x + .055) / 1.055) ** 2.4 for x in c] + [1]; b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = m.diffuse_color = lin
    if "Shade" in m.node_tree.nodes: m.node_tree.nodes["Shade"].inputs[7].default_value = lin      # colour x drawn shadows (shade.py)
    if n in GLOW: b.inputs["Emission Color"].default_value = lin; b.inputs["Emission Strength"].default_value = GLOW[n]
def mat(n):
    full = n if n.startswith("face") else PFX + n          # ToonStyle draws no ink outline on materials named face...
    m = bpy.data.materials.get(full)
    if not m:
        m = bpy.data.materials.new(full); m.use_nodes = True; m.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8; tint(n, PALETTE[n])
    return m
def collection(n):
    c = bpy.data.collections.get(n)
    if not c:
        c = bpy.data.collections.new(n); root = bpy.context.scene.collection
        (bpy.data.collections.get(CHAR) or root).children.link(c)
    return c

def loft(bm, rings, cap0=False, cap1=False, mat=0, closed=True, tip=None):
    vs = [[bm.verts.new(p) for p in r] for r in rings]; n = len(rings[0]); fs = []
    for a, b in zip(vs, vs[1:]):
        for i in range(n if closed else n - 1):
            fs.append(bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i])))
    if tip is not None:
        t = bm.verts.new(tip); fs += [bm.faces.new((vs[-1][i], vs[-1][(i + 1) % n], t)) for i in range(n)]
    if cap0: fs.append(bm.faces.new(vs[0][::-1]))
    if cap1: fs.append(bm.faces.new(vs[-1]))
    for f in fs: f.material_index = mat
    return vs, fs

def thick(bm, pts, faces, t, mat=0, normals=None, chamfer=0.0):
    """Closed plate from an outer sheet: pts, faces (index tuples, any consistent winding), thickness t inwards.
    `normals` = outward direction per point. chamfer > 0 pulls the outer rim in for a catch-light edge."""
    N = normals
    if N is None:
        N = [Vector() for _ in pts]
        for f in faces:
            a, b, c = (pts[i] for i in f[:3]); n = (b - a).cross(c - a)
            for i in f: N[i] = N[i] + n
        N = [n.normalized() for n in N]
    count = {}
    for f in faces:
        for a, b in zip(f, f[1:] + f[:1]): count[(a, b)] = 1
    rim = [(a, b) for a, b in count if (b, a) not in count]
    outer = [bm.verts.new(p) for p in pts]; inner = [bm.verts.new(p - n * t) for p, n in zip(pts, N)]
    fs = [bm.faces.new([outer[i] for i in f]) for f in faces] + [bm.faces.new([inner[i] for i in reversed(f)]) for f in faces]
    if chamfer:
        cen = sum(pts, Vector()) / len(pts); mid = {}
        for i in {i for e in rim for i in e}:
            mid[i] = bm.verts.new(pts[i] - N[i] * min(chamfer, t * .7))
        # pull the outer rim towards its neighbours' centre
        nb = {}
        for a, b in rim: nb.setdefault(a, []).append(b); nb.setdefault(b, []).append(a)
        for i, m in mid.items():
            a, b = (pts[j] for j in nb[i][:2]); e = (b - a).normalized(); inward = N[i].cross(e)
            if inward.dot(cen - pts[i]) < 0: inward = -inward
            outer[i].co = pts[i] + inward * chamfer
        for a, b in rim:
            fs.append(bm.faces.new((outer[b], outer[a], mid[a], mid[b]))); fs.append(bm.faces.new((mid[b], mid[a], inner[a], inner[b])))
    else:
        for a, b in rim: fs.append(bm.faces.new((outer[b], outer[a], inner[a], inner[b])))
    for f in fs: f.material_index = mat
    return outer, inner

def inset(poly, d):
    """Offset a 2D polygon inwards by d."""
    A = sum(a.x * b.y - b.x * a.y for a, b in zip(poly, poly[1:] + poly[:1])); s = 1 if A > 0 else -1; out = []; n = len(poly)
    for i in range(n):
        p, a, b = poly[i], poly[i - 1], poly[(i + 1) % n]
        e1, e2 = (p - a).normalized(), (b - p).normalized(); n1, n2 = Vector((-e1.y, e1.x)) * s, Vector((-e2.y, e2.x)) * s
        m = (n1 + n2); m = m.normalized() if m.length > 1e-6 else n1
        out.append(p + m * (d / max(m.dot(n1), 0.45)))
    return out

def panel(bm, surf, outline, off, t, mat=0, trim=0.0, trim_mat=1, trim_up=0.004, step=(22.0, 0.07), trim_edges=None, scale=None, shape=None, chamfer=0.0, holes=()):
    """Curved plate on `surf`: outline is a list of (az, h). `trim` metres of raised border along `trim_edges`
    (indices of outline edges, all by default). shape(az, h) adds extra lift (folds, flare)."""
    k = scale or math.radians(1) * sum(surf.radius(a, h) for a, h in outline) / len(outline)      # degrees -> metres
    P = [Vector((a * k, h)) for a, h in outline]; HO = [[Vector((a * k, h)) for a, h in q] for q in holes]
    def build(poly, holes, o, th, m, cham=0.0):
        pts = [p.copy() for p in poly]; edges = [(i, (i + 1) % len(poly)) for i in range(len(poly))]
        n0 = len(pts)
        for hole in holes:
            b = len(pts); pts += [p.copy() for p in hole]; edges += [(b + i, b + (i + 1) % len(hole)) for i in range(len(hole))]
        xs, ys = [p.x for p in poly], [p.y for p in poly]
        # interior rows so the sheet follows the surface
        def inside(q, pg):
            c = False
            for a, b in zip(pg, pg[1:] + pg[:1]):
                if (a.y > q.y) != (b.y > q.y) and q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x: c = not c
            return c
        def far(q): return min((q - lerp(a, b, max(0, min(1, (q - a).dot(b - a) / max((b - a).length_squared, 1e-12))))).length for a, b in ((pts[i], pts[j]) for i, j in edges))
        sx, sy = step[0] * k, step[1]
        gx = math.ceil(min(xs) / sx) * sx
        while gx < max(xs):
            gy = math.ceil(min(ys) / sy) * sy
            while gy < max(ys):
                q = Vector((gx, gy))
                if inside(q, poly) and not any(inside(q, h) for h in holes) and far(q) > min(sx, sy) * 0.33: pts.append(q)
                gy += sy
            gx += sx
        v2, e2, f2, *_ = delaunay_2d_cdt(pts, edges, [], 0, 1e-7)
        fs = []
        for f in f2:
            c = sum((v2[i] for i in f), Vector((0, 0))) / len(f)
            if inside(c, poly) and not any(inside(c, h) for h in holes): fs.append(tuple(f))
        P3 = [surf.at(p.x / k, p.y, o + (shape(p.x / k, p.y) if shape else 0)) for p in v2]
        N3 = []
        for p in v2:
            a, h = p.x / k, p.y; du = surf.at(a + 2, h) - surf.at(a - 2, h); dv = surf.at(a, h + .01) - surf.at(a, h - .01)
            N3.append(du.cross(dv).normalized())
        a, b, c = (P3[i] for i in fs[0][:3])
        if (b - a).cross(c - a).dot(N3[fs[0][0]]) < 0: fs = [tuple(reversed(f)) for f in fs]
        thick(bm, P3, fs, th, m, N3, cham)
    if not trim:
        build(P, HO, off, t, mat, chamfer); return
    I = inset(P, trim); n = len(P); on = set(range(n)) if trim_edges is None else {e % n for e in trim_edges}
    build(P, [], off, t, mat)
    # raised border strips, mitred, wrapped over the sheet's edge
    run = []
    i0 = 0
    if len(on) < n:
        i0 = next(i for i in range(n) if i in on and (i - 1) % n not in on)
    seq = [(i0 + j) % n for j in range(n)]
    cur = []
    for i in seq:
        if i in on: cur.append(i)
        elif cur: run.append(cur); cur = []
    if cur: run.append(cur)
    for r in run:
        ids = r + ([] if len(on) == n else [(r[-1] + 1) % n]); loop = len(on) == n
        O2, I2 = [], []
        for a in range(len(ids) if loop else len(ids) - 1):
            i, j = ids[a], ids[(a + 1) % len(ids)]
            m = max(1, int(abs(P[i].x - P[j].x) / (step[0] * k) + 0.5))
            for s in range(m): O2.append(lerp(P[i], P[j], s / m)); I2.append(lerp(I[i], I[j], s / m))
        if not loop: O2.append(P[ids[-1]]); I2.append(I[ids[-1]])
        up = off + trim_up; pts, nor = [], []
        for q in O2 + I2:
            a, h = q.x / k, q.y; du = surf.at(a + 2, h) - surf.at(a - 2, h); dv = surf.at(a, h + .01) - surf.at(a, h - .01)
            pts.append(surf.at(a, h, up + (shape(a, h) if shape else 0))); nor.append(du.cross(dv).normalized())
        L = len(O2); fs = [(i, (i + 1) % L, L + (i + 1) % L, L + i) for i in range(L if loop else L - 1)]
        a, b, c = (pts[i] for i in fs[0][:3])
        if (b - a).cross(c - a).dot(nor[0]) < 0: fs = [tuple(reversed(f)) for f in fs]
        thick(bm, pts, fs, t + trim_up + 0.002, trim_mat, nor, 0.0015)

def band(bm, surf, azs, top, bot, off, t, mat=0, bulge=0.0):
    """Closed ring (belt, cuff) with corners at `azs`; top/bot are functions or lists of heights."""
    g = lambda f, i: f[i] if isinstance(f, (list, tuple)) else f(azs[i]); o = off if callable(off) else (lambda a: off)
    A = [[surf.at(a, g(h, i), e + o(a)) for i, a in enumerate(azs)] for h, e in ((bot, -t), (bot, 0.0), (top, 0.0), (top, -t))]
    if bulge: A.insert(2, [surf.at(a, (g(bot, i) + g(top, i)) / 2, o(a) + bulge) for i, a in enumerate(azs)])
    loft(bm, A + [A[0]], mat=mat)

def solid(bm, pts, faces, mat=0):
    vs = [bm.verts.new(p) for p in pts]
    for f in faces: bm.faces.new([vs[i] for i in f]).material_index = mat
    return vs
def mirror_new(bm, start):
    """Mirror everything added since vertex index `start` across x = 0."""
    bm.verts.ensure_lookup_table(); src = list(bm.verts)[start:]; m = {v: bm.verts.new(mir(v.co)) for v in src}
    for f in [f for f in bm.faces if all(v in m for v in f.verts)]:
        bm.faces.new([m[v] for v in reversed(f.verts)]).material_index = f.material_index

def hits(surf, off, *p): return [surf.hit(*q, off) for q in p]
def both(name, make, mats, coll, angle=28, bone=None):
    """make(bm) builds the left piece in the left limb's stance; the right one is its mirror image, carried by
    the right limb's own bone (the two sides do not stand identically)."""
    Mx = Matrix.Diagonal((-1, 1, 1, 1)); C = STANCE[bone + "_r"] @ Mx @ STANCE[bone + "_l"].inverted() if bone else Mx
    out = []
    for s in "LR":
        bm = bmesh.new(); make(bm)
        if s == "R":
            for v in bm.verts: v.co = C @ v.co
            bmesh.ops.reverse_faces(bm, faces=bm.faces)
        out.append(new_obj(f"{name}_{s}", bm, mats, coll, angle))
    return out
def ridge_plate(bm, rim, inner, faces, t, mat=0, n=None, chamfer=0.0):
    """Faceted plate: rim points then inner (ridge) points, faces index both."""
    pts = [Vector(p) for p in rim + inner]; nor = None
    if n is not None: nor = [Vector(n).normalized()] * len(pts)
    thick(bm, pts, faces, t, mat, nor, chamfer)


# ---------------------------------------------------------------- review renders from the reference cameras
def ref_render(v, path, matcap=True):
    sc = bpy.context.scene; w, h = SIZE[v]; pos, r, u, f, cx, cy = CAM[v]
    cam = bpy.data.objects.get("RefCam") or bpy.data.objects.new("RefCam", bpy.data.cameras.new("RefCam"))
    if cam.name not in sc.collection.objects: sc.collection.objects.link(cam)
    d = cam.data; d.sensor_fit = "HORIZONTAL"; d.sensor_width = 36; d.lens = FOC * 36 / w; d.type = "PERSP"
    d.shift_x = (w / 2 - cx) / w; d.shift_y = (cy - h / 2) / w; d.clip_start = 0.01
    cam.matrix_world = Matrix((r, u, -f)).transposed().to_4x4(); cam.location = pos
    shoot(cam, w, h, path, matcap)
def shoot(cam, w, h, path, matcap=True):
    sc = bpy.context.scene; sc.camera = cam; sc.render.engine = "BLENDER_WORKBENCH"; s = sc.display.shading
    s.light = "STUDIO"; s.color_type = "SINGLE" if matcap else "MATERIAL"; s.single_color = (.8, .8, .8)
    s.show_cavity = True; s.cavity_type = "BOTH"; s.show_shadows = False; s.show_specular_highlight = matcap; s.show_object_outline = False
    s.background_type = "VIEWPORT"; s.background_color = (0, 0, 0); sc.display.render_aa = "8"
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
    sc.render.film_transparent = False; sc.view_settings.view_transform = "Standard"
    sc.render.image_settings.file_format = "PNG"; sc.render.filepath = path; bpy.ops.render.render(write_still=True)
