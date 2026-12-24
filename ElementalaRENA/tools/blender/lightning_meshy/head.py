"""Shared face, the cloth mask over its lower half, spiky swept hair, and the tall collar."""
FACE = {"dz": 0, "dy": .004, "sx": .93, "back": .80}
def build_mask():
    R = face_rings(**FACE); t = .47; rim = [a.lerp(b, u) for a, b, u in zip(R[2], R[3], (t, .30, .30, .30, .30, .30, .30, .30))]
    low = [p + V((0, 0, -.010)) for p in R[0]]
    def out(r, e): c = sum(r, Vector()) / len(r); return [p + V((p.x - c.x, p.y - c.y, 0)).normalized() * e for p in r]
    S_ = [out(low, .004), out(R[1], .004), out(R[2], .0045), out(rim, .0045), out(rim, -.003), out(R[2], -.003), out(R[1], -.003), out(low, -.003)]
    bm = bmesh.new(); loft(bm, S_ + [S_[0]]); return new_obj("LF_Mask", bm, ["Mask"], "Head", 14)
def storm_locks():
    """[(name, path, half width, half depth, has bones, options)]; tips triangulated from the four views."""
    L = []; add = lambda name, path, w, d, ch=0, **k: L.append((name, path, w, d, ch, k))
    add("fore_c", [(.006, -.046, 1.815), (-.010, -.099, 1.792), (-.036, -.111, 1.738), (-.047, -.098, 1.668)], .031, .017, 1, n=(-.2, -1, .15))
    add("fore_l", [(.010, -.046, 1.812), (.032, -.097, 1.790), (.050, -.104, 1.738), (.041, -.099, 1.670)], .029, .016, 1, n=(.3, -1, .15))
    add("fore_r", [(-.016, -.046, 1.816), (-.056, -.086, 1.788), (-.084, -.083, 1.738), (-.108, -.060, 1.684)], .030, .016, 1, n=(-.55, -1, .15))
    add("side_r", [(-.030, -.030, 1.822), (-.082, -.052, 1.796), (-.112, -.036, 1.758), (-.148, -.014, 1.716)], .035, .019, 1, n=(-.7, -1, .5))
    add("side_l", [(.036, -.032, 1.816), (.082, -.050, 1.790), (.108, -.034, 1.752), (.133, -.012, 1.714)], .034, .019, 1, n=(.7, -1, .5))
    add("crest_dn", [(-.026, .014, 1.838), (-.012, -.030, 1.852), (.004, -.062, 1.838), (.014, -.088, 1.800)], .029, .018, 0, n=(.1, -.5, 1))
    add("crest_up", [(-.014, .040, 1.826), (-.014, .018, 1.856), (-.002, -.013, 1.885)], .036, .024, 1, n=(0, -1, .4))
    add("top_l", [(.012, .022, 1.832), (.046, .002, 1.852), (.081, -.032, 1.878)], .030, .022, 1, n=(.2, -1, .4))
    add("top_r", [(-.022, .022, 1.830), (-.068, .026, 1.842), (-.121, .036, 1.853)], .036, .025, 1, n=(-.1, -1, .5))
    add("mid_l", [(.034, -.012, 1.824), (.066, -.018, 1.824), (.101, -.026, 1.834)], .031, .022, 1, n=(.3, -1, .5))
    add("back_r", [(-.040, .040, 1.812), (-.088, .068, 1.804), (-.139, .098, 1.798)], .037, .027, 1, n=(-.4, -.4, 1))
    add("back_l", [(.040, .030, 1.812), (.098, .046, 1.800), (.158, .062, 1.791)], .040, .028, 1, n=(.4, -.4, 1))
    add("rear_up", [(.004, .034, 1.830), (.008, .078, 1.840), (.012, .116, 1.856)], .040, .030, 1, n=(0, .6, 1))
    add("rear_low", [(.008, .052, 1.822), (.012, .108, 1.806), (.016, .146, 1.745)], .044, .026, 1, n=(0, 1, .4))
    add("rear_l", [(.036, .050, 1.806), (.062, .096, 1.790), (.088, .132, 1.752)], .034, .023, 1); add("rear_r", [(-.030, .050, 1.808), (-.056, .096, 1.794), (-.080, .134, 1.760)], .034, .023, 1)
    for z0, z1, out, azs, w in ((1.780, 1.726, .036, (84, 108, 132, 156, 180, 204, 228, 252, 276), .021), (1.738, 1.690, .022, (74, 98, 122, 146, 170, 194, 218, 242, 266, 286), .018)):          # short rows over the ears and the nape
        for q, az in enumerate(azs):
            j = ((q * 37) % 11 - 5) / 5; add(f"nape_{int(z0 * 1000)}_{q}", [SKULL.at(az, z0, .001), SKULL.at(az + 3 * j, (z0 + z1) / 2 + .006, .010 + out * .35), SKULL.at(az + 7 * j, z1 - .006 * j, .006 + out * (1 + .15 * j))], w, .011)
    for k, s in ((1, "l"), (-1, "r")): add("burn_" + s, [(.066 * k, -.024, 1.772), (.080 * k, -.026, 1.728), (.078 * k, -.032, 1.676)], .018, .011)
    return L
def build_storm_hair():
    bm = bmesh.new(); ln = bm.verts.layers.float.new("along"); li = bm.verts.layers.int.new("lock"); lk = storm_locks(); chains = {}
    for i, (name, path, w, d, chain, k) in enumerate(lk):
        R, tip, ts = lock_rings([Vector(p) for p in path], w, d, **k); n0 = len(bm.verts); vs, _ = loft(bm, R, cap0=True, tip=tip); bm.verts.ensure_lookup_table()
        for r, t in zip(vs, ts):
            for v in r: v[ln] = t; v[li] = i
        for v in list(bm.verts)[n0 + len(R) * 7:]: v[ln] = 1.0; v[li] = i
        if chain: chains[name] = [[list(sum(r, Vector()) / 7) for r in R] + [list(tip)], ts + [1.0]]
    ob = new_obj("LF_Hair", bm, ["Hair"], "Hair", 38, doubles=False); ob["chains"] = json.dumps(chains); ob["locks"] = json.dumps([l[0] for l in lk])
    bm = bmesh.new(); hl = {0: 1.786, 20: 1.784, 42: 1.778, 66: 1.750, 90: 1.700, 114: 1.672, 138: 1.658, 160: 1.652, 180: 1.652}; line = lambda a: hl[min(a, 360 - a)]
    loft(bm, [[SKULL.at(a, line(a) + (1.848 - line(a)) * t, .006 if t else .001) for a in AZ16] for t in (0, .22, .45, .68, .86)], cap0=True, tip=V((0, .016, 1.862))); return [ob, new_obj("LF_Scalp", bm, ["Hair"], "Hair", 40)]
def build_collar():
    top = [(0, -.133, 1.598), (.060, -.116, 1.618), (.108, -.070, 1.646), (.133, .004, 1.668), (.128, .070, 1.681), (.076, .117, 1.692), (0, .132, 1.697)]
    low = [(0, -.108, 1.500), (.056, -.106, 1.534), (.098, -.072, 1.580), (.112, .000, 1.612), (.106, .064, 1.616), (.064, .108, 1.612), (0, .122, 1.608)]
    L_ = lambda a, b, t, s=1.0, dz=0.0: [(lerp(p[0], q[0], t) * s, .012 + (lerp(p[1], q[1], t) - .012) * s, lerp(p[2], q[2], t) + dz) for p, q in zip(a, b)]
    return [ringed("LF_Collar", [L_(low, low, 0, .86), low, L_(low, top, .42, .95), L_(low, top, .84), L_(low, top, .85, 1.018), L_(top, top, 0, 1.018), L_(top, top, 0, .94, -.004), L_(low, top, .80, .92), L_(low, top, .40, .84)],
                   ["Purple", "Gold", "Deep"], "Clothing", 36, [0, 0, 0, 1, 1, 1, 1, 2, 2])]
def build_head():
    R = face_rings(**FACE); return [build_face("Skin", **FACE), face_mark("LF_Eyes", facet(R, 3, 4), [EYE], "face_eyes", .002, .003), build_mask()] + build_storm_hair() + build_collar()
