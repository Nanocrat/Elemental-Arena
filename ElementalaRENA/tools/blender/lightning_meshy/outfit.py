"""Bare right arm with its tattoos, dark sleeveless tunic, the purple mantle over the left shoulder, robe skirts, front strip, windblown
back panel and monk's trousers."""
from mathutils.bvhtree import BVHTree
BODY_ = Surf(rows((1.06, 0, .000, .135, .116, .106, 2.4), (1.17, 0, .000, .132, .114, .106, 2.3), (1.245, 0, .000, .135, .118, .106, 2.3), (1.33, 0, .000, .140, .118, .108, 2.3), (1.43, 0, .004, .150, .114, .110, 2.4),
                  (1.50, 0, .010, .144, .096, .106, 2.4), (1.555, 0, .022, .108, .074, .088, 2.2), (1.60, 0, .030, .070, .058, .068, 2.0)))
TUNIC = Surf(rows((1.235, 0, -.008, .160, .138, .124, 2.5), (1.262, 0, -.006, .163, .140, .126, 2.5), (1.32, 0, -.002, .160, .134, .126, 2.5), (1.43, 0, .002, .163, .124, .126, 2.6), (1.50, 0, .006, .169, .106, .122, 2.7),
                  (1.545, 0, .012, .168, .096, .112, 2.5), (1.575, 0, .020, .148, .088, .102, 2.2), (1.600, 0, .026, .116, .084, .094, 2.1), (1.625, 0, .028, .094, .080, .090, 2.0)))
HIP = Surf(rows((.36, 0, .030, .400, .184, .240, 2.2), (.47, 0, .022, .386, .184, .220, 2.2), (.60, 0, .016, .360, .180, .196, 2.2), (.72, 0, .010, .322, .174, .172, 2.2), (.86, 0, .004, .275, .165, .150, 2.2),
                (.98, 0, .004, .228, .152, .138, 2.3), (1.08, 0, .002, .190, .140, .128, 2.3), (1.17, 0, .000, .156, .128, .118, 2.3), (1.25, 0, .000, .138, .120, .110, 2.3)))
AZ10 = [36 * i for i in range(10)]
def arm_surfs(s):
    U, L, lu, ll, k = arm_frames(s)
    up = Surf(rows((0, .004 * k, 0, .042, .044, .044, 2.3), (lu * .20, -.002 * k, 0, .040, .046, .046, 2.3), (lu * .42, -.008 * k, -.002, .046, .055, .054, 2.3), (lu * .62, -.012 * k, -.002, .046, .054, .054, 2.3), (lu * .82, -.014 * k, -.001, .057, .066, .064, 2.3),
                    (lu - .002, -.018 * k, -.001, .066, .073, .071, 2.3), (lu + .045, -.026 * k, .000, .063, .068, .066, 2.3), (lu + .078, -.034 * k, .002, .046, .048, .048, 2.3)), U)
    lo = Surf(rows((ll * .02, 0, 0, .026, .024, .024, 2.3), (ll * .22, 0, 0, .030, .029, .029, 2.3), (ll * .45, .001 * k, 0, .037, .037, .037, 2.3), (ll * .72, .002 * k, 0, .043, .044, .044, 2.3), (ll * .90, .002 * k, 0, .042, .044, .044, 2.3), (ll, .004 * k, 0, .042, .044, .044, 2.3)), L)
    return up, lo, lu, ll, k
def shoulder(surf, lu, s, off=0.0, az=AZ10, turns=(88, 66, 44, 22)):
    """Rings that roll the top of an upper arm over the armpit into the side of the chest, outermost (inside the body) first."""
    k = 1 if s == "l" else -1; base = [surf.at(a, lu - .030, off) for a in az]; pv = V((.150 * k, 0, min(p.z for p in base) - .004 + off)); out = []
    for t in turns:
        c = 1 - .10 * t / 90; q = Quaternion(Y, -math.radians(t) * k); R = [pv + q @ (p - pv) for p in base]; m = sum(R, Vector()) / len(R); out.append([m + (p - m) * c for p in R])
    return out
def build_body_():
    out = []
    bm = bmesh.new(); sculpt_arm(bm, "r"); sculpt_arm(bm, "l", first=14)          # the sleeve hides the rest of his left arm
    out.append(new_obj("LF_Arms", bm, ["Skin"], "Body", 34))
    hands = build_hands(); hands.data.materials.append(mat("Skin")); W = json.loads(hands["weights"])          # fingerless gloves: bare from the middle joint on
    bare = [all(sum(x for b, x in W[v].items() if b[-4:-2] in ("02", "03")) > .45 for v in p.vertices) for p in hands.data.polygons]
    for p, b in zip(hands.data.polygons, bare): p.material_index = int(b)
    return out + [hands]
TATTOO = {"up": [([(-116, .232), (-92, .205), (-112, .178), (-74, .150), (-98, .118), (-66, .086)], .0080, .0040), ([(-74, .150), (-48, .172), (-54, .200), (-34, .224)], .0066, .0016), ([(-98, .118), (-128, .100), (-122, .070), (-146, .044)], .0066, .0016),
                 ([(-20, .206), (-38, .178), (-14, .146), (-34, .112), (-16, .080)], .0062, .0024), ([(-150, .210), (-166, .180), (-146, .150), (-168, .116)], .0060, .0020)],
          "lo": [([(-64, .238), (-92, .222)], .0040, .0030)]}
def build_tattoos():
    up, lo, lu, ll, _ = arm_surfs("r"); bm = bmesh.new(); arms = bpy.data.objects["LF_Arms"]
    for pts, w0, w1 in TATTOO["up"]:
        k = math.radians(1) * .050; P = [Vector((a * k, h)) for a, h in pts]; A, B = [], []; n = len(P)
        for i, p in enumerate(P):
            d1, d2 = (p - P[i - 1]).normalized() if i else None, (P[i + 1] - p).normalized() if i < n - 1 else None; d = ((d1 or d2) + (d2 or d1)).normalized(); m = Vector((-d.y, d.x)); w = lerp(w0, w1, i / (n - 1)) / max(.55, abs(m.dot(Vector((-(d1 or d2).y, (d1 or d2).x))))); A.append(p + m * w); B.append(p - m * w)
        ax = up.M.to_3x3() @ Z; decal(bm, [arms], lambda p: (lambda a_, h_, _: (a_ * k, h_))(*up.uv(p)), lambda p: (lambda d: (d - ax * d.dot(ax)).normalized())(p - up.M.translation), A + B[::-1], .0008, .0030)
    return [new_obj("LF_Tattoos", bm, ["face_tattoo"], "Body", 60)]

# ------------------------------------------------ tunic and mantle
# the outer garment is a vest with one huge armhole on his right: a strap over the shoulder, a strip under the arm, open between them
def armhole(off=.010):
    f = seen(TUNIC, off, 1, FU, (436, 878), (470, 962), (522, 1032), (570, 1085), (600, 1114), (580, 1165), (534, 1235), (474, 1290)) + seen(TUNIC, off, 3, RU, (560, 1308), (490, 1326)); return f + [(-104, 1.292), (-122, 1.318), (-130, 1.372), (-133, 1.440), (-130, 1.505), (-119, 1.548), (-104, 1.562)]
def build_tunic():
    out = []; hem = lambda a: 1.246 + .006 * abs(math.sin(math.radians(a))); f = lambda *p: seen(TUNIC, .010, 1, FU, *p); H = armhole()
    bm = bmesh.new(); o = [(2, 1.262), (8, 1.36), (8, 1.500), (-22, 1.575), (-50, 1.606), (-100, 1.616), (-142, 1.612), (-146, 1.500), (-146, 1.360), (-144, 1.244), (-110, 1.248), (-75, 1.250), (-40, 1.246)]
    panel(bm, TUNIC, o, .008, .013, 0, step=(13, .045), holes=[H], shape=lambda a, h: .010 * smooth((1.31 - h) / .06) + folds(((-20, 1.33, -48, 1.262, .012), (-24, 1.300, -36, 1.250, .008)), 12)(a, h)); out.append(new_obj("LF_Tunic", bm, ["Tunic"], "Clothing", 24))
    # what shows through it: a dark shirt pulled into folds that run from the armpit to the hem and the chest
    fold = folds(((-76, 1.480, -46, 1.400, .024), (-46, 1.402, -70, 1.285, .020), (-46, 1.402, -28, 1.320, .016), (-96, 1.470, -100, 1.285, .014), (-128, 1.450, -118, 1.285, .012)), 17); bm = bmesh.new()
    R = [[BODY_.at(a, z, (-.016 if 1.2 < z < 1.56 else 0) + fold(a if a <= 180 else a - 360, z)) for a in range(0, 360, 12)] for z in (1.10, 1.17, 1.235, 1.262, 1.285, 1.308, 1.330, 1.352, 1.375, 1.400, 1.425, 1.450, 1.480, 1.515, 1.555, 1.600)]; loft(bm, R, cap0=True, cap1=True); out.append(new_obj("LF_Torso", bm, ["Under"], "Clothing", 42))
    bm = bmesh.new(); panel(bm, TUNIC, f((440, 868), (476, 954), (530, 1026), (606, 1106), (640, 1070), (580, 1000), (528, 916), (492, 832)), .017, .010, 0, step=(13, .045), chamfer=.002); out.append(new_obj("LF_NeckBand", bm, ["Trim"], "Clothing", 22))
    bm = bmesh.new(); band(bm, BODY_, AZ16, lambda a: 1.262, lambda a: 1.196, .010, .012); out.append(new_obj("LF_Obi", bm, ["Band"], "Clothing", 30)); return out
MANTLE_FOLDS = ((34, 1.53, 52, 1.27, .011), (60, 1.50, 76, 1.26, .013), (18, 1.45, 24, 1.29, .006), (94, 1.44, 100, 1.26, .010), (128, 1.52, 122, 1.27, .008), (168, 1.50, 158, 1.27, .007), (204, 1.50, 196, 1.27, .007))
def folds(F_, w=11):
    """Ridges running from one (azimuth, height) to another."""
    def s(a, h):
        o = 0
        for a0, h0, a1, h1, d in F_:
            t = (h0 - h) / (h0 - h1)
            if t > 0: o = max(o, d * min(1, t * 1.6) * max(0, 1 - abs(a - lerp(a0, a1, min(t, 1))) / w))
        return o
    return s
SLEEVE_END = {0: (.315, -.108, 1.040), 30: (.372, -.092, 1.082), 60: (.414, -.050, 1.100), 90: (.434, .020, 1.000), 120: (.452, .080, .768), 150: (.394, .088, .678), 180: (.320, .100, .768), 210: (.264, .092, .860), 240: (.232, .058, .944), 270: (.214, .000, .966), 300: (.222, -.060, .976), 330: (.250, -.102, .990)}
# The middle of the sleeve, cut along its folds: point -> (azimuth, height, how far out). They fan out from the corner at the elbow (P); a second corner (Q) laps over the flaring end
SLEEVE_PTS = {"P": (80, 1.296, .018), "a1": (38, 1.264, .013), "a2": (-4, 1.224, .008), "a3": (-42, 1.202, .000), "va1": (46, 1.292, -.004), "va2": (12, 1.262, -.006), "b1": (54, 1.236, .011), "b2": (24, 1.190, .004), "vb1": (44, 1.246, -.005), "vb2": (10, 1.206, -.005),
              "c1": (24, 1.348, .010), "c2": (8, 1.290, .008), "vc1": (50, 1.348, -.005), "vc2": (42, 1.316, -.006), "s1": (74, 1.346, .007), "d1": (122, 1.260, .013), "d2": (164, 1.204, .005), "vd1": (118, 1.234, -.004), "vd2": (150, 1.194, -.005), "e1": (130, 1.320, .008), "e2": (190, 1.336, .003), "ve1": (126, 1.290, -.002), "ve2": (166, 1.262, -.004),
              "l0": (4, 1.168, .003), "l1": (32, 1.172, .009), "l2": (60, 1.178, .015), "Q": (87, 1.168, .021), "l3": (116, 1.156, .012), "l4": (148, 1.146, .003), "t1": (32, 1.152, -.006), "t2": (61, 1.156, -.010), "t3": (88, 1.146, -.010), "t4": (116, 1.138, -.007),
              "g1": (218, 1.300, .004), "g2": (232, 1.220, .003), "g3": (-60, 1.300, .000), "g4": (-64, 1.215, .000), "g5": (204, 1.228, .000), "g6": (200, 1.165, .000), "g7": (-34, 1.158, .000), "g8": (244, 1.160, .000)}
SLEEVE_CREASES = (("P", "a1", "a2", "a3"), ("va1", "va2"), ("P", "b1", "b2"), ("vb1", "vb2"), ("c1", "c2", "a2"), ("vc1", "vc2"), ("s1", "P"), ("P", "d1", "d2"), ("vd1", "vd2"), ("P", "e1", "e2"), ("ve1", "ve2"), ("l0", "l1", "l2", "Q", "l3", "l4"), ("t1", "t2", "t3", "t4"))
def build_mantle():
    f = lambda *p: seen(TUNIC, .018, 1, FU, *p); b = lambda *p: [(a % 360, h) for a, h in seen(TUNIC, .018, 4, BU, *p)]; fo = folds(MANTLE_FOLDS, 13); sh = lambda a, h: fo(a, h) + .011 * smooth((1.345 - h) / .05) - .016 * smooth((1.275 - h) / .03)          # bloused: out over the belt, then tucked under
    front = [(a, min(h, 1.600)) for a, h in f((800, 900), (735, 962), (700, 1000), (690, 1100), (672, 1210), (652, 1320), (640, 1412))]; back = [(238, 1.246), (234, 1.318), (228, 1.372), (225, 1.440), (228, 1.505), (239, 1.552)]
    o = [(48, 1.602)] + front + [(40, 1.246), (90, 1.252), (140, 1.248), (200, 1.246)] + back + [(220, 1.582), (200, 1.602), (160, 1.602), (120, 1.602), (70, 1.602)]; n = len(front)
    bm = bmesh.new(); panel(bm, TUNIC, o, .018, .012, 0, .030, 1, .004, step=(12, .032), trim_edges=range(0, n), shape=sh); out = [new_obj("LF_Mantle", bm, ["Purple", "Trim"], "Clothing", 38)]
    # collar band of the mantle, lying flat round the base of the tall collar at the back and left
    bm = bmesh.new(); panel(bm, TUNIC, [(40, 1.590), (70, 1.594), (110, 1.594), (160, 1.590), (205, 1.588), (240, 1.586), (270, 1.584), (290, 1.586), (288, 1.622), (240, 1.622), (205, 1.622), (160, 1.622), (110, 1.622), (70, 1.622), (44, 1.620)], .021, .010, 0, step=(15, .05), chamfer=.002); out.append(new_obj("LF_MantleBand", bm, ["Deep"], "Clothing", 24))
    # wide sleeve: rings along the arm, then an end cut on a slant that hangs to a point behind the hand
    az = sorted(SLEEVE_END); K = [((.035, .020, 1.526), (1, 0, -.10), .078, .050), ((.090, .018, 1.518), (1, 0, -.12), .088, .056), ((.150, .018, 1.504), (1, 0, -.42), .094, .064), ((.198, .024, 1.478), (.75, 0, -.8), .096, .062), ((.226, .030, 1.410), (.30, 0, -1), .095, .054),
                                  ((.252, .042, 1.296), (.16, 0, -1), .102, .078), ((.280, .046, 1.200), (.16, 0, -1), .114, .106), ((.306, .036, 1.115), (.10, 0, -1), .116, .120)]
    def ring_(c, d, ry, rx, e=0.0):          # az 0 front, 90 outside; rx across, ry front to back
        d = V(d).normalized(); u = (-Y - d * (-Y).dot(d)).normalized(); s = u.cross(d) if u.cross(d).x + u.cross(d).z > 0 else -u.cross(d); r = []
        for a in az: t = math.radians(a); q = (abs(math.sin(t) / (rx + e)) ** 2.3 + abs(math.cos(t) / (ry + e)) ** 2.3) ** (-1 / 2.3); r.append(V(c) + u * (q * math.cos(t)) + s * (q * math.sin(t)))
        return r
    outer = [ring_(*q) for q in K]
    end = [V(SLEEVE_END[a]) for a in az]; trim_ = [e + (p - e).normalized() * min(.034, (p - e).length * .5) for e, p in zip(end, outer[-1])]; c_ = lambda r: sum(r, Vector()) / len(r)
    def shrink(r, e, m=None): m = m or c_(r); return [p + V((m.x - p.x, m.y - p.y, 0)).normalized() * e for p in r]
    im = V((.330, .006, 0)); hang = [p.lerp(e, .5) for p, e in zip(outer[-1], trim_)]
    def finer(r):          # a point between each two, on a smooth curve
        n = len(r); return [q for i in range(n) for q in (r[i], (r[i] + r[(i + 1) % n]) * .5625 - (r[i - 1] + r[(i + 2) % n]) * .0625)]
    rows_ = [finer(r) for r in outer]; AF = [15 * i for i in range(24)]; ZT, ZB, U_ = 1.374, 1.128, .0018
    def on(i, z):          # column i of the plain sleeve at height z
        for a, b in zip(rows_[3:], rows_[4:]):
            if a[i].z >= z >= b[i].z: return a[i].lerp(b[i], (a[i].z - z) / max(a[i].z - b[i].z, 1e-9))
        return min((r[i] for r in rows_), key=lambda p: abs(p.z - z)).copy()
    def cloth(a, z, d=0.0):
        d *= .85
        t = (a % 360) / 15; i = int(t); p = on(i % 24, z).lerp(on((i + 1) % 24, z), t - i); c = sum((on(j, z) for j in range(0, 24, 3)), Vector()) / 8; return p + V((p.x - c.x, p.y - c.y, 0)).normalized() * d
    top, bot = [cloth(a, ZT) for a in AF], [cloth(a, ZB) for a in AF]; cols = [15 * i - 90 for i in range(25)]          # unrolled, with the seam on the inside of the arm
    Q2 = [(a, ZT, 0) for a in cols] + [(a, ZB, 0) for a in cols[::-1]] + [(a, z, 0) for a in (270, -90) for z in ()]; n_ = len(Q2); nm = list(SLEEVE_PTS); Q2 += [SLEEVE_PTS[k] for k in nm]; ed_ = [(i, (i + 1) % n_) for i in range(n_)] + [(n_ + nm.index(x), n_ + nm.index(y)) for c in SLEEVE_CREASES for x, y in zip(c, c[1:])]
    v2, _, f2, ov, *_ = delaunay_2d_cdt([Vector((a * U_, z)) for a, z, _ in Q2], ed_, [], 1, 1e-7); assert len(v2) == len(Q2), "sleeve folds cross each other"; mid = [cloth(*Q2[o[0]]) for o in ov]; upper = [r for r in rows_ if min(p.z for p in r) > ZT + .004]
    low = [finer(r) for r in (hang, trim_, end)]; end = low[2]; inner = [shrink(end, .008, im), shrink(low[1], .013, im), shrink(low[0], .015, im), shrink(bot, .026), shrink([cloth(a, 1.22) for a in AF], .034), shrink([cloth(a, 1.33) for a in AF], .034)]
    bm = bmesh.new(); loft(bm, upper + [top], cap0=True); mv = [bm.verts.new(p) for p in mid]; c_mid = V((.27, .044, 0))
    for f in f2: q = turn_out(mid, [tuple(f)], V(((sum(mid[i].x for i in f) / 3) - c_mid.x, (sum(mid[i].y for i in f) / 3) - c_mid.y, 0)))[0]; bm.faces.new([mv[i] for i in q])
    _, fs = loft(bm, [bot] + low + inner, cap1=True); m = len(AF)
    for i, f_ in enumerate(fs[:-1]): row_ = i // m; f_.material_index = 1 if row_ in (2, 3) else 2 if row_ > 3 else 0
    fs[-1].material_index = 2; out.append(new_obj("LF_MantleSleeve", bm, ["Purple", "Trim", "Deep"], "Clothing", 34)); return out
def build_mantle_marks():
    """The gold bolts of the concept sheet, laid on the finished mantle."""
    m, s = bpy.data.objects["LF_Mantle"], bpy.data.objects["LF_MantleSleeve"]; bm = bmesh.new(); f = screen(1, (180, 80, 4))
    decal(bm, [m, s], *f, [(950, 890), (842, 1008), (874, 1026), (776, 1118), (816, 1128), (750, 1278), (888, 1098), (848, 1084), (944, 986), (902, 970)], .0020, .0045)
    decal(bm, [s], *screen(1, (130, 410, 3.5)), [(1300, 150), (1200, 178), (1130, 268), (1206, 212), (1262, 200)], .0020, .0045)
    return [new_obj("LF_MantleMarks", bm, ["Gold"], "Clothing", 40)]

# ------------------------------------------------ skirts, front strip, back panel
def skirt_piece(name, o, off, mats, trim=0, edges=None, t=.010, step=(16, .07), shape=None):
    bm = bmesh.new(); panel(bm, HIP, o, off, t, 0, trim, 1, .0065, step=step, trim_edges=edges, chamfer=0 if trim else .0015, shape=shape); return new_obj(name, bm, mats, "Clothing", 26)
def build_skirts():
    f = lambda off, *p: seen(HIP, off, 1, FL, *p); l = lambda off, *p: seen(HIP, off, 2, LL, *p); r = lambda off, *p: seen(HIP, off, 3, RL, *p); b = lambda off, *p: [(a % 360, h) for a, h in seen(HIP, off, 4, None, *p)]; out = []
    A = f(.010, (905, 345), (990, 520), (1080, 690), (1156, 850)); B = l(.010, (1140, 805), (1300, 832), (1420, 862)); C = b(.010, (180, 648), (257, 676), (300, 658))
    out.append(skirt_piece("LF_SkirtLow_L", [(A[0][0], 1.16)] + A + B + C + [(C[-1][0] + 2, .90), (C[-1][0], 1.16)], .010, ["Trouser", "Gold"], .030, range(0, 10), shape=folds(((70, 1.08, 74, .62, .010), (118, 1.08, 124, .60, .012), (160, 1.08, 160, .55, .008)))))
    A = f(.010, (612, 345), (530, 520), (462, 700), (400, 850)); B = r(.010, (585, 838), (470, 848)); e = B[-1][0]
    out.append(skirt_piece("LF_SkirtLow_R", [(A[0][0], 1.16)] + A + B + [(e - 5, B[-1][1] - .01), (e - 5, 1.16)], .010, ["Trouser", "Gold"], .030, range(0, 7), shape=folds(((-72, 1.08, -76, .62, .010),))))
    A = f(.026, (850, 205), (900, 310), (980, 410), (1062, 465)); C = b(.026, (180, 486), (266, 493))
    out.append(skirt_piece("LF_SkirtTop_L", [(A[0][0], 1.175)] + A + [(96, .988), (140, .972)] + C[1:] + [(C[-1][0], 1.175)], .026, ["Trouser", "Trim"], .028, range(0, 7)))
    A = f(.026, (690, 205), (640, 310), (555, 405), (460, 462)); out.append(skirt_piece("LF_SkirtTop_R", [(A[0][0], 1.175)] + A + [(-84, .985), (-98, .982), (-100, 1.175)], .026, ["Trouser", "Trim"], .028, range(0, 6)))
    A = f(.018, (682, 300), (672, 640), (662, 1000), (780, 1222), (893, 1060), (888, 700), (858, 300)); o = [(A[0][0], 1.175)] + A + [(A[-1][0], 1.175)]
    out.append(skirt_piece("LF_FrontPanel", o, .018, ["Purple", "Gold"], .020, range(0, 8), step=(14, .09))); bm = bmesh.new()
    decal(bm, [out[-1]], *screen(1, (130, 410, 3.5)), [(770, 560), (752, 790), (735, 812), (792, 872), (752, 900), (784, 1010), (838, 905), (800, 880), (822, 846), (790, 806), (796, 700)], .0016, .004); out.append(new_obj("LF_PanelMark", bm, ["Trim"], "Clothing", 40)); return out
def build_back_panel():
    B = lambda x, y, d: F(x, y, d, 4); two = lambda a, b: T(v1=a, v4=b)
    O = {"a0": B(268, 402, .138), "a1": B(296, 402, .118), "a2": B(326, 404, .062), "r1": B(350, 446, .054), "r2": B(386, 499, .060), "r3": B(428, 547, .082), "c1": two(FL(33, 790), (472, 594)), "c2": two(FL(38, 1000), (468, 646)), "tip": T(v1=FL(62, 1105), v4=(462, 680), v3=RL(375, 1270)),
         "n1": B(446, 652, .090), "n2": B(430, 629, .104), "h1": B(412, 640, .196), "h2": B(380, 641, .244), "h3": B(349, 643, .292), "l1": B(312, 608, .272), "l2": B(286, 560, .244), "l3": B(270, 505, .204), "l4": B(265, 455, .166)}
    I = {"i_c1": B(458, 600, .118), "i_c2": B(456, 640, .098), "i_n": B(428, 604, .122), "i_h1": B(404, 616, .204), "i_h2": B(374, 616, .246), "i_h3": B(347, 616, .288), "g0": B(300, 470, .168), "g1": B(322, 520, .200), "g2": B(346, 575, .240), "k0": B(330, 470, .120), "k1": B(368, 530, .134), "k2": B(404, 580, .160)}
    cr = [("i_c1", "i_c2"), ("i_c1", "i_n"), ("i_n", "i_h1"), ("i_h1", "i_h2"), ("i_h2", "i_h3"), ("g0", "g1"), ("g1", "g2"), ("k0", "k1"), ("k1", "k2")]
    P = {**O, **I}; N = list(P); ix = {n: i for i, n in enumerate(N)}; Q = [Vector(pix(4, p)) for p in P.values()]; n = len(O)
    v2, _, f2, ov, *_ = delaunay_2d_cdt(Q, [(i, (i + 1) % n) for i in range(n)] + [(ix[a], ix[b]) for a, b in cr], [], 0, 1e-6); back = [o[0] if o else None for o in ov]; assert None not in back, "back panel outline crosses itself"
    fs = [tuple(back[i] for i in f) for f in f2 if inside(sum((v2[i] for i in f), Vector((0, 0))) / len(f), Q[:n])]; P = list(P.values()); fs = [f if (P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]]).dot(V((-.2, 1, .1))) > 0 else f[::-1] for f in fs]
    bm = bmesh.new(); outer, inner = thick(bm, P, fs, .011); tag = {v: m for vs in (outer, inner) for v, m in zip(vs, N)}; hem = {"c1", "c2", "tip", "n1", "n2", "h1", "h2", "h3", "i_c1", "i_c2", "i_n", "i_h1", "i_h2", "i_h3"}; low = set(inner)
    for f in bm.faces: f.material_index = 1 if all(tag[v] in hem for v in f.verts) else 2 if all(v in low for v in f.verts) else 0
    return [new_obj("LF_BackPanel", bm, ["Purple", "Trim", "Deep"], "Clothing", 40)]
def build_legs_cloth():
    P = Surf(rows((.975, 0, .006, .188, .110, .114, 2.5), (1.03, 0, .006, .166, .110, .112, 2.5), (1.10, 0, .004, .140, .112, .102, 2.4), (1.17, 0, .004, .128, .112, .098, 2.3)))
    LEG = [(.885, .012, .226, -.092, .108, {}), (.780, .026, .268, -.100, .126, {1: (0, -.006, 0), 3: (0, .006, 0)}), (.660, .040, .328, -.124, .154, {1: (-.010, -.014, 0), 0: (0, .022, 0), 2: (.012, .016, 0), 3: (0, -.004, 0), 5: (0, .012, 0), 7: (0, .008, 0)}),
           (.560, .046, .350, -.122, .172, {1: (-.022, -.012, .030), 0: (0, .026, -.010), 2: (.004, .020, -.024), 3: (.012, .012, .012), 5: (0, .010, 0), 7: (0, .010, .020), 9: (.006, 0, 0)}), (.524, .052, .352, -.104, .174, {4: (0, 0, 0)}), (.476, .050, .368, -.112, .180, {1: (.010, -.022, .018), 0: (-.006, .008, .040), 2: (.020, .006, -.012), 3: (.004, .010, .016), 4: (.006, 0, 0), 6: (0, .004, .014), 7: (0, .006, -.016), 9: (.012, 0, .004)}),
           (.424, .112, .334, -.086, .150, {1: (0, -.004, 0)}), (.390, .184, .308, -.042, .100, {}), (.362, .202, .296, -.032, .086, {})]
    FO = {(.660, 0): (*FL(890, 780), -.104), (.660, 1): (*FL(1026, 780), -.142), (.660, 2): (*FL(1088, 800), -.118), (.660, 3): (*FL(1146, 830), -.070),          # the front folds of the left leg, read off the front view: a ridge runs down to the lip,
          (.560, 0): (*FL(897, 938), -.106), (.560, 1): (*FL(1000, 962), -.146), (.560, 2): (*FL(1078, 1010), -.140), (.560, 3): (*FL(1172, 930), -.066),          # which drops from the inside of the thigh to the knee
          (.524, 0): (*FL(897, 980), -.066), (.524, 1): (*FL(1006, 1012), -.092), (.524, 2): (*FL(1096, 1056), -.122), (.524, 3): (*FL(1178, 1000), -.074),          # and is tucked in underneath
          (.476, 0): (*FL(890, 1072), -.070), (.476, 1): (*FL(1000, 1084), -.096), (.476, 2): (*FL(1110, 1090), -.122), (.476, 3): (*FL(1146, 1062), -.104), (.476, 4): (*FL(1247, 1040), .018)}
    tr = build_trousers(P, ((-.064, .935), (.008, .918), (.078, .948)), LEG, FO, 26); out = [tr]; bm = bmesh.new()
    for leg in range(2):          # gold chevrons at the gathered hem, folded over the very facets of the cloth (ring 5 = widest, ring 6 below it)
        r = lambda ring_, i: tr.data.vertices[67 + leg * 12 * len(LEG) + ring_ * 12 + i].co.copy(); top, mid, a, b = r(5, 3), r(6, 3), r(6, 2), r(6, 4); c = V((top.x * .7, .03, 0))
        P_ = [top, top.lerp(mid, .46), a, a.lerp(mid, .42), b, b.lerp(mid, .42)]; f_ = [(0, 1, 3, 2), (0, 4, 5, 1)]; f_ = [turn_out(P_, [q], V((top.x - c.x, top.y - c.y, 0)))[0] for q in f_]
        n = [((P_[q[1]] - P_[q[0]]).cross(P_[q[2]] - P_[q[0]])).normalized() for q in f_]; N_ = [(n[0] + n[1]).normalized()] * 2 + [n[0]] * 2 + [n[1]] * 2; thick(bm, [p + m * .0035 for p, m in zip(P_, N_)], f_, .008, 0, N_)
    return out + [new_obj("LF_KneeTrim", bm, ["Gold"], "Clothing", 40)]
def build_outfit():
    out = []
    for f in (build_body_, build_tattoos, build_tunic, build_mantle, build_mantle_marks, build_legs_cloth, build_skirts, build_back_panel): out += f()
    return out
