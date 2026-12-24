"""Hood (its own swinging piece), masked face, cowl and shoulder mantle."""
def ringed(name, half, mats, coll="Clothing", angle=20, m=None):
    """Closed ring of cloth from half outlines (front middle -> back middle), mirrored, loops joined into a shell."""
    R = [[Vector(p) for p in r] + [mir(p) for p in r[-2:0:-1]] for r in half]
    bm = bmesh.new(); loft(bm, R + [R[0]]); ob = new_obj(name, bm, mats, coll, angle)
    if m: m(ob)
    return ob
def build_hood():
    V = Vector; z = .0125
    # left half, a grid of (front -> back) rows from the ridge down to the hem
    P = {"beak": V((0, -.147, 1.704)), "peak": F(302, 187, -.118, 9), "low": T(v1=(466, 171), v2=(234, 184)),                       # the opening's edge
         "b0": S(204, 127, 0), "b1": F(302, 162, -.103, 9), "b2": T(v1=(472, 163), v9=(388, 248)),                                              # outer line of the brim band
         "r1": S(230, 102, 0), "r2": V((0, .005, 1.905)), "r3": S(294, 90, 0), "r4": S(311, 105, 0), "r5": S(317, 122, 0), "r6": S(320, 168, 0),   # ridge down the back
         "c1": V((.068, -.050, 1.822)), "c2": V((.080, .010, 1.846)), "c3": V((.0885, .058, 1.844)), "c4": V((.058, .118, 1.842)),                # crown
         "m1": V((.108, -.052, 1.752)), "m2": V((.119, .020, 1.762)), "m3": V((.108, .085, 1.766)), "m4": V((.066, .136, 1.766)),
         "h2": V((.147, .035, 1.688)), "h3": V((.128, .098, 1.698)), "h4": V((.076, .148, 1.703))}
    P["b2"].y = -.018
    N = list(P); left = [("beak", "peak", "b1", "b0"), ("peak", "low", "b2", "m1", "b1"), ("b0", "b1", "c1", "r1"), ("b1", "m1", "c1"), ("r1", "c1", "c2", "r2"), ("c1", "m1", "m2", "c2"), ("r2", "c2", "c3", "r3"), ("c2", "m2", "m3", "c3"),
        ("r3", "c3", "c4", "r4"), ("r4", "c4", "m4", "r5"), ("c3", "m3", "m4", "c4"), ("m1", "b2", "h2", "m2"), ("m2", "h2", "h3", "m3"), ("m3", "h3", "h4", "m4"), ("m4", "h4", "r6", "r5")]
    pts = [P[n].copy() for n in N]; ix = {n: i for i, n in enumerate(N)}; rx = {}
    for n in N:
        if abs(P[n].x) < .004: pts[ix[n]].x = 0; rx[n] = ix[n]
        else: rx[n] = len(pts); pts.append(mir(P[n]))
    f = [tuple(ix[n] for n in q) for q in left]; a, b, c = (pts[i] for i in f[4][:3]); out = (b - a).cross(c - a).z > 0
    f = [q if out else q[::-1] for q in f]; g = [tuple(rx[n] for n in q) for q in left]; g = [q[::-1] if out else q for q in g]
    nor = [Vector() for _ in pts]
    for q in f + g:
        n = (pts[q[1]] - pts[q[0]]).cross(pts[q[2]] - pts[q[0]]).normalized()
        for i in q: nor[i] = nor[i] + n
    bm = bmesh.new(); outer, inner = thick(bm, pts, f + g, .012, 0, [n.normalized() for n in nor])
    bm.faces.ensure_lookup_table(); band = {frozenset(q) for q in (f[0], f[1], g[0], g[1])}; idx = {v: i for i, v in enumerate(outer)}
    for fc in bm.faces:
        k = [idx.get(v) for v in fc.verts]
        if None not in k and frozenset(k) in band or sum(i is not None for i in k) == 2 and all(i in {ix["beak"], ix["peak"], rx["peak"], ix["low"], rx["low"]} for i in k if i is not None): fc.material_index = 1
    out = [new_obj("SF_Hood", bm, ["Hood", "Purple"], "Head", 33)]
    me = out[0].data; sh_ = {}          # the brim keeps its fold line
    for p in me.polygons:
        for e in p.edge_keys: sh_.setdefault(e, set()).add(p.material_index)
    for e in me.edges: e.use_edge_sharp = e.use_edge_sharp or len(sh_[e.key]) > 1
    # the brim's painted crest: a three-pointed mark up the ridge (concept, head detail), laid on the hood
    from mathutils.bvhtree import BVHTree
    me = out[0].data; tree = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons]); bm = bmesh.new()
    for k in (1, -1):
        q = [(267.5, 196), (267.5, 118), (285, 143), (276, 149), (296, 162), (296, 176)]; pp = []
        for x, y in q:
            o, d = ray(9, x, y); h, n, *_ = tree.ray_cast(o, d); pp.append((h + n * .0022, n))
        pp = [(Vector((0 if x < 268 else p.x, p.y, p.z)), n) for (x, _), (p, n) in zip(q, pp)]
        if k < 0: pp = [(mir(p), mir(n)) for p, n in pp]
        fs = [(0, 5, 3), (5, 4, 3), (0, 3, 1), (3, 2, 1)]; P3 = [p for p, _ in pp]
        fs = [t if (P3[t[1]] - P3[t[0]]).cross(P3[t[2]] - P3[t[0]]).dot(pp[t[0]][1]) > 0 else t[::-1] for t in fs]
        thick(bm, P3, fs, .004, 0, [Vector((0, n.y, n.z)).normalized() if abs(p.x) < 1e-6 else n for p, n in pp])
    return out + [new_obj("SF_HoodMark", bm, ["Purple"], "Head", 30, doubles=False)]
def build_head():
    out = [build_face("Mask")]; R = face_rings()
    out.append(face_mark("SF_Eyes", facet(R, 3, 4), [EYE], "face_eyes", .002, .003))
    out.append(face_mark("SF_NoseMark", lambda u, v: facet(R, 3, 2)(u, v), [[(0, -.02), (.34, .02), (.12, .13), (0, .56)]], "Bright", .0012, .003))
    # cowl: stands up around the neck, dips to a point in front
    top = [(0, -.134, 1.600), (.048, -.112, 1.618), (.100, -.070, 1.644), (.150, -.002, 1.674), (.151, .060, 1.681), (.122, .124, 1.678), (.064, .164, 1.674), (0, .178, 1.670)]
    low = [(0, -.112, 1.541), (.050, -.100, 1.558), (.105, -.064, 1.592), (.147, .000, 1.628), (.149, .060, 1.632), (.126, .122, 1.614), (.070, .156, 1.590), (0, .172, 1.572)]
    sh = lambda r, s, dz, cy=.03: [(x * s, cy + (y - cy) * s, z + dz) for x, y, z in r]
    out.append(ringed("SF_Cowl", [sh(low, .60, .012), sh(low, .90, -.010), sh(low, .985, .000), sh(low, 1.0, .010), top, sh(top, .92, -.006), sh(top, .70, -.050)], ["Purple"], angle=22))
    edge = [(0, -.121, 1.481), (.046, -.118, 1.492), (.092, -.104, 1.508), (.153, -.050, 1.552), (.203, .055, 1.612), (.152, .127, 1.575), (.080, .163, 1.546), (0, .179, 1.524)]
    mid = [(0, -.119, 1.520), (.047, -.110, 1.534), (.098, -.082, 1.562), (.150, -.020, 1.606), (.166, .058, 1.630), (.136, .124, 1.604), (.074, .160, 1.574), (0, .176, 1.553)]
    out.append(ringed("SF_Mantle", [sh(low, .72, -.004), sh(edge, .93, -.004), sh(edge, .995, -.009), edge, mid, sh(low, .88, .004)], ["Deep", "Purple"], angle=20, m=lambda ob: [setattr(p, "material_index", 1) for p in ob.data.polygons]))
    # lining between the hood and the cowl, open at the face
    L = Surf(rows((1.58, 0, .030, .118, .110, .118, 2.2), (1.66, 0, .030, .128, .085, .126, 2.2), (1.72, 0, .030, .118, .080, .118, 2.2), (1.78, 0, .030, .100, .070, .104, 2.2)))
    bm = bmesh.new(); az = [48, 70, 92, 114, 136, 158, 180, 202, 224, 246, 268, 290, 312]; zs = (1.59, 1.66, 1.71, 1.76); P = [L.at(a, z) for z in zs for a in az]; n = len(az)
    thick(bm, P, [(r * n + i, r * n + i + 1, (r + 1) * n + i + 1, (r + 1) * n + i) for r in range(3) for i in range(n - 1)], .006); out.append(new_obj("SF_HoodLining", bm, ["Deep"], "Head", 40))
    return out + build_hood()
