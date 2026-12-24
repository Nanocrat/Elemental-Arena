"""Skins the finished stance model to the skeleton and takes it back to the T-pose. Shared by every fighter built here;
each fighter's bind.py says which piece follows what. Armour follows one bone, cloth blends along the body, hair / skirt / cape
follow `cloth_<part>_<chain>_<n>` bone chains that ClothPhysics (scripts/vfx/cloth_physics.gd) simulates in game."""
from mathutils.bvhtree import BVHTree

def norm(w, n=4):
    w = sorted(((b, x) for b, x in w.items() if x > .004), key=lambda t: -t[1])[:n]; s = sum(x for _, x in w); return {b: x / s for b, x in w}
def mix(a, b, t): return {k: a.get(k, 0) * (1 - t) + b.get(k, 0) * t for k in {**a, **b}}
def blend(z, stops):
    """stops: [(z, bone)] rising; smooth hand-over between neighbours."""
    if z <= stops[0][0]: return {stops[0][1]: 1.0}
    for (z0, a), (z1, b) in zip(stops, stops[1:]):
        if z <= z1: return mix({a: 1.0}, {b: 1.0}, smooth((z - z0) / (z1 - z0)))
    return {stops[-1][1]: 1.0}
def hinge(p, up, mid, dn, reach):
    """0 above the joint `mid`, 1 below it, measured across the bend."""
    a, m, c = at(up), at(mid), at(dn); n = ((m - a).normalized() + (c - m).normalized()).normalized(); return smooth(((p - m).dot(n) + reach) / (2 * reach))

TRUNK = [(1.08, "pelvis"), (1.18, "spine_01"), (1.30, "spine_02"), (1.42, "spine_03")]
def trunk(p):
    w = blend(p.z, TRUNK); s = "l" if p.x > 0 else "r"
    return mix(w, {"clavicle_" + s: 1.0}, .75 * smooth((abs(p.x) - .07) / .10) * smooth((p.z - 1.40) / .08))
def scarf(p): return blend(p.z, [(1.53, "spine_03"), (1.68, "neck_01")]) if p.z < 1.68 else {"spine_03": .35, "neck_01": .65}
def head(p): return blend(p.z, [(1.545, "spine_03"), (1.580, "neck_01"), (1.625, "Head")])
def arm(p):
    s = "l" if p.x > 0 else "r"; return mix({"upperarm_" + s: 1.0}, {"lowerarm_" + s: 1.0}, hinge(p, "upperarm_" + s, "lowerarm_" + s, "hand_" + s, .035))
def sleeve(p):
    s = "l" if p.x > 0 else "r"; a, e = at("upperarm_" + s), at("lowerarm_" + s); h = (p - a).dot((e - a).normalized())
    return mix({"clavicle_" + s: 1.0}, {"upperarm_" + s: 1.0}, smooth((h + .055) / .075))
def trousers(p):
    s = "l" if p.x > 0 else "r"; leg = mix({"thigh_" + s: 1.0}, {"calf_" + s: 1.0}, hinge(p, "thigh_" + s, "calf_" + s, "foot_" + s, .055))
    w = mix(blend(p.z, TRUNK), leg, smooth((at("thigh_l").z + .06 - p.z) / .13))
    if abs(p.x) < .02 and p.z > .90: w = mix({"pelvis": 1.0}, {"thigh_l": .5, "thigh_r": .5}, .45)      # the crotch belongs to both legs
    return w
def boot(p):
    s = "l" if p.x > 0 else "r"; f = STANCE["foot_" + s].to_3x3() @ -Y; f.z = 0; f.normalize()
    w = mix({"foot_" + s: 1.0}, {"ball_" + s: 1.0}, smooth(((p - at("ball_" + s)).dot(f) + .025) / .05))
    a = at("foot_" + s); up = (at("calf_" + s) - a).normalized(); return mix(w, {"calf_" + s: 1.0}, smooth(((p - a).dot(up) + .012) / .062))          # above the ankle a shaft belongs to the shin, so a lifted heel never parts from the leg

# ---------------------------------------------------------------- bone chains
CHAINS = {}      # name -> (parent bone, [points, last = end])
def cname(c, j): return f"cloth_{c}_{j}"
def chain_w(c, s, parent):
    """Weights at fraction s down a chain: the root stays on `parent`, neighbours blend."""
    n = len(CHAINS[c][1]) - 1; p = s * n
    if p < .5: return mix(parent, {cname(c, 0): 1.0}, 2 * max(p, 0))
    j = min(int(p - .5), n - 1); f = p - .5 - j
    return {cname(c, j): 1.0} if j == n - 1 else {cname(c, j): 1 - f, cname(c, j + 1): f}
def poly_s(q, P):
    """(distance, fraction) of the closest point on a polyline, fraction counted per segment."""
    best = None
    for i, (a, b) in enumerate(zip(P, P[1:])):
        d = b - a; t = max(0, min(1, (q - a).dot(d) / d.length_squared)); e = (q - a - d * t).length
        if best is None or e < best[0]: best = (e, (i + t) / (len(P) - 1))
    return best

def weights_of(ob):
    n = ob.name.replace(PFX, "FF_", 1); V = [v.co for v in ob.data.vertices]
    if n == "FF_Hands": return json.loads(ob["weights"])
    if n == "FF_Hair": return hair_weights(ob)
    if n == "FF_Scalp": return [{"Head": 1.0}] * len(V)
    if n in SOFT: return [SOFT[n](p) for p in V]
    if n in AT_CENTRE: return [AT_CENTRE[n](sum(V, Vector()) / len(V))] * len(V)
    return [{RIGID[n[:-2]] + "_" + n[-1].lower(): 1.0}] * len(V)

SOLE = CFG.get("sole", .0128)        # the reference stands this much above the skeleton's floor
def bind():
    for s in "lr":      # so the legs are carried this much lower in the T-pose (soles on z = 0); the stance pose lifts them back
        for n in ("thigh_", "calf_", "foot_", "ball_", "ball_leaf_"): STANCE[n + s] = Matrix.Translation((0, 0, SOLE)) @ STANCE[n + s]
    bpy.context.view_layer.objects.active = ARM; ARM.hide_set(False); ARM.select_set(True); bpy.ops.object.mode_set(mode="EDIT"); eb = ARM.data.edit_bones
    for c, (parent, P) in CHAINS.items():
        prev = eb[parent]; I = STANCE[parent].inverted(); P = [I @ p for p in P]
        for j, p in enumerate(P):
            last = j == len(P) - 1; b = eb.new(cname(c, "end" if last else j)); b.head = p; b.tail = p + (p - P[j - 1]).normalized() * .03 if last else P[j + 1]; b.parent = prev; prev = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for c, (parent, P) in CHAINS.items():
        for j in list(range(len(P) - 1)) + ["end"]: STANCE[cname(c, j)] = STANCE[parent].copy()
    for b in ARM.data.bones: REST[b.name] = b.matrix_local.copy()
    ARM.data.pose_position = "POSE"; apply_pose(STANCE); worst = 0
    obs = [o for o in bpy.data.objects if o.type == "MESH" and o.name.startswith(PFX)]
    for ob in obs:
        W = [norm(w) for w in weights_of(ob)]; me = ob.data; was = [v.co.copy() for v in me.vertices]; g = {}
        for v, w in zip(me.vertices, W):
            M = Matrix(((0,) * 4,) * 4)
            for b, x in w.items(): M += STANCE[b] * x
            v.co = M.inverted() @ v.co
        ob.vertex_groups.clear()
        for i, w in enumerate(W):
            for b, x in w.items():
                if b not in g: g[b] = ob.vertex_groups.new(name=b)
                g[b].add([i], x, "REPLACE")
        ob.parent = ARM; md = ob.modifiers.new("Armature", "ARMATURE"); md.object = ARM; me.update()
        for k in ("weights", "chains", "locks"):
            if k in ob: del ob[k]
        for k in ("wid", "along", "lock"):
            if k in me.attributes: me.attributes.remove(me.attributes[k])
        bpy.context.view_layer.update(); ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        worst = max([worst] + [(a.co - b).length for a, b in zip(ev.vertices, was)])
    return worst
