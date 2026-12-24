"""Pixels were read off enlarged crops of the owner's screenshots. Views: 1 front, 2 his left side, 3 his right side, 4 back.
FU = front upper, FL = front lower, BU = back upper, RU / RL = right side upper / lower, LU / LL = left side upper / lower: crop pixel -> screenshot pixel."""
V = Vector
FU = lambda x, y: (180 + x / 4, 80 + y / 4)
FL = lambda x, y: (130 + x / 3.5, 410 + y / 3.5)
BU = lambda x, y: (80 + x / 3.8, 20 + y / 3.8)
RU = lambda x, y: (110 + x / 4, 50 + y / 4)
RL = lambda x, y: (110 + x / 4, 440 + y / 4)
LU = lambda x, y: (90 + (x - 820) / 4, 50 + y / 4)
LL = lambda x, y: (90 + (x - 820) / 3.914, 450 + y / 3.914)
def seen(surf, off, v, crop, *pts):
    """(azimuth, height) of crop pixels on a body surface."""
    return hits(surf, off, *((v, *(crop(*p) if crop else p)) for p in pts))
def turn_out(P, fs, n):
    f = fs[0]; w = sum(((P[f[i]] - P[f[0]]).cross(P[f[i + 1]] - P[f[0]]) for i in range(1, len(f) - 1)), Vector()); return fs if w.dot(n) > 0 else [tuple(f)[::-1] for f in fs]
def inside(q, pg):
    c = False
    for a, b in zip(pg, pg[1:] + pg[:1]):
        if (a.y > q.y) != (b.y > q.y) and q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x: c = not c
    return c
def clip(poly, tri):
    """Part of a convex 2D polygon inside a counter-clockwise triangle."""
    for a, b in zip(tri, tri[1:] + tri[:1]):
        e = b - a; out = []; side = lambda p: e.x * (p.y - a.y) - e.y * (p.x - a.x)
        for p, q in zip(poly, poly[1:] + poly[:1]):
            u, v = side(p), side(q)
            if u >= 0: out.append(p)
            if (u > 0 and v < 0) or (u < 0 and v > 0): out.append(p.lerp(q, u / (u - v)))
        poly = out
        if len(poly) < 3: return []
    return poly
def decal(bm, obs, flat, eye, poly, lift=.0014, t=.0040, mat=0):
    """A flat mark cut to the very facets it lies on. flat(p) -> (x, y) where the outline was drawn, eye(p) -> direction from p to the viewer."""
    from mathutils.bvhtree import BVHTree
    v2, _, f2, *_ = delaunay_2d_cdt([Vector(p) for p in poly], [(i, (i + 1) % len(poly)) for i in range(len(poly))], [], 1, 1e-6); D = [[v2[i] for i in f] for f in f2]; D = [d if (d[1] - d[0]).cross(d[2] - d[0]) > 0 else d[::-1] for d in D]
    x0, x1, y0, y1 = min(p[0] for p in poly), max(p[0] for p in poly), min(p[1] for p in poly), max(p[1] for p in poly); P, ix, fs, N = [], {}, [], {}
    trees = [BVHTree.FromPolygons([v.co for v in o.data.vertices], [p.vertices for p in o.data.polygons]) for o in obs]
    for o in obs:
        me = o.data; me.calc_loop_triangles()
        for lt in me.loop_triangles:
            A = [me.vertices[i].co for i in lt.vertices]; n = lt.normal; c = sum(A, Vector()) / 3
            if n.dot(eye(c)) < .05: continue
            q = [Vector(flat(p)) for p in A]
            if max(p.x for p in q) < x0 or min(p.x for p in q) > x1 or max(p.y for p in q) < y0 or min(p.y for p in q) > y1: continue
            w = (q[1] - q[0]).cross(q[2] - q[0])
            if abs(w) < 1e-12: continue
            if w < 0: q, A = q[::-1], A[::-1]; w = -w
            for d in D:
                r = clip(d, q)
                if len(r) < 3: continue
                f = []; W = []
                for p in r:
                    b, g = (p - q[0]).cross(q[2] - q[0]) / w, (q[1] - q[0]).cross(p - q[0]) / w; W.append(A[0] + (A[1] - A[0]) * b + (A[2] - A[0]) * g)
                m = sum(W, Vector()) / len(W); e = eye(m)
                if any(T_.ray_cast(m + e * .002, e, .5)[0] for T_ in trees): continue          # covered by another fold
                for p in W:
                    k = tuple(round(x / 1e-4) for x in p); k = next((z for z in ((k[0] + a, k[1] + b, k[2] + g) for a in (0, -1, 1) for b in (0, -1, 1) for g in (0, -1, 1)) if z in ix), k)
                    if k not in ix: ix[k] = len(P); P.append(p)
                    if ix[k] not in f: f.append(ix[k]); N[ix[k]] = N.get(ix[k], Vector()) + n
                if len(f) > 2: fs.append(turn_out(P, [tuple(f)], n)[0])
    assert fs, "decal lies on nothing"; seen_, ok = set(), []
    for f in fs:          # leave out slivers, and those that collapsed onto a neighbour
        if sum(((P[f[i]] - P[f[0]]).cross(P[f[i + 1]] - P[f[0]]) for i in range(1, len(f) - 1)), Vector()).length < 1e-7: continue
        e = set(zip(f, f[1:] + f[:1]))
        if not e & seen_: seen_ |= e; ok.append(list(f))
    fs = ok
    for v in range(len(P)):          # where two parts of the mark meet in one corner only, each gets a corner of its own
        todo = [f for f in fs if v in f]
        while todo:
            fan = [todo.pop()]; grow = True
            while grow:
                grow = [f for f in todo if any(len(set(f) & set(g)) > 1 for g in fan)]; fan += grow; todo = [f for f in todo if f not in grow]
            if todo:
                c = sum((P[i] for f in fan for i in f), Vector()) / sum(map(len, fan)); P.append(P[v].lerp(c, .02)); N[len(P) - 1] = N[v]
                for f in fan: f[f.index(v)] = len(P) - 1
    fs = [tuple(f) for f in fs]; keep = sorted({i for f in fs for i in f}); new = {i: j for j, i in enumerate(keep)}; nor = [N[i].normalized() for i in keep]
    thick(bm, [P[i] + n * lift for i, n in zip(keep, nor)], [tuple(new[i] for i in f) for f in fs], t, mat, nor)
def screen(v, crop=None):
    """flat, eye for marks drawn on view v; crop = (origin x, origin y, scale) of the enlarged crop they were read from."""
    x, y, k = crop or (0, 0, 1); o = CAM[v][0]; return (lambda p: ((pix(v, p)[0] - x) * k, (pix(v, p)[1] - y) * k)), (lambda p: (o - p).normalized())
def tube(bm, P, O, r, n=6, closed=True, mat=0, ph=0.0, flat=1.0):
    """Tube along points P with outward directions O; r is a number or a list; flat < 1 squashes it along O."""
    R = []; m = len(P)
    for i, p in enumerate(P):
        g = (P[(i + 1) % m] - P[i - 1]) if closed or 0 < i < m - 1 else (P[1] - P[0] if i == 0 else P[-1] - P[-2]); g.normalize(); o = (O[i] - g * O[i].dot(g)).normalized(); s = g.cross(o); q = r[i] if isinstance(r, list) else r
        R.append([p + (o * math.cos(t) * flat + s * math.sin(t)) * q for t in (2 * math.pi * j / n + ph for j in range(n))])
    return loft(bm, R + [R[0]], mat=mat) if closed else loft(bm, R, cap0=True, cap1=True, mat=mat)
def ringed(name, half, mats, coll="Clothing", angle=20, paint=None):
    """Closed ring of cloth from half outlines (front middle -> back middle), mirrored, loops joined into a shell. paint: material of each loop's faces."""
    R = [[Vector(p) for p in r] + [mir(p) for p in r[-2:0:-1]] for r in half]; bm = bmesh.new(); n = len(R[0])
    for i, (a, b) in enumerate(zip(R, R[1:] + R[:1])): loft(bm, [a, b], mat=paint[i] if paint else 0)
    return new_obj(name, bm, mats, coll, angle)
