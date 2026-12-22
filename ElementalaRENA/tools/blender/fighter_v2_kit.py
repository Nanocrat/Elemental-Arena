"""Shared parts of the v2 fighters (natural body, jointed hands, cloth and hair on bone chains for ClothPhysics).
A build script sets SCENE and P (object prefix, e.g. "FF_"), then runs this file into its own globals:
    exec(open(<this file>, encoding="utf8").read(), globals())
so both can use each other's tables (CHAINS, PANELS, TUBE, STYLE...). Used by build_fire_v2.py and build_lightning_v2.py.
Faces -Y, +X is his left. Chains are named cloth_<part>_<chain>_<joint>; the last joint ("_end") carries no
weight, it only gives the bone before it a length."""
import bpy, bmesh, math, os, sys
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

scene = bpy.data.scenes[SCENE]
bpy.context.window.scene = scene
O = bpy.data.objects

def text_module(name):
    ns = {}
    exec(bpy.data.texts[name].as_string(), ns)
    return ns

K = text_module(P.lower() + "clothing.py")
A = K["A"]
X, Y, Z = K["X"], K["Y"], K["Z"]
finish, offset_ring, loft = K["finish"], K["offset_ring"], K["loft"]

# ---------------------------------------------------------------- body layout: ribcage, waist, pelvis; broad planes
def natural_body(torso=1.0, limbs=1.0):
    """Replaces the fighter's stations with the shared v2 proportions, slimmed by the given factors."""
    # z, half-width, front, back, centre y, pec, ab crease, lat, blade, side y
    A["TORSO"][:11] = [
        (0.930, 0.156, 0.086, 0.100, 0.036, 0.000, 0.0, 0.000, 0.026, 0.010),
        (0.990, 0.150, 0.088, 0.086, 0.030, 0.000, 0.0, 0.000, 0.008, 0.008),
        (1.050, 0.131, 0.084, 0.078, 0.022, 0.000, 0.0, 0.000, 0.000, 0.006),
        (1.100, 0.119, 0.083, 0.076, 0.016, 0.000, 0.0, 0.000, 0.000, 0.005),
        (1.150, 0.123, 0.088, 0.080, 0.010, 0.000, 0.0, 0.004, 0.002, 0.005),
        (1.200, 0.136, 0.096, 0.088, 0.006, 0.000, 0.0, 0.010, 0.006, 0.006),
        (1.245, 0.151, 0.102, 0.095, 0.003, 0.004, 0.0, 0.016, 0.010, 0.010),
        (1.285, 0.165, 0.105, 0.100, 0.000, 0.012, 0.0, 0.020, 0.014, 0.016),
        (1.350, 0.178, 0.106, 0.102, 0.000, 0.018, 0.0, 0.020, 0.018, 0.026),
        (1.430, 0.181, 0.095, 0.096, 0.004, 0.012, 0.0, 0.010, 0.014, 0.034),
        (1.490, 0.168, 0.072, 0.082, 0.010, 0.000, 0.0, 0.000, 0.006, 0.036),
    ]
    A["ARM"][:] = [
        (0.236, 0.060, 1.466, 0.074, 0.054, 0.070, 0.068, {}),
        (0.286, 0.064, 1.461, 0.070, 0.053, 0.066, 0.066, {}),
        (0.332, 0.067, 1.457, 0.054, 0.049, 0.054, 0.058, {}),
        (0.378, 0.068, 1.457, 0.054, 0.048, 0.060, 0.057, {}),
        (0.426, 0.070, 1.456, 0.045, 0.042, 0.048, 0.050, {}),
        (0.463, 0.072, 1.4555, 0.039, 0.037, 0.038, 0.044, {}),
        (0.512, 0.071, 1.457, 0.050, 0.042, 0.049, 0.045, {}),
        (0.572, 0.069, 1.4565, 0.045, 0.039, 0.043, 0.041, {}),
        (0.640, 0.067, 1.456, 0.035, 0.031, 0.034, 0.031, {}),
        (0.692, 0.066, 1.4555, 0.030, 0.026, 0.029, 0.028, {}),
    ]
    A["LEG"][:] = [
        (0.860, 0.100, 0.040, 0.076, 0.100, 0.094, 0.104, {}),
        (0.780, 0.104, 0.036, 0.080, 0.103, 0.100, 0.092, {}),
        (0.690, 0.109, 0.034, 0.074, 0.088, 0.092, 0.082, {}),
        (0.610, 0.112, 0.036, 0.065, 0.071, 0.075, 0.068, {}),
        (0.545, 0.114, 0.040, 0.052, 0.054, 0.062, 0.054, {}),
        (0.480, 0.114, 0.046, 0.053, 0.056, 0.053, 0.060, {}),
        (0.405, 0.114, 0.054, 0.058, 0.064, 0.050, 0.074, {}),
        (0.330, 0.114, 0.060, 0.054, 0.056, 0.046, 0.068, {}),
        (0.220, 0.114, 0.067, 0.042, 0.042, 0.041, 0.047, {}),
        (0.120, 0.114, 0.074, 0.034, 0.035, 0.036, 0.037, {}),
    ]
    A["TORSO"][:11] = [(z, w * torso, f * torso, b * torso, *rest) for z, w, f, b, *rest in A["TORSO"][:11]]
    A["ARM"][:] = [(x, cy, cz, *(r * limbs for r in radii), bumps) for x, cy, cz, *radii, bumps in A["ARM"]]
    A["LEG"][:] = [(z, cx, cy, *(r * limbs for r in radii), bumps) for z, cx, cy, *radii, bumps in A["LEG"]]

def smooth(t):
    t = max(0.0, min(1.0, t)); return t * t * (3 - 2 * t)

def subdivide(obj):
    """One Catmull-Clark step, baked in: turns the designed cage into clean curved forms."""
    mod = obj.modifiers.new("Sub", "SUBSURF"); mod.levels = 1
    new = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    obj.modifiers.remove(mod)
    old = obj.data; name = old.name
    obj.data = new; bpy.data.meshes.remove(old); new.name = name

def unlink_rig(names):
    for n in names:
        o = O[n]; o.modifiers.clear(); o.vertex_groups.clear()

def build_body():
    unlink_rig([o.name for o in scene.objects if o.type == "MESH" and o.name.startswith(P)])
    body = A["build_anatomy"]()
    subdivide(body)
    return body

# ---------------------------------------------------------------- hands: jointed six-sided fingers, shaped palm
def build_hands():
    B = {b.name: b for b in O["Armature"].data.bones}
    bm = bmesh.new()
    for s in ("l", "r"):
        sx = 1 if s == "l" else -1
        ax = Vector((sx, 0, 0))
        A["loft"](bm, [A["section"](Vector((x * sx, y, z)), ax, Y, Z, w, h, 8) for x, y, z, w, h in (
            (0.685, 0.064, 1.454, 0.029, 0.023), (0.715, 0.058, 1.452, 0.039, 0.026), (0.748, 0.057, 1.451, 0.048, 0.027),
            (0.785, 0.061, 1.451, 0.05, 0.024), (0.815, 0.063, 1.450, 0.047, 0.018))])
        for finger, r0 in (("index", 0.0142), ("middle", 0.0148), ("ring", 0.014), ("pinky", 0.0122), ("thumb", 0.0175)):
            chain = [B[f"{finger}_0{k}_{s}"] for k in (1, 2, 3)]
            pts = [Vector(b.head_local) for b in chain] + [Vector(chain[-1].tail_local)]
            pts.append(pts[-1] + (pts[-1] - pts[-2]) * 0.22)
            if finger == "thumb":
                pts[0] = pts[0].lerp(Vector((0.72 * sx, 0.045, 1.446)), 0.45)
            secs = []
            for k in range(len(pts)):
                d = (pts[min(k + 1, 4)] - pts[max(k - 1, 0)]).normalized()
                side = d.cross(Z).normalized(); up = side.cross(d).normalized()
                r = r0 * (1.08, 1.0, 0.9, 0.78, 0.42)[k]                       # wide at the knuckle, small round tip
                secs.append(A["section"](pts[k], d, side, up, r, r * 0.92, 6))
                if k < 3:                                                      # slimmer between the joints
                    secs.append(A["section"](pts[k].lerp(pts[k + 1], 0.5), d, side, up, r * 0.88, r * 0.84, 6))
            A["loft"](bm, secs)
    hands = finish(bm, P + "Hands", ["charcoal"], coll=P + "Body")
    hands.data.materials.clear(); hands.data.materials.append(bpy.data.materials[P + "Skin"])
    return hands

def build_gloves(mats):
    """mats: glove, knuckle plate, its rim."""
    bm = bmesh.new()
    for s in (1, -1):
        secs = [A["section"](Vector((x * s, y, 1.4515)), X, Y, Z, w, h, 8) for x, y, w, h in (
            (0.672, 0.064, 0.036, 0.031), (0.715, 0.058, 0.0455, 0.0325), (0.748, 0.057, 0.0545, 0.0335), (0.785, 0.061, 0.0565, 0.0305), (0.806, 0.063, 0.054, 0.0255))]
        vs, _ = loft(bm, secs)
        bm.faces.new(list(reversed(vs[0]))); bm.faces.new(vs[-1])
        # armoured plate over the knuckles, ember rim
        rim = [(0.728, -0.03), (0.728, 0.03), (0.752, 0.041), (0.795, 0.036), (0.802, 0.0), (0.795, -0.036), (0.752, -0.041)]
        cx, cy = 0.762, 0.06
        rows = [[Vector(((cx + (x - cx) * k) * s, cy + y * k, z)) for x, y in rim] for k, z in ((1.0, 1.474), (1.0, 1.486), (0.82, 1.4915), (0.78, 1.4895))]
        v2, f2 = loft(bm, rows, mat=2)
        bm.faces.new(v2[-1]).material_index = 1
    return finish(bm, P + "Gloves", mats)

# ---------------------------------------------------------------- fitting cloth on the torso
def torso_tube():
    """The torso alone, sides closed (no arms), as a surface to fit cloth on."""
    rings = [A["torso_ring"](s, k) for k, s in enumerate(A["TORSO"][:14])]
    verts = [p for r in rings for p in r]
    faces = [(16 * k + i, 16 * k + (i + 1) % 16, 16 * k + 16 + (i + 1) % 16, 16 * k + 16 + i) for k in range(13) for i in range(16)]
    return BVHTree.FromPolygons(verts, faces)

def on_torso(az, z, d):
    """Point d outside the torso at azimuth az (degrees, 0 = front, + = his left) and height z."""
    a = math.radians(az)
    r = Vector((math.sin(a), -math.cos(a), 0.0))
    hit, _, _, _ = TUBE.ray_cast(Vector((0.0, 0.018, z)), r)
    return hit + r * d

def shell(bm, grid, inner, mats):
    """Two offset point grids joined into one closed panel. mats(row, col) -> material of the outer face."""
    a = [[bm.verts.new(p) for p in r] for r in grid]; b = [[bm.verts.new(p) for p in r] for r in inner]
    R, C = len(a), len(a[0])
    for r in range(R - 1):
        for c in range(C - 1):
            bm.faces.new((a[r][c], a[r][c + 1], a[r + 1][c + 1], a[r + 1][c])).material_index = mats(r, c)
            bm.faces.new((b[r][c], b[r + 1][c], b[r + 1][c + 1], b[r][c + 1])).material_index = 1
    rim = [(r, 0) for r in range(R)] + [(R - 1, c) for c in range(1, C)] + [(r, C - 1) for r in range(R - 2, -1, -1)] + [(0, c) for c in range(C - 2, 0, -1)]
    for p, q in zip(rim, rim[1:] + rim[:1]):
        bm.faces.new((a[p[0]][p[1]], b[p[0]][p[1]], b[q[0]][q[1]], a[q[0]][q[1]])).material_index = 2

# ---------------------------------------------------------------- hanging cloth
CHAINS = {}          # chain name -> (parent bone, [joint positions, last one is the unweighted end])

def coat_surface(az, t, z, d=0.0):
    a = math.radians(az); f = t ** 0.52
    rx = 0.180 + 0.085 * f
    ry = (0.126 + 0.075 * f) if math.cos(a) > 0 else (0.134 + 0.115 * f)
    return Vector(((rx + d) * math.sin(a), 0.03 - (ry + d) * math.cos(a), z))

def build_panels(obj_name, mats, cut):
    """Hanging panels from PANELS (chain name, azimuth start/end, hem height start/end) at COAT_TOP, three chains each.
    cut: hem offsets for the eleven columns."""
    bm = bmesh.new()
    N, R = 10, 9
    for name, a0, a1, h0, h1 in PANELS:
        grid, inner = [], []
        for r in range(R + 1):
            t = r / R
            row, row_in = [], []
            for c in range(N + 1):
                u = c / N
                hem = h0 + (h1 - h0) * u
                if r == R:
                    hem += cut[c]
                fold = 0.013 * math.sin(u * math.pi * 4.0 + 0.6) * smooth(t * 1.2)       # two broad folds, not pleats
                az = a0 + (a1 - a0) * u
                z = COAT_TOP + (hem - COAT_TOP) * t
                row.append(coat_surface(az, t, z, fold))
                row_in.append(coat_surface(az, t, z, fold - 0.007))
            grid.append(row); inner.append(row_in)
        shell(bm, grid, inner, lambda r, c: 0)
        for k, u in enumerate(COAT_CHAINS):
            hem = h0 + (h1 - h0) * u
            CHAINS[f"{name}{k}"] = ("pelvis", [coat_surface(a0 + (a1 - a0) * u, t, COAT_TOP + (hem - COAT_TOP) * t) for t in (0.0, 0.25, 0.5, 0.75, 1.0)])
    return finish(bm, obj_name, mats)

def ribbon(bm, name, parent, path, widths, mat, facing, joints, fork=0.07, cut=None):
    """A folded cloth tail along `path` (5 columns with a ridge and valley, forked end), with its chain.
    mat: a material index, or (row of 12, column) -> index. cut: end offsets for the five columns, instead of the fork."""
    def along(t):
        s = t * (len(path) - 1); i = min(int(s), len(path) - 2)
        p0, p1, p2, p3 = path[max(i - 1, 0)], path[i], path[i + 1], path[min(i + 2, len(path) - 1)]
        f = s - i
        return 0.5 * ((2 * p1) + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)
    R = 12
    grid, inner = [], []
    for r in range(R + 1):
        t = r / R
        p = along(t); tan = (along(min(t + 0.02, 1.0)) - along(max(t - 0.02, 0.0))).normalized()
        side = tan.cross(facing).normalized(); out = side.cross(tan).normalized()
        if out.dot(facing) < 0:
            out = -out
        w = widths[0] + (widths[1] - widths[0]) * smooth(t * 1.6)
        row, row_in = [], []
        for c in range(5):
            u = c / 4 - 0.5
            q = p + side * w * u + out * (0.012 if c % 2 else -0.004) * (0.4 + 0.6 * t)
            if r == R:
                q += tan * (cut[c] if cut else fork if c in (0, 4) else (-fork * 0.45 if c == 2 else 0.0))
            row.append(q); row_in.append(q - out * 0.007)
        grid.append(row); inner.append(row_in)
    shell(bm, grid, inner, mat if callable(mat) else lambda r, c: mat)
    CHAINS[name] = (parent, [along(k / joints) for k in range(joints + 1)])

def V(*c):
    return Vector(c)

# ---------------------------------------------------------------- hair
def build_cap():
    """The original scalp shell, but its lower edge is pulled onto the hairline instead of following the
    head's face grid in steps (it shows on styles with short sides)."""
    bm = bmesh.new(); bm.from_mesh(O[P + "Head"].data); bm.normal_update()
    skull = BVHTree.FromBMesh(bm)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if (c := f.calc_center_median()).z - C.z < HR["hairline"](HR["azimuth"](c))], context="FACES")
    for v in bm.verts:
        if v.is_boundary:
            a = math.atan2(v.co.x, -(v.co.y - C.y))
            hit, _, _, _ = skull.ray_cast(Vector((C.x, C.y, C.z + HR["hairline"](HR["azimuth"](v.co)))), Vector((math.sin(a), -math.cos(a), 0.0)))
            v.co = hit
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * 0.007
    bm.normal_update()
    bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.006)
    me = bpy.data.meshes.new(P + "HairCap_Mesh"); bm.to_mesh(me); bm.free()
    me.materials.append(bpy.data.materials[P + "Hair_Dark"])
    return me

LOCK_RINGS = ((0.0, 0.62), (0.16, 0.95), (0.34, 1.0), (0.52, 0.86), (0.7, 0.62), (0.86, 0.33))      # (along, width)
LOCK_SIDES = 6
LOCK_VERTS = len(LOCK_RINGS) * LOCK_SIDES + 1

def build_locks():
    bvh = BVHTree.FromObject(O[P + "Head"], bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new()
    for az, el, lift, bend, tip, width, mirror in STYLE:
        for s in ((1.0, -1.0) if mirror else (1.0,)):
            a, e = math.radians(az * s), math.radians(el)
            hit, n, _, _ = bvh.ray_cast(C + Vector((0, 0, 0.01)), Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))))
            p0 = hit - n * 0.004
            p2 = C + Vector((bend[0] * s, bend[1], bend[2])); p3 = C + Vector((tip[0] * s, tip[1], tip[2]))
            p1 = hit + n * lift + (p2 - hit) * 0.3
            def at(t):
                return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
            rings = []
            for t, w in LOCK_RINGS:
                p = at(t); tan = (at(min(t + 0.03, 1.0)) - at(max(t - 0.03, 0.0))).normalized()
                out = p - (C + Vector((0, 0.02, 0.02))); out = (out - tan * out.dot(tan)).normalized()
                side = tan.cross(out).normalized()
                hw, h = width * w * 0.5, width * w * 0.2
                # a blade: crisp ridge outside, flat underneath
                rings.append([bm.verts.new(p + q) for q in (side * hw, side * hw * 0.5 + out * h * 0.75, out * h * 1.25, -side * hw * 0.5 + out * h * 0.75, -side * hw, -out * h * 0.5)])
            apex = bm.verts.new(p3)
            for r0, r1 in zip(rings, rings[1:]):
                for i in range(LOCK_SIDES):
                    j = (i + 1) % LOCK_SIDES
                    bm.faces.new((r0[i], r0[j], r1[j], r1[i])).material_index = 1 if r1 is rings[-1] and tip[1] > 0 and STYLE_NAME not in styles["SMALL_TIPS"] else 0      # fringe: ember at the very tip only
            for i in range(LOCK_SIDES):
                bm.faces.new((rings[-1][i], rings[-1][(i + 1) % LOCK_SIDES], apex)).material_index = 1
            bm.faces.new(list(reversed(rings[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    old = O[P + "HairLocks"].data
    me = bpy.data.meshes.new(P + "HairLocks_Mesh"); bm.to_mesh(me); bm.free()
    for m in old.materials:
        me.materials.append(m)
    O[P + "HairLocks"].data = me; bpy.data.meshes.remove(old)

def tie_tail():
    """Pinch the tail where it leaves the head and wrap a band round it (its vertices follow the locks')."""
    bm = bmesh.new(); bm.from_mesh(O[P + "HairLocks"].data); bm.verts.ensure_lookup_table()
    def ring(i, r):
        return bm.verts[i * LOCK_VERTS + LOCK_SIDES * r:i * LOCK_VERTS + LOCK_SIDES * (r + 1)]
    def middle(r):
        pts = [v.co for i in tail_locks for v in ring(i, r)]
        return sum(pts, Vector()) / len(pts)
    centre = middle(1); axis = (middle(2) - middle(0)).normalized()
    side = axis.cross(Vector((0, 0, 1))).normalized(); up = side.cross(axis)
    for i in tail_locks:
        for v in ring(i, 1):
            d = v.co - centre; d -= axis * d.dot(axis)
            v.co = centre + d * min(1.0, 0.027 / max(d.length, 1e-6))
    loops = [[bm.verts.new(centre + axis * a + (side * math.cos(k * math.tau / 10) + up * math.sin(k * math.tau / 10)) * rad) for k in range(10)]
             for a, rad in ((-0.012, 0.028), (-0.008, 0.035), (0.008, 0.035), (0.012, 0.028))]
    for l0, l1 in zip(loops, loops[1:]):
        for k in range(10):
            bm.faces.new((l0[k], l0[(k + 1) % 10], l1[(k + 1) % 10], l1[k])).material_index = 1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(O[P + "HairLocks"].data); bm.free()

HEAD_SCALE, PIVOT = 0.93, Vector((0.0, 0.02, 1.61))      # about eight heads tall

def build_hair(table_file, style_name):
    """Cap and locks in a style from `table_file` (beside this script), the head scaled down with them, and the hair's chains."""
    global H, HR, C, STYLE_NAME, STYLE, styles, TIED, tail_locks, lock_count, moving
    HR = text_module(P.lower() + "hair.py"); C = H["C"]
    HR["build_cap"] = build_cap
    HR["build_hair"]()
    styles = {}
    exec(open(os.path.join(TOOLS, table_file), encoding="utf8").read(), styles)
    STYLE_NAME, STYLE = style_name, styles["STYLES"][style_name]
    build_locks()
    lock_count = len(O[P + "HairLocks"].data.vertices) // LOCK_VERTS
    assert lock_count * LOCK_VERTS == len(O[P + "HairLocks"].data.vertices)
    # Tied-up styles: the locks lifted furthest off the skull are the tail.
    TIED = STYLE_NAME in styles["TIED"]
    tail_locks = [i for i, lift in enumerate(l[2] for l in STYLE for _ in range(2 if l[6] else 1)) if TIED and lift >= 0.07]
    if tail_locks:
        tie_tail()
    for n in (P + "Head", P + "Ear_L", P + "Ear_R", P + "Face", P + "HairCap", P + "HairLocks"):
        for v in O[n].data.vertices:
            v.co = PIVOT + (v.co - PIVOT) * HEAD_SCALE

    # Long locks behind the face move; neighbours share one chain (crown, each side, back, nape), which
    # costs a quarter of a chain per lock and keeps the mane moving as a mass.
    hv = [v.co.copy() for v in O[P + "HairLocks"].data.vertices]
    moving, groups = {}, {}
    for i in range(lock_count):
        ring = [sum((hv[i * LOCK_VERTS + LOCK_SIDES * r + k] for k in range(LOCK_SIDES)), Vector()) / LOCK_SIDES for r in range(len(LOCK_RINGS))]
        tip = hv[i * LOCK_VERTS + LOCK_VERTS - 1]
        if i in tail_locks:
            moving[i] = "tail"
            groups.setdefault("tail", []).append((*ring[1:5], tip))
        elif not TIED and (tip - ring[0]).length > 0.13 and tip.y > 0.05:
            d = tip - C
            group = "crown" if d.z > 0.09 else "left" if d.x > 0.1 else "right" if d.x < -0.1 else "back" if d.z > -0.05 else "nape"
            moving[i] = "hair_" + group
            groups.setdefault(moving[i], []).append((ring[2], ring[4], tip))
    for name, locks in groups.items():
        CHAINS[name] = ("Head", [sum((l[k] for l in locks), Vector()) / len(locks) for k in range(len(locks[0]))])

def shade(angles):
    """Broad planes with crisp borders: smooth inside, sharp above the part's angle (degrees)."""
    for n, angle in angles.items():
        me = O[n].data
        for p in me.polygons:
            p.use_smooth = True
        me.set_sharp_from_angle(angle=math.radians(angle))

# ---------------------------------------------------------------- rig
def start_rig():
    """The fighter's own rig script on the new parts, then the helpers the v2 parts are weighted with."""
    global R, write, per_vertex, missing, skin
    R = text_module(P.lower() + "rig.py")
    R["ARM"].data.pose_position = "REST"
    missing = R["build_rig"]()
    write, per_vertex = R["write"], R["per_vertex"]
    names = {g.index: g.name for g in body.vertex_groups}
    skin = R["transfer_from"](body, [{names[g.group]: g.weight for g in v.groups} for v in body.data.vertices])

def waist(co):
    t = smooth((co.z - 1.03) / 0.09) * 0.45
    return {"pelvis": 1.0 - t, "spine_01": t}

# the jacket moves with the waist under the belt, with the skin above it
def jacket(co):
    t = smooth((co.z - 1.05) / 0.12); w = waist(co); s = skin(co)
    return {k: w.get(k, 0.0) * (1 - t) + s.get(k, 0.0) * t for k in set(w) | set(s)}

def bone(chain, j):
    return f"cloth_{chain}_{j}"

def chain_weights(chain, s, parent):
    """Weights at fraction s (0..1) down a chain: each bone owns its middle, neighbours blend between."""
    joints = len(CHAINS[chain][1]) - 1
    p = s * joints
    if p < 0.5:
        return {parent: 1.0 - 2 * max(p, 0.0), bone(chain, 0): 2 * max(p, 0.0)}
    j = min(int(p - 0.5), joints - 1); f = p - 0.5 - j
    return {bone(chain, j): 1.0} if j == joints - 1 else {bone(chain, j): 1.0 - f, bone(chain, j + 1): f}

def mix(a, b, t):
    return {k: a.get(k, 0.0) * (1 - t) + b.get(k, 0.0) * t for k in set(a) | set(b)}

def coat_w(co):
    az = math.degrees(math.atan2(co.x / 1.0, -(co.y - 0.03)))
    name, a0, a1, h0, h1 = min(PANELS, key=lambda p: max(min(p[1], p[2]) - az, az - max(p[1], p[2]), 0.0))
    u = max(0.0, min(1.0, (az - a0) / (a1 - a0)))
    s = (COAT_TOP - co.z) / (COAT_TOP - (h0 + (h1 - h0) * u))
    s = max(0.0, min(1.0, s))
    k = 0 if u < COAT_CHAINS[1] else 1
    t = max(0.0, min(1.0, (u - COAT_CHAINS[k]) / (COAT_CHAINS[k + 1] - COAT_CHAINS[k])))
    return mix(chain_weights(f"{name}{k}", s, "pelvis"), chain_weights(f"{name}{k + 1}", s, "pelvis"), t)

def tail_w(chains, parent):
    def fn(co):
        best = None
        for c in chains:
            pts = CHAINS[c][1]
            for i, (a, b) in enumerate(zip(pts, pts[1:])):
                t = max(0.0, min(1.0, (co - a).dot(b - a) / (b - a).length_squared))
                d = (co - a.lerp(b, t)).length
                if best is None or d < best[0]:
                    best = (d, c, (i + t) / (len(pts) - 1))
        return chain_weights(best[1], best[2], parent)
    return fn

def by_island(obj, chains, parent):
    """One ribbon = one connected piece = one chain, so ribbons lying close together never share bones."""
    out = [None] * len(obj.data.vertices)
    for piece, chain in zip(sorted(R["islands"](obj.data), key=min), chains):
        fn = tail_w([chain], parent)
        for i in piece:
            out[i] = fn(obj.data.vertices[i].co)
    return out

def hair_w():
    out = []
    for i in range(lock_count):
        c = moving.get(i)
        for v in range(LOCK_VERTS):
            r = v // LOCK_SIDES
            if c == "tail":
                out.append(chain_weights("tail", (0.0, 0.0, 0.25, 0.5, 0.75, 0.88, 1.0)[r], "Head"))
            elif c is None or r < 2:
                out.append({"Head": 1.0})
            else:
                out.append([{"Head": 0.6, bone(c, 0): 0.4}, {bone(c, 0): 1.0}, {bone(c, 0): 0.6, bone(c, 1): 0.4}, {bone(c, 1): 1.0}, {bone(c, 1): 1.0}][r - 2])
    return out + [{"Head": 1.0}] * (len(O[P + "HairLocks"].data.vertices) - len(out))      # the band

def add_cloth_bones():
    global arm, before
    arm = O["Armature"]
    before = {b.name for b in arm.data.bones}
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    arm.hide_set(False); arm.select_set(True); bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for chain, (parent, pts) in CHAINS.items():
        prev = arm.data.edit_bones[parent]
        for j, p in enumerate(pts):
            last = j == len(pts) - 1
            b = arm.data.edit_bones.new(f"cloth_{chain}_end" if last else bone(chain, j))
            b.head = p; b.tail = p + (p - pts[j - 1]).normalized() * 0.03 if last else pts[j + 1]
            b.parent = prev; b.use_connect = False
            prev = b
    bpy.ops.object.mode_set(mode="OBJECT")

def save_checked(hidden):
    """Drops skin hidden(face centre) says is under clothes, so it can never show through them; unwraps, checks and saves."""
    bm = bmesh.new(); bm.from_mesh(body.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if hidden(f.calc_center_median())], context="FACES")
    bm.to_mesh(body.data); bm.free()

    text_module(P.lower() + "uv.py")["unwrap_all"]()

    # ---------------------------------------------------------------- checks
    assert before < {b.name for b in arm.data.bones} and len(before) == 65
    total = 0
    for o in scene.objects:
        if o.type == "MESH" and o.name.startswith(P + ""):
            assert o.parent == arm, o.name
            gn = {g.index: g.name for g in o.vertex_groups}
            for v in o.data.vertices:
                assert 0 < len(v.groups) <= 4 and abs(sum(g.weight for g in v.groups) - 1) < 1e-3, (o.name, v.index)
            assert all(g in arm.data.bones for g in gn.values()), o.name
            total += sum(len(p.vertices) - 2 for p in o.data.polygons)
    arm.data.pose_position = "POSE"
    bpy.ops.wm.save_as_mainfile(filepath=OUT)
    print("BUILT", OUT, "tris", total, "chains", len(CHAINS), "cloth bones", len(arm.data.bones) - 65, "bone-heat gaps", missing)
