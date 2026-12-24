"""Lightning: which piece follows what, and the bone chains of his streamers, jacket fall, tails and hair."""
COAT = {-158: .66, -124: .70, -94: .66, -58: .78, 30: .92, 72: .92, 104: .88, 152: .86}          # azimuth: where that chain ends
def sname(a): return "coat_%s%d" % ("r" if a < 0 else "l", abs(a))
for a, lo_ in COAT.items(): CHAINS[sname(a)] = ("pelvis", [HIP.at(a, lerp(1.09, lo_, t), .012) for t in (0, .36, .68, 1)])
def coat(p):
    a, h, _ = HIP.uv(p); g = [q for q in COAT if (q < 0) == (a < 0)]; w = lambda b: chain_w(sname(b), (1.09 - h) / (1.09 - COAT[b]), {"pelvis": 1.0})
    if a <= g[0]: return w(g[0])
    if a >= g[-1]: return w(g[-1])
    i = max(j for j, b in enumerate(g[:-1]) if b <= a); return mix(w(g[i]), w(g[i + 1]), (a - g[i]) / (g[i + 1] - g[i]))
for n, (az, w_, d_, ln) in SHIDE.items(): CHAINS["sash_" + n.replace("_", "")] = ("pelvis", [HIP.at(az, 1.09 - ln * t, .044) for t in (0, .3, .62, 1)])
def shide(n): return lambda p: chain_w("sash_" + n.replace("_", ""), (1.09 - p.z) / SHIDE[n][3], {"pelvis": 1.0})
KNOT = (.10, .52, 1.0); _h = bpy.data.objects["LF_Hair"]; _raw = json.loads(_h["chains"]); LOCKS = json.loads(_h["locks"])
def along(P, ts, t):
    for (a, ta), (b, tb) in zip(zip(P, ts), zip(P[1:], ts[1:])):
        if t <= tb: return Vector(a).lerp(Vector(b), (t - ta) / (tb - ta))
    return Vector(P[-1])
for c, r in _raw.items(): CHAINS["hair_" + c.replace("_", "")] = ("Head", [along(*r, t) for t in KNOT])
def hair_weights(ob):
    me = ob.data; t = [a.value for a in me.attributes["along"].data]; l = [a.value for a in me.attributes["lock"].data]; out = []; H = {"Head": 1.0}
    for s, i in zip(t, l):
        n = LOCKS[i]; out.append(mix(H, chain_w("hair_" + n.replace("_", ""), max(0, (s - KNOT[0]) / (1 - KNOT[0])), H), .45 if n.startswith("fall") else .8) if n in _raw else H)
    return out
one = lambda b: lambda p: {b: 1.0}
RIGID = {n: "calf" for n in ("FF_ShinWrap", "FF_ShinFork", "FF_KneeTie", "FF_AnkleCoil")}
SOFT = {"FF_Torso": trunk, "FF_WaistWrap": trunk, "FF_ChestScar": trunk, "FF_Jacket": trunk, "FF_ShoulderCords": trunk, "FF_Rope": lambda p: {"pelvis": 1.0}, "FF_Arms": lambda p: arm_all(p), "FF_ArmScar": lambda p: arm_all(p), "FF_Sleeve": sleeve, "FF_Head": head, "FF_Trousers": trousers,
        "FF_JacketFall": coat, "FF_EmptySleeve": coat, "FF_TailFront": coat, "FF_TailBack": coat} | {"FF_Shide_" + n: shide(n) for n in SHIDE}
def arm_all(p):
    s = "l" if p.x > 0 else "r"; a, e = at("upperarm_" + s), at("lowerarm_" + s); return sleeve(p) if (p - a).dot(e - a) < .4 * (e - a).length_squared else arm(p)
for s in "LR":
    for n in ("Boot", "Sole"): SOFT[f"FF_{n}_{s}"] = boot
    RIGID["FF_BootStrap"] = "foot"
AT_CENTRE = {n: one("Head") for n in ("FF_Eyes", "FF_Headband", "FF_Crest", "FF_CrestStone")} | {n: one("spine_03") for n in ("FF_Ring", "FF_RingPoles", "FF_RingDrums", "FF_RingMount", "FF_RingCore", "FF_RingSpark")} \
    | {n: one("lowerarm_l") for n in ("FF_CoilSleeve", "FF_Coil", "FF_CoilCaps")} | {"FF_HandPlate": one("hand_l"), "FF_WristWrap": one("lowerarm_r"), "FF_Buckle": one("pelvis")}
