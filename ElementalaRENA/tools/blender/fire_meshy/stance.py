"""The game's 65-bone skeleton, posed into the reference stance. Everything is modelled around this pose
and taken back to the T-pose at bind time (bind.py), so the posed model equals what was modelled."""
from mathutils import Quaternion
SRC = os.path.join(HERE, "..", "source", "fire_fighter.blend")

def armature():
    a = bpy.data.objects.get("Armature")
    if a:
        if len(a.data.bones) == 65: return a
        for o in [o for o in bpy.data.objects if o.parent == a]: bpy.data.objects.remove(o)        # a bound model: start again from the plain skeleton
        bpy.data.armatures.remove(a.data)
    with bpy.data.libraries.load(os.path.abspath(SRC), link=False) as (s, d): d.objects = ["Armature"]
    a = d.objects[0]; collection("Rig").objects.link(a); a.animation_data_clear()
    assert len(a.data.bones) == 65; a.data.pose_position = "POSE"
    return a
ARM = armature()
# a sculpt whose arms sit differently gets its own arm bones: lift / in = the whole arm up / towards the middle, elbow / hand = metres outwards along the arm
ARM_FIT = {"lift": 0.0, "elbow": 0.0, "hand": 0.0, "in": 0.0} | CFG.get("arm_fit", {})
if any(ARM_FIT.values()):
    bpy.context.view_layer.objects.active = ARM; ARM.hide_set(False); ARM.select_set(True); bpy.ops.object.mode_set(mode="EDIT"); eb = ARM.data.edit_bones
    for s_, k_ in (("l", 1), ("r", -1)):
        up_ = eb["upperarm_" + s_]; fore_ = eb["lowerarm_" + s_]; hand_ = eb["hand_" + s_]; below = lambda b: [b] + [d for c in b.children for d in below(c)]
        for b in below(up_): b.use_connect = False
        for b in below(up_): b.head.z += ARM_FIT["lift"]; b.tail.z += ARM_FIT["lift"]; b.head.x -= ARM_FIT["in"] * k_; b.tail.x -= ARM_FIT["in"] * k_
        for b in below(hand_): b.head.x += ARM_FIT["hand"] * k_; b.tail.x += ARM_FIT["hand"] * k_
        fore_.head.x += ARM_FIT["elbow"] * k_; fore_.tail = hand_.head; up_.tail = fore_.head
    bpy.ops.object.mode_set(mode="OBJECT")
REST = {b.name: b.matrix_local.copy() for b in ARM.data.bones}
HEAD = {n: m.translation.copy() for n, m in REST.items()}

def swing(a, b): return a.normalized().rotation_difference(b.normalized())
def two_bone(root, end, l1, l2, pole):
    d = end - root; L = min(d.length, l1 + l2 - 1e-4); u = d.normalized(); x = (l1 * l1 - l2 * l2 + L * L) / (2 * L)
    p = (pole - u * pole.dot(u)).normalized(); return root + u * x + p * math.sqrt(max(l1 * l1 - x * x, 0)), root + u * L

WRIST = Vector((0.332, 0.000, 1.004)); KNUCKLE = Vector((0.351, -0.004, 0.907))
SPLAY, TOE, CLAV = 11.0, 23.0, 6.5          # degrees: legs apart, feet turned out
ANKLE_Y = 0.078
ANKLE_X = {"l": 0.279, "r": 0.251}      # the reference stands a touch asymmetrically
CURL = {"index": (24, 42, 8), "middle": (27, 44, 9), "ring": (30, 46, 10), "pinky": (33, 48, 10)}
THUMB = (6, 14, 16)
DROP = Vector((0, 0, 0))
POLE = (-0.3, 0.4)      # which way the elbows point: sideways (+ = out), back
FLOOR = 0.0145      # the reference's ground: legs apart lift the feet this much, with the pelvis at rest height

globals().update(CFG.get("stance", {}))
def stance():
    """{bone: matrix that takes rest-pose points to the stance}"""
    D = {}
    def put(n, q, pivot_rest, pivot_new): D[n] = Matrix.Translation(pivot_new) @ q.to_matrix().to_4x4() @ Matrix.Translation(-pivot_rest)
    kids = {b.name: [c.name for c in b.children] for b in ARM.data.bones}
    def inherit(n):
        for c in kids[n]:
            if c not in D: D[c] = D[n].copy()
            inherit(c)
    D["root"] = Matrix(); D["pelvis"] = Matrix.Translation(DROP)
    for s, k in (("l", 1), ("r", -1)):
        fl = lambda v: Vector((v.x * k, v.y, v.z))
        # leg: out from the hip, part of the toe-out in the thigh, the rest in the foot
        hip = HEAD["thigh_" + s] + DROP; sp = Quaternion(Y, -math.radians(SPLAY) * k)
        th = sp @ Quaternion(Z, math.radians(TOE * 0.55) * k); put("thigh_" + s, th, HEAD["thigh_" + s], hip)
        knee = D["thigh_" + s] @ HEAD["calf_" + s]
        want = fl(Vector((ANKLE_X[s], ANKLE_Y, 0))); want.z = knee.z - 0.45
        q = th; calf = HEAD["foot_" + s] - HEAD["calf_" + s]; q = swing(th @ calf, want - knee) @ th
        put("calf_" + s, q, HEAD["calf_" + s], knee); ank = D["calf_" + s] @ HEAD["foot_" + s]
        put("foot_" + s, Quaternion(Z, math.radians(TOE) * k), HEAD["foot_" + s], ank)
        # arm
        put("clavicle_" + s, Quaternion(Y, -math.radians(CLAV) * k) @ Quaternion(Z, -math.radians(6) * k), HEAD["clavicle_" + s], HEAD["clavicle_" + s] + DROP)
        sh = D["clavicle_" + s] @ HEAD["upperarm_" + s]; e0, w0 = HEAD["lowerarm_" + s], HEAD["hand_" + s]; ax = X * k
        E, W = two_bone(sh, fl(WRIST), (e0 - HEAD["upperarm_" + s]).length, (w0 - e0).length, Vector((POLE[0] * k, POLE[1], 0)))
        put("upperarm_" + s, swing(e0 - HEAD["upperarm_" + s], E - sh), HEAD["upperarm_" + s], sh)
        put("lowerarm_" + s, swing(w0 - e0, W - E), e0, E)
        hq = swing(ax, fl(KNUCKLE) - W); put("hand_" + s, hq, w0, W)
        for f, c in CURL.items():
            q = hq
            par = "hand_" + s
            for i, a in enumerate(c):
                n = f"{f}_0{i + 1}_{s}"; q = q @ Quaternion(Y, math.radians(a) * k); put(n, q, HEAD[n], D[par] @ HEAD[n]); par = n
        q = hq
        par = "hand_" + s
        for i, a in enumerate(THUMB):
            n = f"thumb_0{i + 1}_{s}"; b = REST[n]; bend = (Vector((0.5 * k, -0.6, -0.6)).cross(Vector((0.3 * k, 0.75, -0.6)))).normalized()
            q = q @ Quaternion(bend, math.radians(a)); put(n, q, HEAD[n], D[par] @ HEAD[n]); par = n
    inherit("root"); return D
STANCE = stance()
def at(n): return STANCE[n] @ HEAD[n]

def apply_pose(D=None):
    D = D or {}
    for n in [b.name for b in ARM.data.bones]:          # parents come first in bones order
        b = ARM.data.bones[n]; pb = ARM.pose.bones[n]; pb.rotation_mode = "QUATERNION"
        w = D.get(n, Matrix()) @ REST[n]
        if b.parent:
            pw = D.get(b.parent.name, Matrix()) @ REST[b.parent.name]; loc = (REST[b.parent.name].inverted() @ REST[n]).inverted() @ (pw.inverted() @ w)
        else: loc = REST[n].inverted() @ w
        pb.matrix_basis = loc
    bpy.context.view_layer.update()
apply_pose(STANCE)

def limb_frame(lo, hi, side=X):
    """Frame at `lo` with z up the limb towards `hi`, x close to `side`."""
    z = (hi - lo).normalized(); y = z.cross(side).normalized(); x = y.cross(z)
    return Matrix.Translation(lo) @ Matrix((x, y, z)).transposed().to_4x4()
