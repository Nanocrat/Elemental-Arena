"""Fire v3, part 2: layered hair. Every lock grows from the scalp away from a parting above his left eye, follows the skull at its
layer's height and flicks out at the end; each is a fan of thin blades so the ends read as strands. Seeded, so rebuilds match."""
import bpy, bmesh, math, random
from mathutils import Vector
from mathutils.bvhtree import BVHTree
import body as B
smooth = B.smooth

C = Vector((0.0, 0.012, 1.712)); RAD = Vector((0.082, 0.104, 0.101))     # skull as an egg: no ears or nose to snag on
PART = Vector((0.024, -0.062, 1.786))
SIDES = 5
RINGS = (0.0, 0.16, 0.36, 0.57, 0.77, 0.92)
WIDTH = (0.55, 0.95, 1.0, 0.84, 0.54, 0.24)

def skull(p):
    """Closest-ish point on the egg and its normal."""
    q = p - C; k = math.sqrt((q.x / RAD.x) ** 2 + (q.y / RAD.y) ** 2 + (q.z / RAD.z) ** 2)
    s = C + q / max(k, 1e-6); n = Vector(((s.x - C.x) / RAD.x ** 2, (s.y - C.y) / RAD.y ** 2, (s.z - C.z) / RAD.z ** 2)).normalized()
    return s, n

def on_skull(az, el):
    """az: 0 = front, 90 = his left; el: 90 = crown."""
    a, e = math.radians(az), math.radians(el)
    return skull(C + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * 0.1)

def grow(root, heading, length, base, lift, flick, fall, steps=14):
    """March a centreline over the skull. base/lift: height at the root and mid-lock; flick: extra height at the tip; fall: pull down."""
    p, n = skull(root); pts = []; d = heading.normalized(); step = length / steps
    p = p + n * base
    for i in range(steps + 1):
        t = i / steps; pts.append(p.copy())
        s, n = skull(p)
        d = (d - n * d.dot(n) * 0.8 + Vector((0, 0, -1)) * fall * 0.12).normalized()
        q = p + d * step
        s, n = skull(q)
        want = base + lift * smooth(t * 2.2) + flick * smooth((t - 0.45) / 0.55)
        p = q + n * (((s + n * want) - q).dot(n)) * 0.55
    return pts

def sample(pts, t):
    q = max(0.0, min(1.0, t)) * (len(pts) - 1); i = min(int(q), len(pts) - 2)
    return pts[i].lerp(pts[i + 1], q - i)

class Hair:
    def __init__(self, seed=7):
        self.bm = bmesh.new(); self.uv = self.bm.loops.layers.uv.new("UVMap"); self.rng = random.Random(seed); self.count = 0; self.tips = []
    def blade(self, pts, width, thick, mat, tip_mat=None, twist=0.0):
        """One tapered lock along pts: crisp ridge outside, flat inside. UV: u across, v along; each blade reads its own strip."""
        rows = []; u0 = self.rng.random(); L = sum((a - b).length for a, b in zip(pts, pts[1:]))
        for t, w in zip(RINGS, WIDTH):
            p = sample(pts, t); tan = (sample(pts, t + 0.05) - sample(pts, t - 0.05)).normalized()
            out = p - (C + Vector((0, 0.0, -0.01))); out = (out - tan * out.dot(tan)).normalized(); side = tan.cross(out).normalized()
            if twist: out, side = out * math.cos(twist) + side * math.sin(twist), side * math.cos(twist) - out * math.sin(twist)
            hw, h = width * w * 0.5, thick * w
            rows.append([self.bm.verts.new(p + q) for q in (side * hw, side * hw * 0.45 + out * h * 0.8, -side * hw * 0.35 + out * h, -side * hw, -out * h * 0.35)])
        apex = self.bm.verts.new(pts[-1])
        us = (0.0, 0.3, 0.7, 1.0, 0.5)
        def face(vs, uv, m):
            f = self.bm.faces.new(vs); f.material_index = m
            for l, (a, b) in zip(f.loops, uv): l[self.uv].uv = (u0 + a * width * 9.0, b * L * 4.0)
        for r in range(len(RINGS) - 1):
            for i in range(SIDES):
                j = (i + 1) % SIDES; uj = us[j] if j else (1.0 if i != 4 else 0.0)
                m = tip_mat if tip_mat is not None and r >= 3 else mat
                face((rows[r][i], rows[r + 1][i], rows[r + 1][j], rows[r][j]), ((us[i], RINGS[r]), (us[i], RINGS[r + 1]), (uj, RINGS[r + 1]), (uj, RINGS[r])), m)
        for i in range(SIDES):
            j = (i + 1) % SIDES
            face((rows[-1][i], apex, rows[-1][j]), ((us[i], RINGS[-1]), (0.5, 1.0), (us[j], RINGS[-1])), tip_mat if tip_mat is not None else mat)
        self.count += 1
    def clump(self, pts, width, thick, mat, fan=3, spread=1.0, tip_mat=None):
        """A main blade with thinner ones fanning out beside it, of uneven length."""
        r = self.rng
        self.blade(pts, width, thick, mat, tip_mat)
        side0 = (pts[-1] - pts[len(pts) // 2]).cross(pts[len(pts) // 2] - C).normalized()
        for k in range(fan - 1):
            s = (1 if k % 2 else -1) * (0.7 + 0.5 * r.random()); L = 0.78 + 0.26 * r.random(); lift = (r.random() - 0.35) * 0.008
            q = []
            for i in range(len(pts)):
                t = i / (len(pts) - 1); p = sample(pts, t * L); s_out = (p - C).normalized()
                q.append(p + side0 * s * spread * (width * 0.34 + width * 0.75 * t * t) + s_out * (lift * t - 0.0012 * k))
            self.blade(q, width * (0.5 + 0.2 * r.random()), thick * 0.8, mat, tip_mat)

DARK, RED, EMBER = 0, 1, 2

def tangent_away(p, extra=Vector((0, 0, 0))):
    s, n = skull(p); d = (p - PART); d = d - n * d.dot(n)
    d = d.normalized() + extra; return (d - n * d.dot(n)).normalized()

def build(body, arm):
    H = Hair(); r = H.rng
    j = lambda a: (r.random() * 2 - 1) * a
    # nape: dark, long, flicked outwards over the collar
    for az in range(100, 261, 16):
        root = on_skull(az + j(4), -14 + j(4))[0]
        back = abs(az - 180) / 80
        H.clump(grow(root, Vector((0.25 * math.sin(math.radians(az)), 0.15, -1)), 0.125 - 0.030 * back + j(0.014), 0.004, 0.007, 0.022 + j(0.012), 0.5), 0.028, 0.0055, DARK, 3)
    # lower sides and back: short, bushy, ends kicked out
    for row, (el, L, base) in enumerate(((6, 0.082, 0.008), (24, 0.104, 0.014), (42, 0.124, 0.019))):
        for k in range(12):
            az = 64 + k * (296 - 64) / 11 + j(7)
            root, n = on_skull(az, el + j(4))
            out = Vector((math.sin(math.radians(az)), -math.cos(math.radians(az)) * 0.5 + 0.35, -0.75))
            H.clump(grow(root, out, L + j(0.022), base, 0.013, 0.028 + j(0.018), 0.22), 0.034, 0.0070, DARK if row == 0 or (row == 1 and k % 2) else RED, 3)
    # sideburns in front of the ears, close to the head
    for az, L in ((66, 0.074), (76, 0.066), (-66, 0.080), (-76, 0.070)):
        H.clump(grow(on_skull(az, 12)[0], Vector((0, 0.05, -1)), L, 0.004, 0.003, 0.002, 0.6), 0.017, 0.004, DARK, 2)
    # crown and top: sweeps away from the parting, spiky ends
    for el, count, L, base, lift in ((54, 11, 0.134, 0.022, 0.016), (70, 8, 0.146, 0.026, 0.020)):
        for k in range(count):
            az = 40 + k * 280 / (count - 1) + j(6)
            root = on_skull(az, el + j(4))[0]
            H.clump(grow(root, tangent_away(root, Vector((0, 0.25, 0.05))), L + j(0.022), base, lift, 0.030 + j(0.022), 0.05), 0.038, 0.0080, RED, 3)
    # his left of the parting: falls to the temple
    for k, (az, el, L) in enumerate(((30, 50, 0.088), (38, 46, 0.094), (47, 42, 0.090), (57, 40, 0.084), (68, 42, 0.080))):
        root = on_skull(az, el)[0]
        H.clump(grow(root, Vector((0.55, -0.10, -1)), L + 0.010 + j(0.010), 0.014, 0.014, 0.010 + j(0.008), 0.42), 0.026, 0.006, RED, 3)
    # fringe: from the parting across his forehead, over his right eye
    for k in range(9):
        u = k / 8
        root = on_skull(20 - 58 * u, 54 - 6 * u)[0]
        heading = Vector((-0.42 - 0.35 * u, -0.25, -1.0 + 0.25 * u))
        H.clump(grow(root, heading, 0.124 + 0.026 * math.sin(u * math.pi * 0.8) + j(0.010), 0.013 + 0.004 * (k % 2), 0.013, -0.004 + 0.012 * u * u, 0.45), 0.029, 0.006, RED, 3, 0.8)
    for k in range(5):                                         # second fringe layer on top, shorter, swept further to his right
        u = k / 4
        root = PART + Vector((-0.006 - 0.012 * u, 0.006 + 0.016 * u, 0))
        H.clump(grow(root, Vector((-1.0, -0.42 + 0.35 * u, -0.10)), 0.150 + 0.010 * u, 0.022, 0.017, 0.008 + 0.016 * u, 0.36 - 0.24 * u), 0.034, 0.007, RED, 3)
    for k in range(6):                                         # fills the crown behind the parting
        root = PART + Vector((-0.020 + 0.012 * k, 0.020 + 0.004 * (k % 2), 0))
        H.clump(grow(root, Vector((-0.5 + 0.28 * k, 1.0, 0.0)), 0.125 + j(0.015), 0.012, 0.018, 0.020 + j(0.012), 0.05), 0.036, 0.0075, RED, 3)
    # flame tuft: one swept-up plume from the parting that leans back over his right side, ember streaks inside it
    for dx, dy, h, w, bend, back, mat in ((0.000, 0.010, 0.112, 0.040, -0.082, 0.030, RED), (-0.010, 0.018, 0.092, 0.040, -0.100, 0.040, RED), (0.007, 0.018, 0.094, 0.032, -0.062, 0.050, RED),
                                         (-0.020, 0.014, 0.070, 0.038, -0.112, 0.020, RED), (-0.004, 0.007, 0.104, 0.015, -0.088, 0.022, EMBER), (0.003, 0.013, 0.100, 0.012, -0.068, 0.040, EMBER)):
        p0 = skull(PART + Vector((dx, dy, 0)))[0] + Vector((0, 0, 0.004)); pts = []
        for i in range(15):
            t = i / 14
            pts.append(p0 + Vector((0.010 * math.sin(t * math.pi) + bend * t ** 2.0, back * smooth(t), h * math.sin(t * 1.75) / math.sin(1.75))))
        H.clump(pts, w, 0.010 if mat == RED else 0.006, mat, 3 if mat == RED else 2, 0.7)
    # face_*: no ink outline (ToonStyle), which would blacken hundreds of thin strands at fighting distance
    mats = [B.material("face_hair_dark", (0.060, 0.010, 0.012), 0.5), B.material("face_hair_crimson", (0.42, 0.030, 0.020), 0.45), B.material("face_hair_ember", (0.90, 0.26, 0.04), 0.45)]
    bmesh.ops.recalc_face_normals(H.bm, faces=H.bm.faces)
    locks = B.new_object(H.bm, "FF_HairLocks", mats, arm)
    # scalp under the locks, so no skin shows between them
    bm = bmesh.new(); bm.from_mesh(body.data)
    def scalp(c):
        az = math.degrees(math.atan2(abs(c.x), -(c.y - C.y)))
        line = B.table([(0, 1.778), (35, 1.768), (55, 1.734), (75, 1.700), (95, 1.690), (120, 1.650), (150, 1.632), (180, 1.625)], az)
        ear = Vector((abs(c.x) - 0.080, (c.y - 0.008) * 0.6, (c.z - 1.685) * 0.6)).length < 0.017
        return c.z > line and not ear
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not scalp(f.calc_center_median())], context="FACES")
    bm.normal_update()
    for v in bm.verts: v.co += v.normal * (0.0004 if v.is_boundary else 0.004)
    cap = B.new_object(bm, "FF_HairCap", [mats[0]], arm)
    for p in cap.data.polygons: p.material_index = 0
    cap.vertex_groups.clear(); B.rigid(cap, "Head"); B.rigid(locks, "Head")
    print("hair blades", H.count, "tris", sum(len(p.vertices) - 2 for p in locks.data.polygons))
    return locks, cap
