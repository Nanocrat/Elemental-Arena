"""Lightning v2, the storm runner: natural lean body, fitted sleeveless jacket whose gold-edged closing is the bolt, short
split skirt, two long streamers from the collar, runner's boots, swept-back spikes, and cloth/hair bone chains for
ClothPhysics. Reads the approved Lightning file and saves a separate one; never touches the original.
Run: blender -b tools/blender/source/lightning_fighter.blend --python tools/blender/build_lightning_v2.py -- tools/blender/source/lightning_fighter_v2.blend [hairstyle]
Then give him his sculpted head with fire_faces.py --fighter=lightning. Shared parts live in fighter_v2_kit.py."""
import os, sys

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(ARGS[0])
TOOLS = os.path.dirname(os.path.abspath(__file__))
SCENE, P = "Lightning_Fighter", "LF_"
exec(open(os.path.join(TOOLS, "fighter_v2_kit.py"), encoding="utf8").read(), globals())
# palette keys come from Fire's script: crimson = indigo cloth, charcoal = navy cloth, darkred = violet, ember = gold

natural_body(torso=0.965, limbs=0.955)
body = build_body()
build_hands()
build_gloves(["leather", "charcoal", "ember"])

# ---------------------------------------------------------------- runner's boots: slim, pointed, glowing bands, a swept fin
def build_boots():
    bm = bmesh.new()
    #        y      half-width  top height
    foot = [(0.148, 0.032, 0.11), (0.122, 0.044, 0.152), (0.07, 0.047, 0.158), (0.01, 0.046, 0.114), (-0.05, 0.051, 0.08), (-0.115, 0.052, 0.06), (-0.17, 0.040, 0.047), (-0.212, 0.014, 0.034)]
    for side in (1, -1):
        shaft = [offset_ring(K["leg_ring_at"](z, side), d) for z, d in ((0.418, 0.008), (0.43, 0.021), (0.41, 0.024), (0.385, 0.018), (0.32, 0.013), (0.22, 0.013), (0.145, 0.012), (0.12, 0.004))]
        for ring in shaft[1:3]:                                            # the cuff rises to a sharp point at the shin
            for i in (1, 2):
                ring[i].z += 0.045
        vs, faces = loft(bm, shaft)
        for f in faces[:20]:
            f.material_index = 1
        bm.faces.new(vs[-1])
        for z0, h, rise in ((0.285, 0.022, 0.03), (0.19, 0.014, 0.02)):    # glowing bands, chevrons at the front
            lo, hi = K["leg_ring_at"](z0, side), K["leg_ring_at"](z0 + h, side)
            rings = [offset_ring(lo, 0.008), offset_ring(lo, 0.0185), offset_ring(hi, 0.0185), offset_ring(hi, 0.008)]
            for ring in rings:
                for i in (1, 2):
                    ring[i].z -= rise
            loft(bm, rings, cyclic=True, mat=2)
        cx = 0.116 * side
        def sec(y, w, top, base=0.018):
            return [Vector((cx + px * side, y, z)) for px, z in ((w, base), (w * 1.03, base + (top - base) * 0.4), (w * 0.78, base + (top - base) * 0.8),
                    (w * 0.25, top), (-w * 0.25, top), (-w * 0.78, base + (top - base) * 0.8), (-w * 1.03, base + (top - base) * 0.4), (-w, base))]
        fv, _ = loft(bm, [sec(*s) for s in foot])
        bm.faces.new(fv[0]); bm.faces.new(fv[-1])
        cap, cf = loft(bm, [sec(y, w + 0.004, t + 0.005) for y, w, t in ((-0.118, 0.052, 0.0595), (-0.13, 0.05, 0.0565), (-0.17, 0.040, 0.047), (-0.216, 0.015, 0.034))], mat=1)
        bm.faces.new(cap[-1]).material_index = 1
        outline = [(-0.222, 0.016), (-0.175, 0.046), (-0.115, 0.058), (-0.05, 0.057), (0.01, 0.050), (0.075, 0.049), (0.128, 0.045), (0.156, 0.03)]
        pts = [(cx + w * side, y) for y, w in outline] + [(cx - w * side, y) for y, w in reversed(outline)]
        sv, _ = loft(bm, [[Vector((px, py, z)) for px, py in pts] for z in (0.0, 0.021)], mat=3)
        bm.faces.new(sv[0]).material_index = 3; bm.faces.new(sv[-1]).material_index = 3
        # a gold fin swept back from the outer ankle
        base = max(offset_ring(K["leg_ring_at"](0.15, side), 0.013), key=lambda p: p.x * side)
        fin = [base + Vector((dx * side, dy, dz)) for dx, dy, dz in ((0.0, -0.034, -0.014), (0.004, 0.045, 0.02), (0.018, 0.125, 0.088), (0.008, 0.03, 0.052), (0.004, -0.01, 0.024))]
        tops = [[bm.verts.new(p + Vector((o * side, 0, 0))) for p in fin] for o in (-0.004, 0.006)]
        for loop in tops:
            bm.faces.new(loop).material_index = 1
        for i in range(5):
            bm.faces.new((tops[0][i], tops[0][(i + 1) % 5], tops[1][(i + 1) % 5], tops[1][i])).material_index = 1
    return finish(bm, "LF_Boots", ["leather", "ember", "spark", "charcoal"])

build_boots()
K["LEG_FIT"][:] = [(0.86, 0.013), (0.78, 0.015), (0.69, 0.016), (0.61, 0.018), (0.545, 0.018), (0.48, 0.016), (0.43, 0.012), (0.36, 0.008)]
K["build_trousers"]()
K["build_armband"]()

def build_gauntlet():
    """Banded left forearm guard: slim, a point over the elbow, gold bands."""
    bm = bmesh.new()
    def ring(x, d, point=0.0):
        r = offset_ring(K["arm_ring_at"](x), d, X)
        r[3] = r[3] - X * point; r[7] = r[7] - X * point * 0.4                        # back (elbow) and front corners
        return r
    _, faces = loft(bm, [ring(0.525, 0.004, 0.035), ring(0.520, 0.013, 0.038), ring(0.536, 0.0135, 0.03), ring(0.545, 0.0095, 0.02), ring(0.60, 0.0085), ring(0.605, 0.0125), ring(0.622, 0.0125), ring(0.627, 0.0085), ring(0.674, 0.0085), ring(0.680, 0.012), ring(0.691, 0.012), ring(0.691, 0.004)])
    for n, f in enumerate(faces):
        f.material_index = 1 if n // 8 in (0, 1, 2, 5, 6, 9, 10) else 0
    return finish(bm, "LF_Gauntlet", ["charcoal", "ember"], coll="LF_Armor")

build_gauntlet()

# ---------------------------------------------------------------- jacket: his left side laps over the right along a bolt
TUBE = torso_tube()
# x, z of the closing, from his left collarbone down to his right hip
BOLT = [(0.084, 1.516), (0.012, 1.352), (0.072, 1.322), (-0.032, 1.205), (0.030, 1.175), (-0.072, 1.030)]
ROWS = [1.0, 1.030, 1.065, 1.102, 1.14, 1.175, 1.205, 1.245, 1.285, 1.322, 1.352, 1.39, 1.43, 1.468, 1.5, 1.522]
OVER, UNDER = 0.017, 0.010       # how far each side stands off the body

def front_edge(z):
    """Azimuth of the closing at height z."""
    if z >= BOLT[0][1]:
        x = BOLT[0][0]
    else:
        x = BOLT[-1][0]
        for (xa, za), (xb, zb) in zip(BOLT, BOLT[1:]):
            if zb <= z <= za:
                x = xb + (xa - xb) * (z - zb) / (za - zb); break
    y = TUBE.ray_cast(Vector((x, -1.0, z)), Y)[0].y
    return math.degrees(math.atan2(x, 0.018 - y))

def build_jacket():
    bm = bmesh.new()
    for side, d in ((1, OVER), (-1, UNDER)):
        grid, inner = [], []
        for z in ROWS:
            e = front_edge(z)
            start, end = (e, 180.0) if side > 0 else (e + 14.0, -180.0)
            az = [start + (end - start) * c / 15 for c in range(16)]
            grid.append([on_torso(a, z, d) for a in az]); inner.append([on_torso(a, z, d - 0.006) for a in az])
        shell(bm, grid, inner, (lambda r, c: 0) if side > 0 else (lambda r, c: 3))
        # sharp cap over the shoulder joint instead of a sleeve
        def ring(x, grow, peak=0.0):
            st = K["lerp_station"](A["ARM"], x) if x >= 0.236 else (x,) + tuple(A["ARM"][0][1:])
            return [Vector(((p.x + peak * max(0.0, (p.z - st[2]) / st[3])) * side, p.y, p.z)) for p in offset_ring(A["arm_ring"](*st), grow, X)]
        k = 1.0 if side > 0 else 0.0                                                      # plain under the pauldron
        _, faces = loft(bm, [ring(0.115, -0.012), ring(0.165, 0.002), ring(0.195, 0.009), ring(0.222, 0.012, 0.018 * k), ring(0.234, 0.014, 0.024 * k), ring(0.234, 0.007, 0.024 * k), ring(0.205, 0.003)])
        for n, f in enumerate(faces):
            f.material_index = 2 if n // 8 in (3, 4) else (1 if n // 8 > 4 else (0 if side > 0 else 3))
    return finish(bm, "LF_Top", ["crimson", "darkred", "ember", "charcoal"])

build_jacket()

def build_bolt():
    """The gold edge of the closing: a mitred raised strip, so the seam itself is the lightning bolt."""
    pts = [Vector(p) for p in BOLT]
    dirs = [(b - a).normalized() for a, b in zip(pts, pts[1:])]
    nor = [Vector((-d.y, d.x)) for d in dirs]
    mitre = [nor[0]] + [(a + b) / (1.0 + a.dot(b)) for a, b in zip(nor, nor[1:])] + [nor[-1]]
    rows = []
    for k in range(len(pts) - 1):
        n = 8 if (pts[k + 1] - pts[k]).length > 0.1 else 4
        rows += [(pts[k].lerp(pts[k + 1], i / n), mitre[k].lerp(mitre[k + 1], i / n)) for i in range(n)]
    rows.append((pts[-1], mitre[-1]))
    bm = bmesh.new(); grid, inner = [], []
    for i, (p, m) in enumerate(rows):
        w = 0.0135 * min(1.0, 0.45 + 2.2 * min(i, len(rows) - 1 - i) / len(rows))       # tapers to both ends
        row, low = [], []
        for u, lift in ((-1.0, 0.004), (0.0, 0.0085), (1.0, 0.004)):
            q = p + m * w * u
            hit = TUBE.ray_cast(Vector((q.x, -1.0, q.y)), Y)[0]
            out = Vector((hit.x, hit.y - 0.018, 0.0)).normalized()
            row.append(hit + out * (OVER + lift)); low.append(hit + out * (UNDER - 0.002))
        grid.append(row); inner.append(low)
    shell(bm, grid, inner, lambda r, c: 0)
    for f in bm.faces:
        f.material_index = 0
    return finish(bm, "LF_Bolt", ["ember"])

build_bolt()

def build_belt():
    bm = bmesh.new()
    K["band"](bm, 0.982, 1.034, 0.008, 0.026, 2)
    K["band"](bm, 0.978, 0.990, 0.010, 0.030, 0); K["band"](bm, 1.026, 1.038, 0.010, 0.030, 0)       # gold edges on a dark belt
    front = offset_ring(K["torso_ring_at"](1.008), 0.028)[0].y
    hexa = [(0.040, 0.0), (0.017, 0.033), (-0.017, 0.033), (-0.040, 0.0), (-0.017, -0.033), (0.017, -0.033)]
    vs, faces = loft(bm, [[Vector((x * s, front - dy, 1.008 + z * s)) for x, z in hexa] for s, dy in ((1.0, 0.0), (1.0, 0.009), (0.66, 0.012), (0.6, 0.008), (0.3, 0.014))])
    for f in faces[18:]:
        f.material_index = 1
    bm.faces.new(vs[-1]).material_index = 1
    return finish(bm, "LF_Belt", ["ember", "spark", "leather"])

build_belt()

# ---------------------------------------------------------------- hanging cloth: open at the front and sides, legs stay clear
PANELS = [("coat_fl", 32, 92, 0.70, 0.62), ("coat_bl", 112, 173, 0.60, 0.52),    # az start/end, hem start/end
          ("coat_fr", -32, -92, 0.70, 0.62), ("coat_br", -112, -173, 0.60, 0.52)]
COAT_TOP = 1.0
COAT_CHAINS = (0.08, 0.5, 0.92)
build_panels("LF_Tabard", ["charcoal", "darkred", "ember"], (0.02, -0.03, 0.03, 0.0, -0.045, 0.025, -0.005, -0.055, 0.02, -0.015, -0.075))   # bolt-cut hem
for chain, (_, joints) in list(CHAINS.items()):          # the front panels ride on the thighs, or a raised knee comes through at the belt
    if chain.startswith("coat_f"):
        CHAINS[chain] = ("thigh_" + chain[6], joints)

def build_streamers():
    """Two long thin streamers from the back of the collar, glowing at the ends."""
    bm = bmesh.new()
    glow = lambda r, c: 3 if r >= 11 else 0
    ribbon(bm, "scarf_a", "spine_03", [V(-0.034, 0.108, 1.60), V(-0.058, 0.158, 1.46), V(-0.098, 0.21, 1.24), V(-0.135, 0.25, 1.0), V(-0.165, 0.28, 0.74), V(-0.19, 0.31, 0.48)], (0.04, 0.074), glow, Y, 9, cut=(0.10, 0.05, 0.0, -0.04, -0.07))
    ribbon(bm, "scarf_b", "spine_03", [V(0.034, 0.108, 1.60), V(0.052, 0.158, 1.47), V(0.08, 0.205, 1.28), V(0.108, 0.24, 1.06), V(0.13, 0.268, 0.84), V(0.15, 0.295, 0.64)], (0.036, 0.066), glow, Y, 8, cut=(-0.06, -0.035, 0.0, 0.045, 0.09))
    return finish(bm, "LF_Streamers", ["darkred", "darkred", "ember", "spark"])

build_streamers()

def build_collar():
    """Tall gold collar, open at the throat, highest behind the head; violet inside."""
    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new(); grid, inner = [], []
    for t, out, front, back in ((0.0, 0.016, 1.497, 1.520), (0.35, 0.020, 1.527, 1.560), (0.72, 0.026, 1.556, 1.606), (1.0, 0.036, 1.578, 1.648)):
        row, low = [], []
        for c in range(19):
            az = 24.0 + 312.0 * c / 18; a = math.radians(az)
            z = front + (back - front) * (1.0 - math.cos(a)) * 0.5 + (0.012 * t if c in (0, 18) else 0.0)
            r = Vector((math.sin(a), -math.cos(a), 0.0)); neck = Vector((0.0, 0.025, z))
            rad = min((bvh.ray_cast(neck, r)[0] - neck).length, 0.088 - 0.012 * t)       # stands on the neck, doesn't follow the shoulders out
            row.append(neck + r * (rad + out)); low.append(neck + r * (rad + out - 0.008))
        grid.append(row); inner.append(low)
    shell(bm, grid, inner, lambda r, c: 0)
    return finish(bm, "LF_Collar", ["ember", "darkred", "ember"])

build_collar()

# ---------------------------------------------------------------- head (the sculpted one comes from fire_faces.py) and hair
H = text_module("lf_head.py")
H["build_head"]()
subdivide(O["LF_Head"])
H["build_ears"]()
H["build_face"]()
build_hair("lightning_hair_styles.py", ARGS[1] if len(ARGS) > 1 else "sidewind")

def build_pauldron():
    """Right shoulder: two clean steel plates with gold rims and pointed hems, three long fins swept back, a gem at the front.
    Built over the left arm's stations and mirrored, like the original."""
    S = text_module("lf_armor.py"); at = S["arm_point"]
    bm = bmesh.new()
    for rows in ([(0.150, 0.024, 62), (0.190, 0.036, 88), (0.235, 0.043, 100), (0.268, 0.043, 104), (0.281, 0.042, 104)], [(0.262, 0.024, 92), (0.300, 0.034, 94), (0.325, 0.036, 93), (0.337, 0.035, 92)]):
        grid = []
        for r, (x, clear, span) in enumerate(rows):
            row = []
            for c in range(9):
                u = c / 4 - 1.0
                keel = 0.010 * (1.0 - abs(u)) ** 2
                row.append(bm.verts.new(at(x + (0.030 * (1.0 - abs(u)) if r >= len(rows) - 2 else 0.0), span * u, clear + keel)))
            grid.append(row)
        faces = [bm.faces.new((a[i], a[i + 1], b[i + 1], b[i])) for a, b in zip(grid, grid[1:]) for i in range(8)]
        for f in faces[-8:]:
            f.material_index = 2                                                    # gold hem; the thickened copy keeps it
        bm.normal_update()
        bmesh.ops.solidify(bm, geom=faces, thickness=0.011)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for f in bm.faces:
        c = f.calc_center_median(); cy, cz = S["arm_frame"](c.x)[:2]
        d = f.normal.dot(Vector((0, c.y - cy, c.z - cz)).normalized())
        if f.material_index != 2:
            f.material_index = 0 if d > 0.5 else (1 if d < -0.5 else 2)
    plates = len(bm.faces)
    for x, theta, length, fan in ((0.180, -30, 0.125, -0.22), (0.222, -16, 0.175, 0.06), (0.262, -2, 0.130, 0.36)):          # blades, fanned out
        root = at(x, theta, 0.036)
        way = Vector((fan, 0.80, 0.55)).normalized(); up = way.cross(X).normalized() * -1.0
        up = up if up.z > 0 else -up
        flat = (X * 0.62 + up * 0.78).normalized(); flat = (flat - way * flat.dot(way)).normalized(); up = flat.cross(way) if flat.cross(way).z > 0 else way.cross(flat)      # tilted, so they show from the side and from behind
        outline = [root - way * 0.035 - up * 0.016, root + way * length * 0.45 - up * 0.012, root + way * length, root + way * length * 0.35 + up * 0.026, root - way * 0.012 + up * 0.020]
        loops = [[bm.verts.new(p + flat * o) for p in outline] for o in (-0.005, 0.005)]
        for loop in loops:
            bm.faces.new(loop)
        for i in range(5):
            bm.faces.new((loops[0][i], loops[0][(i + 1) % 5], loops[1][(i + 1) % 5], loops[1][i]))
    x, theta = 0.228, 56
    surf = at(x, theta, 0.044); cy, cz = S["arm_frame"](x)[:2]
    n = Vector((0, surf.y - cy, surf.z - cz)).normalized(); v = n.cross(X).normalized()
    hexa = [X * math.cos(math.tau * k / 6) + v * math.sin(math.tau * k / 6) for k in range(6)]
    vs, gem = loft(bm, [[surf + d * r + n * h for d in hexa] for r, h in ((0.027, -0.006), (0.027, 0.008), (0.019, 0.010), (0.018, 0.007), (0.008, 0.017))])
    gem = gem[18:] + [bm.faces.new(vs[-1])]
    bm.faces.ensure_lookup_table()
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[plates:])
    for f in bm.faces[plates:]:
        f.material_index = 2
    for f in gem:
        f.material_index = 4
    for v in bm.verts:
        v.co.x = -v.co.x
    for f in bm.faces:
        f.normal_flip()
    return S["K"]["finish"](bm, "LF_Pauldron", ["armor", "darkred", "ember", "leather", "gem"], coll="LF_Armor", recalc=False)

build_pauldron()

shade({"LF_Body": 50, "LF_Head": 60, "LF_Hands": 50, "LF_Trousers": 34, "LF_Top": 38, "LF_Boots": 34, "LF_Gloves": 38, "LF_Belt": 35, "LF_Collar": 30,
       "LF_Tabard": 24, "LF_Streamers": 24, "LF_HairLocks": 30, "LF_HairCap": 40, "LF_Gauntlet": 30, "LF_Pauldron": 28})

# ---------------------------------------------------------------- rig
start_rig()
write(O["LF_Belt"], per_vertex(O["LF_Belt"], waist))
for n in ("LF_Top", "LF_Bolt"):
    write(O[n], per_vertex(O[n], jacket))
def collar(co):
    t = 0.5 * smooth((co.z - 1.52) / 0.1)
    return {"spine_03": 1.0 - t, "neck_01": t}
write(O["LF_Collar"], per_vertex(O["LF_Collar"], collar))
add_cloth_bones()
write(O["LF_Tabard"], per_vertex(O["LF_Tabard"], coat_w))
write(O["LF_Streamers"], by_island(O["LF_Streamers"], ["scarf_a", "scarf_b"], "spine_03"))
write(O["LF_HairLocks"], hair_w())

# what still shows inside the shoulder caps when an arm is down is shirt, not skin
body.data.materials.append(bpy.data.materials["LF_Cloth_Navy"])
for f in body.data.polygons:
    if (0.09 < abs(f.center.x) < 0.235 and f.center.z < 1.52) or (abs(f.center.x) > 0.05 and f.center.z < 1.53 and abs(f.center.x) < 0.235):      # and round the foot of the collar
        f.material_index = 1

# Skin under the clothes is removed, so it can never show through them. Arms (from inside the cap) and neck stay.
def hidden(c):
    return (c.z < 1.50 and abs(c.x) < 0.19) or c.z < 1.3 or 0.572 < c.x < 0.67
save_checked(hidden)
