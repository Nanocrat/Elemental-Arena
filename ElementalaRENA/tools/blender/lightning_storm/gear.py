"""The thunder ring on his back, drum buckle, coil bracer, wrist wraps, tuning-fork shin guards, split-toe boots."""
OCT = [math.pi / 8 + i * math.pi / 4 for i in range(8)]
RC, RR, TILT = V((0, .232, 1.480)), .290, math.radians(9)
RN = V((0, math.cos(TILT), -math.sin(TILT))); RU = V((0, math.sin(TILT), math.cos(TILT)))          # the ring's facing (backwards) and its up
def rp(th, r, d=0.0): t = math.radians(th); return RC + X * (math.sin(t) * r) + RU * (math.cos(t) * r) + RN * d
def disc(c, u, v, n, r, d): return [c + (u * math.cos(t) + v * math.sin(t)) * r + n * d for t in OCT]
BOLT = [(.10, 1.0), (-.52, .02), (-.06, .06), (-.30, -1.0), (.52, .20), (.04, .16), (.42, .92)]
def bolt(bm, c, u, v, n, s, d, t, mat=0):
    P = [c + (u * x + v * y) * s + n * d for x, y in BOLT]; v2, _, f2, *_ = delaunay_2d_cdt([Vector(p) for p in BOLT], [(i, (i + 1) % 7) for i in range(7)], [], 1, 1e-6); fs = [tuple(f) for f in f2]
    a, b, e = (P[i] for i in fs[0][:3]); fs = fs if (b - a).cross(e - a).dot(n) > 0 else [f[::-1] for f in fs]; thick(bm, P, fs, t, mat, [n] * 7)
def drum(bm, c, u, v, n, r, dp, front=True):
    """Octagonal barrel: lacquer body (0), gold hoops (1), hide heads (2), bolt (3)."""
    q = lambda s, d: disc(c, u, v, n, r * s, d)
    loft(bm, [q(.80, -dp), q(.92, -dp), q(1.0, 0), q(.92, dp), q(.80, dp)], cap0=True, cap1=True)
    for k in (1, -1): R = [q(.76, dp * 1.02 * k), q(.76, dp * 1.22 * k), q(.98, dp * 1.22 * k), q(1.03, dp * .80 * k), q(.90, dp * .70 * k)]; loft(bm, R + [R[0]], mat=1); loft(bm, [q(.80, dp * .9 * k), q(.80, dp * 1.12 * k)], cap0=True, cap1=True, mat=2)
    bolt(bm, c, u, v, n, r * .58, dp * 1.12 + .004, .006, 3)
    if front: bolt(bm, c, -u, v, -n, r * .58, dp * 1.12 + .004, .006, 3)
DRUMS = (62, 106, 150, 210, 254, 298)
def build_ring():
    out = []; bm = bmesh.new(); th = [28 + (360 - 56) * i / 22 for i in range(23)]; w, d = .013, .011
    loft(bm, [[rp(t, RR - w, -d), rp(t, RR + w, -d), rp(t, RR + w, d), rp(t, RR - w, d)] for t in th], cap0=True, cap1=True); out.append(new_obj("LF_Ring", bm, ["Navy"], "Armor", 30)); bm = bmesh.new()
    for k in (1, -1):         # the open ends: magnet poles with a pointed finial
        q = lambda t, a, b, e: [rp(t * k, RR - a, -e), rp(t * k, RR + b, -e), rp(t * k, RR + b, e), rp(t * k, RR - a, e)]
        loft(bm, [q(42, .020, .020, .017), q(40, .024, .024, .020), q(29, .024, .024, .020), q(27, .020, .020, .017)], cap0=True, cap1=True); e = [rp(t * k, r, s) for t, r, s in ((38, RR + .020, -.012), (30, RR + .020, -.012), (30, RR + .020, .012), (38, RR + .020, .012))]
        loft(bm, [e], cap0=True, tip=rp(19 * k, RR + .092)); 
        for t in (84, 128): loft(bm, [q(t - 5, .019, .019, .016), q(t + 5, .019, .019, .016)], cap0=True, cap1=True)
    out.append(new_obj("LF_RingPoles", bm, ["Gold"], "Armor", 20)); bm = bmesh.new()
    for t in DRUMS: a = math.radians(t); drum(bm, rp(t, RR), X, RU, RN, .062, .030)
    out.append(new_obj("LF_RingDrums", bm, ["Drum", "Gold", "Paper", "Navy"], "Armor", 24))
    # hub between the shoulder blades and the three arms that hold the ring
    bm = bmesh.new(); hub = RC - RN * .030; q = lambda s, e: disc(hub, X, RU, RN, s, e); loft(bm, [q(.040, -.085), q(.060, -.050), q(.060, .010), q(.046, .022)], cap0=True, cap1=True)
    for t in (84, 180, 276):
        a = math.radians(t); u = X * math.sin(a) + RU * math.cos(a); s = RN.cross(u); f = lambda r, w, e0, e1: [hub + u * r - s * w + RN * e0, hub + u * r + s * w + RN * e0, hub + u * r + s * w + RN * e1, hub + u * r - s * w + RN * e1]
        loft(bm, [f(.045, .018, -.020, .004), f(.16, .010, -.006, .012), f(RR, .013, .018, .036)], cap0=True, cap1=True)
    out.append(new_obj("LF_RingMount", bm, ["Gold"], "Armor", 24)); bm = bmesh.new(); loft(bm, [disc(hub, X, RU, RN, .034, .016), disc(hub, X, RU, RN, .026, .030)], cap0=True, cap1=True); out.append(new_obj("LF_RingCore", bm, ["Spark"], "Armor", 20))
    # the live spark across the gap
    e = RC + RU * (RR * math.cos(math.radians(27))); xs = [(-.128, 0), (-.078, .030), (-.066, -.012), (-.016, .026), (.006, -.022), (.052, .020), (.070, -.018), (.128, 0)]; wd = [.004, .010, .010, .012, .012, .010, .010, .004]; bm = bmesh.new()
    P = [e + X * x + RU * (z + a) for (x, z), a in zip(xs, wd)] + [e + X * x + RU * (z - a) for (x, z), a in zip(xs, wd)]; f = [(i, i + 1, i + 9, i + 8) for i in range(7)]; f = f if (P[1] - P[0]).cross(P[8] - P[0]).dot(RN) > 0 else [t[::-1] for t in f]
    thick(bm, P, f, .012, 0, [RN] * 16); out.append(new_obj("LF_RingSpark", bm, ["Spark"], "Armor", 10)); return out
def build_buckle():
    c = HIP.at(0, 1.118, .058); bm = bmesh.new(); drum(bm, c, X, Z, -Y, .052, .016, False); return [new_obj("LF_Buckle", bm, ["Drum", "Gold", "Paper", "Spark"], "Accessories", 24)]
def build_forearms():
    up, lo, lu, ll, k = arm_surfs("l"); out = []; az = AZ10; bm = bmesh.new(); r = lambda h, e, s=lo: [s.at(a, h, e) for a in az]
    loft(bm, [r(.012, -.010), r(.012, .008), r(.045, .010), r(.176, .012), r(.206, .014), r(.206, -.008)], cap0=True, cap1=True); out.append(new_obj("LF_CoilSleeve", bm, ["Navy"], "Armor", 40)); bm = bmesh.new()
    for i in range(6): band(bm, lo, az, lambda a: .067 + i * .019 + .004 * math.cos(math.radians(a)), lambda a: .053 + i * .019 + .004 * math.cos(math.radians(a)), .012, .010, bulge=.018)
    out.append(new_obj("LF_Coil", bm, ["Copper"], "Armor", 50)); bm = bmesh.new(); band(bm, lo, az, lambda a: .048, lambda a: .014, .017, .012); band(bm, lo, az, lambda a: .206 + .022 * max(0, math.sin(math.radians(a))), lambda a: .172, .022, .014)
    out.append(new_obj("LF_CoilCaps", bm, ["Gold"], "Armor", 24))
    H = STANCE["hand_l"]; c = .0585; w = lambda x, y, u=0: H @ V((x, c + y, 1.4780 - (x - .704) * .060 + u)); bm = bmesh.new()
    ridge_plate(bm, [w(.716, -.026), w(.716, .026), w(.770, .036, -.003), w(.806, .012), w(.822, -.002, .002), w(.806, -.018), w(.770, -.036, -.003)], [w(.722, 0, .010), w(.774, -.001, .010)], [(0, 7, 8, 6), (7, 1, 2, 8), (8, 2, 3, 4), (6, 8, 4, 5)], .010, 0, H.to_3x3() @ Z, .0018); out.append(new_obj("LF_HandPlate", bm, ["Gold"], "Armor", 14))
    up, lo, lu, ll, k = arm_surfs("r"); bm = bmesh.new()
    for i, (h, t) in enumerate(((.006, .004), (.024, -.004), (.042, .004))): band(bm, lo, az, lambda a: h + .024 + t * math.sin(math.radians(a)), lambda a: h + t * math.sin(math.radians(a)), .004 + .002 * (i % 2), .008)
    return out + [new_obj("LF_WristWrap", bm, ["Wrap"], "Clothing", 30)]
def build_shins():
    M, l = leg_frame(); out = []; az = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330]
    G_ = Surf(rows((.00, 0, -.004, .040, .042, .044, 2.2), (.08, 0, -.006, .036, .040, .042, 2.2), (.14, 0, -.004, .036, .039, .042, 2.2), (.20, -.002, .002, .040, .041, .048, 2.2), (.26, -.004, .008, .050, .048, .056, 2.2), (.33, -.008, .012, .062, .056, .062, 2.3), (.38, -.008, .014, .069, .063, .069, 2.3), (.45, -.008, .016, .072, .068, .072, 2.3)), M)
    def shin(bm):
        q = lambda h, o, t: [G_.at(a, h + t * math.cos(math.radians(a - 20)), o) for a in az]
        _, fs = loft(bm, [q(.01, 0, 0), q(.08, 0, 0), q(.118, .001, .004), q(.120, .0055, .004), q(.158, .002, -.006), q(.160, .0060, -.006), q(.198, .002, .008), q(.201, .0065, .008), q(.242, .002, -.004), q(.245, .0065, -.004), q(.30, .001, 0), q(.37, 0, 0), q(.44, 0, 0)], cap0=True, cap1=True)
        for f in fs[-25:-2] + fs[-1:]: f.material_index = 1
    out += both("LF_ShinWrap", shin, ["Wrap", "Navy"], "Armor", 34, bone="calf")
    def fork(bm):
        o = [(-9, .085), (9, .085), (20, .150), (40, .205), (42, .330), (30, .420), (18, .330), (14, .250), (-14, .250), (-18, .330), (-30, .420), (-42, .330), (-40, .205), (-20, .150)]
        panel(bm, G_, o, .016, .012, 0, step=(16, .05), chamfer=.002, shape=lambda a, h: .010 * smooth((h - .30) / .10) + .006 * max(0, 1 - abs(a) / 24) * (h < .24))
    out += both("LF_ShinFork", fork, ["Gold"], "Armor", 18, bone="calf")
    def knee(bm): band(bm, G_, az, lambda a: .372 + .012 * (1 - math.cos(math.radians(a))) / 2, lambda a: .338 + .012 * (1 - math.cos(math.radians(a))) / 2, .010, .014)
    out += both("LF_KneeTie", knee, ["Navy"], "Clothing", 30, bone="calf")
    def coil(bm):
        for i in range(2): band(bm, G_, az, lambda a: .102 + i * .014, lambda a: .092 + i * .014, .010, .012, bulge=.016)
    return out + both("LF_AnkleCoil", coil, ["Copper"], "Armor", 40, bone="calf")
def build_boots():
    an, f, side = foot_frame(); g = V((an.x, an.y, 0)); w = lambda u, s, z: g + f * u + side * s + Z * (z + .0145)
    def sec(u, hw, zb, zt, tw=.46, bw=.80, c=0.0):
        zm = zb + (zt - zb) * .40; return [w(u, c + hw * s, z) for s, z in ((-bw, zb), (bw, zb), (1, zm), (.80, zb + (zt - zb) * .74), (tw * .5, zt), (-tw * .5, zt), (-.80, zb + (zt - zb) * .74), (-1, zm))]
    def boot(bm):
        loft(bm, [sec(-.050, .034, .028, .140, .9), sec(-.020, .041, .012, .150), sec(.030, .044, .008, .142), sec(.070, .047, .006, .120), sec(.110, .050, .005, .094), sec(.150, .050, .005, .076), sec(.172, .048, .005, .068)], cap0=True, cap1=True)
        loft(bm, [[w(-.004 + r2 * math.cos(t), r1 * math.sin(t), z) for t in OCT] for z, r1, r2 in ((.09, .038, .042), (.14, .044, .047), (.175, .045, .048))], cap0=True, cap1=True)
        loft(bm, [sec(.160, .0190, .005, .068, .5, .8, -.029), sec(.205, .0185, .006, .058, .5, .8, -.028), sec(.236, .013, .012, .042, .7, .9, -.026)], cap0=True, cap1=True)           # big toe on its own
        loft(bm, [sec(.160, .0280, .005, .066, .5, .8, .0205), sec(.196, .0265, .006, .054, .5, .8, .0200), sec(.222, .019, .012, .040, .7, .9, .0170)], cap0=True, cap1=True)
    out = both("LF_Boot", boot, ["Boot"], "Armor", 26, bone="foot")
    def sole(bm):
        q = lambda z, e: [w(u, s + (e if s > 0 else -e), z) for u, s in ((-.062, -.022), (-.030, -.038), (.080, -.044), (.150, -.050), (.222, -.040), (.216, .032), (.150, .048), (.080, .044), (-.030, .038), (-.062, .022))]
        loft(bm, [q(.000, -.001), q(.002, .002), q(.012, .002)], cap0=True, cap1=True)
    out += both("LF_Sole", sole, ["Cloth"], "Armor", 24, bone="foot")
    def strap(bm): loft(bm, [sec(.050, .051, .002, .137), sec(.086, .053, -.001, .116)], cap0=True, cap1=True)
    return out + both("LF_BootStrap", strap, ["Gold"], "Armor", 24, bone="foot")
def build_gear():
    r = []
    for f in (build_ring, build_buckle, build_forearms, build_shins, build_boots): r += f()
    return r
