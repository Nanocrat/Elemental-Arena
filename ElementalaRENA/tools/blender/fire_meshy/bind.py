"""Fire: which piece follows what, and his hair, skirt and cape bone chains (skinning itself: skin.py)."""
# skirt: chains down the hip panels, shared by both layers so they swing together
SKIRT = [-122, -84, -46, -14, 26, 62, 98, 132]
def skirt_low(a): return .70 if abs(a) > 60 else .80
for a in SKIRT:
    lo_ = skirt_low(a); CHAINS["coat_%s%d" % ("r" if a < 0 else "l", abs(a))] = ("pelvis", [HIP.at(a, z, .010) for z in (1.06, lerp(1.06, lo_, .38), lerp(1.06, lo_, .70), lo_)])
def skirt(p):
    a, h, _ = HIP.uv(p); s = (1.06 - h) / (1.06 - skirt_low(a)); n = lambda b: "coat_%s%d" % ("r" if b < 0 else "l", abs(b)); base = {"pelvis": 1.0}
    if a <= SKIRT[0]: return chain_w(n(SKIRT[0]), s, base)
    if a >= SKIRT[-1]: return chain_w(n(SKIRT[-1]), s, base)
    i = max(j for j, b in enumerate(SKIRT[:-1]) if b <= a)
    if SKIRT[i + 1] == 26: return chain_w(n(-14 if a < 6 else 26), s, base)                                 # the panels are split at the front
    return mix(chain_w(n(SKIRT[i]), s, base), chain_w(n(SKIRT[i + 1]), s, base), (a - SKIRT[i]) / (SKIRT[i + 1] - SKIRT[i]))

# cape: three chains laid along the blown cloth, in front-view pixels
CAPE_PX = {"scarf_cape0": [(352, 345), (285, 452), (205, 540), (140, 628), (66, 700)], "scarf_cape1": [(395, 330), (352, 405), (300, 495), (258, 575), (212, 650)], "scarf_cape2": [(440, 318), (415, 385), (372, 455), (308, 552)]}
_me = bpy.data.objects["FF_Cape"].data; _tree = BVHTree.FromPolygons([v.co for v in _me.vertices], [p.vertices for p in _me.polygons])
for c, px in CAPE_PX.items():
    P = []
    for q in px:
        o, r = ray(1, *q); h = _tree.ray_cast(o, r)[0]; P.append(h if h and h.y > .04 else F(*q, .165))
    CHAINS[c] = ("spine_03", P)
def cape(p):
    base = trunk(p); q = Vector(pix(1, p))
    down = smooth((1.47 - p.z) / .06) * smooth((p.y - .05) / .05) if p.x < .20 and p.z > 1.30 else float(p.z <= 1.30 and not (p.x > 0 and p.y < 0))
    if not down: return base
    D = sorted((poly_s(q, [Vector(v) for v in CAPE_PX[c]]) + (c,)) for c in CAPE_PX)[:2]; u = D[0][0] / max(D[0][0] + D[1][0], 1e-6)
    S3 = {"spine_03": 1.0}; return mix(base, mix(chain_w(D[0][2], D[0][1], S3), chain_w(D[1][2], D[1][1], S3), u), down)

# hair: root, middle and end joint for each large lock; the small ones ride on the head
HAIR_CHAINS = ["crest", "spire", "fringe_r", "fringe_l", "r_front", "l_upper", "l_side", "l_back", "b_mid", "b_right", "r_back", "r_top", "r_upper", "r_side", "nape_1778_1", "nape_1778_3", "nape_1778_5", "nape_1778_7"]
KNOT = (.10, .52, 1.0)
_h = bpy.data.objects["FF_Hair"]; _raw = json.loads(_h["chains"]); LOCKS = json.loads(_h["locks"])
def along(P, ts, t):
    for (a, ta), (b, tb) in zip(zip(P, ts), zip(P[1:], ts[1:])):
        if t <= tb: return Vector(a).lerp(Vector(b), (t - ta) / (tb - ta))
    return Vector(P[-1])
for c in HAIR_CHAINS: CHAINS["hair_" + c] = ("Head", [along(*_raw[c], t) for t in KNOT])
def hair_weights(ob):
    me = ob.data; t = [a.value for a in me.attributes["along"].data]; l = [a.value for a in me.attributes["lock"].data]; out = []
    cen = {}
    for v in me.vertices: cen.setdefault(l[v.index], []).append(v.co)
    cen = {k: sum(v, Vector()) / len(v) for k, v in cen.items()}; H = {"Head": 1.0}
    nape = [c for c in HAIR_CHAINS if c.startswith("nape")]; own = {}
    for i, n in enumerate(LOCKS):
        if n in HAIR_CHAINS: own[i] = (n, .5 if n.startswith("fringe") else .8)      # the fringe moves least: a run would press it into the face
        elif n.startswith("nape"):
            own[i] = (min(nape, key=lambda c: (CHAINS["hair_" + c][1][1] - cen[i]).length), .55)       # lower rows borrow the nearest chain, softer
    for v in me.vertices:
        o = own.get(l[v.index]); s = t[v.index]
        if not o: out.append(H); continue
        c, k = o; u = 0 if s <= KNOT[0] else (s - KNOT[0]) / (1 - KNOT[0]); out.append(mix(H, chain_w("hair_" + c, u, H), k))
    return out

# ---------------------------------------------------------------- which piece follows what
RIGID = {"FF_Bracer": "lowerarm", "FF_BracerCuff": "lowerarm", "FF_BracerPlate": "lowerarm", "FF_ElbowGuard": "lowerarm", "FF_WristBand": "lowerarm", "FF_HandPlate": "hand", "FF_Greave": "calf", "FF_ShinPlate": "calf",
         "FF_ShinFin": "calf", "FF_KneeBand": "calf", "FF_KneePlate": "calf", "FF_AnkleBand": "calf", "FF_FootPlate": "foot", "FF_Heel": "foot", "FF_ToeCap": "ball"}
SOFT = {"FF_Torso": trunk, "FF_Jacket": trunk, "FF_Placket": trunk, "FF_BeltTop": trunk, "FF_BeltMain": trunk, "FF_BeltSling": trunk, "FF_BeltEnd": trunk, "FF_MantleFlap": cape, "FF_Head": head, "FF_Arms": arm, "FF_HeelGuard_L": boot, "FF_HeelGuard_R": boot, "FF_Trousers": trousers, "FF_Boot_L": boot, "FF_Boot_R": boot,
        "FF_Sleeve_L": sleeve, "FF_Sleeve_R": sleeve, "FF_ScarfUpper": scarf, "FF_ScarfLower": lambda p: mix(scarf(p), {"spine_03": 1.0}, .6), "FF_Cape": cape, "FF_ArmholeTrim": trunk, "FF_FlameInlay": trunk}
AT_CENTRE = {"FF_Eyes": lambda p: {"Head": 1.0}, "FF_Buckle": trunk, "FF_BeltStud": trunk, "FF_FlamePlate": trunk}      # hard pieces on soft ones: the weights of their centre
for n in ("FF_SkirtLower_L", "FF_SkirtLower_R", "FF_SkirtUpper_L", "FF_SkirtUpper_R"): SOFT[n] = skirt
AT_CENTRE["FF_Pouch"] = skirt
