"""Pauldron, shoulder guards, bracers, wrist bands, hand plates, knee and ankle plates, wrapped shins, pointed boots."""
def build_shoulders():
    out = []; V = Vector
    # left pauldron: a plate over the shoulder that comes to a corner in front, outside and behind
    P = [F(465, 239, -.092), T(v1=(480, 249), v2=(225, 263)), S(244, 241, .246), T(v1=(520, 219), v4=(178, 231)) + V((.006, 0, .003)), S(300, 240, .250), T(v4=(187, 270), v2=(310, 258)), F(230, 262, .112, 4), F(478, 212, -.070), V((.200, .046, 1.622)), F(222, 226, .112, 4)]
    f = [(0, 1, 7), (1, 2, 7), (2, 3, 8, 7), (3, 4, 9, 8), (4, 5, 9), (5, 6, 9)]; f = f if (P[1] - P[0]).cross(P[7] - P[0]).y < 0 else [q[::-1] for q in f]
    bm = bmesh.new(); ridge_plate(bm, P, [], f, .014, 0, None, .0025); out.append(new_obj("SF_Pauldron", bm, ["Light"], "Armor", 16))
    # his right shoulder has no plate: the cloth itself makes the square corner
    q = [T(v1=(316, 210), v3=(204, 193)), T(v1=(311, 252), v3=(230, 238)), T(v4=(385, 270), v3=(176, 236)), T(v1=(309, 254), v3=(204, 242)), T(v1=(355, 226), v3=(236, 206)), T(v1=(334, 203), v3=(205, 186)),
         T(v4=(349, 225), v3=(172, 202)), T(v1=(347, 244), v3=(238, 244)), T(v4=(357, 268), v3=(170, 246)), T(v1=(334, 238), v3=(229, 214))]
    bm = bmesh.new(); bmesh.ops.convex_hull(bm, input=[bm.verts.new(p) for p in q]); bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    out.append(new_obj("SF_ShoulderCap", bm, ["Suit"], "Clothing", 10))
    def guard(bm):      # flared collar under the shoulder cap: notched up in the middle, pointed at the outside
        x = .262; top = [T(v1=(484, 250), v2=(237, 247)), S(255, 272, x), S(272, 262, x + .004), S(293, 270, x), T(v4=(200, 268), v2=(309, 252))]; tip = T(v1=(531, 278), v4=(168, 291))
        lo0, lo1 = T(v1=(497, 276), v2=(232, 290)), T(v4=(188, 294), v2=(312, 291)); low = [lo0, lo0.lerp(tip, .55) + V((.004, -.012, 0)), tip, lo1.lerp(tip, .55) + V((.004, .012, 0)), lo1]
        ridge_plate(bm, top + low, [], [(i, i + 5, i + 6, i + 1) for i in range(4)], .011, 0, None, .002)
    return out + both("SF_ShoulderGuard", guard, ["Metal"], "Armor", 16, bone="upperarm")
def build_bracers():
    U, L, lu, ll, k = arm_frames("l"); out = []
    A = Surf(rows((.00, 0, 0, .031, .029, .029, 2.2), (.05, 0, 0, .034, .034, .034, 2.2), (.10, .001, 0, .038, .040, .042, 2.2), (.15, .001, 0, .044, .048, .048, 2.2), (.20, .002, 0, .050, .054, .056, 2.2), (.26, .004, 0, .056, .058, .060, 2.2), (.36, .004, 0, .056, .058, .060, 2.2)), L)
    h2 = lambda off, *q: hits(A, off, *((2, x, y) for x, y in q))
    def base(bm):
        az = [0, 36, 72, 108, 144, 180, 216, 252, 288, 324]; loft(bm, [[A.at(a, h, o) for a in az] for h, o in ((.016, -.012), (.018, .001), (.055, .003), (.058, .0055), (.105, .003), (.108, .0055), (.165, .003), (.165, -.006))], cap0=True, cap1=True)
    out += both("SF_Bracer", base, ["Band"], "Armor", 40, bone="lowerarm")
    def cuff(bm):       # broad band round the inside of the elbow
        o = [(-176, .176), (-120, .164), (-60, .166), (-12, .176), (40, .190), (40, .222), (-12, .214), (-60, .204), (-120, .204), (-176, .214)]
        panel(bm, A, o, .014, .010, 0, step=(26, .05), chamfer=.002, shape=lambda a, h: .008 * max(0, math.sin(math.radians(-a))))
    out += both("SF_BracerCuff", cuff, ["Strap"], "Armor", 18, bone="lowerarm")
    def plate(bm):      # forearm plate, ridge down the middle, running under the elbow guard
        o = h2(.012, (258, 379), (243, 405), (236, 428), (234, 442), (252, 446), (268, 440), (273, 418), (268, 398)); panel(bm, A, o, .012, .010, 0, step=(24, .04), chamfer=.002, shape=lambda a, h: .012 * max(0, 1 - abs(a - 92) / 46))
    out += both("SF_ForearmPlate", plate, ["Metal"], "Armor", 16, bone="lowerarm")
    def guard(bm):      # elbow spike over an arched lower edge
        o = h2(.024, (264, 334), (246, 366), (234, 386), (230, 409), (240, 384), (259, 363), (271, 380), (277, 417), (288, 396), (289, 384), (277, 360)); ct = o[0][0]
        panel(bm, A, o, .026, .012, 0, step=(22, .035), chamfer=.0025, shape=lambda a, h: .012 * max(0, 1 - abs(a - ct) / 40) + .050 * smooth((h - .235) / .09))
    out += both("SF_ElbowGuard", guard, ["Light"], "Armor", 16, bone="lowerarm")
    def wrist(bm):
        az = [92, 135, 180, 225, 270, 315, 0, 48]; up = [.074, .046, .040, .040, .040, .040, .042, .050]; lo = [.030, .004, .008, .008, .008, .008, .006, .002]; band(bm, A, az, up, lo, lambda a: .016 + .010 * (a == 92), .013)
    out += both("SF_WristBand", wrist, ["Metal"], "Armor", 18, bone="lowerarm")
    def hand(bm):       # pointed plate on the back of the hand, notched towards the wrist
        H = STANCE["hand_l"]; c = .0585; z = lambda x: 1.4780 - (x - .704) * .060; w = lambda x, y, up=0: H @ Vector((x, c + y, z(x) + up))
        rim = [w(.722, -.022, .004), w(.744, .002, .012), w(.728, .034, .004), w(.786, .049, -.004), w(.822, -.002, .004), w(.768, -.054, -.004)]
        ridge_plate(bm, rim, [], [(0, 1, 4, 5), (1, 2, 3, 4)], .009, 0, H.to_3x3() @ Z, .0018)
    return out + both("SF_HandPlate", hand, ["Light"], "Armor", 12, bone="hand")
def build_legs():
    M, l = leg_frame(); out = []
    G = Surf(rows((.00, 0, -.004, .044, .044, .046, 2.2), (.08, 0, -.004, .041, .041, .043, 2.2), (.14, 0, -.004, .040, .040, .042, 2.2), (.18, 0, -.002, .045, .044, .050, 2.2), (.24, -.002, .002, .058, .060, .070, 2.2), (.30, -.004, .004, .067, .068, .079, 2.2), (.37, -.004, .006, .070, .066, .076, 2.2), (.45, -.004, .008, .072, .066, .074, 2.2)), M)
    def shin(bm):       # calf and three wrapped layers, each lapping over the one below
        az = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330]; q = lambda h, o, t: [G.at(a, h + t * math.cos(math.radians(a - 20)), o) for a in az]
        loft(bm, [q(.01, 0, 0), q(.08, 0, 0), q(.125, 0, 0), q(.127, .0045, .004), q(.158, .002, -.006), q(.160, .0060, -.006), q(.192, .002, .010), q(.195, .0065, .010), q(.25, .003, .004), q(.30, 0, 0), q(.37, 0, 0), q(.44, 0, 0)], cap0=True, cap1=True)
    out += both("SF_Greave", shin, ["Band"], "Armor", 34, bone="calf")
    def knee(bm):       # band under the knee that drops into a spike down the shin
        az = [14, 44, 74, 104, 140, 180, 220, 256, 290, 324]; top = [.318, .352, .372, .384, .396, .400, .392, .380, .368, .346]; bot = [.204, .282, .318, .332, .338, .340, .338, .334, .324, .286]
        band(bm, G, az, top, bot, lambda a: .013 + .020 * (a == 14), .014)
    out += both("SF_KneeBand", knee, ["Metal"], "Armor", 16, bone="calf")
    def diamond_(bm):   # four-sided plate on the gathered cloth above it
        q = lambda x, y, d: F(829 - x, y, d); P = [q(321, 622, -.074), q(299, 641, -.026), q(311, 666, -.052), q(346, 640, -.038)]; c = q(316, 640, -.076)
        ridge_plate(bm, P, [c], [(0, 4, 1), (1, 4, 2), (2, 4, 3), (3, 4, 0)][::1] if (P[0] - c).cross(P[1] - c).y > 0 else [(1, 4, 0), (2, 4, 1), (3, 4, 2), (0, 4, 3)], .012, 0, None, .0015)
    out += both("SF_KneePlate", diamond_, ["Metal"], "Armor", 10, bone="calf")
    def ankle(bm):      # front plate and back plate meeting in a V on each side
        az = [14, 58, 100, 118, 150, 180, 212, 250, 272, 318]; top = [.112, .074, .030, .052, .072, .068, .070, .046, .026, .070]; bot = [.066, .012, -.030, -.012, .006, .010, .006, -.014, -.034, .008]
        R_ = {14: .042, 58: .036, 100: .026, 118: .022, 150: .026, 180: .026, 212: .026, 250: .020, 272: .022, 318: .032}; band(bm, G, az, top, bot, lambda a: R_[a], .012)
    return out + both("SF_AnklePlate", ankle, ["Metal"], "Armor", 16, bone="calf")
def build_boots():
    an, f, side = foot_frame(); g = Vector((an.x, an.y, 0)); w = lambda u, s, z: g + f * u + side * s + Z * (z + .0145); out = []
    def sec(u, hw, zb, zt, tw=.46, bw=.80, c=0.0):
        zm = zb + (zt - zb) * .40; return [w(u, c + hw * s, z) for s, z in ((-bw, zb), (bw, zb), (1, zm), (.80, zb + (zt - zb) * .74), (tw * .5, zt), (-tw * .5, zt), (-.80, zb + (zt - zb) * .74), (-1, zm))]
    def boot(bm):
        loft(bm, [sec(-.050, .034, .030, .150, .9), sec(-.020, .042, .016, .158), sec(.030, .046, .006, .152), sec(.070, .049, .000, .134), sec(.104, .052, -.004, .103), sec(.106, .049, -.004, .097), sec(.132, .051, -.005, .084)], cap0=True, cap1=True)
        loft(bm, [[w(-.004 + r2 * math.cos(t), r1 * math.sin(t), z) for t in (i * math.pi / 4 + .39 for i in range(8))] for z, r1, r2 in ((.09, .036, .038), (.14, .036, .037), (.20, .034, .034))], cap0=True, cap1=True)
    out += both("SF_Boot", boot, ["Boot"], "Armor", 24, bone="foot")
    def instep(bm): loft(bm, [sec(.128, .054, -.007, .090), sec(.166, .053, -.008, .072)], cap0=True, cap1=True)
    out += both("SF_BootPlate", instep, ["Bright"], "Armor", 24, bone="foot")
    def toe(bm): loft(bm, [sec(.158, .050, -.007, .070), sec(.192, .048, -.004, .057), sec(.226, .040, .004, .045, .5), sec(.256, .024, .020, .033, .8, .9)], cap0=True, cap1=True)
    out += both("SF_ToeCap", toe, ["Boot"], "Armor", 20, bone="foot")
    def heel(bm):
        q = lambda u0, u1, hw, z: [w(u0, -hw * .62, z), w(u0 + .016, -hw, z), w(u1, -hw, z), w(u1, hw, z), w(u0 + .016, hw, z), w(u0, hw * .62, z)]
        loft(bm, [q(-.070, -.006, .042, .000), q(-.074, .000, .044, .030), q(-.062, .002, .040, .085)], cap0=True, cap1=True)
    return out + both("SF_Heel", heel, ["Boot"], "Armor", 24, bone="foot")
def build_armor():
    r = []
    for f in (build_shoulders, build_bracers, build_legs, build_boots): r += f()
    return r
