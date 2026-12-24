"""Bare drummer's torso with a wrapped waist, a happi jacket worn off the right shoulder, the lightning scar on that arm, work trousers,
the shrine rope with zigzag paper streamers."""
TORSO = Surf(rows((1.06, 0, .004, .140, .120, .105, 2.4), (1.17, 0, .004, .134, .118, .100, 2.3), (1.262, 0, .003, .128, .114, .096, 2.3), (1.33, 0, .003, .138, .121, .098, 2.3), (1.41, 0, .004, .152, .129, .105, 2.4),
                  (1.48, 0, .006, .158, .113, .108, 2.4), (1.53, 0, .016, .132, .086, .094, 2.2), (1.565, 0, .026, .084, .060, .072, 2.0), (1.590, 0, .032, .052, .044, .050, 2.0), (1.61, 0, .034, .044, .036, .042, 2.0)))
HIP = Surf(rows((.50, 0, .014, .350, .190, .170, 2.2), (.68, 0, .012, .318, .182, .156, 2.2), (.78, 0, .012, .280, .180, .146, 2.3), (.86, 0, .012, .254, .174, .138, 2.3), (.945, 0, .010, .222, .164, .130, 2.3),
                (1.05, 0, .006, .182, .150, .122, 2.3), (1.10, 0, .004, .160, .138, .115, 2.3), (1.17, 0, .002, .146, .124, .108, 2.3), (1.25, 0, .002, .138, .118, .102, 2.3)))
AZ10 = [36 * i for i in range(10)]
def arm_surfs(s):
    U, L, lu, ll, k = arm_frames(s)
    up = Surf(rows((0, .004 * k, 0, .043, .045, .045, 2.3), (lu * .20, -.002 * k, 0, .040, .046, .046, 2.3), (lu * .40, -.008 * k, -.002, .045, .053, .053, 2.3), (lu * .62, -.012 * k, -.002, .046, .054, .054, 2.3), (lu * .80, -.014 * k, -.001, .054, .062, .062, 2.3),
                    (lu - .005, -.018 * k, -.001, .062, .067, .067, 2.3), (lu + .045, -.026 * k, .000, .060, .064, .064, 2.3), (lu + .078, -.034 * k, .002, .046, .048, .048, 2.3)), U)
    lo = Surf(rows((ll * .02, 0, 0, .026, .024, .024, 2.3), (ll * .22, 0, 0, .030, .029, .029, 2.3), (ll * .45, .001 * k, 0, .037, .037, .037, 2.3), (ll * .72, .002 * k, 0, .043, .044, .044, 2.3), (ll * .90, .002 * k, 0, .042, .044, .044, 2.3), (ll, .004 * k, 0, .043, .045, .045, 2.3)), L)
    return up, lo, lu, ll, k
def shoulder(surf, lu, s, off=0.0, az=AZ10, turns=(88, 66, 44, 22)):
    """Rings that roll the top of an upper arm over the armpit into the side of the chest, outermost (inside the body) first."""
    k = 1 if s == "l" else -1; base = [surf.at(a, lu - .030, off) for a in az]; pv = V((.150 * k, 0, min(p.z for p in base) - .004 + off)); out = []
    for t in turns:
        c = 1 - .10 * t / 90; q = Quaternion(Y, -math.radians(t) * k); R = [pv + q @ (V((p.x, p.y, p.z)) - pv) for p in base]; m = sum(R, Vector()) / len(R); out.append([m + (p - m) * c for p in R])
    return out
def build_torso_bare():
    step = {1.41: {0: -.005, 20: .008, 42: .009, 66: .003}, 1.36: {0: -.007, 20: -.003, 42: -.002}, 1.30: {0: -.003, 20: .006, 42: -.003, 66: -.004}, 1.47: {0: -.003, 20: .004, 42: .003}}
    bm = bmesh.new(); loft(bm, [[TORSO.at(a, z, step.get(z, {}).get(min(a, 360 - a), 0)) for a in AZ16] for z in (1.10, 1.17, 1.225, 1.262, 1.30, 1.36, 1.41, 1.47, 1.53, 1.565, 1.59, 1.608)], cap0=True, cap1=True)
    out = [new_obj("LF_Torso", bm, ["Skin"], "Body", 20)]; bm = bmesh.new()
    for i, (h, t) in enumerate(((1.150, .012), (1.190, -.010), (1.230, .012), (1.268, -.012), (1.302, .008))):          # strips of cotton wound round the waist
        tl = lambda a, t=t: t * math.sin(math.radians(a + 20)); band(bm, TORSO, AZ16, lambda a: h + .050 + tl(a), lambda a: h + tl(a), .005 + .0025 * (i % 2), .009)
    out.append(new_obj("LF_WaistWrap", bm, ["Wrap"], "Clothing", 24)); bm = bmesh.new()
    for s in "lr":
        up, lo, lu, ll, k = arm_surfs(s); mid = [(up.at(a, 0) + lo.at(a, ll)) / 2 for a in AZ10]
        loft(bm, shoulder(up, lu, s) + [[up.at(a, h) for a in AZ10] for h in (lu - .030, lu * .76, lu * .62, lu * .40, lu * .20)] + [mid] + [[lo.at(a, ll * t) for a in AZ10] for t in (.90, .72, .45, .22, .02)], cap0=True, cap1=True)
    return out + [new_obj("LF_Arms", bm, ["Skin"], "Body", 30)]
def vein(bm, surf, pts, w0, w1, off=.0035, k=None):
    """A branch of the scar: a strip along (azimuth, height) points, tapering from w0 to w1."""
    k = k or math.radians(1) * sum(surf.radius(a, h) for a, h in pts) / len(pts); P = [Vector((a * k, h)) for a, h in pts]; A, B = [], []; n = len(P)
    for i, p in enumerate(P):
        d = ((P[min(i + 1, n - 1)] - p).normalized() if i < n - 1 else Vector((0, 0))) + ((p - P[i - 1]).normalized() if i else Vector((0, 0))); d.normalize(); m = Vector((-d.y, d.x)) * lerp(w0, w1, i / (n - 1)); A.append(p + m); B.append(p - m)
    panel(bm, surf, [(q.x / k, q.y) for q in A + B[::-1]], off, .004, 0, step=(24, .05), scale=k)
def build_scar():
    up, lo, lu, ll, _ = arm_surfs("r"); bm = bmesh.new(); o = -70
    main = [(o - 6, .012), (o + 22, .034), (o - 18, .058), (o + 14, .092), (o - 24, .118), (o + 6, .160), (o - 14, .190), (o + 4, .225)]; vein(bm, lo, main, .0022, .0052)
    for q in ([(o + 14, .092), (o + 46, .112), (o + 40, .138)], [(o - 24, .118), (o - 60, .132), (o - 56, .160), (o - 82, .176)], [(o + 6, .160), (o + 40, .176), (o + 34, .204)]): vein(bm, lo, q, .0032, .0008)
    m2 = [(o + 4, .016), (o - 20, .044), (o + 16, .080), (o - 16, .108), (o + 18, .146), (o - 6, .178), (o + 14, .212)]; vein(bm, up, m2, .0052, .0040)
    for q in ([(o + 16, .080), (o + 52, .096), (o + 46, .124), (o + 74, .140)], [(o - 16, .108), (o - 52, .124), (o - 48, .152), (o - 76, .170)], [(o - 6, .178), (o - 44, .196), (o - 40, .222)], [(o + 18, .146), (o + 54, .164)]): vein(bm, up, q, .0034, .0008)
    out = [new_obj("LF_ArmScar", bm, ["Spark"], "Body", 30)]; bm = bmesh.new()
    vein(bm, TORSO, [(-74, 1.505), (-56, 1.496), (-52, 1.472), (-38, 1.466), (-34, 1.440), (-20, 1.430), (-17, 1.402)], .0060, .0010, .011)         # runs in from the shoulder
    vein(bm, TORSO, [(-52, 1.472), (-56, 1.446), (-46, 1.426), (-50, 1.396)], .0038, .0008, .011); vein(bm, TORSO, [(-34, 1.440), (-36, 1.414), (-28, 1.396), (-31, 1.372)], .0034, .0008, .011); vein(bm, TORSO, [(-38, 1.466), (-28, 1.482), (-20, 1.480)], .0032, .0008, .011)
    return out + [new_obj("LF_ChestScar", bm, ["Spark"], "Body", 30)]
def build_jacket():
    nk = [(30, 1.592), (15, 1.535), (-3, 1.450), (-24, 1.345), (-46, 1.235), (-66, 1.130)]; bk = [(208, 1.120), (212, 1.240), (206, 1.360), (198, 1.470), (184, 1.550), (172, 1.592)]
    fine = lambda P: [q for a, b in zip(P, P[1:]) for q in (a, (lerp(a[0], b[0], .5), lerp(a[1], b[1], .5)))] + [P[-1]]; o = fine(nk) + [(0, 1.120), (70, 1.120), (140, 1.120)] + fine(bk) + [(125, 1.594), (75, 1.594)]
    bm = bmesh.new(); panel(bm, TORSO, o, .018, .011, 0, .026, 1, .008, step=(18, .055), trim_edges=list(range(10)) + list(range(14, 24))); out = [new_obj("LF_Jacket", bm, ["Cloth", "Navy"], "Clothing", 24)]
    up, lo, lu, ll, k = arm_surfs("l"); bm = bmesh.new(); az = [0, 40, 80, 115, 150, 180, 215, 250, 290, 325]
    drop = lambda a: -.030 * max(0, math.sin(math.radians(a))) - .018 * max(0, -math.cos(math.radians(a)))            # hem falls to a corner outside and behind
    q = lambda h, e, d=0.0: [up.at(a, h + d * drop(a), e) for a in az]
    sh = lambda e: shoulder(up, lu, "l", e, az); R = sh(.018) + [q(lu - .030, .019), q(lu * .72, .022), q(lu * .46, .030, .6), q(lu * .40, .034, .8), q(lu * .24, .043, 1), q(lu * .24, .033, 1), q(lu * .46, .018, .6), q(lu * .72, .008), q(lu - .030, .006)]
    _, fs = loft(bm, R, cap0=True, cap1=True)
    for f in fs[70:90]: f.material_index = 1
    return out + [new_obj("LF_Sleeve", bm, ["Cloth", "Navy"], "Clothing", 26)]
def build_skirts():
    out = []; H = HIP
    def make(name, o, off, mats, trim=0, edges=None, t=.010):
        bm = bmesh.new(); panel(bm, H, o, off, t, 0, trim, 1, .004, step=(18, .07), trim_edges=edges, chamfer=0 if trim else .0015); out.append(new_obj(name, bm, mats, "Clothing", 26))
    # right: the half of the jacket he slipped off hangs from the rope, its empty sleeve over it
    make("LF_JacketFall", [(-34, 1.11), (-40, .960), (-58, .800), (-92, .690), (-128, .640), (-158, .780), (-164, .950), (-162, 1.11)], .008, ["Cloth", "Navy"], .026, range(0, 7))
    make("LF_EmptySleeve", [(-74, 1.11), (-70, .900), (-64, .740), (-86, .640), (-110, .690), (-106, .900), (-102, 1.11)], .026, ["Cloth", "Navy"], .036, [2, 3])
    # left: two tails, the front one over the back one
    make("LF_TailBack", [(66, 1.11), (74, .940), (104, .840), (140, .780), (162, .900), (166, 1.11)], .008, ["Cloth", "Navy"], .024, range(0, 5))
    make("LF_TailFront", [(24, 1.11), (22, .980), (40, .870), (66, .900), (92, .960), (96, 1.11)], .020, ["Cloth", "Navy"], .024, range(0, 5))
    return out
SHIDE = {"f_l": (17, .020, 1, .40), "f_r": (-17, .018, -1, .31), "s_l": (84, .020, 1, .38), "b_l": (166, .022, -1, .46), "b_r": (-170, .022, 1, .54)}        # name: (azimuth, half width, which way it steps, length)
def build_shide():
    """Folded paper streamers: each fold leans one way and the next steps back over, so the strip falls like a bolt."""
    out = []
    for n, (az, w, d, ln) in SHIDE.items():
        k = math.radians(1) * HIP.radius(az, .92); m = 4; h = ln / m; A, B = [], []; x = -.014
        for j in range(m):
            y = 1.105 - j * h; A += [(x - w, y), (x - w - .030, y - h - .012)]; B += [(x + w, y + (.022 if j else 0)), (x + w - .030, y - h + .010)]; x += .020 + (.006 if j % 2 else 0)
        A[-1] = (A[-1][0] + .004, A[-1][1] - .020); bm = bmesh.new(); panel(bm, HIP, [(az + d * a / k, q) for a, q in A + B[::-1]], .044, .007, 0, step=(24, .06), scale=k, chamfer=.0012); out.append(new_obj("LF_Shide_" + n, bm, ["Paper"], "Accessories", 24))
    return out
def tube(bm, P, O, r, n=6, closed=True, mat=0, ph=0.0):
    """Tube along points P with outward directions O; r is a number or a list."""
    R = []; m = len(P)
    for i, p in enumerate(P):
        g = (P[(i + 1) % m] - P[i - 1]) if closed or 0 < i < m - 1 else (P[1] - P[0] if i == 0 else P[-1] - P[-2]); g.normalize(); o = (O[i] - g * O[i].dot(g)).normalized(); s = g.cross(o); q = r[i] if isinstance(r, list) else r
        R.append([p + (o * math.cos(t) + s * math.sin(t)) * q for t in (2 * math.pi * j / n + ph for j in range(n))])
    return loft(bm, R + [R[0]], mat=mat) if closed else loft(bm, R, cap0=True, cap1=True, mat=mat)
def rope(bm, P, O, r, turns, n=5):
    """Two strands twisted round each other along a closed path."""
    m = len(P)
    for st in (0, math.pi):
        Q, D = [], []
        for i, p in enumerate(P):
            g = (P[(i + 1) % m] - P[i - 1]).normalized(); o = (O[i] - g * O[i].dot(g)).normalized(); s = g.cross(o); t = 2 * math.pi * turns * i / m + st; d = o * math.cos(t) + s * math.sin(t); Q.append(p + d * r * .62); D.append(d)
        tube(bm, Q, D, r * .74, n)
def build_rope():
    N = 48; az = [360 * i / N for i in range(N)]; hz = lambda a: 1.128 - .012 * math.cos(math.radians(a)); bm = bmesh.new(); C = lambda p: V((p.x, p.y, 0)).normalized()
    P = [HIP.at(a, hz(a), .026) for a in az]; rope(bm, P, [C(p) for p in P], .024, 8); out = [new_obj("LF_Rope", bm, ["Rope"], "Accessories", 60)]
    # cords over both shoulders that carry the drum ring, crossing behind
    bm = bmesh.new()
    for k in (1, -1):
        q = [(180, 1.400), (158, 1.462), (134, 1.520), (108, 1.560), (76, 1.560), (62, 1.520), (56, 1.460), (60, 1.396), (76, 1.352), (100, 1.330), (130, 1.336), (158, 1.362)]; P = [TORSO.at(a * k, h, .028 if k > 0 or a > 120 else .016) for a, h in q]; ax = V((.09 * k, .02, 1.45))
        tube(bm, P, [(p - ax).normalized() for p in P], .0125, 6)
    return out + [new_obj("LF_ShoulderCords", bm, ["Rope"], "Accessories", 50)]
def build_outfit():
    hands = build_hands(); hands.data.materials.append(mat("Skin"))
    for p in hands.data.polygons: p.material_index = 1 if p.center.x < 0 else 0          # the struck hand is bare
    tr = build_trousers(FOLD={}); return build_torso_bare() + [hands, tr] + build_scar() + build_jacket() + build_skirts() + build_shide() + build_rope()
