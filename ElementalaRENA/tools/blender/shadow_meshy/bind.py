"""Shadow: which piece follows what, and the bone chains of his hood, skirt, back strip and cape."""
SKIRT = [-172, -128, -86, -50, -20, 20, 50, 86, 128, 172]
def skirt_low(a): return .60 if abs(a) in (86, 128) else .66 if abs(a) == 50 else .74
def sname(a): return "coat_%s%d" % ("r" if a < 0 else "l", abs(a))
for a in SKIRT: CHAINS[sname(a)] = ("pelvis", [HIP.at(a, z, .010) for z in (1.06, lerp(1.06, skirt_low(a), .36), lerp(1.06, skirt_low(a), .68), skirt_low(a))])
def skirt(p):
    a, h, _ = HIP.uv(p); base = {"pelvis": 1.0}; g = SKIRT[:5] if a < 0 else SKIRT[5:]; w = lambda b: chain_w(sname(b), (1.06 - h) / (1.06 - skirt_low(b)), base)
    if a <= g[0]: return w(g[0])
    if a >= g[-1]: return w(g[-1])
    i = max(j for j, b in enumerate(g[:-1]) if b <= a); return mix(w(g[i]), w(g[i + 1]), (a - g[i]) / (g[i + 1] - g[i]))
_s = bpy.data.objects["SF_BackStrip"].data; _z = lambda z: Vector((-.035, .122 + (1.10 - z) * .105, z))
CHAINS["sash_back"] = ("pelvis", [_z(z) for z in (1.09, .90, .68, .40)])
def strip(p): return chain_w("sash_back", (1.09 - p.z) / .69, {"pelvis": 1.0})
CAPE_PX = {"scarf_cape0": [(345, 262), (398, 352), (468, 440), (540, 490), (600, 545)], "scarf_cape1": [(300, 270), (362, 385), (440, 490), (520, 560), (592, 660)], "scarf_cape2": [(255, 270), (310, 380), (378, 480), (440, 552), (494, 610)]}
_me = bpy.data.objects["SF_Cape"].data; _tree = BVHTree.FromPolygons([v.co for v in _me.vertices], [p.vertices for p in _me.polygons])
for c, px in CAPE_PX.items():
    P = []
    for q in px:
        o, r = ray(4, *q); h = _tree.ray_cast(o, r)[0] or _tree.find_nearest(F(*q, .25, 4))[0]; P.append(h - r * -.004)
    CHAINS[c] = ("spine_03", P)
def cape(p):
    base = trunk(p); q = Vector(pix(4, p)); down = smooth((1.52 - p.z) / .10); S3 = {"spine_03": 1.0}
    D = sorted((poly_s(q, [Vector(v) for v in CAPE_PX[c]]) + (c,)) for c in CAPE_PX)[:2]; u = D[0][0] / max(D[0][0] + D[1][0], 1e-6)
    return mix(base, mix(chain_w(D[0][2], D[0][1], S3), chain_w(D[1][2], D[1][1], S3), u), down)
# hood: four chains hang off the crown of the head, so the hem and the beak sway a little while the crown stays put
HOOD = {"hood_back": [(0, .060, 1.850), (0, .140, 1.790), (0, .165, 1.700)], "hood_l": [(.050, .020, 1.850), (.118, .010, 1.770), (.146, .010, 1.685)], "hood_r": [(-.050, .020, 1.850), (-.118, .010, 1.770), (-.146, .010, 1.685)], "hood_front": [(0, -.020, 1.870), (0, -.095, 1.830), (0, -.146, 1.705)]}
for c, P in HOOD.items(): CHAINS[c] = ("Head", [Vector(p) for p in P])
def hood(p):
    H = {"Head": 1.0}; D = sorted(poly_s(p, CHAINS[c][1]) + (c,) for c in HOOD)[:2]; u = D[0][0] / max(D[0][0] + D[1][0], 1e-6)
    w = lambda d: mix(H, chain_w(d[2], min(max((1.862 - p.z) / .165, 0), 1), H), .45 if d[2] == "hood_front" else .9); return mix(w(D[0]), w(D[1]), u)
def suit_arm(p):
    s = "l" if p.x > 0 else "r"; a, e = at("upperarm_" + s), at("lowerarm_" + s); return sleeve(p) if (p - a).dot(e - a) < .4 * (e - a).length_squared else arm(p)
RIGID = {n: "lowerarm" for n in ("FF_Bracer", "FF_BracerCuff", "FF_ForearmPlate", "FF_ElbowGuard", "FF_WristBand")} | {n: "calf" for n in ("FF_Greave", "FF_KneeBand", "FF_KneePlate")} | {"FF_HandPlate": "hand", "FF_ShoulderGuard": "upperarm", "FF_Heel": "foot", "FF_BootPlate": "foot"}
SOFT = {"FF_Torso": trunk, "FF_ShoulderCap": lambda p: sleeve(p), "FF_Head": head, "FF_Arms": suit_arm, "FF_ArmWraps": suit_arm, "FF_Trousers": trousers, "FF_Cowl": scarf, "FF_Mantle": lambda p: mix(trunk(p), scarf(p), .5 * smooth((.15 - abs(p.x)) / .1)), "FF_Hood": hood, "FF_HoodMark": hood, "FF_Cape": cape, "FF_BackStrip": strip,
        "FF_SashTop": trunk, "FF_SashLow": trunk, "FF_SashCross": trunk, "FF_Strap": trunk, "FF_StrapEnd": trunk, "FF_AnklePlate_L": boot, "FF_AnklePlate_R": boot, "FF_Boot_L": boot, "FF_Boot_R": boot, "FF_ToeCap_L": boot, "FF_ToeCap_R": boot}
for n in ("Low", "Mid", "Top"):
    for s in "LR": SOFT[f"FF_Skirt{n}_{s}"] = skirt
SOFT["FF_Tab_L"] = SOFT["FF_Tab_R"] = skirt
AT_CENTRE = {"FF_BuckleChest": trunk, "FF_BuckleSash": trunk, "FF_HoodLining": lambda p: {"Head": 1.0}, "FF_Eyes": lambda p: {"Head": 1.0}, "FF_NoseMark": lambda p: {"Head": 1.0}, "FF_Pauldron": lambda p: {"clavicle_l": .5, "upperarm_l": .5}}
