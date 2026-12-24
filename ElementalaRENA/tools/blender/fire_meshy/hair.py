"""Hair: individually modelled locks. Tips are triangulated from the reference views; every lock is one closed
piece with rings along its length, so a bone chain can bend it. HAIR_CHAINS lists the locks that get bones."""
HC = Vector((0, .018, 1.755))
def lock_rings(path, w, d, prof=None, n=None):
    """Rings of a faceted lock along a Catmull-Rom path; six-sided: ridge outside, two side edges, flat underside."""
    P = [Vector(p) for p in path]; Q = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    def at_(t):
        x = t * (len(P) - 1); i = min(int(x), len(P) - 2); f = x - i; a, b, c, e = Q[i:i + 4]
        return .5 * ((2 * b) + (c - a) * f + (2 * a - 5 * b + 4 * c - e) * f * f + (3 * b - a - 3 * c + e) * f ** 3)
    prof = prof or ((0.0, .72), (.20, 1.0), (.42, 1.08), (.63, .86), (.82, .46)); R = []
    for t, s in prof:
        c = at_(t); g = (at_(min(t + .03, 1)) - at_(max(t - .03, 0))).normalized(); o = Vector(n) if n else c - HC
        o = (o - g * o.dot(g)).normalized(); sd = g.cross(o)
        R.append([c + o * (d * s * .95), c + sd * (w * s * .62) + o * (d * s * .45), c + sd * (w * s) - o * (d * s * .15), c + sd * (w * s * .45) - o * (d * s * .7), c - sd * (w * s * .45) - o * (d * s * .7), c - sd * (w * s) - o * (d * s * .15), c - sd * (w * s * .62) + o * (d * s * .45)])
    return R, at_(1.0), [t for t, _ in prof]
CARVED = {   # front locks, facet by facet: name -> (rim: pixel in view 3 + depth from the side view, inner ridge points, faces, thickness, index of the tip)
    "crest": ([(276, 67, 0.029), (299, 110, 0.002), (347, 141, -0.030), (355, 173, -0.055), (317, 214, -0.072), (302, 190, -0.070), (264, 155, -0.045), (250, 129, -0.009)],
              [(300, 128, -0.028), (324, 158, -0.070), (321, 190, -0.084), (281, 150, -0.060)],
              [(0, 8, 1), (1, 8, 9, 2), (2, 9, 10, 3), (3, 10, 4), (4, 10, 5), (5, 10, 9, 11), (5, 11, 6), (6, 11, 7), (7, 11, 8, 0), (11, 9, 8)], .034, 0),
    "fringe_r": ([(306, 210, -0.078), (326, 226, -0.080), (343, 230, -0.076), (343, 268, -0.078), (315, 302, -0.082), (283, 334, -0.078), (275, 300, -0.076), (272, 264, -0.068), (289, 222, -0.072)],
              [(324, 250, -0.094), (308, 285, -0.096), (281, 262, -0.086)],
              [(0, 9, 1), (1, 9, 2), (2, 9, 10, 3), (3, 10, 4), (4, 10, 5), (5, 10, 6), (6, 10, 11), (6, 11, 7), (7, 11, 8), (8, 11, 0), (0, 11, 9), (9, 11, 10)], .013, 5),
    "fringe_l": ([(357, 172, -0.045), (397, 198, -0.030), (418, 240, -0.020), (415, 292, -0.030), (392, 345, -0.057), (389, 300, -0.064), (383, 269, -0.074), (336, 211, -0.088), (321, 222, -0.086), (322, 208, -0.080)],
              [(374, 190, -0.062), (403, 240, -0.058), (409, 285, -0.052), (350, 200, -0.090)],
              [(0, 10, 1), (1, 10, 11, 2), (2, 11, 12, 3), (3, 12, 4), (4, 12, 5), (5, 12, 11, 6), (6, 11, 13, 7), (11, 10, 13), (0, 13, 10), (0, 9, 13), (9, 8, 7, 13)], .014, 4),
    "crown": ([(318, 122, 0.004), (366, 136, 0.020), (390, 158, 0.010), (374, 183, -0.045), (355, 173, -0.055), (345, 141, -0.030)], [(374, 152, -0.018)],
              [(0, 1, 6, 5), (1, 2, 6), (2, 3, 6), (3, 4, 6), (4, 5, 6)], .055, None),
    "spire": ([(404, 120, 0.054), (431, 172, 0.022), (424, 190, 0.006), (396, 190, -0.020), (380, 178, -0.025), (390, 155, 0.010)], [(417, 163, 0.000)],
              [(0, 6, 1), (1, 6, 2), (2, 6, 3), (3, 6, 4), (4, 6, 5), (5, 6, 0)], .036, 0),
    "r_front": ([(288, 182, -0.060), (262, 192, -0.045), (241, 222, -0.040), (214, 258, -0.054), (252, 254, -0.060), (286, 218, -0.078), (304, 208, -0.080)], [(268, 210, -0.074), (244, 240, -0.072)],
              [(0, 1, 7), (1, 2, 8, 7), (2, 3, 8), (3, 4, 8), (4, 5, 7, 8), (5, 6, 7), (6, 0, 7)], .016, 3)}
def locks():
    """[(name, path, half width, half depth, chain or None, kwargs)]"""
    a = lambda *p: Vector(p); L = []
    add = lambda name, path, w, d, chain=None, **k: L.append((name, path, w, d, chain, k))
    # crown
    # left side, front to back
    c = T(v1=(476, 144), v3=(466, 188), v9=(434, 180), v8=(228, 232), v2=(327, 150), v7=(270, 101)); add("l_upper", [a(.046, -.040, 1.806), a(.078, -.006, 1.800), c], .023, .017, "l_upper", n=(.5, -1, .25))
    e = T(v1=(481, 171), v2=(331, 178), v7=(289, 126), v3=(484, 263), v9=(451, 244), v8=(207, 316)); add("l_side", [a(.062, -.036, 1.768), a(.094, .002, 1.746), e], .026, .021, "l_side", n=(1, -1, .25))
    g = T(v2=(348, 152), v7=(296, 101), v8=(243, 250)); add("l_back_up", [a(.058, .018, 1.815), a(.080, .052, 1.822), g], .022, .017, "l_back_up")
    f = T(v2=(353, 186), v7=(301, 134), v8=(242, 350)); add("l_back", [a(.068, .025, 1.786), a(.092, .062, 1.775), f], .023, .017, "l_back")
    # back
    b = T(v8=(333, 302), v2=(372, 170)); add("b_mid", [a(.028, .060, 1.815), a(.034, .100, 1.806), b], .031, .024, "b_mid")
    m = T(v2=(345, 143), v7=(281, 88), v8=(322, 213)); add("b_small", [a(.036, .040, 1.835), m], .015, .012)
    j = T(v8=(443, 244), v2=(365, 156)); add("b_right", [a(.010, .070, 1.826), a(-.028, .098, 1.822), j], .034, .023, "b_right")
    i_ = T(v8=(462, 182), v6=(375, 79)); add("b_top", [a(.020, .030, 1.855), a(-.030, .056, 1.862), i_], .020, .014, "b_top")
    k = T(v8=(512, 285), v6=(353, 111)); add("r_back", [a(-.040, .062, 1.806), a(-.076, .080, 1.798), k], .024, .017, "r_back")
    # right side
    r1 = T(v3=(203, 149), v1=(380, 128), v9=(160, 121), v6=(370, 81), v8=(517, 183)); add("r_top", [a(-.034, .020, 1.842), a(-.074, .024, 1.833), r1], .023, .016, "r_top", n=(0, -1, .25))
    r2 = T(v3=(174, 209), v1=(367, 150), v9=(132, 168), v6=(350, 102), v8=(558, 250)); add("r_upper", [a(-.044, -.022, 1.818), a(-.090, .012, 1.799), r2], .032, .020, "r_upper", n=(0, -1, .25))
    r3 = T(v3=(154, 270), v1=(367, 175), v9=(105, 277), v6=(377, 131), v8=(553, 335)); add("r_side", [a(-.060, -.030, 1.775), a(-.098, -.012, 1.748), r3], .030, .020, "r_side", n=(0, -1, .25))
    r4 = T(v3=(214, 258), v1=(393, 171), v9=(163, 287), v6=(409, 130))
    r5 = T(v3=(161, 292), v1=(367, 181), v6=(362, 136)); add("r_low", [a(-.066, .020, 1.775), a(-.100, .034, 1.756), r5], .024, .017, "r_low", n=(0, -1, .25))
    fr = T(v1=(414, 198), v6=(428, 158), v2=(270, 221), v3=(283, 334), v9=(230, 369))
    fl_ = T(v3=(392, 345), v9=(339, 376), v1=(451, 203), v7=(223, 164), v2=(278, 220))
    fs = T(v3=(363, 288), v9=(311, 328)); add("fringe_s", [a(.014, -.054, 1.772), fs], .009, .006)
    add("fringe_s2", [a(.008, -.054, 1.772), fs + a(-.007, 0, .010)], .007, .005)
    # locks framing the face
    sr = T(v3=(273, 350), v9=(220, 376), v6=(420, 163)); add("cheek_r", [a(-.052, -.046, 1.768), a(-.068, -.044, 1.722), sr], .020, .012)
    add("cheek_l", [a(.060, -.040, 1.765), a(.071, -.036, 1.712), T(v2=(290, 219), v7=(236, 164))], .019, .011)
    add("cheek_l2", [a(.070, -.010, 1.750), a(.078, -.010, 1.705), T(v2=(298, 221), v7=(242, 169))], .016, .011)
    add("cheek_r2", [a(-.070, -.010, 1.750), a(-.079, -.010, 1.705), mir(T(v2=(298, 221), v7=(242, 169)))], .016, .011)
    # nape: shingled rows, the top one filling in under the big back locks, down and outwards (views 8, 2, 6)
    for z0, z1, out, azs, w in ((1.812, 1.752, .052, (146, 168, 190, 212, 236), .024), (1.778, 1.722, .050, (78, 104, 130, 154, 178, 204, 228, 254, 280), .021), (1.742, 1.690, .036, (98, 120, 142, 167, 192, 216, 242, 266), .019), (1.704, 1.658, .020, (118, 138, 158, 180, 202, 222, 242), .017)):
        for q, az in enumerate(azs):
            sd_ = .5 if az < 125 or az > 240 else 1.0                  # flat against the jaw, fuller behind
            j_ = ((q * 37) % 11 - 5) / 5                                  # small fixed variation so the rows are not a comb
            add(f"nape_{int(z0 * 1000)}_{q}", [SKULL.at(az, z0, .001), SKULL.at(az + 3 * j_, (z0 + z1) / 2 + .006, .010 + out * .30 * sd_), SKULL.at(az + 7 * j_, z1 - .006 * j_, .006 + out * sd_ * (1 + .15 * j_) + (.012 if az > 190 else -.004))], w, .011,
                "nape_%d" % q if z0 == 1.778 and 0 < q < 8 else None)
    return L
def build_hair():
    bm = bmesh.new(); ln = bm.verts.layers.float.new("along"); li = bm.verts.layers.int.new("lock"); lk = locks()
    bms = bmesh.new(); chains = {}
    for i, (name, path, w, d, chain, k) in enumerate(lk):
        path = [Vector(p) + Vector((0, -.005, 0)) for p in path]; R, tip, ts = lock_rings(path, w, d, **k); n0 = len(bm.verts)
        vs, _ = loft(bm, R, cap0=True, tip=tip); bm.verts.ensure_lookup_table()
        for r, t in zip(vs, ts):
            for v in r: v[ln] = t; v[li] = i
        for v in list(bm.verts)[n0 + len(R) * 7:]: v[ln] = 1.0; v[li] = i
        if chain:
            cen = [sum(r, Vector()) / 7 for r in R] + [tip]; chains[name] = [list(c) for c in cen], ts + [1.0]
    names = [l[0] for l in lk]
    for name, (rim, ridge, faces, depth, tip_i) in CARVED.items():
        P = [F(a, b, y - .006, 3) for a, b, y in rim + ridge]; r = len(rim)
        cen = sum(P[:r], Vector()) / r; back = Vector((0, 1, -.15)).normalized()
        # rear half: the rim pulled in and back, closed on one centre point per half
        tip = P[tip_i] if tip_i is not None else P[0]; far = max(range(r), key=lambda i: (P[i] - tip).length); root = P[far] if tip_i is not None else P[3]
        ax = root - tip; t_ = lambda p: 1 - max(0, min(1, (p - tip).dot(ax) / ax.length_squared))
        vs = [bm.verts.new(p) for p in P]; tw = [t_(p) for p in P]
        rear = [cen.lerp(p, .62) + back * (depth * min(1, 2.2 * (1 - t_(p)) + .05)) if tip_i is None or i != tip_i else None for i, p in enumerate(P[:r])]
        rv = [vs[tip_i] if q is None else bm.verts.new(q) for q in rear]; li_ = len(names); names.append(name)
        for f in faces: bm.faces.new([vs[i] for i in f])
        for i in range(r):
            j = (i + 1) % r; q = [vs[j], vs[i], rv[i], rv[j]]; q = [v for k_, v in enumerate(q) if v not in q[:k_]]; bm.faces.new(q)
        bm.faces.new(rv[::-1])
        for v, t in list(zip(vs, tw)) + [(v, t) for v, t, q in zip(rv, tw, rear) if q is not None]: v[ln] = t; v[li] = li_
        if tip_i is not None:
            chains[name] = [[list(root.lerp(tip, t) + back * depth * .3 * (1 - t)) for t in (0, .33, .66, 1)], [0, .33, .66, 1]]
    ob = new_obj("FF_Hair", bm, ["Hair"], "Hair", 38, doubles=False)
    ob["chains"] = json.dumps(chains); ob["locks"] = json.dumps(names)
    # scalp under the locks
    bm = bmesh.new(); hl = {0: 1.764, 20: 1.764, 42: 1.760, 66: 1.728, 90: 1.690, 114: 1.668, 138: 1.655, 160: 1.650, 180: 1.650}
    line = lambda a: hl[min(a, 360 - a)] if min(a, 360 - a) in hl else 1.70
    rings = []
    for t in (0, .22, .45, .68, .86):
        rings.append([SKULL.at(a, line(a) + (1.848 - line(a)) * t, .005 if t else .001) + Vector((0, -.006, 0)) for a in AZ16])
    loft(bm, rings, cap0=True, tip=Vector((0, .016, 1.858))); new_obj("FF_Scalp", bm, ["Hair"], "Hair", 40); bms.free()
    return ob
