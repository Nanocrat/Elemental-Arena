"""Shared face, headband with a bolt-shaped crest, and white hair blown back with amber tips."""
V = Vector
def flat(name, outline, y, t, mats, coll="Accessories", tilt=None):
    """Plate cut from a front-view outline [(x, z)], at depth y(x, z)."""
    v2, _, f2, *_ = delaunay_2d_cdt([Vector(p) for p in outline], [(i, (i + 1) % len(outline)) for i in range(len(outline))], [], 1, 1e-6)
    P = [V((p.x, y(p.x, p.y), p.y)) for p in v2]; fs = [f if (P[f[1]] - P[f[0]]).cross(P[f[2]] - P[f[0]]).y < 0 else f[::-1] for f in map(tuple, f2)]
    return P, fs
def build_crest():
    bm = bmesh.new(); az = [0, 20, 42, 66, 90, 114, 138, 160, 180, 200, 222, 246, 270, 294, 318, 340]
    up = lambda a: 1.790 - .010 * (1 - math.cos(math.radians(a))) / 2; band(bm, SKULL, az, up, lambda a: up(a) - .030, .007, .012)
    out = [new_obj("LF_Headband", bm, ["Navy"], "Head", 40)]
    bm = bmesh.new(); panel(bm, SKULL, [(0, 1.742), (34, 1.757), (64, 1.764), (60, 1.794), (32, 1.796), (0, 1.812), (-32, 1.796), (-60, 1.794), (-64, 1.764), (-34, 1.757)], .016, .010, 0, step=(30, .05), chamfer=.0025, shape=lambda a, h: .006 * max(0, 1 - abs(a) / 30)); y = lambda x, z: -.082 + (z - 1.79) * .22 + abs(x) * .42
    half = [(.007, 1.792), (.036, 1.784), (.080, 1.846), (.069, 1.852), (.128, 1.950), (.046, 1.866), (.056, 1.860)]
    for k in (1, -1):
        P, fs = flat("", [(x * k, z) for x, z in half], y, .008, None); thick(bm, P, fs, .010, 0, None, .002)
    out.append(new_obj("LF_Crest", bm, ["Gold"], "Head", 20)); bm = bmesh.new()
    c = SKULL.at(0, 1.777, .026); q = [(0, .016), (.011, 0), (0, -.022), (-.011, 0)]; vs = [bm.verts.new(c + V((x, 0, z))) for x, z in q]; f, b = bm.verts.new(c + V((0, -.008, 0))), bm.verts.new(c + V((0, .014, 0)))
    for i in range(4): bm.faces.new((vs[i], vs[(i + 1) % 4], f)); bm.faces.new((vs[(i + 1) % 4], vs[i], b))
    return out + [new_obj("LF_CrestStone", bm, ["Spark"], "Head", 10)]

def storm_locks():
    """[(name, path, half width, half depth, chain or None, kwargs)], all blown back off the forehead."""
    L = []; add = lambda name, p, w, d, chain=None, **k: L.append((name, p, w, d, name if chain else None, k))
    add("top_c", [(-.004, -.044, 1.808), (-.008, .000, 1.862), (-.016, .070, 1.888), (-.030, .165, 1.916)], .032, .024, 1)
    add("top_l", [(.034, -.036, 1.802), (.050, .010, 1.850), (.060, .076, 1.868), (.082, .160, 1.880)], .029, .022, 1)
    add("top_r", [(-.038, -.036, 1.802), (-.056, .010, 1.852), (-.074, .072, 1.876), (-.112, .144, 1.908)], .029, .022, 1)
    add("side_l", [(.060, -.022, 1.782), (.083, .026, 1.812), (.092, .082, 1.818), (.116, .156, 1.822)], .027, .020, 1)
    add("side_r", [(-.060, -.022, 1.782), (-.085, .026, 1.814), (-.100, .076, 1.824), (-.138, .136, 1.842)], .027, .020, 1)
    add("low_l", [(.068, .000, 1.748), (.088, .042, 1.764), (.094, .088, 1.758), (.110, .142, 1.752)], .024, .018, 1)
    add("low_r", [(-.068, .000, 1.748), (-.090, .042, 1.766), (-.100, .084, 1.764), (-.126, .134, 1.766)], .024, .018, 1)
    add("back_c", [(.004, .036, 1.840), (.010, .092, 1.846), (.020, .172, 1.842)], .032, .024, 1)
    add("back_l", [(.040, .056, 1.808), (.052, .106, 1.802), (.068, .164, 1.788)], .029, .021, 1)
    add("back_r", [(-.036, .056, 1.812), (-.050, .106, 1.808), (-.076, .162, 1.800)], .029, .021, 1)
    for z0, z1, out, azs, w in ((1.786, 1.742, .044, (128, 152, 176, 200, 226), .024), (1.746, 1.698, .030, (100, 124, 148, 172, 196, 220, 244, 262), .020), (1.708, 1.660, .016, (118, 140, 162, 184, 206, 228, 246), .017)):
        for q, az in enumerate(azs):
            j = ((q * 37) % 11 - 5) / 5; add(f"nape_{int(z0 * 1000)}_{q}", [SKULL.at(az, z0, .001), SKULL.at(az + 3 * j, (z0 + z1) / 2 + .006, .010 + out * .35), SKULL.at(az + 7 * j, z1 - .006 * j, .006 + out * (1 + .15 * j))], w, .011)
    for k, s in ((1, "l"), (-1, "r")): add("burn_" + s, [(.070 * k, -.014, 1.772), (.080 * k, -.012, 1.732), (.072 * k, -.030, 1.680)], .018, .011); add("burn2_" + s, [(.074 * k, .014, 1.765), (.083 * k, .016, 1.722), (.076 * k, .006, 1.672)], .018, .011)
    add("fall_r", [(-.030, -.044, 1.812), (-.062, -.070, 1.800), (-.080, -.066, 1.755), (-.076, -.062, 1.690)], .015, .010, 1, n=(-.4, -1, .2))
    return L
def build_storm_hair():
    bm = bmesh.new(); ln = bm.verts.layers.float.new("along"); li = bm.verts.layers.int.new("lock"); lk = storm_locks(); chains = {}; tips = set()
    for i, (name, path, w, d, chain, k) in enumerate(lk):
        path = [Vector(p) for p in path]; R, tip, ts = lock_rings(path, w, d, **k); vs, fs = loft(bm, R, cap0=True, tip=tip); bm.verts.ensure_lookup_table()
        for r, t in zip(vs, ts):
            for v in r: v[ln] = t; v[li] = i
        tv = next(v for f in fs[-8:] for v in f.verts if all(v not in r for r in vs)); tv[ln] = 1.0; tv[li] = i
        if chain:
            for f in tv.link_faces: f.material_index = 1
            for f in fs:
                if all(v in vs[-1] or v in vs[-2] for v in f.verts): f.material_index = 1
            chains[name] = [[list(sum(r, Vector()) / 7) for r in R] + [list(tip)], ts + [1.0]]
    ob = new_obj("LF_Hair", bm, ["Hair", "HairTip"], "Hair", 38, doubles=False); ob["chains"] = json.dumps(chains); ob["locks"] = json.dumps([l[0] for l in lk])
    bm = bmesh.new(); hl = {0: 1.794, 20: 1.792, 42: 1.784, 66: 1.750, 90: 1.700, 114: 1.672, 138: 1.658, 160: 1.652, 180: 1.652}; line = lambda a: hl[min(a, 360 - a)]
    loft(bm, [[SKULL.at(a, line(a) + (1.848 - line(a)) * t, .006 if t else .001) for a in AZ16] for t in (0, .22, .45, .68, .86)], cap0=True, tip=V((0, .016, 1.862))); return [ob, new_obj("LF_Scalp", bm, ["Hair"], "Hair", 40)]
def build_head():
    R = face_rings(**FACE); return [build_face("Skin", **FACE), face_mark("LF_Eyes", facet(R, 3, 4), [EYE], "face_eyes", .002, .003)] + build_crest() + build_storm_hair()
