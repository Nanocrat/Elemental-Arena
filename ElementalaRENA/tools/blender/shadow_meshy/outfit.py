"""Suit, trousers, sash, skirt panels, straps, buckles and the torn cape."""
from mathutils.bvhtree import BVHTree
TORSO = Surf(rows((1.06, 0, .004, .150, .122, .106, 2.4), (1.17, 0, .004, .141, .120, .100, 2.3), (1.262, 0, .003, .134, .116, .096, 2.3), (1.33, 0, .003, .143, .124, .098, 2.3), (1.41, 0, .004, .155, .131, .105, 2.4),
                  (1.48, 0, .006, .160, .114, .108, 2.4), (1.54, 0, .014, .138, .088, .096, 2.2), (1.58, 0, .022, .095, .066, .080, 2.0), (1.61, 0, .024, .062, .056, .058, 2.0)))
HIP = Surf(rows((.55, 0, .012, .385, .140, .165, 2.2), (.64, 0, .012, .355, .140, .160, 2.2), (.72, 0, .010, .314, .144, .156, 2.2), (.84, 0, .008, .285, .140, .142, 2.2), (.96, 0, .006, .232, .138, .130, 2.3), (1.06, 0, .004, .182, .130, .118, 2.3),
                (1.14, 0, .004, .158, .126, .110, 2.3), (1.262, 0, .003, .141, .120, .100, 2.3), (1.34, 0, .003, .146, .126, .100, 2.3)))
def build_torso():
    # planes of the chest and belly, as steps off the smooth body: (height: {azimuth, mirrored: lift})
    step = {1.41: {0: -.004, 20: .008, 42: .008, 66: .002}, 1.36: {0: -.006, 20: -.004, 42: -.003}, 1.30: {0: .004, 20: .006, 42: -.004, 66: -.004}, 1.262: {20: -.004, 42: -.004}, 1.47: {0: -.002, 20: .003}}
    bm = bmesh.new(); R = []
    for z in (1.10, 1.17, 1.225, 1.262, 1.30, 1.36, 1.41, 1.47, 1.53, 1.57, 1.60): R.append([TORSO.at(a, z, step.get(z, {}).get(min(a, 360 - a), 0)) for a in AZ16])
    loft(bm, R, cap0=True, cap1=True); return new_obj("SF_Torso", bm, ["Suit"], "Body", 20)
def build_suit_arms():
    bm = bmesh.new(); w = bmesh.new()
    for s in "lr":
        U, L, lu, ll, k = arm_frames(s); r = lambda h, cx, cy, rx, ry, M=U: ring(M, h, cx * k, cy, rx, ry, 10, 2.3)
        t, n = (-.018, .84) if s == "r" else (-.026, .78)      # the left shoulder sits lower, under its pauldron
        R = [r(lu + .108 + t, -.020, .002, .040 * n, .050 * n), r(lu + .094 + t, -.018, .000, .053 * n, .064 * n), r(lu + .050, -.012, -.002, .053 * n, .066 * n), r(lu - .005, -.012, -.002, .050, .062), r(lu * .80, -.014, -.002, .050, .062), r(lu * .62, -.014, -.002, .044, .053), r(lu * .36, -.010, 0, .040, .049), r(lu * .20, -.002, 0, .044, .053)]
        a, b = r(0, .004, 0, .052, .054), r(ll, .004, 0, .052, .054, L); R.append([(p + q) / 2 for p, q in zip(a, b)])
        R += [r(h, cx, 0, rx, ry, L) for h, cx, rx, ry in ((ll * .90, .000, .046, .049), (ll * .78, 0, .041, .044), (ll * .55, 0, .036, .040), (ll * .30, 0, .032, .034), (ll * .02, 0, .028, .026))]
        loft(bm, R, cap0=True, cap1=True)
        def tilt(h, g, t):       # cloth wound round the upper arm, slanting down to the outside
            return [p + (U.to_3x3() @ Z) * (t * math.sin(2 * math.pi * i / 10) * k) for i, p in enumerate(r(h, -.012, -.001, .0445 + g, .054 + g))]
        a = [tilt(lu * .36, -.006, .010), tilt(lu * .36, .003, .010), tilt(lu * .50, .0045, -.004), tilt(lu * .66, .003, -.012), tilt(lu * .66, -.006, -.012)]; loft(w, a + [a[0]])
        a = [tilt(lu * .57, -.004, .012), tilt(lu * .57, .007, .012), tilt(lu * .70, .007, -.018), tilt(lu * .70, -.004, -.018)]; loft(w, a + [a[0]])
    return [new_obj("SF_Arms", bm, ["Suit"], "Body", 42), new_obj("SF_ArmWraps", w, ["Band"], "Clothing", 42)]
def build_legs_cloth():
    P = Surf(rows((.975, 0, .006, .190, .108, .114, 2.5), (1.03, 0, .006, .168, .110, .113, 2.5), (1.10, 0, .004, .140, .112, .102, 2.4), (1.17, 0, .004, .126, .112, .094, 2.3)))
    LEG = [(.885, .014, .232, -.106, .108, {}), (.800, .040, .254, -.106, .114, {}), (.712, .064, .280, -.102, .130, {}), (.645, .076, .306, -.099, .152, {}), (.585, .080, .330, -.080, .172, {5: (0, 0, .010), 6: (0, 0, .030), 7: (0, 0, .026), 8: (.004, 0, .006)}),
           (.520, .156, .310, -.040, .140, {8: (.006, 0, 0), 9: (.004, 0, 0)}), (.488, .168, .298, -.020, .126, {})]
    FOLD = {(.585, 0): (447, 599, -.045), (.585, 1): (479, 610, -.080), (.585, 2): (504, 599, -.088), (.585, 3): (530, 609, -.056), (.585, 4): (546, 617, .026), (.520, 1): (489, 640, -.046), (.520, 2): (516, 646, -.056), (.520, 3): (530, 640, -.030)}
    return [build_trousers(P, ((-.064, .945), (.008, .930), (.078, .955)), LEG, FOLD, 30)]

BZ = [0, 22, 45, 68, 90, 112, 135, 158, 180, -158, -135, -112, -90, -68, -45, -22]
def build_sash():
    out = []; wob = lambda a, p: math.sin(math.radians(a * 2 + p))
    bm = bmesh.new(); band(bm, HIP, BZ, lambda a: 1.262 + .004 * wob(a, 30) + (.006 if abs(a) > 60 else 0), lambda a: 1.196 + .004 * wob(a, 80), .008, .012, bulge=.003); out.append(new_obj("SF_SashTop", bm, ["Purple"], "Clothing", 30))
    lo = lambda a: 1.118 - .040 * smooth((a + 60) / 110) * smooth((150 - a) / 70) + (.018 if a < -60 else 0)
    bm = bmesh.new(); band(bm, HIP, BZ, lambda a: 1.204 + .003 * wob(a, 0), lo, .014, .014, bulge=.018); out.append(new_obj("SF_SashLow", bm, ["Deep"], "Clothing", 30))
    # the end that crosses from the right hip down to the buckle, and a second fold over it
    bm = bmesh.new()
    for off, q in ((.022, [(363, 341), (381, 341), (416, 356), (452, 370), (440, 388), (400, 374), (356, 356)]), (.026, [(357, 360), (392, 374), (440, 384), (440, 398), (400, 392), (352, 382)])):
        panel(bm, HIP, hits(HIP, off, *((1, x, y) for x, y in q)), off, .010, 0, step=(24, .06), chamfer=.002)
    out.append(new_obj("SF_SashCross", bm, ["Deep"], "Clothing", 24)); return out
def diamond(name, c4, y, n, depth=.022):
    """Square frame standing on its corner with a raised stone: corners in view 1 (top, right, bottom, left)."""
    P = [F(px, py, d) for (px, py), d in zip(c4, y)]; c = sum(P, Vector()) / 4; n = Vector(n).normalized(); q = lambda s, d: [c + (p - c) * s + n * d for p in P]
    bm = bmesh.new(); loft(bm, [q(.96, -depth), q(1, 0), q(.88, .009), q(.62, .009), q(.56, 0)], cap0=True, cap1=True)
    vs, fs = loft(bm, [q(.50, -.002), q(.46, .006)], cap0=True, tip=c + n * .012, mat=1); return new_obj(name, bm, ["Light", "Bright"], "Accessories", 20, doubles=False)
def build_buckles():
    return [diamond("SF_BuckleChest", [(446, 224), (465, 238), (449, 260), (431, 241)], (-.102, -.118, -.132, -.126), (.10, -1, .22)), diamond("SF_BuckleSash", [(452, 369), (474, 390), (462, 415), (435, 390)], (-.134, -.128, -.143, -.143), (.12, -1, .06))]
def build_straps():
    bm = bmesh.new(); f = lambda v, *q: hits(TORSO, .010, *((v, x, y) for x, y in q))
    fr = [(-62, 1.287), (-18, 1.379), (18, 1.480), (46, 1.545), (58, 1.515), (31, 1.446), (-4, 1.345), (-42, 1.263), (-61, 1.263)]          # view 1, as (azimuth, height)
    panel(bm, TORSO, fr, .016, .014, 0, step=(15, .05), chamfer=.0018)
    b = [(112, 1.530), (130, 1.548), (184, 1.416), (240, 1.298), (246, 1.257), (224, 1.275), (176, 1.381), (142, 1.470)]; panel(bm, TORSO, b, .014, .012, 0, step=(15, .05), chamfer=.0018)
    out = [new_obj("SF_Strap", bm, ["Strap"], "Accessories", 24)]
    # its loose end goes round under the left arm (azimuth, height)
    bm = bmesh.new(); t = [(30, 1.448), (44, 1.385), (60, 1.326), (96, 1.342), (144, 1.412), (142, 1.480), (100, 1.402), (66, 1.400), (50, 1.450)]
    panel(bm, TORSO, t, .017, .014, 0, step=(15, .05), chamfer=.0018); return out + [new_obj("SF_StrapEnd", bm, ["Strap"], "Accessories", 24)]

def build_skirt():
    H = HIP; out = []
    def make(name, off, front, back, z, mats, t=.009, trim=0, edges=None, side=()):
        o = hits(H, off, *front) + hits(H, off, *side); b = [(a % 360 if o[0][0] > 0 else -((-a) % 360), h) for a, h in hits(H, off, *back)]; o = o + b
        o = [(o[0][0], z)] + o + [(o[-1][0], z)]; bm = bmesh.new()
        panel(bm, H, o, off, t, 0, trim, 1, .003, step=(20, .08), trim_edges=edges, chamfer=0 if trim else .0015); out.append(new_obj(name, bm, mats, "Clothing", 28))
    v = lambda n, *q: tuple((n, x, y) for x, y in q)
    make("SF_SkirtLow_L", .008, v(1, (474, 440), (478, 505), (490, 567), (525, 613)), v(4, (192, 552), (238, 487), (276, 456)), 1.150, ["Wrap", "Metal"], trim=.030, edges=range(2, 9), side=v(2, (240, 610), (264, 597), (301, 609)))
    make("SF_SkirtMid_L", .019, v(1, (474, 420), (500, 470), (533, 526)), v(4, (177, 529), (232, 490), (281, 446)), 1.150, ["Deep"], side=v(2, (243, 562), (275, 561), (304, 524)))
    make("SF_SkirtTop_L", .030, v(1, (476, 412), (492, 436), (518, 486)), v(4, (190, 487), (255, 445), (279, 412)), 1.150, ["Purple"], side=v(2, (258, 514), (292, 494)))
    make("SF_SkirtLow_R", .008, v(1, (360, 440), (352, 466), (305, 577), (299, 560), (263, 587)), v(4, (398, 565), (387, 583), (356, 525), (322, 468), (304, 425)), 1.150, ["Wrap", "Metal"], trim=.030, edges=range(2, 9))
    make("SF_SkirtMid_R", .019, v(1, (382, 402), (355, 462), (298, 512)), v(4, (400, 515), (355, 490), (320, 456), (302, 412)), 1.150, ["Deep"])
    make("SF_SkirtTop_R", .030, v(1, (366, 398), (350, 430), (318, 468)), v(4, (378, 480), (340, 440), (321, 410)), 1.150, ["Purple"])
    for n, q in (("R", ((366, 394), (384, 394), (366, 517), (361, 523), (347, 508), (356, 462))), ("L", ((450, 404), (463, 408), (480, 498), (468, 513), (461, 500)))):
        o = hits(H, .014, *v(1, *q)); bm = bmesh.new(); o[0] = (o[0][0], 1.10); o[1] = (o[1][0], 1.10); panel(bm, H, o, .015 if n == "R" else .026, .008, 0, step=(20, .08), chamfer=.0015); out.append(new_obj("SF_Tab_" + n, bm, ["Purple"], "Clothing", 20))
    # long strip hanging from the back of the sash, cut on a slant
    L_, R_ = [(284, 398), (283, 470), (283, 560), (283, 640), (282, 702)], [(299, 398), (314, 455), (320, 530), (321, 618), (313, 648)]; y = [.128, .146, .164, .182, .200]
    P = [F(*q, d, 4) for q, d in zip(L_, y)] + [F(*q, d, 4) for q, d in zip(R_, y)]
    for p in P[:5]: p.x = max(p.x, -.002)
    bm = bmesh.new(); f = [(i, i + 1, i + 6, i + 5) for i in range(4)]; f = f if (P[1] - P[0]).cross(P[6] - P[0]).y > 0 else [q[::-1] for q in f]; thick(bm, P, f, .009, 0, None); out.append(new_obj("SF_BackStrip", bm, ["Wrap"], "Clothing", 20)); return out

def sheet(v, outline, inner, creases=()):
    """Triangulate a cloth outline as view v sees it: {name: point} dicts. Returns (points, faces, names)."""
    P = {**outline, **inner}; N = list(P); ix = {n: i for i, n in enumerate(N)}; Q = [Vector(pix(v, p)) for p in P.values()]; n = len(outline)
    e = [(i, (i + 1) % n) for i in range(n)] + [(ix[a], ix[b]) for a, b in creases]; v2, _, f2, ov, *_ = delaunay_2d_cdt(Q, e, [], 0, 1e-6)
    back = [o[0] if o else None for o in ov]; assert None not in back, "outline crosses itself near %s" % [min(N, key=lambda k: (Q[ix[k]] - q).length) for q, o in zip(v2, ov) if not o]
    poly = Q[:n]
    def inside(q):
        c = False
        for a, b in zip(poly, poly[1:] + poly[:1]):
            if (a.y > q.y) != (b.y > q.y) and q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x: c = not c
        return c
    return list(P.values()), [tuple(back[i] for i in f) for f in f2 if inside(sum((v2[i] for i in f), Vector((0, 0))) / len(f))], N
def build_cape():
    V = Vector; B = lambda x, y, d: F(x, y, d, 4); two = lambda a, b: T(v1=a, v4=b)
    O = {"a0": V((-.158, .100, 1.575)), "a1": V((-.085, .150, 1.562)), "a2": V((0, .167, 1.548)), "a3": V((.085, .150, 1.562)), "a4": V((.180, .085, 1.600)),
         "l1": B(222, 245, .128), "l2": B(255, 285, .140), "l3": B(290, 330, .165), "l4": B(330, 420, .212), "l5": B(375, 490, .258), "l6": B(440, 560, .300),
         "cD": two((211, 577), (496, 625)), "cN": two((212, 540), (492, 583)), "n1": two((185, 560), (522, 605)), "cN3": two((170, 578), (545, 630)), "cC": two((155, 619), (554, 664)), "cN2": two((151, 592), (560, 632)), "n2": two((125, 622), (585, 660)), "cB": two((98, 670), (606, 698)),
         "cS2": two((106, 597), (598, 622)), "cS": two((124, 563), (579, 586)), "cH5": two((124, 594), (583, 620)), "cH4": two((140, 572), (566, 605)), "cH3": two((140, 540), (566, 568)), "cH2": two((134, 545), (571, 573)), "cH1": two((133, 523), (571, 546)), "cH0": two((112, 521), (588, 542)),
         "cA": two((70, 584), (623, 592)), "cU5": two((98, 510), (600, 520)), "cU4": two((110, 485), (590, 500)), "k1": two((140, 471), (565, 485)), "cU3": two((166, 460), (536, 473)), "cU2": two((172, 447), (528, 460)), "cE": two((149, 422), (550, 438)), "cU1": two((203, 434), (493, 446)),
         "u4": B(470, 430, .062), "u3": B(440, 390, .072), "u2": B(400, 345, .086), "u1": B(370, 300, .100), "u0": B(352, 262, .108)}
    for n in ("cN3", "n1", "cN", "cD"): O[n] = F(*pix(4, O[n]), min(O[n].y, .325), 4)          # keep the torn hem on one sheet
    # ridges and valleys running with the wind; depth behind the body from the side views
    I = {"f00": (300, 262, .172), "f01": (322, 330, .206), "f02": (365, 410, .256), "f03": (425, 490, .298), "f04": (476, 548, .320), "f10": (322, 262, .150), "f11": (352, 325, .168), "f12": (402, 400, .200), "f13": (462, 470, .240), "f14": (520, 535, .275),
         "f20": (340, 270, .142), "f21": (378, 328, .150), "f22": (432, 402, .158), "f23": (492, 466, .178), "f24": (545, 512, .205)}
    I = {k: B(*q) for k, q in I.items()}; I.update({"g0": two((112, 645), (596, 672)), "g1": two((133, 600), (572, 634))})
    cr = [(f"f{i}{j}", f"f{i}{j + 1}") for i in range(3) for j in range(4)]
    P, fs, N = sheet(4, O, I, cr); fs = [f if (P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]]).dot(Vector((.15, 1, .1))) > 0 else f[::-1] for f in fs]
    bm = bmesh.new(); outer, inner = thick(bm, P, fs, .010)
    bright = {"cD", "cN", "n1", "cN3", "cC", "cN2", "n2", "cB", "cS2", "cS", "cH5", "cH4", "cH3", "cH2", "cH1", "cH0", "cA", "cU5", "g0", "g1", "f04", "f14", "f24"}; tag = {v: n for vs in (outer, inner) for v, n in zip(vs, N)}
    side = set(inner)
    for f in bm.faces: f.material_index = 1 if all(tag[v] in bright for v in f.verts) else 2 if all(v in side for v in f.verts) else 0      # tips glow brighter, the lining is darker
    return [new_obj("SF_Cape", bm, ["Purple", "Bright", "Deep"], "Clothing", 50)]

def build_outfit():
    out = [build_torso()] + build_suit_arms(); hands = build_hands(); out.append(hands)
    for f in (build_legs_cloth, build_sash, build_buckles, build_straps, build_skirt, build_cape): out += f()
    return out
