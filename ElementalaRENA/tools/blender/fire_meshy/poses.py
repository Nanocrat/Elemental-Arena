"""Deformation checks: hand poses, arm / leg poses, and a head-turn + run-bob action. Poses are dicts {bone: world matrix from the
T-pose}, stored as actions (fake user) in the .blend so they can be opened again."""
HANDS = {   # finger: (knuckle, middle, tip) degrees, spread; thumb: (curl x3, across the palm)
    "open": dict(index=(0, 0, 0, -7), middle=(0, 0, 0, -1), ring=(0, 0, 0, 5), pinky=(0, 0, 0, 12), thumb=(-6, -4, 0, -10)),
    "fist": dict(index=(86, 104, 72, 2), middle=(88, 106, 72, 0), ring=(89, 106, 72, -2), pinky=(90, 104, 70, -4), thumb=(14, 32, 44, 36)),
    "relaxed": dict(index=(18, 26, 14, -1), middle=(24, 30, 18, 0), ring=(29, 32, 20, 1), pinky=(33, 32, 20, 3), thumb=(6, 12, 10, 10)),
    "pointing": dict(index=(2, 3, 2, 0), middle=(87, 106, 72, 0), ring=(89, 106, 72, -2), pinky=(90, 104, 70, -4), thumb=(14, 32, 42, 34)),
    "half": dict(index=(42, 48, 30, 0), middle=(46, 50, 32, 0), ring=(48, 52, 32, 0), pinky=(50, 50, 32, 1), thumb=(10, 22, 22, 28))}
KIDS = {b.name: [c.name for c in b.children] for b in ARM.data.bones}
def spread_down(D, n):
    for c in KIDS[n]:
        if c not in D: D[c] = D[n].copy()
        spread_down(D, c)
def turn(D, n, q):
    """Rotate bone n by q (in the parent's frame, T-pose axes) on top of its parent's pose."""
    par = ARM.data.bones[n].parent
    while par and par.name not in D: par = par.parent           # nearest posed ancestor
    P = D[par.name] if par else Matrix(); h = REST[n].translation
    D[n] = P @ Matrix.Translation(h) @ q.to_matrix().to_4x4() @ Matrix.Translation(-h)
def hand(D, s, pose):
    k = 1 if s == "l" else -1; rad = math.radians
    for f in ("index", "middle", "ring", "pinky"):
        a, b, c, sp = pose[f]
        turn(D, f"{f}_01_{s}", Quaternion(Z, rad(sp) * k) @ Quaternion(Y, rad(a) * k)); turn(D, f"{f}_02_{s}", Quaternion(Y, rad(b) * k)); turn(D, f"{f}_03_{s}", Quaternion(Y, rad(c) * k))
    a, b, c, op = pose["thumb"]; t0, t1 = REST["thumb_01_" + s].translation, REST["thumb_04_leaf_" + s].translation; d = (t1 - t0).normalized()
    ax = d.cross(Vector((.25 * k, 1, -.55)).normalized()).normalized()             # curls towards the palm's far side
    turn(D, "thumb_01_" + s, Quaternion(X * k, rad(op)) @ Quaternion(ax, rad(a))); turn(D, "thumb_02_" + s, Quaternion(ax, rad(b))); turn(D, "thumb_03_" + s, Quaternion(ax, rad(c)))
def full(D): D.setdefault("root", Matrix()); spread_down(D, "root"); return D
def hand_pose(name, wrist=None):
    D = {}
    for s in "lr":
        if wrist: turn(D, "hand_" + s, wrist(1 if s == "l" else -1))
        hand(D, s, HANDS[name])
    return full(D)
def ortho(path, centre, look, size, w=420, h=420, up=Z, matcap=True):
    cam = bpy.data.objects.get("RefCam") or bpy.data.objects.new("RefCam", bpy.data.cameras.new("RefCam"))
    if cam.name not in bpy.context.scene.collection.objects: bpy.context.scene.collection.objects.link(cam)
    d = cam.data; d.type = "ORTHO"; d.ortho_scale = size; d.shift_x = d.shift_y = 0; d.sensor_fit = "AUTO"; f = Vector(look).normalized(); r = f.cross(Vector(up)).normalized(); u = r.cross(f)
    cam.matrix_world = Matrix((r, u, -f)).transposed().to_4x4(); cam.location = Vector(centre) - f * 4; d.clip_start = .01; d.clip_end = 20; shoot(cam, w, h, path, matcap)
def store(name, D=None):
    """Keep the current pose as an action."""
    old = bpy.data.actions.get(name)
    if old: bpy.data.actions.remove(old)
    ARM.animation_data_create(); ARM.animation_data.action = bpy.data.actions.new(name); ARM.animation_data.action.use_fake_user = True
    for pb in ARM.pose.bones:
        if pb.name.startswith("cloth_"): continue
        pb.keyframe_insert("rotation_quaternion", frame=1)
        if pb.name in ("root", "pelvis", "thigh_l", "thigh_r"): pb.keyframe_insert("location", frame=1)
    ARM.animation_data.action = None
def body_pose(name):
    """Fight-like poses that stress shoulders, elbows, hips and knees. World-axis rotations from the T-pose."""
    r = math.radians; q = lambda ax, a: Quaternion(ax, r(a)); D = {}
    if name == "guard":
        turn(D, "spine_02", q(Z, 12))
        for s, k, up, inw, el in (("l", 1, 38, 62, 105), ("r", -1, 52, 38, 118)):
            turn(D, "upperarm_" + s, q(Z, -inw * k) @ q(Y, up * k)); turn(D, "lowerarm_" + s, q(Z, -el * k)); turn(D, "hand_" + s, Quaternion()); hand(D, s, HANDS["fist"])
        turn(D, "thigh_l", q(X, -38) @ q(Y, -8)); turn(D, "calf_l", q(X, 45)); turn(D, "thigh_r", q(X, 16) @ q(Y, 12)); turn(D, "calf_r", q(X, 30))
    if name == "punch":
        turn(D, "spine_02", q(Z, -28)); turn(D, "upperarm_l", q(Z, -62)); turn(D, "lowerarm_l", q(Z, -4)); hand(D, "l", HANDS["fist"])
        turn(D, "upperarm_r", q(Y, -60)); turn(D, "lowerarm_r", q(Z, 110)); hand(D, "r", HANDS["fist"]); turn(D, "thigh_l", q(X, -45)); turn(D, "calf_l", q(X, 55)); turn(D, "thigh_r", q(X, 28)); turn(D, "calf_r", q(X, 12))
    if name == "kick":
        for s, k in (("l", 1), ("r", -1)): turn(D, "upperarm_" + s, q(Y, 48 * k)); turn(D, "lowerarm_" + s, q(Z, -70 * k)); hand(D, s, HANDS["relaxed"])
        turn(D, "thigh_l", q(X, -88)); turn(D, "calf_l", q(X, 12)); turn(D, "calf_r", q(X, 14)); turn(D, "thigh_r", q(X, -6))
    if name == "raise":
        for s, k in (("l", 1), ("r", -1)): turn(D, "clavicle_" + s, q(Y, -18 * k)); turn(D, "upperarm_" + s, q(Y, -52 * k)); turn(D, "lowerarm_" + s, q(Y, -12 * k)); hand(D, s, HANDS["open"])
        turn(D, "Head", q(Z, 45) @ q(X, 12))
    return full(D)
BODY = ("guard", "punch", "kick", "raise")
