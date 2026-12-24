"""Six thunder drums on a rigid harness, rope belt with hanging ends, flared cuff, bead bracelets, shin wraps and strapped sandals."""
RC, RX, RZ = V((0, .198, 1.636)), .337, .359          # the ring stands upright behind him, a touch taller than wide
def rp(th, r=0.0, d=0.0): t = math.radians(th); n = V((math.sin(t) / RX, 0, math.cos(t) / RZ)).normalized(); return RC + V((math.sin(t) * RX, d, math.cos(t) * RZ)) + n * r
DRUMS = {1: 0, 2: 62.5, 3: 115.5, 4: 180, 5: 244.5, 6: 297.5}; DR, DH = .098, .0555          # radius, half depth
KANJI = [[(-.62, .92), (.62, .92), (.60, .76), (-.60, .76)], [(-.86, .62), (.86, .62), (.98, .54), (.72, .16), (.58, .20), (.70, .46), (-.70, .46), (-.76, .14), (-.92, .14)], [(-.085, .80), (.085, .80), (.085, .02), (-.085, .02)],          # rain: top stroke, roof, middle
         [(-.52, .36), (-.20, .32), (-.22, .20), (-.52, .24)], [(-.52, .16), (-.20, .12), (-.22, .00), (-.52, .04)], [(.20, .36), (.52, .32), (.50, .20), (.20, .24)], [(.20, .16), (.52, .12), (.50, .00), (.20, .04)],                                # its four drops
         [(-.60, -.10), (.60, -.10), (.56, -.24), (-.56, -.24)], [(-.60, -.10), (-.44, -.10), (-.42, -.92), (-.54, -.92)], [(.60, -.10), (.44, -.10), (.42, -.92), (.54, -.92)], [(-.54, -.92), (.54, -.92), (.54, -.78), (-.54, -.78)],                # field: frame
         [(-.075, -.16), (.075, -.16), (.075, -.86), (-.075, -.86)], [(-.50, -.45), (.50, -.45), (.50, -.58), (-.50, -.58)]]                                                                                                                          # and cross
def drum(i, th):
    c = rp(th); n = 12; q = lambda r, d: [c + V((math.sin(a) * r, d, math.cos(a) * r)) for a in (2 * math.pi * (j + .5) / n for j in range(n))]; bm = bmesh.new()
    prof = [(.0745, DH - .004, 2), (.0760, DH, 1), (.0860, DH, 1), (.0900, DH - .006, 1), (.0895, .034, 1), (DR, .034, 0)]; prof += [(r, -d, m) for r, d, m in prof[::-1]]          # hide, lacing ring, wooden barrel
    R = [q(r, d) for r, d, _ in prof]; k_ = len(R) // 2
    for a, (x, y) in enumerate(zip(R, R[1:])): loft(bm, [x, y], cap0=False, cap1=False, mat=0 if k_ - 2 <= a <= k_ else 1)
    loft(bm, [q(.0745, DH - .004)], cap0=True, mat=2); loft(bm, [q(.0745, -(DH - .004))], cap1=True, mat=2)
    for k in (1, -1):
        for j, s in enumerate(KANJI):
            P = [c + V((-x * .050 * k, (DH - .004 + .0010 + .0002 * (j % 3)) * k, y * .052 - .001)) for x, y in s]; m = Y * k; v2, _, f2, *_ = delaunay_2d_cdt([Vector(p) for p in s], [(a, (a + 1) % len(s)) for a in range(len(s))], [], 1, 1e-6); thick(bm, P, turn_out(P, [tuple(f) for f in f2], m), .003, 3, [m] * len(P))
    return new_obj(f"LF_Drum_{i}", bm, ["Wood", "Gold", "Hide", "face_ink"], "Armor", 24)
def bar(bm, a, b, w0, w1, up, mat_=0, over=0.0):
    """Four-sided strut from a to b: half sizes (across, along `up`)."""
    d = (b - a).normalized(); a, b = a - d * over, b + d * over; u = (up - d * up.dot(d)).normalized(); s = d.cross(u); f = lambda p, w: [p + s * w[0] + u * w[1], p - s * w[0] + u * w[1], p - s * w[0] - u * w[1], p + s * w[0] - u * w[1]]; loft(bm, [f(a, w0), f(b, w1)], cap0=True, cap1=True, mat=mat_)
def build_drums():
    out = [drum(i, t) for i, t in DRUMS.items()]; bm = bmesh.new(); th = [i * 7.5 for i in range(48)]; w, d = .0125, .0135
    R = [[rp(t, -w, -d), rp(t, w, -d), rp(t, w, d), rp(t, -w, d)] for t in th]; loft(bm, R + [R[0]])
    for t in (30, 90, 150, 210, 270, 330): q = lambda s: [rp(s, -.022, -.020), rp(s, .022, -.020), rp(s, .022, .020), rp(s, -.022, .020)]; loft(bm, [q(t - 2.7), q(t + 2.7)], cap0=True, cap1=True, mat=1)
    out.append(new_obj("LF_Harness", bm, ["Iron", "Gold"], "Armor", 26))
    # what carries it: a plate strapped flat to the upper back, two arms to the lower drums and a spine down to the bottom one
    bm = bmesh.new(); py = .152; o = [(-.052, 1.560), (.052, 1.560), (.084, 1.515), (.072, 1.425), (.034, 1.380), (-.034, 1.380), (-.072, 1.425), (-.084, 1.515)]; q = lambda s, y: [V((x * s, y, 1.475 + (z - 1.475) * s)) for x, z in o]
    loft(bm, [q(1, .112), q(1, py - .006), q(.90, py)], cap0=True, cap1=True); loft(bm, [q(.50, py - .004), q(.50, py + .008), q(.38, py + .014)], cap0=True, cap1=True, mat=1)
    for k in (1, -1):
        e = rp(DRUMS[3] * k); a = V((.060 * k, py - .012, 1.496)); m = V((.150 * k, .190, 1.488)); bar(bm, a, m, (.018, .013), (.016, .012), Y, 0, .006); bar(bm, m, V((e.x - .085 * k, .198, e.z)), (.016, .012), (.016, .012), Y, 0, .006); bar(bm, V((e.x - .108 * k, .198, e.z)), V((e.x - .084 * k, .198, e.z)), (.024, .020), (.024, .020), Y, 1)
    bar(bm, V((0, py - .012, 1.400)), V((0, .186, 1.375)), (.018, .012), (.017, .012), Y, 0, .008); out.append(new_obj("LF_HarnessMount", bm, ["Iron", "Gold"], "Armor", 24)); bm = bmesh.new()
    for k in (1, -1):          # straps: up over the shoulders under the collar, and down round the ribs to the belt
        g = lambda P: [(a % 360, h) for a, h in ([(p[0], p[1]) if k > 0 else (360 - p[0], p[1]) for p in P])]
        panel(bm, TUNIC, g([(166, 1.540), (150, 1.530), (128, 1.604), (150, 1.612)]), .032, .010, 0, step=(12, .05), chamfer=.002); panel(bm, TUNIC, g([(166, 1.425), (152, 1.440), (128, 1.262), (146, 1.255)]), .032, .010, 0, step=(12, .05), chamfer=.002)
    out.append(new_obj("LF_HarnessStraps", bm, ["Band"], "Armor", 30)); return out

# ------------------------------------------------ rope belt
BZ_ = 1.186
def plait(bm, P, O, r, amp, dep, turns, n=6):
    """Three strands plaited along the closed path P; O points outwards."""
    m = len(P)
    for s in range(3):
        Q, D = [], []
        for i, p in enumerate(P):
            t = 2 * math.pi * (turns * i / m + s / 3); Q.append(p + Z * (amp * math.sin(t)) + O[i] * (dep * math.sin(2 * t))); D.append(O[i])
        tube(bm, Q, D, r, n, flat=.86)
def twist(bm, P, r, turns, n=6):
    """Two strands twisted along an open path."""
    m = len(P)
    for st in (0, math.pi):
        Q, D = [], []
        for i, p in enumerate(P):
            g = (P[min(i + 1, m - 1)] - P[max(i - 1, 0)]).normalized(); u = (-Y - g * (-Y).dot(g)).normalized(); s = g.cross(u); t = 2 * math.pi * turns * i / (m - 1) + st; d = u * math.cos(t) + s * math.sin(t); Q.append(p + d * r * .42); D.append(d)
        tube(bm, Q, D, r * .90, n, closed=False)
ROPE_ENDS = {"R": [V((-.022, -.172, 1.150)), V((-.046, -.180, 1.060)), V((-.056, -.182, .940)), V((-.060, -.184, .902)), V((-.064, -.186, .806))], "L": [V((.036, -.172, 1.150)), V((.060, -.184, 1.050)), V((.082, -.188, .912)), V((.086, -.190, .866)), V((.098, -.192, .744))]}
def build_rope():
    N = 45; az = [360 * i / N for i in range(N)]; P = [HIP.at(a, BZ_ - .010 * math.cos(math.radians(a)), -.004) for a in az]; O = [V((p.x, p.y, 0)).normalized() for p in P]; bm = bmesh.new(); plait(bm, P, O, .0265, .0185, .0070, 5, 7)
    tube(bm, P, O, .0215, 6)          # core, so no gap shows between the strands
    c = HIP.at(0, BZ_ - .018, .026); q = lambda *p: [c + V(v) * .86 for v in p]          # the knot: one fat turn on his right, one lying across it, the tail tucked under
    for p, r in ((q((-.020, .008, .038), (-.034, -.012, .012), (-.030, -.016, -.016), (-.012, -.006, -.040)), .0290), (q((-.018, -.010, .020), (.006, -.022, .030), (.034, -.012, .020), (.052, .008, .002)), .0260), (q((-.010, -.014, -.012), (.012, -.022, -.014), (.034, -.012, -.024), (.044, .004, -.036)), .0240)):
        r *= .88; tube(bm, p, [-Y] * 4, [r * .72, r, r, r * .72], 8, closed=False)
    out = [new_obj("LF_RopeBelt", bm, ["Rope"], "Accessories", 62)]
    for s, E in ROPE_ENDS.items():
        k = 1.15 if s == "L" else 1.0; bm = bmesh.new(); seg = [E[0].lerp(E[1], t / 7) for t in range(7)] + [E[1].lerp(E[2], t / 11) for t in range(12)]; twist(bm, seg, .0165 * k, .95, 7)
        hx = lambda c, r, ry=1.0: [c + V((math.sin(t) * r, -math.cos(t) * r * ry, 0)) for t in (math.pi * i / 3 + math.pi / 6 for i in range(6))]
        loft(bm, [hx(E[2] + Z * .008, .016 * k), hx(E[2] - Z * .010, .0265 * k, .95), hx(E[3] + Z * .010, .026 * k, .95), hx(E[3], .018 * k)], cap0=True, cap1=True); loft(bm, [hx(E[3] + Z * .004, .018 * k), hx(E[4], .036 * k, .80)], cap0=True, cap1=True, mat=1)
        out.append(new_obj("LF_RopeEnd_" + s, bm, ["Rope", "Rope"], "Accessories", 30))
    return out

# ------------------------------------------------ arms: flared cuff, wraps, bead bracelets, glove plates
def beads(bm, surf, h, r, n=7, tilt=.006, ph=0.0):
    for i in range(n):
        a = 360 * i / n + ph; rr = r * (1.12 if i % 3 == 0 else .96); c = surf.at(a, h + tilt * math.cos(math.radians(a)), rr * .62); o = (c - surf.M @ V((*surf.row(h)[:2], h))).normalized(); z = (surf.M.to_3x3() @ Z).normalized(); s = o.cross(z)
        ring_ = lambda e, q: [c + z * e + (o * math.cos(t) + s * math.sin(t)) * q for t in (math.pi * j / 4 for j in range(8))]; loft(bm, [ring_(-.86 * rr, .42 * rr), ring_(-.36 * rr, .95 * rr), ring_(.36 * rr, .95 * rr), ring_(.86 * rr, .42 * rr)], cap0=True, cap1=True, mat=int(i % 3 == 0 and i > 0))
def build_forearms():
    out = []; EIGHT = [22.5 + 45 * i for i in range(8)]
    for s in "LR":
        k = 1 if s == "L" else -1; wr, el = at("hand_" + s.lower()), at("lowerarm_" + s.lower()); M = limb_frame(wr, el); bk = lambda h: .012 * smooth(h / .09)          # the bandaged forearm is thick right down to the beads
        B = Surf(rows((-.02, 0, 0, .030, .034, .036, 2.3), (.010, .001 * k, .001, .033, .038, .041, 2.3), (.040, .003 * k, .004, .040, .046, .050, 2.3), (.085, .005 * k, .008, .047, .054, .058, 2.3), (.160, .002 * k, .006, .047, .052, .054, 2.3), (.300, 0, 0, .046, .048, .048, 2.3)), M); az = [30 * i for i in range(12)]
        r = lambda h, e, t=0.0, p=0: [B.at(a, h + t * math.cos(math.radians(a - p)), e) for a in az]; bm = bmesh.new()
        loft(bm, [r(-.004, -.006), r(-.004, .002), r(.030, .0015, .010, 200), r(.032, .0050, .010, 200), r(.066, .0015, -.016, 60), r(.068, .0050, -.016, 60), r(.104, .002, .010, 160), r(.150, .000)], cap0=True, cap1=True); out.append(new_obj("LF_ArmWrap_" + s, bm, ["Band"], "Armor", 24))
        bm = bmesh.new(); beads(bm, B, .008, .0265, 7, .004 * k, 12 * k); out.append(new_obj("LF_Beads_" + s, bm, ["Bead", "Gold"], "Accessories", 52))
    wr, el = at("hand_r"), at("lowerarm_r"); M = limb_frame(wr, el); C = Surf(rows((0, 0, .002, 1, 1, 1, 2.0), (.4, 0, .002, 1, 1, 1, 2.0)), M); bm = bmesh.new()
    def r(h, rad, tilt=0.0, zig=0.0, wide=1.0):          # eight corners; tilt lifts the outer side, zig staggers the corners
        return [M @ V((math.sin(math.radians(a)) * rad * wide, .004 - math.cos(math.radians(a)) * rad, h - tilt * math.sin(math.radians(a)) + (zig if i % 2 else -zig))) for i, a in enumerate(EIGHT)]
    t = el - wr; L_ = t.length; hh = lambda f: L_ * f
    # cut from flat facets: rim with its border, one zigzag ridge low down, then in again to the band
    R = [r(hh(.300), .055), r(hh(.300), .066, .004), r(hh(.368), .071, .006), r(hh(.372), .067, .006), r(hh(.470), .095, .008, .017), r(hh(.725), .073, .012, .004), r(hh(.730), .076, .012, .004), r(hh(.795), .068, .014, .004), r(hh(.795), .056, .014, .004), r(hh(.600), .052, .008)]; paint = (1, 1, 1, 0, 0, 1, 1, 1, 0, 0)
    for i, (a, b) in enumerate(zip(R, R[1:] + R[:1])): loft(bm, [a, b], mat=paint[i])
    out.append(new_obj("LF_Cuff", bm, ["Band", "Gold"], "Armor", 12))
    def plate(bm):      # back of the glove, pointed towards the knuckles
        H_ = STANCE["hand_l"]; c = .0585; w = lambda x, y, u=0: H_ @ V((x + ARM_FIT["hand"] - ARM_FIT["in"], c + y, 1.4780 + ARM_FIT["lift"] - (x - .704) * .060 + u)); ridge_plate(bm, [w(.722, -.034), w(.722, .034), w(.764, .044, -.003), w(.800, .002, .002), w(.764, -.044, -.003)], [w(.730, 0, .006)], [(0, 5, 4), (5, 1, 2), (5, 2, 3), (4, 5, 3)], .009, 0, H_.to_3x3() @ Z, .0015)
    return out + both("LF_HandPlate", plate, ["Band"], "Armor", 14, bone="hand")

# ------------------------------------------------ shins and sandals
def build_shins():
    M, l = leg_frame(); out = []; az = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330]
    G_ = Surf(rows((.00, 0, -.004, .034, .038, .040, 2.2), (.08, 0, -.006, .032, .036, .038, 2.2), (.12, 0, -.005, .035, .038, .042, 2.2), (.18, 0, .000, .040, .042, .048, 2.2), (.26, 0, .006, .048, .047, .056, 2.2), (.34, -.006, .012, .062, .056, .062, 2.3), (.45, -.006, .016, .066, .062, .066, 2.3)), M)
    def shin(bm):          # linen strips crossing in front, a dark one between them
        q = lambda h, o, t, p=20: [G_.at(a, h + t * math.cos(math.radians(a - p)), o) for a in az]
        S_ = [(-.040, .004, 0, 0), (-.018, .003, 0, 0), (.004, .002, 0, 0), (.026, .001, 0, 0), (.050, 0, 0, 0), (.098, .001, .004, 0), (.100, .0055, .006, 0), (.146, .002, -.014, 0), (.148, .0065, -.016, 0), (.190, .002, .016, 0), (.192, .0065, .018, 1), (.214, .003, .018, 1), (.216, .0065, -.012, 0), (.262, .002, -.012, 0), (.264, .007, .004, 0), (.330, .003, 0, 0), (.42, 0, 0, 0)]; R = [q(h, o, t) for h, o, t, _ in S_]
        for i in range(len(R) - 1): loft(bm, R[i:i + 2], cap0=i == 0, cap1=i == len(R) - 2, mat=S_[i][3])
    out += both("LF_ShinWrap", shin, ["Wrap", "Band"], "Armor", 30, bone="calf")
    def tie(bm):          # faceted cloth roll above the ankle
        w = lambda a: .010 * math.sin(math.radians(3 * a + 40)); band(bm, G_, [0, 45, 90, 135, 180, 225, 270, 315], lambda a: .128 + w(a) * .5, lambda a: .080 + w(a) * .4, lambda a: .010, .014, bulge=.017)
    return out + both("LF_AnkleTie", tie, ["Band"], "Armor", 16, bone="calf")
def build_sandals():
    an, f, side = foot_frame(); g = V((an.x, an.y, 0)); w = lambda u, s, z: g + f * u + side * s + Z * (z + .0145)
    def sec(u, hw, zb, zt, tw=.46, bw=.80, c=0.0, e=0.0):
        hw, zt, zb = hw + e, zt + e, zb - e * .4; zm = zb + (zt - zb) * .40; return [w(u, c + hw * s, z) for s, z in ((-bw, zb), (bw, zb), (1, zm), (.80, zb + (zt - zb) * .74), (tw * .5, zt), (-tw * .5, zt), (-.80, zb + (zt - zb) * .74), (-1, zm))]
    FT = [(-.050, .030, .008, .112, .9), (-.020, .037, .006, .128, .6), (.030, .040, .006, .112, .5), (.070, .043, .006, .088, .5), (.110, .047, .006, .064, .55), (.142, .048, .006, .050, .6)]
    def at_u(u, e):
        for a, b in zip(FT, FT[1:]):
            if u <= b[0]: t = (u - a[0]) / (b[0] - a[0]); q = [lerp(x, y, t) for x, y in zip(a, b)]; return sec(u, q[1], q[2], q[3], q[4], e=e)
    def foot(bm):
        loft(bm, [sec(*q) for q in FT], cap0=True, cap1=True)          # the bandage of the shin runs down into it
        for s0, hw, l, z in ((-.0290, .0165, .204, .042), (-.0050, .0088, .194, .035), (.0115, .0082, .186, .032), (.0265, .0078, .176, .030), (.0400, .0072, .164, .027)): loft(bm, [sec(.128, hw, .006, z + .006, .6, .86, s0), sec(lerp(.128, l, .55), hw * 1.02, .006, z + .003, .6, .86, s0), sec(l - .008, hw * .92, .006, z - .006, .6, .86, s0), sec(l, hw * .70, .010, z - .014, .6, .86, s0)], cap0=True, cap1=True)
    out = both("LF_Foot", foot, ["Skin"], "Body", 28, bone="foot")
    def sole(bm):
        q = lambda z, e: [w(u, s + (e if s > 0 else -e), z) for u, s in ((-.064, -.024), (-.036, -.040), (.060, -.044), (.130, -.054), (.206, -.050), (.216, -.022), (.190, .040), (.150, .055), (.060, .045), (-.036, .040), (-.064, .024))]
        loft(bm, [q(-.0145, -.002), q(-.012, .001), q(.004, .002)], cap0=True, cap1=True)
    out += both("LF_Sole", sole, ["Sole"], "Armor", 24, bone="foot")
    def straps(bm):          # heel counter, instep strap, toe strap and the collar over the ankle, gold edges on the front ones
        def wrap(u0, u1, e, mat_, s0=0, s1=0): loft(bm, [at_u(u0, e * .3), at_u(u0, e), at_u(u1, e), at_u(u1, e * .3)], cap0=True, cap1=True, mat=mat_)
        loft(bm, [sec(-.057, .029, .008, .108, .9), at_u(-.050, .0055), at_u(-.020, .0055), at_u(.012, .0055), at_u(.012, .0015)], cap0=True, cap1=True); wrap(.040, .078, .0060, 0); wrap(.079, .086, .0068, 1); wrap(.098, .134, .0062, 0); wrap(.135, .141, .0070, 1)
        cir = lambda z, r1, r2, t0=0.0: [w(-.004 + t0 * math.cos(t) + r2 * math.cos(t), r1 * math.sin(t), z - .014 * max(0, math.cos(t))) for t in (i * math.pi / 4 for i in range(8))]
        loft(bm, [cir(.098, .034, .036), cir(.098, .043, .050), cir(.122, .041, .045), cir(.122, .032, .034)], cap0=True, cap1=True, mat=1)
    return out + both("LF_SandalStraps", straps, ["Band", "Gold"], "Armor", 24, bone="foot")
def build_gear():
    r = []
    for f in (build_drums, build_rope, build_forearms, build_shins, build_sandals): r += f()
    return r
