"""Cloth: scarf (two rings), mantle + cape in one welded sheet, sleeves, cropped jacket, skirt panels, pouch, belts."""
from mathutils.bvhtree import BVHTree
HIP = Surf(rows((.68, 0, .012, .315, .180, .150, 2.2), (.78, -.006, .012, .269, .180, .142, 2.3), (.86, -.006, .012, .247, .176, .136, 2.3), (.945, -.003, .010, .222, .167, .128, 2.3),
                (1.05, 0, .006, .186, .164, .122, 2.3), (1.10, 0, .004, .162, .150, .117, 2.3), (1.17, 0, .002, .146, .124, .108, 2.3), (1.25, 0, .002, .138, .118, .102, 2.3)))
def flip(o): return [(-a, h) for a, h in o][::-1]

# ---------------------------------------------------------------- skirt
def build_skirt():
    H = HIP; out = []
    # left: lower panel, then the shorter one over it
    lo = hits(H, .006, (7, 212, 458), (7, 216, 497), (7, 240, 533), (7, 262, 558), (2, 283, 618), (2, 303, 630), (2, 326, 632), (12, 285, 598), (12, 323, 558), (12, 333, 530), (12, 345, 487))
    lo = [(lo[0][0], 1.10)] + lo + [(lo[-1][0] + 1, 1.10)]
    up = hits(H, .018, (7, 203, 428), (7, 199, 440), (7, 240, 480), (7, 270, 499), (2, 300, 548), (2, 319, 549), (12, 330, 500), (12, 343, 480))
    up = [(up[0][0], 1.13)] + up + [(up[-1][0], 1.13)]
    n = len(lo) - 1; m = len(up) - 1
    for name, o, off, e, tr in (("FF_SkirtLower_L", lo, .006, range(0, n), .020), ("FF_SkirtUpper_L", up, .018, range(0, m), .020)):
        bm = bmesh.new(); panel(bm, H, o, off, .009, 0, tr, 1, .004, step=(20, .075), trim_edges=e); out.append(new_obj(name, bm, ["Red", "Gold"], "Clothing", 25))
    # right: longer lower panel; the upper one ends in the gold diamond tab under the buckle
    rlo = hits(H, .006, (6, 428, 430), (6, 428, 445), (6, 423, 520), (6, 372, 548), (6, 320, 577)); rlo = [(rlo[0][0], 1.09)] + rlo[1:-1] + hits(H, .006, (12, 526, 654), (12, 439, 592), (12, 412.5, 535), (12, 406, 488)) + [(-150, 1.10)]
    bm = bmesh.new(); panel(bm, H, rlo, .006, .009, 0, .023, 1, .004, step=(20, .075), trim_edges=range(0, len(rlo) - 2), shape=lambda a, h: .018 * smooth((.90 - h) / .17) * smooth((-a - 60) / 25)); out.append(new_obj("FF_SkirtLower_R", bm, ["Red", "Gold"], "Clothing", 25))
    rup = hits(H, .018, (6, 443, 408), (6, 445, 428), (6, 430, 441), (6, 419, 432), (6, 405, 458), (6, 370, 473)) + [(-88, .930)]
    rup = [(rup[0][0], 1.13)] + rup + hits(H, .018, (12, 462, 523), (12, 440, 502), (12, 428, 484)) + [(-133, 1.13)]
    bm = bmesh.new(); panel(bm, H, rup, .018, .009, 0, .024, 1, .004, step=(20, .075), trim_edges=range(4, len(rup) - 2))
    tab = hits(H, .023, (6, 432, 398), (6, 446, 398), (6, 445, 428), (6, 430, 441), (6, 417, 429), (6, 432, 416)); panel(bm, H, tab, .0235, .010, 1, chamfer=.0015)
    out.append(new_obj("FF_SkirtUpper_R", bm, ["Red", "Gold"], "Clothing", 25))
    # hip pouch: a flat case with a flap
    po = hits(H, .034, (6, 364, 384), (6, 398, 387), (6, 396, 418), (6, 356, 436), (6, 346, 412)); bm = bmesh.new()
    lift = lambda a, h: .012 * max(0, (1.13 - h) / .08)
    panel(bm, H, po, .032, .018, 0, chamfer=.003, shape=lift)
    fl_ = hits(H, .040, (6, 364, 384), (6, 398, 387), (6, 396, 394), (6, 381, 403), (6, 362, 406), (6, 350, 400)); panel(bm, H, fl_, .038, .008, 0, chamfer=.002, shape=lift)
    out.append(new_obj("FF_Pouch", bm, ["Leather"], "Accessories", 25))
    return out

# ---------------------------------------------------------------- belts and buckle
BZ = [0, 22, 45, 68, 90, 112, 135, 158, 180, -158, -135, -112, -90, -68, -45, -22]
def build_belts():
    H = HIP; side = lambda a: smooth(abs(math.sin(math.radians(a)))) if abs(a) < 90 else 1.0; back = lambda a: smooth((abs(a) - 90) / 40); out = []
    bm = bmesh.new(); band(bm, H, BZ, lambda a: 1.216 + .032 * side(a), lambda a: 1.180 + .030 * side(a) - .030 * back(a), .000, .008); out.append(new_obj("FF_BeltTop", bm, ["Leather"], "Accessories", 28))
    bm = bmesh.new(); band(bm, H, BZ, lambda a: 1.203 + .030 * side(a), lambda a: 1.140 + .028 * side(a) + (.006 if a > 0 else 0) - .010 * back(a), .007, .011); out.append(new_obj("FF_BeltMain", bm, ["Leather"], "Accessories", 28))
    # the loose belt slung over the left hip
    top = hits(H, .020, (1, 436, 400), (1, 453, 416), (2, 262, 457), (2, 291, 463)); bot = hits(H, .022, (2, 292, 494), (2, 270, 488), (2, 250, 480), (1, 440, 438))
    o = [(top[0][0], top[0][1])] + top[1:] + [(a % 360, h) for a, h in hits(H, .022, (12, 350, 440), (12, 400, 425), (12, 440, 418), (12, 444, 452), (12, 398, 460), (12, 345, 474))] + bot
    bm = bmesh.new(); panel(bm, H, o, .024, .014, 0, chamfer=.002, shape=lambda a, h: .010 * smooth((a - 30) / 50) * max(0, min(1, (1.16 - h) / .08)))
    out.append(new_obj("FF_BeltSling", bm, ["Leather"], "Accessories", 28))
    # its hanging end behind the right hip, half under the cape
    o = hits(H, .028, (12, 396, 452), (12, 398, 477), (12, 420, 492), (12, 432, 486), (12, 452, 500), (12, 462, 470), (12, 440, 446))
    bm = bmesh.new(); panel(bm, H, o, .034, .012, 0, chamfer=.002); out.append(new_obj("FF_BeltEnd", bm, ["Leather"], "Accessories", 28))
    a, h = H.hit(1, 475, 436, .03); p = H.at(a, h, .022); n = (H.at(a, h, .05) - p).normalized(); u = n.cross(Z).normalized(); w = u.cross(n)
    bm = bmesh.new(); rr = [[p + n * d + (u * math.cos(t) + w * math.sin(t)) * r for t in (i * math.pi / 3 for i in range(6))] for d, r in ((-.006, .0095), (.008, .0095), (.0125, .006))]
    loft(bm, rr, cap0=True, cap1=True); out.append(new_obj("FF_BeltStud", bm, ["Gold"], "Accessories", 28))
    # buckle: bevelled six-sided frame, recessed plate, loose strap end and pin
    hexa = [(398, 417), (410, 396), (441, 395), (453, 417), (440, 442), (408, 439)]; dep = [-.140, -.139, -.137, -.140, -.152, -.154]
    P = [F(x, y, d) for (x, y), d in zip(hexa, dep)]; c = sum(P, Vector()) / 6; n = -Y
    q = lambda s, d: [c + (p - c) * s + n * d for p in P]
    bm = bmesh.new(); loft(bm, [q(1.0, -.030), q(1.0, .002), q(.90, .012), q(.68, .012), q(.62, .001)], cap0=True, cap1=True)
    pin = [(419, 409), (426, 402), (441, 406), (440, 416), (436, 430), (424, 426), (418, 420)]; pp = [F(x, y, c.y - .001) for x, y in pin]; pc = sum(pp, Vector()) / 7
    loft(bm, [[p for p in pp], [p + n * .007 for p in pp], [pc + (p - pc) * .82 + n * .010 for p in pp]], cap0=True, cap1=True)
    b = F(417, 417, c.y - .010); loft(bm, [[b + (X * math.cos(t) + Z * math.sin(t)) * r + n * d for t in (i * math.pi / 3 for i in range(6))] for d, r in ((-.008, .006), (.001, .007), (.006, .004))], cap0=True, cap1=True)
    out.append(new_obj("FF_Buckle", bm, ["Gold"], "Accessories", 28))
    return out

# ---------------------------------------------------------------- cropped jacket with its front trim, placket under it
def build_jacket():
    J = TORSO
    o = [J.hit(1, 409, 268, .018), J.hit(1, 411, 330, .018), J.hit(1, 414, 355, .018), J.hit(1, 395, 357, .018), J.hit(1, 377, 359, .016), (-88, 1.300), (-125, 1.300), (-125, 1.49), (-60, 1.505)]
    bm = bmesh.new(); panel(bm, J, o, .021, .012, 0, .024, 1, .005, step=(18, .055), trim_edges=[0, 1, 2, 3, 4, 5],
                            shape=lambda a, h: .006 * math.sin((h - 1.30) * 30 + a * .05) * smooth((-a - 25) / 25))
    a = new_obj("FF_Jacket", bm, ["DarkRed", "Gold"], "Clothing", 25)
    bm = bmesh.new(); p = hits(J, .006, (1, 396, 350), (1, 406, 350), (1, 407, 390), (1, 398, 390)); panel(bm, J, p, .005, .007, 0, chamfer=.0012)
    return [a, new_obj("FF_Placket", bm, ["Gold"], "Clothing", 25)]

# ---------------------------------------------------------------- sleeves
def build_sleeves():
    out = []
    for s in "lr":
        U, L, lu, ll, k = arm_frames(s); bm = bmesh.new(); n = 12
        def rg(h, cx, cy, rx, ry, tilt=0.0, corner=0.0):
            r = []
            for i in range(n):
                a = 2 * math.pi * i / n; sn, c = math.sin(a), math.cos(a); q = (abs(sn / rx) ** 2.2 + abs(c / ry) ** 2.2) ** (-1 / 2.2)
                r.append(U @ Vector((cx * k + q * sn, cy - q * c, h + tilt * sn * k + corner * c)))
            return r
        R = [rg(lu + .046, -.026, -.004, .012, .014), rg(lu + .038, -.024, -.006, .032, .034), rg(lu + .018, -.026, -.006, .042, .044), rg(lu - .012, -.023, -.006, .043, .045), rg(lu * .80, -.020, -.008, .042, .045), rg(lu * .62, -.021, -.010, .046, .048),
             rg(.112, -.022, -.014, .062, .056, .018, -.004), rg(.110, -.018, -.014, .055, .049, .018, -.004), rg(.150, -.016, -.010, .040, .042)]
        loft(bm, R, cap0=True, cap1=True)
        # trimmed cuff lap at the front inside, lower than the rest of the hem
        S_ = Surf(rows((.05, -.018 * k, -.014, .066, .060, .060, 2.2), (.108, -.018 * k, -.014, .062, .056, .056, 2.2), (lu * .62, -.021 * k, -.010, .046, .048, .048, 2.2)), U)
        f = lambda a: a * k
        lap = [(f(28), .150), (f(38), .100), (f(-40), .062), (f(-95), .055), (f(-140), .075), (f(-140), .125), (f(-60), .130)]
        panel(bm, S_, lap, .004, .010, 0, .022, 1, .003, step=(24, .06), trim_edges=[0, 1, 2, 3])
        out.append(new_obj("FF_Sleeve_" + s.upper(), bm, ["Black", "Orange"], "Clothing", 36))
    return out

# ---------------------------------------------------------------- scarf
SA = [0, 28, 56, 90, 124, 152, 180, 208, 236, 270, 304, 332]
def build_scarf():
    out = []; C = lambda a: math.cos(math.radians(a)); s_ = lambda a: math.sin(math.radians(a))
    def rg(rx, rf, rb, cy, z, cx=-.004):
        r = []
        for i, a in enumerate(SA):
            sn, c = s_(a), C(a); ry = rf if c > 0 else rb; g = lambda v: v[i] if isinstance(v, (list, tuple)) else v(a) if callable(v) else v
            q = (abs(sn / g(rx)) ** 2.3 + abs(c / (g(rf) if c > 0 else g(rb))) ** 2.3) ** (-1 / 2.3); r.append(Vector((cx + q * sn, cy - q * c, g(z))))
        return r
    def fold(r, amp, ph, k=2.0):        # soft swirl: the radius waves around the ring, shifted from ring to ring
        return [p + Vector((p.x, p.y - .018, 0)).normalized() * (amp * math.sin(math.radians(a * k + ph))) for p, a in zip(r, SA)]
    top = [1.625, 1.630, 1.645, 1.666, 1.680, 1.687, 1.690, 1.686, 1.672, 1.651, 1.632, 1.625]
    low = [1.534, 1.556, 1.584, 1.600, 1.602, 1.602, 1.602, 1.602, 1.598, 1.590, 1.566, 1.540]
    mid = [a * .45 + b * .55 for a, b in zip(top, low)]; hi = [a * .82 + b * .18 for a, b in zip(top, low)]
    bm = bmesh.new()
    loft(bm, [rg(.070, .070, .072, .022, 1.560), rg(.105, .100, .092, .018, low), fold(rg([.120, .124, .120, .122, .122, .12, .12, .12, .122, .124, .118, .112], [.102, .110, .112, .11, .1, .1, .1, .1, .1, .112, .104, .098], .104, .016, mid), 0.006, 60),
              fold(rg([.13, .13, .132, .136, .134, .13, .13, .13, .134, .140, .134, .13], [.108, .106, .108, .11, .1, .1, .1, .1, .1, .112, .112, .110], .108, .018, hi), 0.005, 130), rg([.128, .126, .125, .133, .140, .136, .13, .136, .143, .146, .139, .131], .107, .122, .020, top),
              rg(.123, .096, .101, .020, [z - .001 for z in top]), rg(.100, .080, .086, .020, [z - .045 for z in top]), rg(.072, .066, .074, .020, 1.590), rg(.070, .070, .072, .022, 1.560)])
    out.append(new_obj("FF_ScarfUpper", bm, ["Red"], "Clothing", 48))
    t2 = [1.564, 1.580, 1.600, 1.610, 1.610, 1.608, 1.606, 1.608, 1.606, 1.606, 1.590, 1.570]
    b2 = [1.500, 1.522, 1.552, 1.566, 1.558, 1.541, 1.532, 1.541, 1.558, 1.562, 1.546, 1.518]
    m2 = [a * .55 + b * .45 for a, b in zip(t2, b2)]
    bm = bmesh.new()
    loft(bm, [rg(.085, .078, .080, .020, 1.545), rg(.124, .123, .100, .016, b2), fold(rg([.13, .132, .138, .146, .142, .13, .13, .13, .140, .143, .130, .128], .130, .114, .016, [a + .014 for a in b2]), 0.006, 200),
              fold(rg([.13, .134, .140, .147, .144, .13, .13, .13, .142, .147, .136, .13], .121, .117, .016, m2), 0.006, 110), rg([.125, .13, .134, .138, .136, .125, .125, .125, .136, .140, .130, .125], .114, .110, .016, t2), rg(.098, .090, .090, .018, [z - .006 for z in t2]), rg(.085, .078, .080, .020, 1.545)])
    out.append(new_obj("FF_ScarfLower", bm, ["Red"], "Clothing", 48))
    return out

# ---------------------------------------------------------------- mantle + cape
def build_cape():
    V3 = Vector
    tipR = T(v1=(395, 291), v6=(417, 253)); notch = T(v1=(363, 284), v6=(380, 245)); drape = T(v1=(497, 376), v7=(236, 353), v2=(265, 401))
    ARCH = [T(v7=(284, 249), v2=(306, 298)), T(v7=(303, 230), v2=(326.5, 273.6)), T(v7=(316, 227), v2=(339, 271)), T(v7=(334, 234), v2=(358, 280.6)), T(v7=(335, 258), v2=(367, 305)), S(361, 334, .200), S(352, 357, .190)]
    # columns around the neck: (under the scarf, half way, edge)
    col = [(V3((.004, -.070, 1.530)), None, F(434, 275, -.088)),
           (V3((-.030, -.068, 1.545)), None, tipR + V3((0, -.004, 0))),
           (V3((-.066, -.050, 1.560)), None, notch + V3((0, -.004, 0))),
           (V3((-.088, -.030, 1.575)), V3((-.150, -.046, 1.556)), F(347, 267, -.045)),
           (V3((-.095, .012, 1.582)), V3((-.165, .000, 1.572)), F(334, 259, -.005)),
           (V3((-.092, .055, 1.582)), V3((-.165, .056, 1.562)), F(489, 252, .062, 12)),
           (V3((-.070, .094, 1.575)), V3((-.150, .112, 1.545)), F(476, 281, .118, 12)),
           (V3((-.040, .112, 1.570)), V3((-.090, .140, 1.535)), V3((-.150, .147, 1.450))),
           (V3((0, .118, 1.568)), V3((-.012, .146, 1.530)), V3((-.045, .153, 1.445))),
           (V3((.040, .112, 1.570)), V3((.070, .142, 1.535)), V3((.060, .153, 1.445))),
           (V3((.070, .094, 1.575)), V3((.142, .118, 1.545)), V3((.160, .146, 1.435))),
           (V3((.092, .055, 1.582)), V3((.165, .085, 1.555)), ARCH[4]),      # back of the left armhole
           (V3((.095, .020, 1.582)), V3((.160, .038, 1.577)), (ARCH[2] + ARCH[3]) / 2),      # over the left shoulder
           (V3((.088, -.022, 1.575)), V3((.150, -.030, 1.548)), ARCH[1]),   # front of the armhole
           (V3((.070, -.044, 1.562)), V3((.128, -.070, 1.508)), V3((.206, -.026, 1.462)))]
    bm = bmesh.new(); pts, faces, nor = [], [], []
    def add(p): pts.append(p.copy()); return len(pts) - 1
    G = []
    for i, (a, m, e) in enumerate(col):
        m = m or (a + e) / 2 + V3((0, -.012, .004)); G.append([add(a), add(m), add(e)])
    for a, b in zip(G, G[1:]):
        for r in range(2): faces.append((a[r], b[r], b[r + 1], a[r + 1]))
    # left drape: hangs in front of the shoulder down to a point
    inn = [F(468, 262, -.074), F(475, 283, -.108), F(483, 312, -.124), F(490, 345, -.121)]
    midf = [V3((.128, -.070, 1.508)), F(497, 300, -.120), F(502, 328, -.118)]
    oute = [V3((.206, -.026, 1.462)), T(v1=(524, 305), v7=(280, 290)), T(v1=(514, 334), v7=(258, 311))]
    i0 = [add(p) for p in inn]; m1, m2 = add(midf[1]), add(midf[2]); o1, o2 = add(oute[1]), add(oute[2]); t = add(drape); g = G[-1]
    faces += [(g[0], g[1], i0[0]), (i0[0], g[1], i0[1]), (g[1], m1, i0[1]), (m1, i0[2], i0[1]), (g[1], g[2], o1, m1), (m1, m2, i0[3], i0[2]), (m1, o1, o2, m2), (i0[3], m2, t), (m2, o2, t)]
    faces = [tuple(reversed(f)) if False else f for f in faces]
    # cape: laid out in front-view pixels. The outline is read off views 1, 6 and 12 (back); depths in between are spread from it
    top = [G[i][2] for i in range(6, 12)]; B = lambda px, py, d: F(px, py, d, 12)
    C = {"r1": T(v1=(306, 374), v6=(305, 335)), "r2": T(v1=(267, 443), v6=(265, 406)) + V3((0, .012, 0)), "r3": T(v1=(210, 487), v6=(219, 464)) + V3((0, .012, 0)), "sh": T(v1=(153, 521), v6=(177, 503)), "t1": T(v1=(133, 551), v6=(157, 539)),
         "n1": T(v1=(159, 533), v6=(185, 517)), "nb": T(v12=(662, 572), v6=(194.7, 524)), "mb": B(700, 650, .085), "cb": B(740, 712, .095), "vb": B(648, 687, .13), "w1": T(v1=(223, 604), v12=(624, 682)), "w2": F(223, 632, .165),
         "t3": T(v1=(207, 654), v12=(642, 744)), "l1": T(v1=(250, 631), v12=(590, 712)), "c6": B(545, 650, .170), "c5": B(500, 592, .172), "c4": B(470, 550, .172), "c3": B(412, 468, .168), "c2": B(385, 433, .164), "c1": B(352, 394, .158),
         "nt": B(328, 362, .152), "tl": B(331, 404, .140), "b1": B(305, 372, .118), "a6": ARCH[6], "a5": ARCH[5]}
    order = list(C)
    known = [(Vector(pix(1, p)), p.y) for p in [pts[i] for i in top] + list(C.values()) + [F(290, 490, .180), F(250, 545, .176), F(355, 370, .166), F(400, 330, .160)]]
    def dep(q): w = [(1 / ((q - k).length + 4) ** 3, y) for k, y in known]; return sum(a * y for a, y in w) / sum(a for a, _ in w)
    def onto(px, py, lift):         # back-view pixel on the spread surface, lifted towards the back camera
        y_ = .16
        for _ in range(4): y_ = dep(Vector(pix(1, B(px, py, y_))))
        return B(px, py, y_ + lift)
    FOLDS = [(.008, (312, 328), (390, 405), (470, 510), (545, 610), (612, 706)), (-.003, (345, 325), (435, 415), (520, 525), (600, 640)), (.008, (380, 325), (470, 415), (560, 525), (662, 662)),
             (-.001, (415, 325), (495, 420), (585, 525), (676, 625)), (.006, (450, 325), (505, 420), (585, 505))]      # long ridges and valleys running with the wind
    creases = []
    for i, (lift, *P) in enumerate(FOLDS):
        for j, q in enumerate(P):
            C[f"d{i}{j}"] = onto(*q, lift * (.1 if j == 0 else 1))
            if j: creases.append((f"d{i}{j - 1}", f"d{i}{j}"))
    # the edge turns over to the front and widens into the long lower corner: a second layer sharing the outer edge
    L2 = {"e1": T(v1=(152, 583), v6=(180, 576)), "e2": T(v1=(133, 610), v6=(163, 605)), "e3": T(v1=(94, 647), v6=(124, 650)), "tip": T(v1=(63, 702), v6=(94, 713)), "u1": T(v1=(98, 674), v6=(128, 681)), "u2": T(v1=(147, 653), v6=(181, 647)),
          "s0": T(v1=(178, 661), v6=(200, 652)), "s1": T(v1=(172, 676), v6=(189, 669)), "s2": T(v1=(190, 664), v6=(211, 654)), "fv": T(v1=(203, 607), v6=(228, 590)), "f1": T(v1=(203, 547), v6=(238, 535)), "f2": T(v1=(221, 500), v6=(250, 490)), "f3": T(v1=(253, 469), v6=(272, 425)), "f4": T(v1=(291, 418), v6=(297, 360))}
    edge = ["r1", "r2", "r3", "sh", "nb"]; order2 = edge + list(L2); L2["k1"] = F(165, 600, L2["e2"].y + .02); L2["k2"] = F(185, 575, L2["e1"].y + .012)
    def lay(v, P, order, extra, creases, tail=()):
        """Triangulate an outline as view v sees it and return the sheet as (points, faces)."""
        names = order + [n for n in extra if n not in order]; ids = [P[n] for n in names] + [pts[i] for i in tail]; P2 = [Vector(pix(v, p)) for p in ids]; loc = {n: i for i, n in enumerate(names)}
        loop = [loc[n] for n in order] + list(range(len(names), len(ids))); edges = list(zip(loop, loop[1:] + loop[:1])) + [(loc[a], loc[b]) for a, b in creases]
        v2, _, f2, ov, *_ = delaunay_2d_cdt(P2, edges, [], 0, 1e-6); back = [o[0] if o else None for o in ov]; assert None not in back, "cape outline crosses itself near %s" % [min(names, key=lambda n: (P2[loc[n]] - q).length) for q, o in zip(v2, ov) if not o]
        poly = [P2[i] for i in loop]
        def inside(q):
            c = False
            for a, b in zip(poly, poly[1:] + poly[:1]):
                if (a.y > q.y) != (b.y > q.y) and q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x: c = not c
            return c
        return ids, [tuple(back[i] for i in f) for f in f2 if inside(sum((v2[i] for i in f), Vector((0, 0))) / len(f))]
    ids, fs = lay(12, C, order, C, creases, top[::-1]); base = len(pts) ; n = len(ids) - 6; pts += ids[:n]; glob = list(range(base, base + n)) + top[::-1]; faces += [tuple(glob[i] for i in f) for f in fs]
    def outward(P, F_, probe):      # one consistent winding (outside = away from the body)
        tmp = bmesh.new(); vs = [tmp.verts.new(p) for p in P]; tmp.verts.index_update(); fm = [tmp.faces.new([vs[i] for i in f]) for f in F_]
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces); tmp.normal_update(); near = min(fm, key=lambda f: (f.calc_center_median() - probe).length); sgn = near.normal.y > 0
        r = [tuple(v.index for v in (f.verts if sgn else reversed(f.verts))) for f in fm]; tmp.free(); return r
    thick(bm, pts, outward(pts, faces, V3((0, .155, 1.48))), .013)
    P2_, F2_ = lay(1, {**L2, **{n: C[n] + V3((0, -.004, 0)) for n in edge}}, order2, L2, [("u2", "k1")]); thick(bm, P2_, outward(P2_, F2_, L2["k1"]), .010)
    out = [new_obj("FF_Cape", bm, ["Red"], "Clothing", 45)]
    # the right half of the mantle lies over the cape and ends in a small torn point below the scarf
    me = out[0].data; tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    o = [(352, 251), (372, 262), (398, 281), (422, 297), (441, 286), (456, 277), (471, 280), (480, 262), (466, 253), (440, 247), (400, 250)]; inn = [(425, 262), (455, 256), (395, 260)]
    P = []
    for q in o + inn:
        a, d = ray(12, *q); h, nr, *_ = tree.ray_cast(a, d); assert h, q; P.append(h - d * (.012 if q in inn else .007 if q[1] > 250 else .002))
    v2, _, f2, *_ = delaunay_2d_cdt([Vector(q) for q in o + inn], [(i, (i + 1) % len(o)) for i in range(len(o))], [], 1, 1e-6)
    f2 = [tuple(f) if (P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]]).y > 0 else tuple(reversed(f)) for f in f2]
    bm = bmesh.new(); thick(bm, P, f2, .009); out.append(new_obj("FF_MantleFlap", bm, ["Red"], "Clothing", 40))
    # rolled hem around the left armhole
    e = ARCH[::-1]; cen = V3((.225, .045, 1.42)); q = []
    for i, p in enumerate(e):
        g = (e[min(i + 1, 6)] - e[max(i - 1, 0)]).normalized(); s_ = V3((1, 0, .15)); s_ = (s_ - g * s_.dot(g)).normalized(); o = g.cross(s_); o = o if o.dot(p - cen) > 0 else -o
        q.append([p + s_ * a + o * b for a, b in ((.008, -.010), (.008, .006), (.002, .011), (-.010, .011), (-.010, -.010))])
    bm = bmesh.new(); loft(bm, q, cap0=True, cap1=True); out.append(new_obj("FF_ArmholeTrim", bm, ["Red"], "Clothing", 40))
    return out

def build_clothing():
    r = []
    for f in (build_skirt, build_belts, build_jacket, build_sleeves, build_scarf, build_cape): r += f()
    return r
