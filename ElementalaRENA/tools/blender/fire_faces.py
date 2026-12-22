"""Face options for the current Fire (v2) in the game's toon style: a sculpted head (brow, nose, cheekbones, lips, jaw) with clean planes and
flat colours, graphic eyes and brows, under his own hair, ears and scarf. Nothing else on him changes. In the game: "hothead" (D70).
The head is sampled from the CC0 base body (shaped by fire_v3/body.py) as a radius map round the head, simplified, then eased onto his old skull.
Run from the project root:
blender -b --factory-startup --python tools/blender/fire_faces.py -- <out folder> [rival veteran hothead stoic dragon]      (preview GLBs)
Another fighter (needs source/<fighter>_fighter_v2.blend): add --fighter=lightning, and pick from that fighter's faces.
Game source (then export it with export_fighter_proto.py and export_rival.py):
blender -b --factory-startup --python tools/blender/fire_faces.py -- <out folder> hothead --save=tools/blender/source/fire_fighter_hothead.blend"""
import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, "fire_v3"))
import body as B
smooth = B.smooth
OUT, *PICK = sys.argv[sys.argv.index("--") + 1:]; SAVE = [a[7:] for a in PICK if a.startswith("--save=")]; PICK = [a for a in PICK if not a.startswith("--")]; OUT = os.path.abspath(OUT); os.makedirs(OUT, exist_ok=True)
FIGHTER = next((a[10:] for a in sys.argv if a.startswith("--fighter=")), "fire"); P_ = FIGHTER[0].upper() + "F_"
IRIS = {"fire": "face_iris_ember"}.get(FIGHTER, "face_iris_" + FIGHTER); SKIN, LIDS, BROWS = ("face_%s_%s" % (n, FIGHTER) for n in ("skin", "lids", "brows"))
SHADE = {"fire": (0.43, 0.19, 0.125), "lightning": (0.40, 0.215, 0.145)}[FIGHTER]      # his skin in shadow
SCALE, AXIS, WIDE, SHORT = 0.95, 0.020, 1.06, 0.92                    # sculpted head -> his size; the map's axis runs up through (0, AXIS)
NT, NZ, Z0, Z1 = 180, 140, 1.545, 1.822
JAW = B.JAW

# Everything drawn on the face is a band between two lines, in metres: x out from the middle, height from eye level. His left side; mirrored.
EYE = dict(top=[(0.0145, -0.0045), (0.0215, 0.0028), (0.034, 0.0066), (0.047, 0.0068), (0.0565, 0.0038)], low=[(0.0145, -0.0045), (0.0215, -0.0072), (0.034, -0.0080), (0.047, -0.0048), (0.0565, 0.0038)],
           lash=[(0.0110, -0.0055), (0.0205, 0.0074), (0.034, 0.0124), (0.050, 0.0136), (0.0660, 0.0125)], iris=(0.0350, 0.0016, 0.0098))
FACES = {"fire": {
    "rival": dict(brow=([(0.0085, 0.0215), (0.034, 0.0315), (0.053, 0.0385), (0.0660, 0.0310)], [(0.0085, 0.0125), (0.034, 0.0225), (0.053, 0.0315), (0.0660, 0.0310)]),
                  mouth=[(-0.0175, -0.0015), (-0.008, 0.0008), (0, 0.0), (0.008, 0.0008), (0.0175, -0.0015)]),
    "veteran": dict(
        jaw=[(1.570, 0.78), (1.585, 0.88), (1.605, 0.97), (1.625, 0.97), (1.650, 0.95), (1.680, 0.98), (1.710, 0.98), (1.76, 0.97)], nose=1.20, ridge=0.0022,
        eye=dict(top=[(0.0150, -0.0030), (0.0215, 0.0028), (0.034, 0.0052), (0.047, 0.0045), (0.0560, 0.0005)], low=[(0.0150, -0.0030), (0.0215, -0.0062), (0.034, -0.0076), (0.047, -0.0058), (0.0560, 0.0005)],
                 lash=[(0.0120, -0.0045), (0.0205, 0.0066), (0.034, 0.0104), (0.049, 0.0104), (0.0615, 0.0050)], iris=(0.0350, 0.0002, 0.0090)),
        brow=([(0.0075, 0.0200), (0.030, 0.0265), (0.050, 0.0300), (0.0670, 0.0200)], [(0.0075, 0.0080), (0.030, 0.0135), (0.050, 0.0190), (0.0670, 0.0190)]),
        mouth=[(-0.0200, -0.0030), (-0.009, 0.0), (0, 0.0), (0.009, 0.0), (0.0200, -0.0030)], goatee=True, scar=True),
    "hothead": dict(jawline=0.0035, detail=0.07,
        jaw=[(1.570, 0.62), (1.585, 0.73), (1.605, 0.84), (1.625, 0.91), (1.650, 0.96), (1.680, 0.99), (1.710, 0.98), (1.76, 0.97)], nose=0.85,
        eye=dict(top=[(0.0130, -0.0035), (0.0205, 0.0058), (0.034, 0.0098), (0.047, 0.0094), (0.0575, 0.0040)], low=[(0.0130, -0.0030), (0.0205, -0.0088), (0.034, -0.0108), (0.047, -0.0080), (0.0575, 0.0030)],
                 lash=[(0.0105, -0.0045), (0.0195, 0.0104), (0.034, 0.0156), (0.049, 0.0156), (0.0650, 0.0125)], iris=(0.0350, 0.0016, 0.0112)),
        brow=([(0.0090, 0.0300), (0.032, 0.0425), (0.050, 0.0465), (0.0650, 0.0385)], [(0.0090, 0.0220), (0.032, 0.0345), (0.050, 0.0400), (0.0650, 0.0385)]),
        brow_r=([(0.0085, 0.0235), (0.032, 0.0325), (0.050, 0.0380), (0.0650, 0.0320)], [(0.0085, 0.0150), (0.032, 0.0245), (0.050, 0.0315), (0.0650, 0.0320)]),
        mouth=[(-0.0150, -0.0005), (0, -0.0010), (0.010, 0.0010), (0.0240, 0.0085)], grin=[(-0.0150, -0.0005), (0, -0.0062), (0.012, -0.0058), (0.0240, 0.0085)]),
    "stoic": dict(
        jaw=[(1.570, 0.56), (1.585, 0.65), (1.605, 0.75), (1.625, 0.81), (1.650, 0.88), (1.680, 0.96), (1.710, 0.97), (1.76, 0.97)], long=0.0060, nose=0.95,
        eye=dict(top=[(0.0140, -0.0040), (0.0215, 0.0010), (0.034, 0.0026), (0.047, 0.0020), (0.0580, 0.0005)], low=[(0.0140, -0.0040), (0.0215, -0.0065), (0.034, -0.0080), (0.047, -0.0060), (0.0580, 0.0005)],
                 lash=[(0.0110, -0.0055), (0.0205, 0.0044), (0.034, 0.0076), (0.049, 0.0078), (0.0680, 0.0070)], iris=(0.0350, 0.0010, 0.0096)),
        brow=([(0.0115, 0.0245), (0.034, 0.0300), (0.053, 0.0310), (0.0690, 0.0220)], [(0.0115, 0.0195), (0.034, 0.0245), (0.053, 0.0260), (0.0690, 0.0220)]),
        mouth=[(-0.0155, 0.0), (0, 0.0002), (0.0155, 0.0)], flame=True),
    "dragon": dict(
        jaw=[(1.570, 0.58), (1.585, 0.69), (1.605, 0.82), (1.625, 0.89), (1.650, 0.92), (1.680, 0.96), (1.710, 0.97), (1.76, 0.97)], ridge=0.0016,
        eye=dict(top=[(0.0125, -0.0075), (0.0215, 0.0025), (0.034, 0.0080), (0.047, 0.0105), (0.0590, 0.0100)], low=[(0.0125, -0.0075), (0.0215, -0.0080), (0.034, -0.0070), (0.047, -0.0015), (0.0590, 0.0100)],
                 lash=[(0.0095, -0.0110), (0.0205, 0.0058), (0.034, 0.0128), (0.049, 0.0170), (0.0690, 0.0235)], iris=(0.0360, 0.0028, 0.0098), slit=0.40),
        brow=([(0.0070, 0.0185), (0.030, 0.0300), (0.052, 0.0455), (0.0700, 0.0560)], [(0.0070, 0.0085), (0.030, 0.0205), (0.052, 0.0350), (0.0700, 0.0560)]),
        mouth=[(-0.0190, -0.0045), (-0.008, 0.0012), (0, 0.0), (0.008, 0.0012), (0.0190, -0.0045)], paint=True),
}, "lightning": {
    # half-lidded and unbothered, one corner of the mouth up
    "cool": dict(jawline=0.0030, detail=0.07, under=True,
        jaw=[(1.570, 0.56), (1.585, 0.66), (1.605, 0.77), (1.625, 0.84), (1.650, 0.90), (1.680, 0.96), (1.710, 0.97), (1.76, 0.97)], long=0.0030, nose=0.88,
        eye=dict(top=[(0.0135, -0.0045), (0.0210, 0.0018), (0.034, 0.0042), (0.047, 0.0044), (0.0585, 0.0040)], low=[(0.0135, -0.0045), (0.0210, -0.0078), (0.034, -0.0092), (0.047, -0.0062), (0.0585, 0.0040)],
                 lash=[(0.0105, -0.0060), (0.0200, 0.0058), (0.034, 0.0098), (0.049, 0.0108), (0.0650, 0.0118)], iris=(0.0352, 0.0004, 0.0104)),
        brow=([(0.0095, 0.0235), (0.032, 0.0335), (0.052, 0.0400), (0.0690, 0.0355)], [(0.0095, 0.0175), (0.032, 0.0275), (0.052, 0.0350), (0.0690, 0.0355)]),
        brow_r=([(0.0095, 0.0205), (0.032, 0.0280), (0.052, 0.0335), (0.0690, 0.0300)], [(0.0095, 0.0145), (0.032, 0.0220), (0.052, 0.0285), (0.0690, 0.0300)]),
        mouth=[(-0.0150, -0.0008), (0, -0.0014), (0.0105, 0.0004), (0.0225, 0.0066)]),
    # fox eyes, brows drawn down: he has already picked his moment
    "sharp": dict(jawline=0.0035, detail=0.07,
        jaw=[(1.570, 0.54), (1.585, 0.64), (1.605, 0.76), (1.625, 0.84), (1.650, 0.91), (1.680, 0.97), (1.710, 0.97), (1.76, 0.97)], ridge=0.0018, nose=0.90,
        eye=dict(top=[(0.0130, -0.0065), (0.0215, 0.0016), (0.034, 0.0062), (0.047, 0.0086), (0.0590, 0.0090)], low=[(0.0130, -0.0065), (0.0215, -0.0084), (0.034, -0.0080), (0.047, -0.0030), (0.0590, 0.0090)],
                 lash=[(0.0100, -0.0095), (0.0205, 0.0050), (0.034, 0.0112), (0.049, 0.0148), (0.0690, 0.0200)], iris=(0.0358, 0.0016, 0.0098)),
        brow=([(0.0080, 0.0165), (0.030, 0.0270), (0.052, 0.0400), (0.0710, 0.0470)], [(0.0080, 0.0095), (0.030, 0.0200), (0.052, 0.0325), (0.0710, 0.0470)]),
        mouth=[(-0.0160, 0.0004), (-0.004, -0.0010), (0.008, -0.0002), (0.0200, 0.0048)]),
    # wide awake, blue war paint under the eyes
    "charged": dict(jawline=0.0032, detail=0.07,
        jaw=[(1.570, 0.58), (1.585, 0.69), (1.605, 0.80), (1.625, 0.87), (1.650, 0.93), (1.680, 0.97), (1.710, 0.97), (1.76, 0.97)], nose=0.86,
        eye=dict(top=[(0.0130, -0.0040), (0.0205, 0.0046), (0.034, 0.0086), (0.047, 0.0086), (0.0580, 0.0052)], low=[(0.0130, -0.0040), (0.0205, -0.0086), (0.034, -0.0102), (0.047, -0.0070), (0.0580, 0.0052)],
                 lash=[(0.0100, -0.0055), (0.0195, 0.0090), (0.034, 0.0142), (0.049, 0.0148), (0.0670, 0.0150)], iris=(0.0352, 0.0012, 0.0106)),
        brow=([(0.0085, 0.0200), (0.031, 0.0310), (0.052, 0.0410), (0.0690, 0.0400)], [(0.0085, 0.0125), (0.031, 0.0235), (0.052, 0.0345), (0.0690, 0.0400)]),
        mouth=[(-0.0155, 0.0), (0, -0.0010), (0.010, 0.0002), (0.0210, 0.0055)], paint=True, paint_colour=(0.22, 0.55, 0.95)),
}}

JAWLINE = [(0.0, -0.098), (0.45, -0.092), (1.08, -0.066), (1.45, -0.036), (1.75, -0.020)]      # the jaw's edge: angle round the head, height from eye level

OUTLINE = [(-0.100, 0.018), (-0.094, 0.027), (-0.068, 0.0570), (-0.040, 0.0670), (-0.015, 0.0775)]            # his jaw from the front: height, half width

def line(pts, x):
    if x <= pts[0][0]: return pts[0][1]
    for (a, u), (b, v) in zip(pts, pts[1:]):
        if x <= b: return u + (v - u) * (x - a) / (b - a)
    return pts[-1][1]

def tree(*objs):
    vs, fs = [], []
    for o in objs:
        n = len(vs); vs += [o.matrix_world @ v.co for v in o.data.vertices]; fs += [[n + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(vs, fs)

TH = np.linspace(-math.pi, math.pi, NT, endpoint=False); ZS = np.linspace(Z0, Z1, NZ)     # angle 0 faces front (-Y), + is his left
def radius_map(t):
    r = np.full((NZ, NT), np.nan)
    for i, z in enumerate(ZS):
        for j, a in enumerate(TH):
            d = Vector((math.sin(a), -math.cos(a), 0)); c = Vector((0, AXIS, z)); hit = t.ray_cast(c + d * 0.3, -d, 0.3)[0]
            if hit: r[i, j] = (hit - c).length
    return r

def blur(r, mm):
    """Gaussian on the head's surface, about `mm` millimetres wide."""
    dz = (Z1 - Z0) / (NZ - 1) * 1000; dt = 2 * math.pi / NT * 85
    for axis, step in ((0, dz), (1, dt)):
        n = max(1, int(3 * mm / step)); k = np.exp(-0.5 * (np.arange(-n, n + 1) * step / mm) ** 2); k /= k.sum()
        pad = [(0, 0), (0, 0)]; pad[axis] = (n, n); q = np.pad(r, pad, mode="edge" if axis == 0 else "wrap")
        r = np.apply_along_axis(lambda a: np.convolve(a, k, mode="valid"), axis, q)
    return r

S = lambda t: (lambda c: c * c * (3 - 2 * c))(np.clip(t, 0, 1))

def make(name, F):
    B.JAW = F.get("jaw", JAW); src, arm = B.load_base(); B.sculpt_head(src)
    b = B.Brush([v for v in src.data.vertices if v.co.z > 1.5 and abs(v.co.x) < 0.14])
    b.scale((0, -0.105, 1.650), (0.030, 0.036, 0.026), (F.get("nose", 1.0), 1.0, 1.0))
    if F.get("long"): b.move((0, -0.080, 1.585), (0.06, 0.06, 0.036), (0, 0, -F["long"]))
    B.subdivide(src); B.close_mouth(src); balls = B.build_eyes(arm)

    with bpy.data.libraries.load(os.path.join(HERE, "source", f"{FIGHTER}_fighter_v2.blend")) as (lib, dst): dst.objects = [n for n in lib.objects if n.startswith(P_ + "") and n != P_ + "ReviewCam" or n == "Armature"]
    mine = {o.name.split(".")[0]: o for o in dst.objects}
    for o in dst.objects: bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.update(); rig = mine["Armature"]; old = mine[P_ + "Head"]; face = mine[P_ + "Face"]; old_t = tree(old)
    mat = {m.name.split(".")[0]: m for m in face.data.materials if m}
    ps = [face.matrix_world @ face.data.vertices[i].co for p in face.data.polygons if face.data.materials[p.material_index].name.startswith(IRIS) for i in p.vertices]
    eye_z = (min(p.z for p in ps) + max(p.z for p in ps)) / 2

    # fit: same eye height, forehead flush with the old one
    t = tree(src, balls); front = lambda t, x, z: t.ray_cast(Vector((x, -0.3, z)), Vector((0, 1, 0)))[0].y
    dz = eye_z - B.EYE.z * SCALE; dy = sum(front(old_t, x, eye_z + 0.042) - front(t, x / SCALE, (eye_z + 0.042 - dz) / SCALE) * SCALE for x in (0.0, 0.015, 0.03)) / 3
    for o in (src, balls):
        for v in o.data.vertices: q = v.co * SCALE + Vector((0, dy, dz)); h = q.z - eye_z; v.co = Vector((q.x * WIDE, q.y, eye_z + (h if h > 0 else h * SHORT)))
    r = radius_map(tree(src, balls)); assert not np.isnan(r[ZS < eye_z + 0.05]).any(), "hole in the sculpted face"
    ro = radius_map(old_t); ro = np.where(np.isnan(ro), 0.004, ro); r = np.where(np.isnan(r), ro, r)      # his skull is a little taller

    # simplify: broad planes everywhere, the nose and lips a little crisper, sockets and lids melted into one shallow hollow
    A, Zm = np.meshgrid(TH, ZS); X = np.sin(A) * r; H = Zm - eye_z; Xa = np.abs(X); fr = np.abs(A) < 1.2
    mouth_z = (1.623 * SCALE + dz - eye_z) * SHORT; nose_z = (1.6415 * SCALE + dz - eye_z) * SHORT
    fine, mid, wide = blur(r, 1.8), blur(r, 4.0), blur(r, 7.5)
    nose = fr * S((0.019 - Xa) / 0.008) * S((H + 0.058) / 0.006) * S((0.004 - H) / 0.018); lips = fr * S((0.026 - Xa) / 0.008) * S((0.013 - np.abs(H - mouth_z)) / 0.005)
    chin = S((-0.080 - H) / 0.012)
    eye = fr * S(1.5 - np.sqrt(((Xa - 0.034) / 0.026) ** 2 + (H / 0.017) ** 2))
    m = mid * (1 - eye) + wide * eye; k = np.maximum(np.maximum(nose, lips * 0.8), chin * 0.7); m = m * (1 - k) + fine * k
    m -= 0.0022 * eye                                                                      # keeps the socket readable under the graphic eye
    m += F.get("ridge", 0.0016) * fr * S(1 - np.abs(H - 0.0185) / 0.012) * S((0.058 - Xa) / 0.02)      # brow ridge
    m += 0.0024 * fr * S(1 - np.sqrt(((Xa - 0.052) / 0.020) ** 2 + ((H + 0.024) / 0.012) ** 2))        # cheekbone plane
    # under the hair and behind the cheeks: his old skull, so hair cap, locks and ears still fit
    aa = np.abs(A); up = S((H - 0.030) / 0.025); back = S((aa - 0.80) / 0.75) * S((H + 0.098) / 0.040); w = np.maximum(up, back)
    m = m * (1 - w) + (ro - 0.0008) * w
    side = S((aa - 0.62) / 0.3) * S((H + 0.115) / 0.02) * (1 - up); m = m * (1 - side) + blur(m, 12.0) * side

    # a defined jaw: fuller along the edge, most at the corner below the ear, and tucked in underneath
    J = F.get("jawline", 0.0)
    if J:
        edge = np.interp(aa, [a for a, _ in JAWLINE], [h for _, h in JAWLINE]); along = S((aa - 0.30) / 0.45) * S((1.75 - aa) / 0.35)
        m += J * (0.35 + 0.65 * np.exp(-((aa - 1.08) / 0.26) ** 2)) * along * np.exp(-((H - edge - 0.006) / 0.0095) ** 2)
        under = along * S((edge - H) / 0.010); m = m * (1 - under) + np.maximum(m - 0.022, np.minimum(m, 0.050)) * under

    # the jaw's outline from the front, in straight runs: cheek, corner, chin
    wide_k = np.ones((NZ, NT))
    if J:
        h = ZS - eye_z; on = (H > edge - 0.002) & fr; now = np.where(on, np.abs(np.sin(A)) * m, 0).max(1); want = np.interp(h, [a for a, _ in OUTLINE], [w_ for _, w_ in OUTLINE])
        t_ = S((-0.012 - h) / 0.018); k_ = np.where((h > OUTLINE[0][0]) & (now > 0.01), 1 + (np.clip(want / np.maximum(now, 0.01), 0.75, 1.3) - 1) * t_, 1.0)
        k_ = np.convolve(np.pad(k_, 2, mode="edge"), [0.1, 0.2, 0.4, 0.2, 0.1], mode="valid"); wide_k = 1 + (k_[:, None] - 1) * (1 - under)      # the neck keeps its width
        print("jaw outline mm", [(round(a * 1000), round(b_ * 1000), round(c * 1000)) for a, b_, c in list(zip(h, now, now * k_))[::4] if -0.105 < a < 0])

    if FIGHTER != "fire":                                                                  # Fire's scarf hides the base; everyone else shows a neck, so tuck it into the body's
        base = -0.122 + 0.050 * S((aa - 0.85) / 0.55)                                      # under the chin in front, up at the ear lobes behind it
        m = np.minimum(m, 0.034 + 0.12 * S((H - base) / 0.034))

    # mesh, thinned to the game's level of detail
    bm = bmesh.new(); g = [[bm.verts.new((math.sin(a) * m[i, j] * wide_k[i, j], AXIS - math.cos(a) * m[i, j], z)) for j, a in enumerate(TH)] for i, z in enumerate(ZS)]
    for i in range(NZ - 1):
        for j in range(NT): bm.faces.new((g[i][j], g[i][(j + 1) % NT], g[i + 1][(j + 1) % NT], g[i + 1][j]))
    bm.faces.new(g[-1]); bm.normal_update()
    skin = mine[P_ + "Body"].data.materials[0]; head = B.new_object(bm, P_ + "HeadNew", [skin], rig); B.lighten(head, F.get("detail", 0.055)); st = tree(head)
    head.data.materials.append(mat[SKIN])                                      # same colour, no ink outline: it would scribble over the nose
    for p in head.data.polygons: p.material_index = int(abs(math.atan2(p.center.x, AXIS - p.center.y)) < 1.0 and p.center.z > eye_z - 0.088)

    if F.get("under"):                                                                     # the underside of the jaw and the throat below it sit in shadow, or the jaw melts into the neck
        if "face_shade" not in mat: mat["face_shade"] = B.material("face_shade", SHADE, 0.9)
        neck = mine[P_ + "Body"]; jaw_z = lambda a: eye_z + float(np.interp(a, [q[0] for q in JAWLINE], [q[1] for q in JAWLINE]))
        for o in (head, neck):
            o.data.materials.append(mat["face_shade"]); k = len(o.data.materials) - 1
            for p in o.data.polygons:
                c = o.matrix_world @ p.center; a = abs(math.atan2(c.x, AXIS - c.y))
                if o is neck and abs(c.x) < 0.075 and c.z > eye_z - 0.135 or o is head and a < 1.9 and c.z < jaw_z(a) - 0.002: p.material_index = k

        # the cheeks are lit as one smooth surface: in two-tone light every small bump would otherwise break the shadow into smudges
        me = head.data; me.update(); lit = [n.vector.copy() for n in me.corner_normals]
        for l in me.loops:
            c = me.vertices[l.vertex_index].co; h = c.z - eye_z; a = abs(math.atan2(c.x, AXIS - c.y))
            w = smooth((a - 0.24) / 0.20) * smooth((1.9 - a) / 0.3) * smooth((0.012 - h) / 0.014) * smooth((h - (jaw_z(a) - eye_z) + 0.004) / 0.004)
            if w > 0:
                n = Vector((c.x / 0.075 ** 2, (c.y - AXIS) / 0.100 ** 2, 0)).normalized(); n.z = -0.30 * smooth((-0.015 - h) / 0.07); lit[l.index] = lit[l.index].lerp(n.normalized(), w).normalized()
        me.normals_split_custom_set(lit)

    bm = bmesh.new(); names = []
    def band(mname, top, low, x0, x1, lift, sides=(1, -1), n=16, base=0.0, colour=None):
        if mname not in mat: mat[mname] = B.material(mname, colour, 0.9)
        if mname not in names: names.append(mname)
        for s in sides:
            cols = []
            for i in range(n + 1):
                x = x0 + (x1 - x0) * i / n; hi, lo = top(x), low(x); hi = max(hi, lo + 1e-5); col = []
                for u in (0, 0.34, 0.67, 1):
                    q = Vector((x * s, -0.3, eye_z + base + lo + (hi - lo) * u)); hit = st.ray_cast(q, Vector((0, 1, 0)))[0]; col.append(bm.verts.new(hit - Vector((0, lift, 0))))
                cols.append(col)
            for a, c in zip(cols, cols[1:]):
                for i in range(3):
                    f = bm.faces.new((a[i], c[i], c[i + 1], a[i + 1])); f.material_index = names.index(mname); f.normal_update()
                    if f.normal.y > 0: f.normal_flip()
    P = lambda pts: (lambda x: line(pts, x))
    E = F.get("eye", EYE); top, low = P(E["top"]), P(E["low"]); x0, x1 = E["top"][0][0], E["top"][-1][0]
    band("face_eye", top, low, x0, x1, 0.0010)
    def disc(mname, cx, cz, rx, rz, lift, clip=True):
        up = lambda x: cz + rz * math.sqrt(max(0, 1 - ((x - cx) / rx) ** 2)); dn = lambda x: 2 * cz - up(x)
        band(mname, (lambda x: min(up(x), top(x))) if clip else up, (lambda x: max(dn(x), low(x))) if clip else dn, cx - rx, cx + rx, lift)
    cx, cz, rad = E["iris"]; disc(IRIS, cx, cz, rad, rad, 0.0017); disc("face_pupil", cx, cz, rad * E.get("slit", 0.46), rad * (0.80 if "slit" in E else 0.56), 0.0024)
    disc("face_glint", cx - rad * 0.38, cz + rad * 0.36, rad * 0.24, rad * 0.24, 0.0031)
    lash = P(E["lash"]); a, c = E["lash"][0][0], E["lash"][-1][0]; band(LIDS, lash, lambda x: min(top(x), lash(x)) if x <= x1 else lash(x) - (lash(x1) - top(x1)) * (1 - (x - x1) / (c - x1)), a, c, 0.0033, n=22)
    band(LIDS, low, lambda x: low(x) - 0.0016 * smooth((x - 0.026) / 0.018), 0.026, x1, 0.0028)
    if "brow_r" in F:
        for s, (t_, l_) in ((1, F["brow"]), (-1, F["brow_r"])): band(BROWS, P(t_), P(l_), t_[0][0], t_[-1][0], 0.0030, (s,))
    else: t_, l_ = F["brow"]; band(BROWS, P(t_), P(l_), t_[0][0], t_[-1][0], 0.0030)
    M = F["mouth"]; mx0, mx1 = M[0][0], M[-1][0]; taper = lambda x: 0.0014 * math.sin(math.pi * (0.06 + 0.88 * (x - mx0) / (mx1 - mx0))) ** 0.6
    shade = SHADE                                                            # his skin in shadow, as a drawn shape
    band("face_shade", lambda x: nose_z + 0.0006, lambda x: nose_z - 0.0042 + 0.42 * abs(x), -0.0098, 0.0098, 0.0010, (1,), n=12, colour=shade)
    lz = min(z for _, z in F.get("grin", M)[1:-1]) + mouth_z; band("face_shade", lambda x: lz - 0.0072, lambda x: lz - 0.0100 + 0.30 * abs(x), -0.0090, 0.0090, 0.0010, (1,), n=12, colour=shade) if not F.get("goatee") else None
    if "grin" in F: band("face_eye", P(M), P(F["grin"]), mx0, mx1, 0.0012, (1,), base=mouth_z); band("face_mouth", lambda x: line(F["grin"], x) + 0.0004, lambda x: line(F["grin"], x) - taper(x) * 1.4, mx0, mx1, 0.0016, (1,), base=mouth_z)
    band("face_mouth", lambda x: line(M, x) + taper(x), lambda x: line(M, x) - taper(x), mx0, mx1, 0.0018, (1,), base=mouth_z)
    if F.get("goatee"):
        band(BROWS, lambda x: -0.0150 + 0.0030 * abs(x) / 0.014, lambda x: -0.0330 + 0.55 * abs(x), -0.0140, 0.0140, 0.0030, (1,), base=mouth_z)
    if F.get("scar"):
        for z0, z1, xa in ((0.0480, 0.0315, 0.0400), (-0.0125, -0.0400, 0.0440)):          # a cut through the left brow and down the cheek
            h = 0.0027; band("face_scar", lambda x: z0 - abs(x - xa) / h * 0.004, lambda x: z1 + abs(x - xa) / h * 0.004, xa - h, xa + h, 0.0012, (1,), n=4, colour=(0.42, 0.10, 0.085))
    if F.get("flame"):
        flame = [(-0.0085, 0.0420), (-0.0060, 0.0490), (-0.0040, 0.0455), (0.0, 0.0640), (0.0040, 0.0455), (0.0060, 0.0490), (0.0085, 0.0420)]
        band("face_mark", P(flame), lambda x: 0.0330 + 0.0090 * (abs(x) / 0.0085) ** 2, -0.0085, 0.0085, 0.0012, (1,), n=24, colour=(0.95, 0.36, 0.06))
    if F.get("paint"):
        for xa, za, xb, zb, h in ((0.0300, -0.0170, 0.0680, -0.0095, 0.0034), (0.0360, -0.0290, 0.0660, -0.0220, 0.0028)):
            mid_ = lambda x: za + (zb - za) * (x - xa) / (xb - xa); half = lambda x: h * (x - xa) / (xb - xa)
            band("face_paint", lambda x: mid_(x) + half(x), lambda x: mid_(x) - half(x), xa, xb, 0.0012, colour=F.get("paint_colour", (0.55, 0.035, 0.03)))
    def stroke(mname, path, half, cast, lift, colour, n=18):
        """A tapered drawn line. cast(u, v) -> (point on the surface, outward normal)."""
        if mname not in mat: mat[mname] = B.material(mname, colour, 0.9)
        if mname not in names: names.append(mname)
        P2 = [Vector(q) for q in path]; rows = []
        def at(t):                                                                         # Catmull-Rom through the points
            q = t * (len(P2) - 1); i = min(int(q), len(P2) - 2); f = q - i; a, b_, c, d = P2[max(i - 1, 0)], P2[i], P2[i + 1], P2[min(i + 2, len(P2) - 1)]
            return 0.5 * (2 * b_ + (c - a) * f + (2 * a - 5 * b_ + 4 * c - d) * f * f + (3 * b_ - a - 3 * c + d) * f ** 3)
        for k in range(n + 1):
            t = k / n; c = at(t); d = (at(min(t + 0.03, 1)) - at(max(t - 0.03, 0))).normalized(); w = half * max(0.02, math.sin(math.pi * t)) ** 0.7; row = []
            for u in (-1, 0, 1): q = c + Vector((-d.y, d.x)) * w * u; hit, nor = cast(q.x, q.y); row.append((bm.verts.new(hit + nor * lift), nor))
            rows.append(row)
        for a, b_ in zip(rows, rows[1:]):
            for i in range(2):
                f = bm.faces.new((a[i][0], a[i + 1][0], b_[i + 1][0], b_[i][0])); f.material_index = names.index(mname); f.normal_update()
                if f.normal.dot(a[i][1]) < 0: f.normal_flip()
    if J:
        for s in (1, -1):
            ear = tree(mine[P_ + "Ear_L" if s > 0 else P_ + "Ear_R"]); out = Vector((s, 0, 0))
            on_ear = lambda y, z: (ear.ray_cast(Vector((0.2 * s, y, z)), -out)[0] or ear.find_nearest(Vector((0.1 * s, y, z)))[0], out)
            stroke("face_shade", [(0.0305, 1.7055), (0.0330, 1.7150), (0.0420, 1.7195), (0.0500, 1.7130), (0.0495, 1.7000), (0.0440, 1.6885)], 0.0017, on_ear, 0.0009, shade)      # the rim's inner fold
            stroke("face_shade", [(0.0330, 1.7050), (0.0405, 1.7050), (0.0420, 1.6960), (0.0370, 1.6860), (0.0330, 1.6830)], 0.0036, on_ear, 0.0009, shade)                         # the hollow
            def on_jaw(a, h, s=s):
                d = Vector((math.sin(a) * s, -math.cos(a), 0)); hit = st.ray_cast(Vector((0, AXIS, eye_z + h)) + d * 0.3, -d)[0]; return hit, d
            stroke("face_shade", [(a_, h_ + o_) for a_, h_, o_ in ((1.42, -0.0375, 0.004), (1.22, -0.0560, 0.003), (1.05, -0.0675, 0.0025), (0.80, -0.0785, 0.002), (0.52, -0.0900, 0.0015))], 0.0024, on_jaw, 0.0008, shade)
    feats = B.new_object(bm, P_ + "FaceNew", [mat[n] for n in names], rig)
    for o in (head, feats): B.rigid(o, "Head")

    keep = [head, feats, rig] + [o for q, o in mine.items() if q not in ("Armature", P_ + "Head", P_ + "Face")]
    for o in list(bpy.data.objects):
        if o not in keep: bpy.data.objects.remove(o)
    rig.name = "Armature"; head.name = P_ + "Head"; feats.name = P_ + "Face"
    for o in bpy.context.scene.objects: o.select_set(o in keep)
    bpy.context.view_layer.objects.active = rig; path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_animations=False)
    print("BUILT", path, os.path.getsize(path) // 1024, "KB, head tris", sum(len(p.vertices) - 2 for p in head.data.polygons), "face tris", sum(len(p.vertices) - 2 for p in feats.data.polygons))

def save(path):
    """Writes the head and face just built into a copy of his source file, in place of the old ones."""
    tmp = os.path.join(OUT, "head.blend"); new = [bpy.data.objects[n] for n in (P_ + "Head", P_ + "Face")]
    for o in new: o.parent = None; o.modifiers.clear()
    bpy.data.libraries.write(tmp, set(new)); bpy.ops.wm.open_mainfile(filepath=os.path.join(HERE, "source", f"{FIGHTER}_fighter_v2.blend"))
    O = bpy.data.objects; rig = O["Armature"]; home = O[P_ + "Head"].users_collection[0]; known = {m.name for m in bpy.data.materials}
    for n in (P_ + "Head", P_ + "Face"): bpy.data.objects.remove(O[n])
    with bpy.data.libraries.load(tmp) as (lib, dst): dst.objects = [P_ + "Head", P_ + "Face"]
    for o in dst.objects:
        home.objects.link(o); o.parent = rig; o.modifiers.new("Armature", "ARMATURE").object = rig
        for slot in o.material_slots:                                                      # his own materials, so palettes and the rival recolour them
            base = slot.material.name.split(".")[0]
            if base in known: slot.material = bpy.data.materials[base]
    assert [o.name for o in dst.objects] == [P_ + "Head", P_ + "Face"], [o.name for o in dst.objects]
    bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(path)); os.remove(tmp); print("SAVED", path)

for n in PICK or FACES[FIGHTER]: make(n, FACES[FIGHTER][n])
if SAVE: assert len(PICK) == 1; save(SAVE[0])
