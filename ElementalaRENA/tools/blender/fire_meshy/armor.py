"""Bracers, wrist bands, hand plates, flame plate, greaves, knee plates, boots. Left side is authored, right side mirrored
(the reference is symmetric here), then placed on each side's own bones."""
def build_bracers():
    U, L, lu, ll, k = arm_frames("l")
    A = Surf(rows((.00, 0, 0, .030, .027, .027, 2.2), (.05, 0, 0, .031, .029, .029, 2.2), (.10, .001, 0, .036, .034, .036, 2.2), (.15, .001, 0, .044, .046, .046, 2.2), (.19, .000, 0, .049, .055, .057, 2.2), (.225, 0, 0, .050, .058, .058, 2.2), (.30, 0, 0, .062, .058, .058, 2.2)), L)
    hv = lambda v, x, y, o: A.hit(v, x, y, o)
    out = []
    # base bracer: closed sleeve of armour, narrow at the wrist
    def base(bm):
        az = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330]
        loft(bm, [[A.at(a, h, o) for a in az] for h, o in ((.016, -.012), (.018, .000), (.035, .003), (.07, .004), (.10, .003), (.135, .003), (.165, .003), (.165, -.006))], cap0=True, cap1=True)      # closed behind the hand, so no hole shows when the wrist bends
    out += both("FF_Bracer", base, ["Glove"], "Armor", 34, bone="lowerarm")
    # flared cuff bands on the inside of the elbow
    def cuff(bm):
        for (h0, h1, o, a0, a1) in ((.178, .216, .017, -178, 62), (.140, .176, .012, -170, 50)):
            o_ = [(a0, h0 + .012), (-90, h0 - .004), (-30, h0 + .006), (a1, h0 + .030), (a1, h1 + .020), (-30, h1 + .004), (-90, h1 - .006), (a0, h1 + .006)]
            panel(bm, A, o_, o, .008, 0, step=(26, .05), chamfer=.0018, shape=lambda a, h: .012 * max(0, -math.sin(math.radians(a))))
    out += both("FF_BracerCuff", cuff, ["Leather"], "Armor", bone="lowerarm")
    # long outer plate with a ridge down the forearm
    def plate(bm):
        o_ = [(90, .038), (52, .060), (34, .105), (26, .150), (40, .190), (90, .205), (140, .190), (158, .150), (148, .105), (128, .060)]
        panel(bm, A, o_, .012, .010, 0, .010, 1, .003, step=(32, .05), chamfer=.002, shape=lambda a, h: .010 * max(0, 1 - abs(a - 90) / 40) * min(1, h / .12))
    out += both("FF_BracerPlate", plate, ["Red", "Gold"], "Armor", 24, bone="lowerarm")
    # pointed elbow guard: tip above the elbow, arched lower edge
    def guard(bm):
        tip = hv(2, 325, 391, .030); o_ = [(92, tip[1] + .012), (48, .238), (20, .196), (26, .166), (58, .186), (92, .206), (124, .188), (154, .166), (162, .196), (134, .238)]
        panel(bm, A, o_, .021, .012, 0, step=(24, .04), chamfer=.003, shape=lambda a, h: .010 * max(0, 1 - abs(a - 92) / 45) - .004 * smooth((h - .205) / .08))
    out += both("FF_ElbowGuard", guard, ["Gold"], "Armor", 24, bone="lowerarm")
    def wrist(bm):
        az = [90, 125, 160, 195, 235, 270, 305, 345, 20, 55]
        up = {90: .072, 125: .056, 55: .056}; lo = {90: -.006, 125: .010, 55: .010}
        band(bm, A, az, [up.get(a, .048) for a in az], [lo.get(a, .012) for a in az], lambda a: .014 + .005 * (a == 90), .012)
    out += both("FF_WristBand", wrist, ["Gold"], "Armor", 24, bone="lowerarm")
    # plate over the back of the hand: widest just under the wrist band, narrowing to a flat edge at the knuckles, ridge down the middle
    def hand(bm):
        H = STANCE["hand_l"]; c = .0635; z = lambda x: 1.4775 - (x - .704) * .065; w = lambda x, y, up=0: H @ Vector((x, c + y, z(x) + up))
        rim = [w(.700, -.029), w(.700, .029), w(.738, .038, -.003), w(.792, .025, -.002), w(.806, .015), w(.806, -.017), w(.792, -.027, -.002), w(.738, -.038, -.003)]
        mid = [w(.700, 0, .007), w(.742, 0, .008), w(.806, -.001, .003)]
        ridge_plate(bm, rim, mid, [(0, 8, 9, 7), (8, 1, 2, 9), (9, 2, 3, 10), (10, 3, 4), (9, 10, 6, 7), (10, 5, 6)], .009, 0, (H.to_3x3() @ Z), .0015)
    out += both("FF_HandPlate", hand, ["Glove"], "Armor", 20, bone="hand")
    return out

def build_flame_plate():
    """Flame emblem on the left drape: a flat flame laid on the cloth and a thicker one standing off its edge (outlines from view 7)."""
    from mathutils.bvhtree import BVHTree
    me = bpy.data.objects["FF_Cape"].data; tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    a, b, c = T(v1=(535, 273), v7=(298, 241)), T(v1=(538, 306), v7=(298, 277)), T(v1=(505, 309), v7=(247, 280)); n = (b - a).cross(c - a).normalized()
    if n.y > 0: n = -n
    def on(x, y, d, free):
        o, r = ray(7, x, y); t = tree.ray_cast(o, r)[3]; p = (a - o).dot(n) / r.dot(n)
        if not free and (t is None or t > p + .03): return tree.find_nearest(o + r * p)[0] + n * d      # just past the cloth's edge
        t = p if t is None else min(t, p) if free else t
        return o + r * t + n * d
    out = []
    for name, poly, d, t, ch, free in (("FF_FlameInlay", [(272, 253), (258, 263), (246, 280), (250.5, 294), (242, 318), (237, 347), (258, 311), (264, 288), (259, 272), (263, 260)], .006, .012, .0015, False),
                                       ("FF_FlamePlate", [(296, 241), (295, 266), (298, 277), (279, 305), (257, 311), (264, 288), (276, 276), (283, 265), (289, 250)], .013, .016, .003, True)):
        v2, _, f2, *_ = delaunay_2d_cdt([Vector(p) for p in poly], [(i, (i + 1) % len(poly)) for i in range(len(poly))], [], 1, 1e-6)
        m = [min(range(len(poly)), key=lambda i: (Vector(poly[i]) - q).length) for q in v2]; fs = [tuple(m[i] for i in f) for f in f2]; pts = [on(x, y, d, free) for x, y in poly]
        x, y, z = (pts[i] for i in fs[0][:3])
        if (y - x).cross(z - x).dot(n) < 0: fs = [tuple(reversed(f)) for f in fs]
        bm = bmesh.new(); thick(bm, pts, fs, t, 0, [n] * len(pts), ch); out.append(new_obj(name, bm, ["Orange"], "Armor", 24))
    return out

def build_legs():
    M, l = leg_frame(); out = []
    G = Surf(rows((.06, .000, -.008, .034, .040, .040, 2.2), (.12, .000, -.006, .032, .036, .040, 2.2), (.18, -.002, .002, .033, .036, .042, 2.2), (.26, -.004, .008, .046, .044, .050, 2.2),
                  (.33, -.008, .012, .060, .054, .060, 2.3), (.38, -.008, .014, .068, .062, .068, 2.3), (.45, -.008, .016, .072, .068, .072, 2.3)), M)
    H = lambda v, x, y, o=0.0: G.hit(v, x, y, o)
    def shin(bm):
        az = [0, 28, 58, 90, 122, 152, 180, 208, 238, 270, 302, 332]; loft(bm, [[G.at(a, h) for a in az] for h in (.02, .06, .12, .18, .26, .33, .38, .44)], cap0=True, cap1=True)
    out += both("FF_Greave", shin, ["Boot"], "Armor", 38, bone="calf")
    def front(bm):      # narrow shin plate running from the knee to the ankle band
        panel(bm, G, [(-26, .375), (-20, .26), (-15, .165), (14, .160), (22, .26), (34, .375)], .003, .007, 0, step=(40, .09), chamfer=.0018)
    out += both("FF_ShinPlate", front, ["Boot"], "Armor", 24, bone="calf")
    def fin(bm):        # winged plate on the outside of the shin
        o_ = [H(2, 326, 770, .012), H(2, 344, 801, .010), H(2, 330, 809, .008), H(2, 321, 822, .006), H(2, 320, 856, .006), H(2, 312, 836, .008), H(2, 304, 800, .010), H(2, 308, 787, .012)]
        panel(bm, G, o_, .014, .010, 0, step=(24, .06), chamfer=.002, shape=lambda a, h: .024 * smooth((h - .33) / .07))
    out += both("FF_ShinFin", fin, ["Gold"], "Armor", 24, bone="calf")
    def knee(bm):
        az = [0, 35, 70, 105, 140, 180, 220, 255, 285, 325]
        top = [.392, .400, .415, .425, .432, .432, .428, .412, .400, .392]; bot = [.350, .352, .366, .372, .368, .362, .356, .350, .350, .352]
        band(bm, G, az, top, bot, lambda a: .018 + (.010 if 90 < a < 200 else 0), .016)
    out += both("FF_KneeBand", knee, ["Leather"], "Armor", 26, bone="calf")
    def kplate(bm):     # knee diamond: a ridge from the top point to the bottom point, notched sides
        top = T(v1=(517, 679), v7=(255, 675), v6=(493, 630), v2=(273, 735)); bot = T(v1=(533, 732), v7=(281, 738), v6=(490, 681), v2=(293, 804)); rd = T(v1=(525, 693), v7=(251, 688), v6=(503, 641), v2=(262, 748))
        ax = bot - top; sd = (Matrix.Rotation(math.radians(TOE * .5), 3, "Z") @ X); fw = ax.cross(sd).normalized(); fw = fw if fw.y < 0 else -fw
        base = lambda t: top.lerp(bot, t); lift = (rd - top).dot(fw)
        P_ = lambda t, x, d: base(t) + sd * x + fw * (lift + d)
        side_ = [(.36, .034, -.030), (.55, .021, -.026), (.72, .025, -.024)]
        rim = [top] + [P_(t, -x, d) for t, x, d in side_] + [bot] + [P_(t, x, d) for t, x, d in side_[::-1]]
        ridge_plate(bm, rim, [rd, P_(.55, 0, -.004), P_(.72, 0, -.008)], [(0, 1, 8), (1, 2, 9, 8), (2, 3, 10, 9), (3, 4, 10), (4, 5, 10), (5, 6, 9, 10), (6, 7, 8, 9), (7, 0, 8)], .013, 0, None, .002)
    out += both("FF_KneePlate", kplate, ["Gold"], "Armor", 18, bone="calf")
    def ankle(bm):
        az = [8, 45, 90, 135, 180, 225, 270, 325]
        band(bm, G, az, [.180, .158, .148, .146, .146, .146, .148, .156], [.134, .124, .112, .110, .110, .110, .114, .122], lambda a: .012 + .006 * (a == 8), .012)
    out += both("FF_AnkleBand", ankle, ["Red"], "Armor", 24, bone="calf")
    return out

def build_boots():
    an, f, side = foot_frame(); g = Vector((an.x, an.y, 0)); w = lambda u, s, z: g + f * (u * (.87 if u > 0 else .95)) + side * s + Z * (z * .95 + FLOOR + .003); out = []
    def sec(u, hw, zb, zt, c=0.0, tw=.62, bw=.80):       # eight-sided foot section, flat top and sole
        zm = zb + (zt - zb) * .42
        return [w(u, c + hw * s, z) for s, z in ((-bw, zb), (bw, zb), (1, zb + (zm - zb) * .5), (.94, zm + (zt - zm) * .35), (tw, zt), (-tw, zt), (-.94, zm + (zt - zm) * .35), (-1, zb + (zm - zb) * .5))]
    def foot(bm):
        loft(bm, [sec(-.054, .024, .052, .118, tw=.8), sec(-.046, .032, .046, .134), sec(-.012, .037, .040, .148), sec(.030, .045, .033, .134), sec(.075, .049, .020, .112), sec(.130, .054, .010, .088), sec(.172, .053, .010, .075, .001), sec(.212, .048, .015, .066, .003)], cap0=True, cap1=True)
        G2 = [(.09, .034, .036, -.012), (.13, .032, .034, -.007), (.185, .029, .029, .003)]      # shaft up into the greave
        loft(bm, [[w(u0 + r2 * math.cos(t), r1 * math.sin(t), z) for t in (i * math.pi / 4 + .39 for i in range(8))] for z, r1, r2, u0 in G2], cap0=True, cap1=True)
    out += both("FF_Boot", foot, ["Boot"], "Armor", 40, bone="foot")
    def toe(bm):
        loft(bm, [sec(.200, .0520, .012, .0745, .002, .74, .86), sec(.226, .0480, .013, .0705, .003, .74, .86), sec(.274, .035, .045, .051, .005, .92, .95)], cap0=True, cap1=True)
    out += both("FF_ToeCap", toe, ["Sole"], "Armor", 14, bone="foot")
    def heel(bm):
        q = lambda u0, u1, hw, z: [w(u0, -hw * .7, z), w(u0 + .012, -hw, z), w(u1, -hw, z), w(u1, hw, z), w(u0 + .012, hw, z), w(u0, hw * .7, z)]
        loft(bm, [q(-.072, -.002, .043, .016), q(-.066, .004, .041, .060)], cap0=True, cap1=True)
    out += both("FF_Heel", heel, ["Sole"], "Armor", 24, bone="foot")
    def counter(bm):    # the shoe's low, smooth back: a shell around the heel that ends in one clean edge under the ankle band
        A = [-100, -70, -38, 0, 38, 70, 100]; q = lambda z, ru, rs: [w(-.016 - ru * math.cos(math.radians(a)), rs * math.sin(math.radians(a)), z) for a in A]
        P = q(.056, .055, .046) + q(.095, .054, .047) + q(.148, .045, .041); n = len(A)
        thick(bm, P, [(r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i) for r in range(2) for i in range(n - 1)][::1], .007, 0, [(p - w(-.012, 0, p.z)).normalized() for p in P])
    out += both("FF_HeelGuard", counter, ["Boot"], "Armor", 34, bone="foot")
    def plate(bm):      # saddle plate: medial, top and lateral facet, with a tab behind it on each side
        rear = [w(.047, -.062, .080), w(.062, -.034, .137), T(v1=(556, 824), v2=(309, 917.5), v7=(311, 842)), T(v2=(336, 956), v7=(341, 870))]
        front = [w(.101, -.062, .066), w(.120, -.034, .108), T(v1=(565, 845), v2=(290, 937.5), v7=(297.5, 865)), T(v1=(582.5, 856.7), v2=(317.5, 968), v7=(329, 887.5))]
        ridge_plate(bm, rear + front, [], [(i, i + 4, i + 5, i + 1) for i in range(3)], .012, 0, None, .002)
        for s_ in (1, -1):
            q = [w(.036, s_ * .041, .132), w(.012, s_ * .043, .146), w(-.026, s_ * .044, .112), w(.018, s_ * .051, .084)]
            thick(bm, q, [(0, 1, 2, 3) if s_ < 0 else (3, 2, 1, 0)], .008, 0, [side * s_] * 4, .0018)
    out += both("FF_FootPlate", plate, ["Gold"], "Armor", 20, bone="foot")
    return out

def build_armor():
    r = []
    for f in (build_bracers, build_flame_plate, build_legs, build_boots): r += f()
    return r
