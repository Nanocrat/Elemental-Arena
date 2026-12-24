"""Head, neck, torso, arms, jointed hands and trousers. All in the stance pose."""
def rows(*r): return [tuple(x) for x in r]
# (z, cx, cy, half width, front, back, squareness)
TORSO = Surf(rows((1.06, 0, .004, .128, .118, .104, 2.3), (1.17, 0, .004, .123, .118, .098, 2.3), (1.25, 0, .002, .114, .110, .090, 2.2),
                  (1.33, 0, .000, .121, .111, .096, 2.2), (1.41, 0, .002, .136, .118, .104, 2.3), (1.47, 0, .006, .146, .099, .108, 2.4),
                  (1.52, 0, .014, .134, .083, .098, 2.2), (1.56, 0, .022, .092, .066, .080, 2.0), (1.60, 0, .024, .062, .056, .058, 2.0)))
AZ16 = [0, 20, 42, 66, 90, 114, 138, 160, 180, 200, 222, 246, 270, 294, 318, 340]

def build_torso():
    bm = bmesh.new()
    zs = [1.10, 1.17, 1.25, 1.31, 1.375, 1.41, 1.46, 1.51, 1.55, 1.59]
    rings = []
    for z in zs:
        r = []
        for a in AZ16:
            o = 0.0; f = math.cos(math.radians(a))
            if z == 1.375 and f > .6: o = -0.006                    # crease under the chest
            if z == 1.41 and .3 < f < .97: o = 0.007                # pectoral plane
            if z == 1.31 and f > .9: o = 0.003
            if z in (1.17, 1.25, 1.31): o += .0045 * math.sin(math.radians(a * 3 + (z - 1.1) * 1500)) * (1 - max(0, -f))      # shirt pulled in soft diagonal folds
            r.append(TORSO.at(a, z, o))
        rings.append(r)
    loft(bm, rings, cap0=True, cap1=True)
    return new_obj("FF_Torso", bm, ["Black"], "Body", 50)

HEAD_ROWS = rows((1.530, 0, .030, .052, .050, .054, 2.0), (1.585, 0, .022, .054, .052, .058, 2.0), (1.605, 0, -.004, .040, .046, .070, 2.1), (1.625, 0, -.004, .056, .056, .078, 2.2),
                 (1.665, 0, .002, .067, .063, .086, 2.3), (1.71, 0, .006, .0715, .067, .092, 2.3), (1.755, 0, .010, .0735, .070, .094, 2.3),
                 (1.80, 0, .014, .070, .069, .090, 2.2), (1.835, 0, .016, .052, .053, .068, 2.0), (1.852, 0, .016, .024, .025, .032, 2.0))
SKULL = Surf(HEAD_ROWS)
FACE = {"dz": -.008, "dy": .018, "sx": .90, "back": .76}          # the shared face, seated on his skull behind the fringe
def build_head():
    R = face_rings(**FACE)
    return [build_face("Skin", **FACE), face_mark("FF_Eyes", facet(R, 3, 4), [EYE], "face_eyes", .002, .003)]

# ------------------------------------------------ arms: along the posed bones
def arm_frames(s):
    k = 1 if s == "l" else -1; sh, el, wr = at("upperarm_" + s), at("lowerarm_" + s), at("hand_" + s)
    return limb_frame(el, sh), limb_frame(wr, el), (sh - el).length, (el - wr).length, k
def ring(M, h, cx, cy, rx, ry, n=10, pw=2.2, ph=0.0):
    out = []
    for i in range(n):
        a = 2 * math.pi * i / n + ph; s, c = math.sin(a), math.cos(a); r = (abs(s / rx) ** pw + abs(c / ry) ** pw) ** (-1 / pw)
        out.append(M @ Vector((cx + r * s, cy - r * c, h)))
    return out
def build_arms():
    bm = bmesh.new()
    for s in "lr":
        U, L, lu, ll, k = arm_frames(s)
        R = [ring(U, h, cx * k, cy, rx, ry) for h, cx, cy, rx, ry in ((lu * .60, -.015, -.009, .035, .037), (lu * .48, -.014, -.009, .036, .039), (lu * .36, -.011, -.007, .037, .040), (lu * .24, -.006, -.004, .035, .038), (lu * .12, -.002, -.001, .034, .036))]
        mid = ring(U, 0, 0, 0, .036, .037); m2 = ring(L, ll, 0, 0, .036, .037); R.append([(a + b) / 2 for a, b in zip(mid, m2)])
        R += [ring(L, h, cx * k, cy, rx, ry) for h, cx, cy, rx, ry in ((ll * .88, 0, 0, .037, .038), (ll * .70, .002, 0, .038, .037), (ll * .45, .001, 0, .033, .032), (ll * .22, 0, 0, .028, .026), (ll * .02, 0, 0, .026, .023))]
        loft(bm, R, cap0=True, cap1=True)
    return new_obj("FF_Arms", bm, ["Skin"], "Body", 42)

# ------------------------------------------------ hands: built on the rest-pose finger bones, then taken to the stance
# One finger design for all four (owner's choice: clean and alike, not the reference's uneven ones): same section, same joint
# loops, same chisel tip; only the thickness here and the bone lengths differ. The thumb uses the same section and tip.
FINGERS = (("index", .0126), ("middle", .0130), ("ring", .0125), ("pinky", .0110))
SECT = ((-1, -.40), (-.58, -.84), (.58, -.84), (1, -.40), (1, .42), (.60, 1), (-.60, 1), (-1, .42))      # flat back, bevels, flat sides, shallower pad
def section(c, side, up, w, h, wn=None):
    """wn: half width on the -side, when the two sides differ."""
    return [c + side * (a * (w if a > 0 or wn is None else wn)) + up * (b * h) for a, b in SECT]
def digit(p1, p2, p3, d, up, r, B):
    """Sections (centre, half width, half height, weights) from the middle joint to the tip."""
    J = .0040; l3 = (p3 - p2).length
    return [(p1 - d * J, r * .99, r * .94, {B[0]: .86, B[1]: .14}), (p1, r * 1.03, r * 1.02, {B[0]: .5, B[1]: .5}), (p1 + d * J, r * .97, r * .92, {B[0]: .14, B[1]: .86}),
            (p2 - d * J, r * .90, r * .84, {B[1]: .86, B[2]: .14}), (p2, r * .91, r * .87, {B[1]: .5, B[2]: .5}), (p2 + d * J, r * .87, r * .81, {B[1]: .14, B[2]: .86}),
            (p2 + d * l3 * .48 - up * r * .02, r * .78, r * .72, {B[2]: 1.0}), (p2 + d * l3 * .86 - up * r * .34, r * .40, r * .26, {B[2]: 1.0})]
PZ = 1.4505 + ARM_FIT["lift"]          # height of the palm in the T-pose
def hand_rest(bm, s):
    """One welded hand. Every finger joint gets three loops (before, on, after) so it folds instead of pinching;
    the palm is a grid whose front edge is shared with the finger roots. Returns {vertex: (bone weights)}."""
    k = 1 if s == "l" else -1; H = lambda n: HEAD[f"{n}_{s}"]; W = {}; hb = "hand_" + s
    fl = lambda x, y, z: Vector((x * k, y, z))
    chain = {f: [H(f + "_01"), H(f + "_02"), H(f + "_03"), H(f + "_04_leaf")] for f, _ in FINGERS}
    # --- finger tubes
    roots = {}
    for f, r in FINGERS:
        p = chain[f]; d = (p[3] - p[0]).normalized(); side = Y; up = side.cross(d).normalized()
        up = up if up.z > 0 else -up; B = [f"{f}_0{i}_{s}" for i in (1, 2, 3)]
        S = [(p[0] + d * .012, r * 1.0, r * 1.0, {B[0]: 1.0})] + digit(p[1], p[2], p[3], d, up, r, B)
        vs, _ = loft(bm, [section(c, side, up, w, h) for c, w, h, _ in S], cap1=True)
        for ringv, (_, _, _, w) in zip(vs, S):
            for v in ringv: W[v] = w
        roots[f] = (vs[0], p[0], d, side, up, r)
    # --- palm: rings around the hand, 4 fingers x 2 columns on back and pad; the front edge follows the slant of the knuckles
    order = [f for f, _ in FINGERS]; kx = [abs(chain[f][0].x) - abs(chain["index"][0].x) for f in order]
    def palm_ring(x, widen, back, pad, yc=None, slant=0.0):
        """8 back + 8 pad points, following the finger root spacing."""
        ys = []
        for f in order:
            y0 = chain[f][0].y; r = dict(FINGERS)[f]; ys += [y0 - r * .58, y0 + r * .58]
        c0 = (ys[0] + ys[-1]) / 2; c = c0 if yc is None else yc
        yy = [c + (y - c0) * widen for y in ys]; n = len(yy); xx = [x + slant * kx[i // 2] for i in range(8)]
        arch = lambda i: 1 - ((i - 3.5) / 3.5) ** 2
        top = [fl(xx[i], y, PZ + back + .003 * arch(i)) for i, y in enumerate(yy)]; bot = [fl(xx[i], y, PZ - pad + .004 * arch(i)) for i, y in enumerate(yy)]
        e0 = fl(xx[0], yy[0] - .0055, PZ); e1 = fl(xx[-1], yy[-1] + .0045, PZ)
        return [e0] + top + [e1] + bot[::-1]
    R = [(.6930, .60, .020, .021, .0645, 0), (.7060, .74, .021, .022, .0645, 0), (.7250, .84, .0205, .022, .064, .1), (.7450, .91, .019, .0215, .063, .25), (.7720, .98, .0165, .019, .0625, .5), (.8090, 1.0, .0130, .0125, None, 1)]
    rv, _ = loft(bm, [palm_ring(*q) for q in R], cap0=True)
    for v in (v for r in rv for v in r): W[v] = {hb: 1.0}
    last = rv[-1]                      # [edge0, back 8, edge1, pad 8 reversed]
    back, pad = last[1:9], last[10:18][::-1]
    # knuckle loop per finger: shared webs between neighbours keep the hand welded while fingers stay independent
    mids = []
    for i in range(3):
        a, b = order[i], order[i + 1]; m = (chain[a][0] + chain[b][0]) / 2 + X * k * .0070
        t = bm.verts.new(m + Z * .0050); u = bm.verts.new(m - Z * .0060)
        for v in (t, u): W[v] = {hb: .70, f"{a}_01_{s}": .15, f"{b}_01_{s}": .15}
        mids.append((t, u))
    for i, f in enumerate(order):
        rt, p0, d, side, up, r = roots[f]; B1 = f"{f}_01_{s}"
        kn = []                       # loop on the knuckle itself
        for (a, b) in ((-.62, 1.10), (.62, 1.10), (.62, -.92), (-.62, -.92)):
            v = bm.verts.new(p0 + d * (.0 if b > 0 else .003) + side * (a * r) + up * (b * r)); kn.append(v); W[v] = {hb: .5, B1: .5}
        L = (last[0], last[0]) if i == 0 else mids[i - 1]; Rr = (last[9], last[9]) if i == 3 else mids[i]
        bl, br, pl, pr_ = back[2 * i], back[2 * i + 1], pad[2 * i], pad[2 * i + 1]
        # section order: 0(-y,low) 1(-,bottom) 2(+,bottom) 3(+,low) 4(+,high) 5(+,top) 6(-,top) 7(-,high)
        q = [(bl, br, kn[1], kn[0]), (pr_, pl, kn[3], kn[2]), (kn[0], kn[1], rt[5], rt[6]), (kn[2], kn[3], rt[1], rt[2]),
             (kn[1], rt[4], rt[5]), (kn[2], rt[2], rt[3]), (kn[0], rt[6], rt[7]), (kn[3], rt[0], rt[1])]
        # sides
        if i == 0: q += [(last[0], bl, kn[0]), (last[0], kn[3], pl), (last[0], kn[0], rt[7], rt[0], kn[3])]
        else: q += [(L[0], kn[0], rt[7]), (L[0], rt[7], rt[0], L[1]), (L[1], rt[0], kn[3]), (bl, kn[0], L[0]), (pl, L[1], kn[3])]
        if i == 3: q += [(last[9], kn[1], br), (last[9], pr_, kn[2]), (last[9], kn[2], rt[3], rt[4], kn[1])]
        else: q += [(Rr[0], rt[4], kn[1]), (Rr[0], Rr[1], rt[3], rt[4]), (Rr[1], kn[2], rt[3]), (br, Rr[0], kn[1]), (pr_, kn[2], Rr[1])]
        for f_ in q: bm.faces.new(f_)
        if i < 3:
            nb, np_ = back[2 * i + 2], pad[2 * i + 2]; bm.faces.new((br, nb, mids[i][0])); bm.faces.new((pr_, mids[i][1], np_))
    # --- thumb: a broad base out of the index-side edge of the palm (a hole of six edge quads) that keeps the web high, then the finger design
    B = [f"thumb_0{i}_{s}" for i in (1, 2, 3)]; t = [H("thumb_01"), H("thumb_02"), H("thumb_03"), H("thumb_04_leaf")]
    hole = [rv[1][0], rv[1][1], rv[2][1], rv[3][1], rv[4][1], rv[4][0], rv[4][17], rv[3][17], rv[2][17], rv[1][17]]
    for v in (rv[2][0], rv[3][0]): W.pop(v, None)
    bmesh.ops.delete(bm, geom=[rv[2][0], rv[3][0]], context="VERTS")
    d = (t[3] - t[0]).normalized(); side = (X * k - d * (X * k).dot(d)).normalized(); up = side.cross(d).normalized(); up = up if up.z > 0 else -up      # side: towards the fingers
    r = .0135; ten = lambda q: [q[0], q[1], q[2], q[3], (q[3] + q[4]) / 2, q[4], q[5], q[6], q[7], (q[7] + q[0]) / 2]
    l1 = (t[1] - t[0]).length
    S = [(t[0] + d * l1 * .40, .0215, .0150, .0150, {hb: .40, B[0]: .60}), (t[1] - d * .011, .0150, .0140, .0155, {B[0]: .95, B[1]: .05})] + [(c, w, h, None, g) for c, w, h, g in digit(t[1], t[2], t[3], d, up, r, B)]
    tv, _ = loft(bm, [ten(section(c, side, up, w, h, wn)) for c, w, h, wn, _ in S], cap1=True)
    for ringv, (*_, w) in zip(tv, S):
        for v in ringv: W[v] = w
    # match hole and thumb loop by the rotation/direction with the least total distance
    n = len(hole); best = None
    for rev in (0, 1):
        rr = tv[0][::-1] if rev else tv[0]
        for o in range(n):
            c = sum((hole[j].co - rr[(j + o) % n].co).length_squared for j in range(n))
            if best is None or c < best[0]: best = (c, [rr[(j + o) % n] for j in range(n)])
    for j in range(n): bm.faces.new((hole[j], hole[(j + 1) % n], best[1][(j + 1) % n], best[1][j]))
    for v in hole: W[v] = {hb: .88, B[0]: .12}
    return W
def build_hands():
    bm = bmesh.new(); lay = bm.verts.layers.int.new("wid"); table = []
    for s in "lr":
        for v, w in hand_rest(bm, s).items():
            v[lay] = len(table); table.append(w)
    for v in bm.verts:                                       # rest -> stance with the very weights they are skinned with
        M = Matrix(((0,) * 4,) * 4)
        for b, w in table[v[lay]].items(): M += STANCE[b] * w
        v.co = M @ v.co
    ob = new_obj("FF_Hands", bm, ["Glove"], "Body", 30, doubles=False)
    ob["weights"] = json.dumps([table[a.value] for a in ob.data.attributes["wid"].data])
    return ob

# ------------------------------------------------ trousers: one welded mesh, crotch split, ballooned and gathered under the knee
PELVIS = Surf(rows((.975, 0, .006, .188, .106, .112, 2.5), (1.03, 0, .006, .165, .108, .112, 2.5), (1.10, 0, .004, .136, .110, .102, 2.4), (1.17, 0, .004, .121, .112, .094, 2.3)))
CROTCH = ((-.062, .928), (.008, .915), (.075, .944))
def build_trousers(P=PELVIS, crotch=CROTCH, LEG=None, FOLD=None, angle=38):
    bm = bmesh.new()
    az = [0, 22, 45, 68, 90, 112, 135, 158, 180, 202, 225, 248, 270, 292, 315, 338]
    pel = [[bm.verts.new(P.at(a, z)) for a in az] for z in (1.17, 1.10, 1.03, .975)]
    for a, b in zip(pel, pel[1:]):
        for i in range(16): bm.faces.new((a[i], a[(i + 1) % 16], b[(i + 1) % 16], b[i]))
    bot = pel[-1]
    crotch = [bm.verts.new((0, y, z)) for y, z in crotch]
    # leg rings: 12 points, 0 = front centre seam, 4 = outside, 8 = back seam, 9-11 = inside (back to front)
    ANG = [-38, -14, 14, 48, 90, 128, 160, 188, 214, 246, 270, 300]
    LEG = LEG or [  # z, inner x, outer x, front y, back y, {point: (dx, dy, dz)}
        (.885, .012, .240, -.106, .104, {}),
        (.800, .032, .266, -.106, .108, {8: (-.007, 0, 0), 9: (-.010, 0, 0)}),
        (.712, .043, .299, -.106, .126, {0: (0, 0, .020), 1: (.004, -.004, .022), 2: (0, 0, .01), 4: (.004, 0, -.006), 6: (0, .004, -.01), 8: (-.008, 0, 0), 9: (-.010, 0, 0)}),
        (.645, .050, .280, -.106, .142, {0: (.012, .030, .004), 1: (.002, .034, -.026), 2: (0, .006, -.034), 3: (.004, 0, -.012), 4: (0, .01, 0), 5: (-.006, -.006, 0), 8: (-.006, 0, 0), 9: (-.008, 0, 0), 10: (.004, 0, 0)}),
        (.572, .040, .329, -.103, .165, {0: (.004, .006, .012), 1: (.004, -.002, -.004), 2: (-.010, -.004, -.022), 3: (-.02, 0, -.016), 4: (0, .01, -.004), 5: (0, 0, .012), 6: (0, 0, .026), 7: (0, 0, .022), 10: (0, 0, .004)}),
        (.522, .098, .286, -.040, .122, {8: (.014, 0, .008), 9: (.016, 0, .004)}), (.492, .112, .276, -.018, .112, {})]
    # front folds of the left leg, read straight off the front view (pixel, pixel, depth)
    FOLD = FOLD if FOLD is not None else {(.712, 0): (451, 588, -.078), (.712, 1): (468, 598, -.108), (.712, 2): (501, 598, -.112), (.712, 3): (538, 601, -.076), (.712, 4): (552, 610, .012),
            (.645, 0): (450, 626, -.058), (.645, 1): (480, 643, -.066), (.645, 2): (511, 640, -.110), (.645, 3): (534, 640, -.078), (.645, 4): (543, 632, .022),
            (.572, 0): (458, 656, -.086), (.572, 1): (486, 668, -.108), (.572, 2): (506, 681, -.106), (.572, 3): (531, 658, -.088), (.572, 4): (564, 664, .022)}
    legs = []
    for z, xi, xo, yf, yb, tw in LEG:
        cx, cy, rx, ry = (xi + xo) / 2, (yf + yb) / 2, (xo - xi) / 2, (yb - yf) / 2; r = []
        for i, a in enumerate(ANG):
            s, c = math.sin(math.radians(a)), math.cos(math.radians(a)); q = (abs(s / rx) ** 2.5 + abs(c / ry) ** 2.5) ** (-1 / 2.5)
            t = tw.get(i, (0, 0, 0))
            if (z, i) in FOLD: r.append(F(*FOLD[z, i]) + Vector((.003, 0, 0))); continue
            r.append(Vector((cx + q * s + t[0], cy - q * c + t[1], z + t[2])))
        legs.append(r)
    for k in (1, -1):
        top = [bot[i if k > 0 else (16 - i) % 16] for i in range(9)] + crotch[::-1]
        prev = top
        for r in legs:
            cur = [bm.verts.new((p.x * k + (-.003 if k > 0 else .010 * smooth((.60 - p.z) / .08)), p.y, p.z)) for p in r]
            for i in range(12):
                q = (prev[i], prev[(i + 1) % 12], cur[(i + 1) % 12], cur[i]); bm.faces.new(q if k > 0 else q[::-1])
            prev = cur
        bm.faces.new(prev if k < 0 else prev[::-1])
    bm.faces.new(pel[0])
    return new_obj("FF_Trousers", bm, ["Trouser"], "Clothing", angle)

def leg_frame():
    kn, an = at("calf_l"), at("foot_l"); q = STANCE["calf_l"].to_3x3() @ X
    return limb_frame(an, kn, q), (kn - an).length
def foot_frame():
    an = at("foot_l"); f = STANCE["foot_l"].to_3x3() @ -Y; f.z = 0; f.normalize(); side = Z.cross(f).normalized()      # side = towards the character's left
    side = side if side.x > 0 else -side
    return an, f, side

def build_body():
    return [f() for f in (build_torso, build_head, build_arms, build_hands, build_trousers)]
