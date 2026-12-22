"""Fire v2: natural body layout, full layered jacket, livelier face, hands and boots, and cloth/hair bone
chains for ClothPhysics. Reads the approved Fire file and saves a separate one; never touches the original.
Run: blender -b tools/blender/source/fire_fighter.blend --python tools/blender/build_fire_v2.py -- tools/blender/source/fire_fighter_v2.blend [hairstyle]
Then export with export_fighter_proto.py. Shared parts live in fighter_v2_kit.py."""
import os, sys

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(ARGS[0])
TOOLS = os.path.dirname(os.path.abspath(__file__))
SCENE, P = "Fire_Fighter", "FF_"
exec(open(os.path.join(TOOLS, "fighter_v2_kit.py"), encoding="utf8").read(), globals())

natural_body()
body = build_body()
build_hands()
build_gloves(["leather", "armor", "ember"])

# ---------------------------------------------------------------- boots: sole and heel, instep, toe cap, straps
def build_boots():
    bm = bmesh.new()
    #        y      half-width  top height
    foot = [(0.150, 0.034, 0.10), (0.125, 0.047, 0.142), (0.07, 0.051, 0.15), (0.01, 0.052, 0.122), (-0.05, 0.057, 0.09), (-0.115, 0.06, 0.07), (-0.165, 0.05, 0.058), (-0.198, 0.027, 0.042)]
    for side in (1, -1):
        shaft = [offset_ring(K["leg_ring_at"](z, side), d) for z, d in ((0.44, 0.012), (0.452, 0.026), (0.432, 0.031), (0.405, 0.024), (0.33, 0.017), (0.22, 0.017), (0.135, 0.02), (0.12, 0.018))]
        for ring in shaft[1:3]:                                            # the cuff rises to a point at the shin
            for i in (1, 2):
                ring[i].z += 0.03
        vs, faces = loft(bm, shaft)
        for f in faces[:20]:
            f.material_index = 1
        bm.faces.new(vs[-1])
        cx = 0.117 * side
        def sec(y, w, top, base=0.02):
            return [Vector((cx + px * side, y, z)) for px, z in ((w, base), (w * 1.03, base + (top - base) * 0.4), (w * 0.8, base + (top - base) * 0.8),
                    (w * 0.3, top), (-w * 0.3, top), (-w * 0.8, base + (top - base) * 0.8), (-w * 1.03, base + (top - base) * 0.4), (-w, base))]
        fv, _ = loft(bm, [sec(*s) for s in foot])
        bm.faces.new(fv[0]); bm.faces.new(fv[-1])
        # toe cap: a slightly larger armour shell over the front of the foot
        cap, cf = loft(bm, [sec(y, w + 0.005, t + 0.006) for y, w, t in ((-0.085, 0.0585, 0.079), (-0.1, 0.0592, 0.0745), (-0.165, 0.05, 0.058), (-0.203, 0.028, 0.042))], mat=2)
        for f in cf[:8]:
            f.material_index = 1
        bm.faces.new(cap[-1]).material_index = 2
        # sole with a raised heel
        outline = [(-0.206, 0.03), (-0.17, 0.057), (-0.115, 0.067), (-0.05, 0.064), (0.01, 0.057), (0.075, 0.056), (0.13, 0.052), (0.156, 0.036)]
        pts = [(cx + w * side, y) for y, w in outline] + [(cx - w * side, y) for y, w in reversed(outline)]
        sv, _ = loft(bm, [[Vector((px, py, z)) for px, py in pts] for z in (0.0, 0.024)], mat=3)
        bm.faces.new(sv[0]).material_index = 3; bm.faces.new(sv[-1]).material_index = 3
        # two straps round the ankle, buckle on the outside
        for z0 in (0.15, 0.2):
            r0, r1 = K["leg_ring_at"](z0, side), K["leg_ring_at"](z0 + 0.024, side)
            loft(bm, [offset_ring(r0, 0.012), offset_ring(r0, 0.026), offset_ring(r1, 0.026), offset_ring(r1, 0.012)], cyclic=True, mat=4)
            c = max(offset_ring(r0, 0.026), key=lambda p: p.x * side)
            box = bmesh.ops.create_cube(bm, size=1.0)["verts"]
            for v in box:
                v.co = c + Vector((v.co.x * 0.012, v.co.y * 0.03, 0.012 + v.co.z * 0.032))
                for f in v.link_faces:
                    f.material_index = 1
    return finish(bm, "FF_Boots", ["leather", "ember", "armor", "charcoal", "darkred"])

build_boots()
# loose trousers: roomy at the thigh, stacked folds above the knee, bloused over the boot cuff
K["LEG_FIT"][:] = [(0.86, 0.017), (0.80, 0.02), (0.73, 0.023), (0.675, 0.028), (0.645, 0.023), (0.61, 0.029), (0.58, 0.022), (0.55, 0.027), (0.515, 0.023), (0.485, 0.032), (0.455, 0.028), (0.435, 0.008)]
K["build_trousers"]()
for n, v in enumerate(O["FF_Trousers"].data.vertices):          # creases run diagonally, not as level hoops
    if 0.44 < v.co.z < 0.84:
        v.co.z += 0.016 * math.sin(2.0 * math.atan2(v.co.x - math.copysign(0.112, v.co.x), -(v.co.y - 0.04)) + 20.0 * v.co.z)
K["build_shin_plates"]()
for v in O["FF_ShinPlates"].data.vertices:                       # knee guard stands clear of the bloused trousers
    v.co.y -= 0.026 * smooth((v.co.z - 0.37) / 0.08)
K["build_bracers"]()

# ---------------------------------------------------------------- jacket: undershirt, crossed coat front, lapels, sleeves
TUBE = torso_tube()

ROWS = [1.0, 1.04, 1.075, 1.105, 1.13, 1.165, 1.205, 1.245, 1.285, 1.32, 1.36, 1.4, 1.44, 1.475, 1.5, 1.52]

def blouse(z):
    """Extra room where the coat folds over the sash."""
    return 0.013 * max(0.0, 1.0 - abs(z - 1.135) / 0.045)

def front_edge(z):
    """Azimuth of the left panel's front edge: crossed over at the waist, open at the throat."""
    t = max(0.0, min(1.0, (z - 1.1) / 0.4))
    return -30.0 + 64.0 * t

def build_jacket():
    bm = bmesh.new()
    for side in (1, -1):
        d = 0.021 if side > 0 else 0.0145                                   # left panel lies over the right
        grid, inner = [], []
        for z in ROWS:
            e = front_edge(z)
            az = [e, e + 5.0] + [e + 5.0 + (180.0 - e - 5.0) * c / 12 for c in range(1, 13)]
            grid.append([on_torso(a * side, z, d + blouse(z)) for a in az])
            inner.append([on_torso(a * side, z, d - 0.006 + blouse(z)) for a in az])
        shell(bm, grid, inner, lambda r, c: 2 if c == 0 else (1 if c in (5, 6) else 0))
        # lapel folded back along the front edge, widest at the chest
        rows = [z for z in ROWS if z >= 1.075]
        grid, inner = [], []
        for z in rows:
            e = front_edge(z); w = 12.0 + 15.0 * smooth((z - 1.12) / 0.2) * (1.0 - 0.5 * smooth((z - 1.36) / 0.16))
            az = [e + 3.0, e + 3.0 + w * 0.55, e + 3.0 + w]
            grid.append([on_torso(a * side, z, d + blouse(z) + o) for a, o in zip(az, (0.008, 0.015, 0.008))])
            inner.append([on_torso(a * side, z, d + blouse(z) + 0.001) for a in az])
        shell(bm, grid, inner, lambda r, c: 1)
        # short flared sleeve over the shoulder joint
        def ring(x, grow, dx=0.0):
            st = K["lerp_station"](A["ARM"], x) if x >= 0.236 else (x,) + tuple(A["ARM"][0][1:])
            pts = A["arm_ring"](*st)
            return [Vector(((p.x + dx) * side, p.y, p.z)) for p in offset_ring(pts, min(grow, 0.013) if side > 0 else grow, X)]
        sleeve = [ring(0.168, -0.004), ring(0.2, 0.012), ring(0.236, 0.017), ring(0.286, 0.019), ring(0.335, 0.024), ring(0.362, 0.031), ring(0.374, 0.033), ring(0.374, 0.025), ring(0.33, 0.017), ring(0.29, 0.01)]
        _, faces = loft(bm, sleeve)
        for n, f in enumerate(faces):
            f.material_index = 2 if n // 8 in (5, 6) else (1 if n // 8 > 6 else 0)
    obj = finish(bm, "FF_Top", ["darkred", "charcoal", "ember"])   # dark coat, so the crimson scarf and tails stand out
    bm = bmesh.new()
    cols = [i * 15.0 for i in range(24)]
    loft(bm, [[on_torso(a, z, 0.006) for a in cols] for z in ROWS + [1.55, 1.585]])
    finish(bm, "FF_Undershirt", ["charcoal"])
    return obj

build_jacket()

# ---------------------------------------------------------------- sash and belt over the jacket
def build_waist():
    bm = bmesh.new()
    for z0, z1, d, b in ((1.052, 1.108, 0.031, 0.006), (1.03, 1.072, 0.034, 0.005)):      # two overlapping wraps
        K["band"](bm, z0, z1, 0.012, d, 0, bulge=b)
    knot = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.034)
    from mathutils import Matrix
    bmesh.ops.transform(bm, matrix=Matrix.Diagonal((1.0, 0.65, 0.9, 1.0)), verts=knot["verts"])
    bmesh.ops.translate(bm, vec=KNOT, verts=knot["verts"])
    finish(bm, "FF_Sash", ["crimson"])
    bm = bmesh.new()
    K["band"](bm, 0.985, 1.035, 0.012, 0.036, 0)
    front = offset_ring(K["torso_ring_at"](1.01), 0.036)[0].y
    hexa = [(0.038, 0.0), (0.02, 0.029), (-0.02, 0.029), (-0.038, 0.0), (-0.02, -0.029), (0.02, -0.029)]
    vs, _ = loft(bm, [[Vector((x * s, front - dy, 1.01 + z * s)) for x, z in hexa] for s, dy in ((1.0, 0.0), (1.0, 0.009), (0.62, 0.012), (0.5, 0.006))], mat=1)
    bm.faces.new(vs[-1]).material_index = 2
    finish(bm, "FF_Belt", ["leather", "ember", "armor"])

KNOT = on_torso(-62.0, 1.066, 0.05)
build_waist()

# ---------------------------------------------------------------- hanging cloth
PANELS = [("coat_fl", 70, 108, 0.46, 0.38), ("coat_bl", 116, 175, 0.36, 0.24),    # az start/end, hem start/end
          ("coat_fr", -70, -108, 0.46, 0.38), ("coat_br", -116, -175, 0.36, 0.24)]
COAT_TOP = 1.0
COAT_CHAINS = (0.08, 0.5, 0.92)      # across a panel; three, so a leg can't slip between them
build_panels("FF_CoatTails", ["crimson", "darkred", "ember"], (-0.05, 0.0, 0.035, 0.012, -0.012, -0.035, 0.0, 0.03, 0.01, -0.02, -0.055))   # uneven flame-cut hem

def build_tails():
    bm = bmesh.new()
    ribbon(bm, "scarf_a", "spine_03", [V(-0.045, 0.155, 1.56), V(-0.075, 0.2, 1.42), V(-0.115, 0.225, 1.25), V(-0.15, 0.25, 1.05), V(-0.18, 0.285, 0.84)], (0.08, 0.135), 0, Y, 6)
    ribbon(bm, "scarf_b", "spine_03", [V(0.03, 0.155, 1.56), V(0.045, 0.192, 1.43), V(0.06, 0.212, 1.28), V(0.085, 0.235, 1.1)], (0.075, 0.115), 1, Y, 5)
    finish(bm, "FF_ScarfTails", ["crimson", "darkred", "ember"])
    bm = bmesh.new()
    out = Vector((KNOT.x, KNOT.y, 0)).normalized()
    k = KNOT + out * 0.012
    ribbon(bm, "sash_a", "pelvis", [k, k + out * 0.03 + V(-0.005, 0, -0.14), k + out * 0.045 + V(-0.015, 0, -0.3), k + out * 0.05 + V(-0.02, 0, -0.42)], (0.045, 0.075), 0, out, 4, 0.045)
    ribbon(bm, "sash_b", "pelvis", [k + V(0.025, -0.008, 0), k + out * 0.03 + V(0.045, -0.012, -0.12), k + out * 0.045 + V(0.055, -0.014, -0.27)], (0.04, 0.062), 0, out, 3, 0.04)
    finish(bm, "FF_SashTails", ["crimson", "darkred", "ember"])

build_tails()

# ---------------------------------------------------------------- scarf: three uneven wraps instead of a stiff collar
def build_scarf():
    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    bm = bmesh.new()
    n = 20
    #        low f   low b   high f  high b  thickness  phase  material
    wraps = ((1.452, 1.505, 1.535, 1.59, 0.058, 0.3, 0), (1.515, 1.565, 1.572, 1.625, 0.055, 1.9, 1), (1.553, 1.61, 1.598, 1.668, 0.05, 3.4, 0))
    for zl_f, zl_b, zh_f, zh_b, thick, phase, mat in wraps:
        lo, hi = K["skin_loop"](bvh, zl_f, zl_b, n), K["skin_loop"](bvh, zh_f, zh_b, n)
        rings = [[] for _ in range(6)]
        for i in range(n):
            a = lo[i][2]
            r = Vector((math.sin(a), -math.cos(a), 0.0))
            fold = 1.0 + 0.16 * math.sin(3 * a + phase) + (0.12 if i % 2 else -0.06)          # hand-wound: uneven, creased
            slope = 0.012 * math.sin(a + phase)
            neck = Vector((0.0, 0.025, 0.0))
            rl = min((lo[i][0] - neck).to_2d().length, 0.135); rh = min((hi[i][0] - neck).to_2d().length, 0.1)
            zl, zh = lo[i][0].z + slope, hi[i][0].z + slope
            for ring, (t, out) in zip(rings, ((0.0, 0.004), (-0.05, 0.75), (0.3, 1.1), (0.7, 1.0), (1.02, 0.6), (0.95, 0.06))):
                rad = rl + (rh - rl) * t + thick * out * (fold if out > 0.1 else 1.0)
                ring.append(neck + r * rad + Z * (zl + (zh - zl) * t))
        loft(bm, rings, cyclic=True, mat=mat)
    return finish(bm, "FF_Scarf", ["crimson", "darkred"])

build_scarf()

# ---------------------------------------------------------------- head: smaller, clean planes, a face with intent
H = text_module("ff_head.py")
H["FEATURES"][:] = [   # (material, outline for the LEFT side, offset off the skin)
    ("face_eye", [(0.0165, -0.0045), (0.024, 0.0045), (0.04, 0.0095), (0.056, 0.0085), (0.0635, 0.0035), (0.053, -0.0065), (0.038, -0.0095), (0.0245, -0.0085)], 0.0012),
    ("face_iris_ember", H["ellipse"](0.0385, 0.0004, 0.0108, 0.0108, 12), 0.002),
    ("face_pupil", H["ellipse"](0.0385, 0.0004, 0.0046, 0.0066, 8), 0.0027),
    ("face_glint", H["ellipse"](0.0342, 0.0048, 0.0027, 0.0027, 6), 0.0045),
    # heavy upper lid cutting across the iris, winged at the outer corner
    ("face_lids_fire", [(0.0125, -0.0045), (0.0225, 0.0085), (0.04, 0.0145), (0.058, 0.0145), (0.0705, 0.0125), (0.0655, 0.0055),
                        (0.0565, 0.0062), (0.04, 0.0068), (0.0255, 0.0022), (0.0165, -0.0055)], 0.0036),
    ("face_lids_fire", [(0.028, -0.0098), (0.04, -0.0112), (0.054, -0.008), (0.0655, 0.0035), (0.0535, -0.0062), (0.04, -0.0092)], 0.0032),
    ("face_brows_fire", [(0.009, 0.0155), (0.036, 0.0275), (0.062, 0.0385), (0.071, 0.0365), (0.06, 0.0475), (0.035, 0.0385), (0.0095, 0.0265)], 0.003),
]
# a confident half-smile: higher on his left
H["MOUTH"][:] = [(-0.0165, -0.0598), (-0.002, -0.0622), (0.012, -0.0596), (0.0225, -0.0545), (0.0115, -0.0572), (-0.002, -0.0592), (-0.0165, -0.0578)]
H["build_head"]()
subdivide(O["FF_Head"])
H["build_ears"]()
H["build_face"]()

def add_nose():
    """A real bridge and tip in place of the old three-triangle nose."""
    face = O["FF_Face"]; C = H["C"]
    bvh = BVHTree.FromObject(O["FF_Head"], bpy.context.evaluated_depsgraph_get())
    slot = face.data.materials.find("face_skin_fire")
    bm = bmesh.new(); bm.from_mesh(face.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == slot], context="FACES")
    rows = []
    for z, half, out in ((0.012, 0.003, 0.0005), (-0.004, 0.0035, 0.005), (-0.019, 0.0052, 0.0105), (-0.0305, 0.0085, 0.0155), (-0.037, 0.0068, 0.003)):
        pts = []
        for x, o in ((half + 0.0055, -0.0015), (half * 0.55, out * 0.8), (0.0, out), (-half * 0.55, out * 0.8), (-half - 0.0055, -0.0015)):
            hit, _, _, _ = bvh.ray_cast(Vector((C.x + x, C.y - 0.5, C.z + z)), Y)
            pts.append(bm.verts.new(hit - Y * o))
        rows.append(pts)
    new = [bm.faces.new((a[i], a[i + 1], b[i + 1], b[i])) for a, b in zip(rows, rows[1:]) for i in range(4)]
    new.append(bm.faces.new(rows[-1]))
    for f in new:
        f.material_index = slot
        f.normal_update()
        if f.normal.y > 0:
            f.normal_flip()
    bm.to_mesh(face.data); bm.free()

add_nose()
build_hair("fire_hair_styles.py", ARGS[1] if len(ARGS) > 1 else "warrior_tail")
text_module("ff_armor.py")["build_pauldron"]()

shade({"FF_Body": 50, "FF_Head": 60, "FF_Hands": 50, "FF_Trousers": 34, "FF_Top": 38, "FF_Undershirt": 50, "FF_Boots": 38, "FF_Gloves": 38,
                 "FF_Sash": 35, "FF_Scarf": 32, "FF_CoatTails": 24, "FF_ScarfTails": 24, "FF_SashTails": 24, "FF_HairLocks": 30, "FF_HairCap": 40})

# ---------------------------------------------------------------- rig
start_rig()
write(O["FF_Undershirt"], per_vertex(O["FF_Undershirt"], skin))
write(O["FF_Scarf"], per_vertex(O["FF_Scarf"], lambda co: {"spine_03": 1.0 - 0.55 * smooth((co.z - 1.52) / 0.12), "neck_01": 0.55 * smooth((co.z - 1.52) / 0.12)}))
for n in ("FF_Sash", "FF_Belt"):
    write(O[n], per_vertex(O[n], waist))
for n in ("FF_Top", "FF_Undershirt"):
    write(O[n], per_vertex(O[n], jacket))
add_cloth_bones()
write(O["FF_CoatTails"], per_vertex(O["FF_CoatTails"], coat_w))
write(O["FF_ScarfTails"], by_island(O["FF_ScarfTails"], ["scarf_a", "scarf_b"], "spine_03"))
write(O["FF_SashTails"], by_island(O["FF_SashTails"], ["sash_a", "sash_b"], "pelvis"))
write(O["FF_HairLocks"], hair_w())

# Skin under the clothes is removed, so it can never show through them. Arms (from inside the sleeve) and neck stay.
def hidden(c):
    return (c.z < 1.52 and abs(c.x) < 0.27) or c.z < 1.3 or 0.572 < abs(c.x) < 0.67
save_checked(hidden)
