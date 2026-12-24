"""Lightning: which piece follows what, and the bone chains of his skirts, back panel, sleeve, rope ends and hair."""
SK = {-132: .62, -92: .66, -58: .68, -30: .72, 30: .72, 60: .68, 94: .64, 134: .58, 176: .52, 212: .56}          # azimuth: where that chain ends
def sname(a): return "robe_%s%d" % ("r" if a < 0 else "l", abs(a))
for a, lo_ in SK.items(): CHAINS[sname(a)] = ("pelvis", [HIP.at(a, lerp(1.09, lo_, t), .012) for t in (0, .36, .68, 1)])
def skirt(p, left):
    a, h, _ = HIP.uv(p); a = a % 360 if left and (a > 5 or a < -100) else a; g = [q for q in SK if (q > 0) == left]; w = lambda b: chain_w(sname(b), (1.09 - h) / (1.09 - SK[b]), {"pelvis": 1.0})
    if a <= g[0]: return w(g[0])
    if a >= g[-1]: return w(g[-1])
    i = max(j for j, b in enumerate(g[:-1]) if b <= a); return mix(w(g[i]), w(g[i + 1]), (a - g[i]) / (g[i + 1] - g[i]))
CHAINS["robe_front"] = ("pelvis", [HIP.at(1, z, .040) for z in (1.09, .87, .64, .40)])
def strip(p): return chain_w("robe_front", (1.09 - p.z) / .69, {"pelvis": 1.0})
for s, E in ROPE_ENDS.items(): CHAINS["cord_" + s.lower()] = ("pelvis", [E[0], E[1], E[2], E[4]])
def rope_end(s): return lambda p: chain_w("cord_" + s.lower(), poly_s(p, CHAINS["cord_" + s.lower()][1])[1], {"pelvis": 1.0})
# the back panel: three chains fanning out from the belt, laid on the finished cloth
PANEL_PX = {"robe_panela": [(284, 412), (290, 480), (312, 555), (347, 632)], "robe_panelb": [(304, 412), (334, 482), (376, 556), (412, 628)], "robe_panelc": [(320, 414), (366, 488), (424, 562), (462, 672)]}
_me = bpy.data.objects["LF_BackPanel"].data; _tree = BVHTree.FromPolygons([v.co for v in _me.vertices], [p.vertices for p in _me.polygons])
for c, px in PANEL_PX.items(): CHAINS[c] = ("pelvis", [(_tree.ray_cast(*ray(4, *q))[0] or _tree.find_nearest(F(*q, .16, 4))[0]) for q in px])
def back_panel(p):
    q = Vector(pix(4, p)); P_ = {"pelvis": 1.0}; D = sorted((poly_s(q, [Vector(v) for v in PANEL_PX[c]]) + (c,)) for c in PANEL_PX)[:2]; u = D[0][0] / max(D[0][0] + D[1][0], 1e-6); return mix(chain_w(D[0][2], D[0][1], P_), chain_w(D[1][2], D[1][1], P_), u)
# the sleeve rides the arm; the long point behind the hand swings on two chains of its own
CHAINS["scarf_sleevea"] = ("lowerarm_l", [V((.372, .070, 1.120)), V((.396, .082, .960)), V((.404, .086, .820)), V((.396, .088, .690))])
CHAINS["scarf_sleeveb"] = ("lowerarm_l", [V((.262, .040, 1.110)), V((.250, .050, 1.040)), V((.246, .056, .960))])
def mantle_sleeve(p):
    base = sleeve(p) if p.z > 1.36 else mix({"upperarm_l": 1.0}, {"lowerarm_l": 1.0}, smooth((1.27 - p.z) / .13)); F_ = {"lowerarm_l": 1.0}; t = smooth((p.y - .010) / .07)
    a, b = chain_w("scarf_sleevea", poly_s(p, CHAINS["scarf_sleevea"][1])[1], F_), chain_w("scarf_sleeveb", poly_s(p, CHAINS["scarf_sleeveb"][1])[1], F_); return mix(base, mix(a, b, smooth((.33 - p.x) / .08)), max(t, .5 * smooth((.32 - p.x) / .06)) * smooth((1.13 - p.z) / .05))
def mantle(p): return mix(trunk(p), {"clavicle_l": 1.0}, .5 * smooth((p.x - .10) / .06) * smooth((p.z - 1.46) / .07))
KNOT = (.10, .52, 1.0); _h = bpy.data.objects["LF_Hair"]; _raw = json.loads(_h["chains"]); LOCKS = json.loads(_h["locks"])
def along(P, ts, t):
    for (a, ta), (b, tb) in zip(zip(P, ts), zip(P[1:], ts[1:])):
        if t <= tb: return Vector(a).lerp(Vector(b), (t - ta) / (tb - ta))
    return Vector(P[-1])
for c, r in _raw.items(): CHAINS["hair_" + c.replace("_", "")] = ("Head", [along(*r, t) for t in KNOT])
def hair_weights(ob):
    me = ob.data; t = [a.value for a in me.attributes["along"].data]; l = [a.value for a in me.attributes["lock"].data]; H = {"Head": 1.0}
    return [mix(H, chain_w("hair_" + LOCKS[i].replace("_", ""), max(0, (s - KNOT[0]) / (1 - KNOT[0])), H), .5 if LOCKS[i].startswith("fore") else .8) if LOCKS[i] in _raw else H for s, i in zip(t, l)]
def mark(p): return mantle_sleeve(p) if p.x > .20 or p.z < 1.24 else mantle(p)
one = lambda b: lambda p: {b: 1.0}
RIGID = {"FF_AnkleTie": "calf", "FF_ArmWrap": "lowerarm", "FF_Beads": "lowerarm", "FF_HandPlate": "hand"}
SOFT = {"FF_Torso": trunk, "FF_Obi": trunk, "FF_Tunic": trunk, "FF_NeckBand": trunk, "FF_Mantle": mantle, "FF_MantleBand": trunk, "FF_MantleSleeve": mantle_sleeve, "FF_MantleMarks": mark, "FF_Collar": scarf, "FF_Arms": arm_weights, "FF_Tattoos": arm_weights, "FF_Head": head, "FF_Mask": head, "FF_Trousers": trousers, "FF_KneeTrim": trousers,
        "FF_SkirtLow_L": lambda p: skirt(p, True), "FF_SkirtTop_L": lambda p: skirt(p, True), "FF_SkirtLow_R": lambda p: skirt(p, False), "FF_SkirtTop_R": lambda p: skirt(p, False), "FF_FrontPanel": strip, "FF_PanelMark": strip, "FF_BackPanel": back_panel, "FF_RopeEnd_L": rope_end("L"), "FF_RopeEnd_R": rope_end("R"), "FF_HarnessStraps": trunk}
for s in "LR":
    for n in ("Foot", "Sole", "SandalStraps", "ShinWrap"): SOFT[f"FF_{n}_{s}"] = boot
AT_CENTRE = {"FF_Eyes": one("Head"), "FF_Cuff": one("lowerarm_r"), "FF_RopeBelt": one("pelvis"), "FF_Harness": one("spine_03"), "FF_HarnessMount": one("spine_03")} | {f"FF_Drum_{i}": one("spine_03") for i in DRUMS}
