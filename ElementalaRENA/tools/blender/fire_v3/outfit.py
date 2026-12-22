"""Fire v3, part 3: torn black sleeveless gi, wide ragged trousers, red leather sash with two hanging tails, fingerless gloves and
open-toed foot wraps, with a flame emblem. Garments are cut from the body surface, so they fit it and keep its skin weights.
Hanging tails get cloth_sash_* bone chains for ClothPhysics. UVs are in metres (textures tile), v runs up the cloth."""
import bpy, bmesh, math, random
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree
import body as B
smooth, table = B.smooth, B.table
X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
CHAINS = {}          # chain name -> (parent bone, joint positions; the last is the unweighted end)
SASH = (1.030, 1.150)
W = B.SHOULDER                                                # everything on the arms sits this much further out
rng = random.Random(3)

def tree(*objs):
    vs, fs = [], []
    for o in objs:
        n = len(vs); vs += [v.co.copy() for v in o.data.vertices]; fs += [[n + i for i in p.vertices] for p in o.data.polygons]
    return BVHTree.FromPolygons(vs, fs)

def cut_from(body, name, keep, mats, arm):
    """A copy of the body faces for which keep(centre) holds, weights included."""
    o = body.copy(); o.data = body.data.copy(); o.name = o.data.name = name; bpy.context.scene.collection.objects.link(o)
    o.data.materials.clear()
    for m in mats: o.data.materials.append(m)
    bm = bmesh.new(); bm.from_mesh(o.data)
    for f in bm.faces: f.material_index = 0
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
    return o, bm

def relax(bm, times, factor=0.5, free=False):
    for _ in range(times):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if free or not v.is_boundary], factor=factor, use_axis_x=True, use_axis_y=True, use_axis_z=True)

def clear_of(bm, bvh, gap):
    """Pushes the cloth out until it is `gap` clear of what is under it."""
    for v in bm.verts:
        hit, n, _, _ = bvh.find_nearest(v.co)
        d = (v.co - hit).dot(n)
        g = gap(v.co) if callable(gap) else gap
        if d < g: v.co += n * (g - d)

def bisect(bm, co, no, only=None, clear=True):
    """Cuts along a plane and drops the side the normal points to."""
    faces = [f for f in bm.faces if only is None or only(f.calc_center_median())]
    geom = list({e for f in faces for e in f.edges} | {v for f in faces for v in f.verts}) + faces
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-5)
    if clear:
        no = Vector(no).normalized(); co = Vector(co)
        dead = [f for f in bm.faces if (only is None or only(f.calc_center_median())) and (f.calc_center_median() - co).dot(no) > 0]
        bmesh.ops.delete(bm, geom=dead, context="FACES")

def ragged(bm, near, out, depth, cuts=2):
    """Tears an edge: splits the boundary edges for which near(mid) holds and pushes the new points in and out along `out`."""
    edges = [e for e in bm.edges if e.is_boundary and near((e.verts[0].co + e.verts[1].co) / 2)]
    bmesh.ops.subdivide_edges(bm, edges=edges, cuts=cuts)
    for v in {v for e in bm.edges if e.is_boundary and near((e.verts[0].co + e.verts[1].co) / 2) for v in e.verts}:
        o = out(v.co) if callable(out) else Vector(out)
        big = noise.noise(v.co * 28.0) * 0.8; small = rng.random() ** 1.5
        v.co += o * depth * (big + small - 0.2)

def finish(o, bm, flat_uv=None):
    bm.normal_update(); bm.to_mesh(o.data); bm.free()
    for p in o.data.polygons: p.use_smooth = True
    return o

def cylinder_uv(o, centre=lambda c: (0.0, 0.02), radius=0.13):
    """UV in metres: round the limb or trunk, and up."""
    me = o.data
    uv = me.uv_layers.get("UVMap") or (me.uv_layers[0] if me.uv_layers else me.uv_layers.new(name="UVMap")); uv.name = "UVMap"
    for p in me.polygons:
        cx, cy = centre(p.center); a0 = math.atan2(p.center.x - cx, -(p.center.y - cy))
        for li in p.loop_indices:
            c = me.vertices[me.loops[li].vertex_index].co; a = math.atan2(c.x - cx, -(c.y - cy))
            a += math.tau * round((a0 - a) / math.tau)
            uv.data[li].uv = (a * radius, c.z)

def rewrite(o, fn):
    """Replaces an object's weights: fn(position, old weights) -> {bone: weight}. Keeps the four strongest."""
    names = {g.index: g.name for g in o.vertex_groups}
    old = [{names[g.group]: g.weight for g in v.groups if g.weight > 1e-4} for v in o.data.vertices]
    new = [fn(v.co, w) for v, w in zip(o.data.vertices, old)]
    o.vertex_groups.clear()
    for i, w in enumerate(new):
        top = sorted(w.items(), key=lambda k: -k[1])[:4]; s = sum(k[1] for k in top)
        for b, k in top:
            (o.vertex_groups.get(b) or o.vertex_groups.new(name=b)).add([i], k / s, "REPLACE")

def mix(a, b, t):
    return {k: a.get(k, 0.0) * (1 - t) + b.get(k, 0.0) * t for k in set(a) | set(b)}

def waist(co):
    """Everything belted together moves as one: pelvis below, easing into the lower spine."""
    t = smooth((co.z - 1.05) / 0.12) * 0.5
    return {"pelvis": 1.0 - t, "spine_01": t}

def belted(co, w):
    return mix(waist(co), w, smooth(abs(co.z - 1.09) / 0.12 - 0.35)) if w else waist(co)

# ------------------------------------------------------------------ gi
def edge_x(z):
    """The left panel's front edge: crosses over at the waist, opens to the side of the neck."""
    return (z - 1.262) * 0.262

def build_gi(body, arm, skin, cloth):
    panels = []
    for s in (1, -1):                                              # his left panel lies on top
        o, bm = cut_from(body, "FF_Gi", lambda c: 1.045 < c.z < 1.64 and abs(c.x) < 0.32 and c.x * s > -0.10, [cloth], arm)
        relax(bm, 14)
        clear_of(bm, skin, lambda c: 0.0085 + (0.0035 if s > 0 and c.y < 0.03 else 0.0) + 0.024 * smooth(1 - abs(c.z - 1.175) / 0.13) * smooth((c.z - 1.09) / 0.05))
        for v in bm.verts:                                         # broad pulled folds running from the shoulder to the sash
            if v.co.z < 1.46:
                k = smooth((1.46 - v.co.z) / 0.1) * smooth((v.co.z - 1.10) / 0.06)
                v.co += v.normal * 0.0034 * k * math.sin(v.co.x * s * 85 + v.co.z * 46 + 2.2 * noise.noise(v.co * 9))
        front = lambda c: c.y < 0.035
        bisect(bm, (0, 0, 1.262), (-s * 1.0, 0, 0.262), front)
        bisect(bm, (-0.0 * s, 0, 0), (-s, 0, 0), lambda c: c.y >= 0.035)
        bisect(bm, (0, 0.03, 1.578), (0, -0.40, 1.0), lambda c: c.y >= 0.035)               # nape
        hole = Vector((0.205 + W, 0, 1.352)); top = Vector((0.228 + W, 0, 1.530)); d = (top - hole).normalized(); no = Vector((d.z * s, 0, -d.x))
        bisect(bm, (hole.x * s, 0, hole.z), no, lambda c: c.x * s > 0.12 and c.z > 1.30)
        ragged(bm, lambda m: m.x * s > 0.17 and m.z > 1.29, lambda c: (no * 0.8 + Vector((0, 0, -0.35 if c.z > 1.45 else 0.1))), 0.017, 2)
        finish(o, bm); panels.append(o)
    a, b = panels
    def shoulder(co, w):
        """The stiff torn cap mostly stays with the shoulder when the arm drops, so it stands off the arm."""
        w = dict(belted(co, w))
        for q in "lr":
            k = w.pop(f"upperarm_{q}", 0.0)
            f = 0.5 * smooth((co.z - 1.40) / 0.06)                  # only the top: lower down the arm would push through it
            if k: w[f"upperarm_{q}"] = k * (1 - f); w[f"clavicle_{q}"] = w.get(f"clavicle_{q}", 0.0) + k * f
        return w
    for o in panels: rewrite(o, shoulder)
    bpy.context.view_layer.objects.active = a
    for o in bpy.context.selected_objects: o.select_set(False)
    a.select_set(True); b.select_set(True); bpy.ops.object.join()
    a.name = a.data.name = "FF_Gi"
    cylinder_uv(a, radius=0.15)
    return a

def build_collar(gi, arm, mat):
    """The folded band round the neck and down both edges, his left end on top."""
    t = tree(gi); objs = []
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap")
    for s in (-1, 1):
        z0 = 1.085 if s > 0 else 1.215                               # the under panel's band starts where it is covered
        path = [Vector(((edge_x(z) + 0.006) * s, -0.3, z)) for z in [z0 + (1.515 - z0) * i / 20 for i in range(21)]]
        pts = []
        for p in path:
            hit, n, _, _ = t.ray_cast(p, Y)
            if hit is None: hit, n, _, _ = t.find_nearest(Vector((p.x, -0.02, p.z)))
            pts.append(hit)
        last = pts[-1]; a0 = math.atan2(abs(last.x), -(last.y - 0.035))
        for i in range(1, 11):                                     # round the neck: the cloth's own top edge, found from the inside
            a = a0 + (math.pi - a0) * i / 10; d = Vector((math.sin(a) * s, -math.cos(a), 0)); z = 1.64
            while z > 1.5:
                hit = t.ray_cast(Vector((0, 0.035, z)), d)[0]
                if hit and (hit - Vector((0, 0.035, z))).length < 0.15: break
                z -= 0.002
            pts.append(hit)
        pts[-1].x = 0.0
        for _ in range(3): pts = [pts[0]] + [(a + b * 2 + c) / 4 for a, b, c in zip(pts, pts[1:], pts[2:])] + [pts[-1]]
        rows = []; run = 0.0
        for i, p in enumerate(pts):
            tan = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            n = t.find_nearest(p)[1]; n = (n - tan * n.dot(tan)).normalized(); across = tan.cross(n).normalized()
            if across.dot(Vector((s, 0, 0)) if p.y < 0.03 else Vector((0.6 * s, 0.6, -1))) < 0: across = -across
            wide = 0.036; lift = 0.0035 if s > 0 else 0.001
            def lay(u, h, p=p, across=across, n=n):               # the band lies on the cloth, folded over its edge
                if u <= 0.001: return p + across * u + n * (h + lift)
                hit, m, _, _ = t.find_nearest(p + across * u); return hit + (m if m.dot(n) > 0 else n) * (h + lift)
            if i: run += (p - pts[i - 1]).length
            prof = ((-0.004, 0.000), (-0.006, 0.005), (0.000, 0.0085), (wide * 0.5, 0.0075), (wide - 0.004, 0.0075), (wide, 0.004), (wide - 0.001, -0.002))
            rows.append(([bm.verts.new(lay(u, h)) for u, h in prof], run))
        for (r0, a), (r1, b) in zip(rows, rows[1:]):
            for i in range(6):
                f = bm.faces.new((r0[i], r0[i + 1], r1[i + 1], r1[i]))
                for l, q in zip(f.loops, ((a, i), (a, i + 1), (b, i + 1), (b, i))): l[uv].uv = (q[0], q[1] / 6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = B.new_object(bm, "FF_Collar", [mat], arm); copy_weights(o, gi); return o

def copy_weights(o, src):
    """Weights from the nearest point of src's surface (blended over the face it lands on)."""
    names = {g.index: g.name for g in src.vertex_groups}; me = src.data
    t = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices for p in me.polygons])
    out = []
    for v in o.data.vertices:
        hit, _, fi, _ = t.find_nearest(v.co); w = {}
        ids = me.polygons[fi].vertices; ks = [1.0 / ((me.vertices[i].co - hit).length + 1e-4) for i in ids]
        for i, k in zip(ids, ks):
            for g in me.vertices[i].groups: w[names[g.group]] = w.get(names[g.group], 0.0) + g.weight * k / sum(ks)
        out.append(w)
    o.vertex_groups.clear(); it = iter(out); rewrite(o, lambda co, _: next(it))

def flame_shape():
    """The emblem: a three-tongued flame round a hollow core, drawn as outlines in a unit square."""
    outer = [(0.50, 0.00), (0.24, 0.07), (0.08, 0.25), (0.06, 0.45), (0.15, 0.62), (0.20, 0.80), (0.27, 0.66), (0.33, 0.72), (0.40, 0.88), (0.50, 1.00), (0.52, 0.86), (0.62, 0.70),
             (0.66, 0.58), (0.72, 0.66), (0.76, 0.80), (0.88, 0.60), (0.94, 0.40), (0.90, 0.22), (0.76, 0.07)]
    inner = [(0.50, 0.13), (0.36, 0.20), (0.31, 0.33), (0.38, 0.46), (0.49, 0.62), (0.54, 0.47), (0.64, 0.38), (0.68, 0.27), (0.62, 0.18)]
    return outer, inner

def emblem(gi, arm, mat, spots):
    """Flame patches laid on the cloth: spots are (centre x, z, height, side: -1 front, +1 back)."""
    t = tree(gi); outer, inner = flame_shape(); bm = bmesh.new()
    for cx, cz, h, side in spots:
        part = bmesh.new()
        for loop in (outer, inner):
            vs = [part.verts.new(((x - 0.5) * h * 0.85, 0, (z - 0.5) * h)) for x, z in loop]
            for a, b in zip(vs, vs[1:] + vs[:1]): part.edges.new((a, b))
        bmesh.ops.triangle_fill(part, use_beauty=True, use_dissolve=False, edges=part.edges)
        bmesh.ops.subdivide_edges(part, edges=[e for e in part.edges if e.calc_length() > h * 0.12], cuts=2, use_grid_fill=True)
        bmesh.ops.triangulate(part, faces=part.faces)
        for v in part.verts:
            p = Vector((cx + v.co.x * (-side), side * 0.4, cz + v.co.z)); hit, n, _, _ = t.ray_cast(p, Y * -side)
            v.co = hit + Y * side * 0.0022
        for f in part.faces:
            f.normal_update()
            if f.normal.y * side < 0: f.normal_flip()
        me = bpy.data.meshes.new("tmp"); part.to_mesh(me); part.free(); bm.from_mesh(me); bpy.data.meshes.remove(me)
    o = B.new_object(bm, "FF_Emblem", [mat], arm)
    uv = o.data.uv_layers.new(name="UVMap")
    for l in o.data.loops: c = o.data.vertices[l.vertex_index].co; uv.data[l.index].uv = (c.x, c.z)
    copy_weights(o, gi); return o

# ------------------------------------------------------------------ trousers and the gi's skirt
LEG = [(0.10, 0.112), (0.18, 0.106), (0.30, 0.096), (0.42, 0.090), (0.52, 0.086), (0.62, 0.093), (0.74, 0.101), (0.86, 0.104)]
def leg_axis(z): return (0.114, table([(0.09, 0.075), (0.30, 0.072), (0.54, 0.042), (0.86, 0.026)], z))

def build_trousers(body, arm, skin, cloth):
    o, bm = cut_from(body, "FF_Trousers", lambda c: 0.075 < c.z < 1.10 and abs(c.x) < 0.26, [cloth], arm)
    relax(bm, 8)
    for v in bm.verts:
        c = v.co; s = 1.0 if c.x >= 0 else -1.0
        if c.z < 0.93:
            ax, ay = leg_axis(c.z); d = Vector((c.x * s - ax, c.y - ay)); r = d.length; a = math.atan2(d.x, -d.y)
            want = table(LEG, c.z) * (1.0 + 0.07 * abs(math.cos(a)))
            z = c.z                                                # folds: stacked at the hem, pulled across the knee, long ones down the thigh
            wob = 2.2 * noise.noise(Vector((c.x * 6, c.y * 6, z * 4)))
            f = 0.0050 * math.sin(4 * a + 9 * z * s + wob) * smooth((0.90 - z) / 0.2) * smooth((z - 0.10) / 0.15)       # long hanging folds
            f += 0.0050 * math.sin(2 * a * s + 70 * z + wob) * smooth(1 - abs(z - 0.47) / 0.12) * (0.5 + 0.5 * math.cos(a - math.pi))   # bunched behind the knee
            f += 0.0045 * math.sin(a * 2 + 80 * z + wob) * smooth((0.24 - z) / 0.10)                                    # stacked at the hem
            t = smooth((0.93 - z) / 0.12); new = r + (max(want, r + 0.008) + f - r) * t
            q = d.normalized() * new
            c.x = max(ax + q.x, 0.004) * s; c.y = ay + q.y
    clear_of(bm, skin, 0.006)
    for v in bm.verts:
        if v.co.x and abs(v.co.x) < 0.004: v.co.x = math.copysign(0.004, v.co.x) if v.co.z < 0.80 else v.co.x
    bisect(bm, (0, 0, 0.100), (0, 0, -1))
    ragged(bm, lambda m: m.z < 0.15, (0, 0, -1), 0.022, 2)
    finish(o, bm); rewrite(o, lambda co, w: belted(co, w) if co.z > 1.0 else w)
    cylinder_uv(o, lambda c: (0.114 * (1 if c.x > 0 else -1), 0.04) if c.z < 0.86 else (0.0, 0.03), 0.105)
    return o

def build_skirt(trousers, arm, cloth):
    """The gi below the sash: one wrapped piece, overlapping at his right hip, torn hem, longest at the open corner."""
    t = tree(trousers); bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap"); N, R = 64, 7
    grid = []
    for r in range(R + 1):
        row = []; u = r / R
        for k in range(N + 1):
            a = math.radians(-38 + 392 * k / N); lap = 0.006 * smooth((k / N - 0.88) / 0.08)
            front = 0.5 + 0.5 * math.cos(a)
            hem = 0.905 - 0.030 * (1 - front) - 0.035 * smooth((k / N - 0.80) / 0.2) - 0.012 * math.sin(3 * a)
            if r == R: hem += 0.016 * noise.noise(Vector((k * 0.45, 0, 0))) + 0.014 * (rng.random() - 0.4)
            z = 1.060 + (hem - 1.060) * u; d = Vector((math.sin(a), -math.cos(a), 0))
            hit, n, _, _ = t.ray_cast(Vector((0, 0.025, max(z, 0.93))) + d * 0.5, -d)
            rad = (hit - Vector((0, 0.025, hit.z))).length + 0.009 + lap + 0.010 * smooth(u) + 0.005 * smooth(u * 1.4) * math.sin(9 * a + 1.0 + 1.5 * u)
            row.append(bm.verts.new(Vector((0, 0.025, z)) + d * rad))
        grid.append(row)
    for r in range(R):
        for k in range(N):
            f = bm.faces.new((grid[r + 1][k], grid[r + 1][k + 1], grid[r][k + 1], grid[r][k]))
            for l, (i, j) in zip(f.loops, ((r + 1, k), (r + 1, k + 1), (r, k + 1), (r, k))): l[uv].uv = (j / N * 1.05, grid[i][j].co.z)
    o = B.new_object(bm, "FF_GiSkirt", [cloth], arm); copy_weights(o, trousers)
    rewrite(o, lambda co, w: mix(waist(co), w, 0.62 * smooth((1.03 - co.z) / 0.12)))
    return o

# ------------------------------------------------------------------ sash
def build_sash(under, arm, strap):
    t = tree(*under); bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap"); N = 56
    lo, hi = SASH
    wraps = ((lo + 0.000, lo + 0.052, 0.0100, 0.4, 0.003), (hi - 0.050, hi, 0.0095, 2.1, -0.003), (lo + 0.034, hi - 0.034, 0.0165, 4.0, 0.004))   # low z, high z, out, phase, tilt
    def surface(a, z):
        d = Vector((math.sin(a), -math.cos(a), 0)); o = Vector((0, 0.02, z))
        for turn in (0.0, 0.03, -0.03, 0.08):                      # a ray can slip through the seam up the back
            e = Vector((math.sin(a + turn), -math.cos(a + turn), 0)); hit = t.ray_cast(o + e * 0.5, -e)[0]
            if hit: return (hit - o).length, d, o
        raise ValueError(f"no cloth under the sash at {a:.2f}, {z:.3f}")
    radius = {}
    for k in range(N):
        a = k / N * math.tau; radius[k] = max(surface(a, z)[0] for z in (lo + 0.01, (lo + hi) / 2, hi - 0.01))
    radius = {k: (radius[k - 1 if k else N - 1] + 2 * radius[k] + radius[(k + 1) % N]) / 4 for k in range(N)}
    for z0, z1, out, ph, tilt in wraps:
        prof = ((0.0, -0.006), (0.0, 0.55), (0.10, 1.0), (0.30, 1.0), (0.5, 1.12), (0.70, 1.0), (0.90, 1.0), (1.0, 0.55), (1.0, -0.006)); rows = []
        for u, h in prof:
            row = []
            for k in range(N):
                a = k / N * math.tau; d = Vector((math.sin(a), -math.cos(a), 0))
                crease = 0.0016 * math.sin(a * 17 + ph * 3 + 3 * u) + 0.0014 * noise.noise(Vector((a * 6, u * 3, ph)))
                z = z0 + (z1 - z0) * u + tilt * math.sin(a + ph) + 0.002 * math.sin(3 * a + ph)
                row.append(bm.verts.new(Vector((0, 0.02, z)) + d * (radius[k] + (out * h if h > 0 else h) + (crease if h > 0.5 else 0))))
            rows.append(row)
        for r in range(len(rows) - 1):
            for k in range(N):
                j = (k + 1) % N; f = bm.faces.new((rows[r][k], rows[r][j], rows[r + 1][j], rows[r + 1][k]))
                for l, (i, q) in zip(f.loops, ((r, k), (r, k + 1), (r + 1, k + 1), (r + 1, k))): l[uv].uv = (q / N * 0.92, prof[i][0])
    # knot, a little to his right of centre: a wrapped loop over a flattened core
    a = -0.16; ra, d, o = surface(a, 1.088); front = o + d * (ra + 0.028); side = d.cross(Z).normalized()
    for rad, scale, off, turn in ((0.034, (1.0, 0.62, 1.05), Vector((0, 0, 0)), 0.0), (0.027, (1.45, 0.72, 0.55), side * 0.004 + d * 0.006 + Z * 0.004, 0.5)):
        vs = bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=9, radius=rad)["verts"]
        for v in vs:
            p = v.co; p = Vector((p.x * scale[0], p.y * scale[1], p.z * scale[2])); p *= 1 + 0.07 * math.sin(p.x * 260 + p.z * 140)
            x, z = p.x * math.cos(turn) - p.z * math.sin(turn), p.x * math.sin(turn) + p.z * math.cos(turn)
            v.co = front + off + side * x + d * p.y + Z * z
        for f in {f for v in vs for f in v.link_faces}:
            for l in f.loops: q = l.vert.co - front; l[uv].uv = (q.dot(side), 0.5 + q.z * 4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = B.new_object(bm, "FF_Sash", [strap], arm); rewrite(o, lambda co, _: waist(co))
    build_tails(front, d, side, arm, strap)
    return o

def build_tails(knot, d, side, arm, strap):
    bm = bmesh.new(); uv = bm.loops.layers.uv.new("UVMap"); layer = bm.verts.layers.deform.verify(); marks = []
    for name, length, w0, w1, swing, joints in (("sash_a", 0.205, 0.032, 0.056, 0.050, 3), ("sash_b", 0.262, 0.034, 0.060, -0.060, 4)):
        def at(t):
            return knot + side * (swing * (smooth(t * 1.1) + 0.12)) * -1 + d * (0.006 + 0.012 * math.sin(t * 2.4)) + Z * (-0.012 - length * t)
        R = 13; rows = []
        for r in range(R + 1):
            t = r / R; p = at(t); tan = (at(t + 0.02) - at(t - 0.02)).normalized(); sd = tan.cross(d).normalized(); out = sd.cross(tan).normalized()
            if out.dot(d) < 0: out = -out
            w = (w0 + (w1 - w0) * smooth(t * 1.5)) * 0.5; ridge = 0.0045 * math.sin(t * 7 + joints); row = []
            for u, h in ((-1, 0.0), (-0.86, 0.0032), (0, 0.0024 + ridge), (0.86, 0.0032), (1, 0.0), (0.86, -0.0024), (0, -0.0030 + ridge), (-0.86, -0.0024)):
                q = p + sd * w * u + out * h
                if r == R: q += tan * (0.034 * (0.5 - 0.5 * u) - 0.010)          # cut on the slant
                row.append(bm.verts.new(q)); marks.append((name, t))
            rows.append(row)
        vv = (0.0, 0.07, 0.5, 0.93, 1.0, 0.93, 0.5, 0.07)
        for r in range(R):
            for i in range(8):
                j = (i + 1) % 8; f = bm.faces.new((rows[r][i], rows[r][j], rows[r + 1][j], rows[r + 1][i]))
                for l, (a, b) in zip(f.loops, ((r, i), (r, j), (r + 1, j), (r + 1, i))): l[uv].uv = (a / R * length, vv[b])
        for row in (rows[0], rows[-1]): bm.faces.new(row)
        CHAINS[name] = ("pelvis", [at(k / joints) for k in range(joints + 1)])
    bm.verts.layers.deform.remove(layer)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = B.new_object(bm, "FF_SashTails", [strap], arm); it = iter(marks)
    rewrite(o, lambda co, _: chain_weights(*next(it)))
    return o

def chain_weights(chain, s, ):
    """Weights at fraction s down a chain: each bone owns its middle, neighbours blend between."""
    parent, pts = CHAINS[chain]; joints = len(pts) - 1; p = s * joints
    if p < 0.5: return {parent: 1.0 - 2 * p, f"cloth_{chain}_0": 2 * p} if p > 0 else {parent: 1.0}
    j = min(int(p - 0.5), joints - 1); f = p - 0.5 - j
    return {f"cloth_{chain}_{j}": 1.0} if j == joints - 1 else {f"cloth_{chain}_{j}": 1.0 - f, f"cloth_{chain}_{j + 1}": f}

def add_chain_bones(arm):
    for o in bpy.context.selected_objects: o.select_set(False)
    arm.select_set(True); bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode="EDIT")
    for chain, (parent, pts) in CHAINS.items():
        prev = arm.data.edit_bones[parent]
        for j, p in enumerate(pts):
            last = j == len(pts) - 1; b = arm.data.edit_bones.new(f"cloth_{chain}_end" if last else f"cloth_{chain}_{j}")
            b.head = p; b.tail = p + (p - pts[j - 1]).normalized() * 0.03 if last else pts[j + 1]; b.parent = prev; b.use_connect = False; prev = b
    bpy.ops.object.mode_set(mode="OBJECT")

# ------------------------------------------------------------------ gloves and foot wraps
FINGERS = ("index", "middle", "ring", "pinky", "thumb")

def lip(bm, depth):
    """Turns every open edge inwards, so the leather has a visible thickness."""
    bm.normal_update(); edges = [e for e in bm.edges if e.is_boundary]; normals = {v: v.normal.copy() for e in edges for v in e.verts}
    new = bmesh.ops.extrude_edge_only(bm, edges=edges)["geom"]
    for v in [g for g in new if isinstance(g, bmesh.types.BMVert)]:
        src = min(normals, key=lambda k: (k.co - v.co).length_squared); v.co -= normals[src] * depth

def ring_band(bm, uv, centre, axis, u, w, section, rows, n=22):
    """A leather band round a limb; section(angle) -> radius, rows: (along, out)."""
    prev = None
    for r, (along, out) in enumerate(rows):
        ring = [bm.verts.new(centre + axis * along + (u * math.cos(a) + w * math.sin(a)) * (section(a) + out)) for a in (k * math.tau / n for k in range(n))]
        if prev:
            for k in range(n):
                j = (k + 1) % n; f = bm.faces.new((prev[k], prev[j], ring[j], ring[k])); f.normal_update(); m = f.calc_center_median() - centre
                for l, (a, b) in zip(f.loops, ((k, r - 1), (k + 1, r - 1), (k + 1, r), (k, r))): l[uv].uv = (a / n * 0.24, b / (len(rows) - 1))
                if f.normal.dot(m - axis * m.dot(axis)) < 0: f.normal_flip()
        prev = ring

def build_gloves(body, arm, skin, leather, strap):
    bones = arm.data.bones; names = {g.index: g.name for g in body.vertex_groups}; me = body.data
    o, bm = cut_from(body, "FF_Gloves", lambda c: abs(c.x) > 0.640 + W, [leather, strap], arm)
    dl = bm.verts.layers.deform.verify(); by = {g.name: g.index for g in o.vertex_groups}
    for s, sx in (("l", 1), ("r", -1)):
        for f in FINGERS:
            b = bones[f"{f}_02_{s}"]; k = 0.30 if f != "thumb" else 0.05
            head, d = b.head_local, (b.tail_local - b.head_local).normalized(); co = head + d * b.length * k
            nxt = bones[f"{f}_03_{s}"]; mid = head + d * b.length
            others = [bones[f"{q}_02_{s}"] for q in FINGERS if q != f]
            def mine(c, head=head, d=d, others=others, sx=sx):
                if c.x * sx < 0.70: return False
                def dist(h, dd): v = c - h; return (v - dd * v.dot(dd)).length
                return (c - head).dot(d) > -0.02 and dist(head, d) < min(dist(q.head_local, (q.tail_local - q.head_local).normalized()) for q in others)
            bisect(bm, co, d, mine)
        bisect(bm, ((0.640 + W) * sx, 0, 0), (-sx, 0, 0), lambda c, sx=sx: c.x * sx > 0.5)
        for f in FINGERS[:4]:                                      # padded knuckles
            k = bones[f"{f}_01_{s}"].head_local
            for v in bm.verts:
                q = v.co - k
                if q.length < 0.02 and v.normal.z > 0.1: v.co += v.normal * 0.0048 * smooth(1 - q.length / 0.018)
    key = lambda c: tuple(round(q, 5) for q in c); under = {key(v.co) for v in bm.verts if not v.is_boundary}
    tucked = [v for v in me.vertices if abs(v.co.x) > 0.70 + W and key(v.co) in under]; assert tucked
    for v, n in [(v, v.normal.copy()) for v in tucked]: v.co -= n * 0.0022          # skin under the leather, clear of it when he makes a fist
    bm.normal_update()
    for v in bm.verts:
        crease = 0.0008 * math.sin(v.co.x * 520 + 2 * noise.noise(v.co * 60)) * smooth((0.76 - abs(v.co.x)) / 0.05)
        v.co += v.normal * (0.0026 + crease)
    lip(bm, 0.0030)
    uv = bm.loops.layers.uv.active
    for f in bm.faces:
        for l in f.loops: l[uv].uv = l[uv].uv * 1.6                # the body's own layout, about 1.6 m a side
    n0 = len(bm.faces)
    for sx in (1, -1):                                             # wrist strap, cuff band
        for x, h, out in ((0.652 + W, 0.021, 0.0052), (0.682 + W, 0.013, 0.0048)):
            c = Vector((x * sx, 0.066, 1.4515))
            def section(a, c=c):
                d = Y * math.cos(a) + Z * math.sin(a); hit = skin.ray_cast(c + d * 0.2, -d)[0]; return (hit - c).length
            half = h / 2; ring_band(bm, uv, c, X * sx, Y, Z, section, ((-half, 0.0), (-half, out * 0.8), (-half * 0.6, out + 0.0012), (0, out + 0.0004), (half * 0.6, out + 0.0012), (half, out * 0.8), (half, 0.0)))
    bm.faces.ensure_lookup_table()
    for f in bm.faces[n0:]: f.material_index = 1
    finish(o, bm)
    missing = [v.index for v in o.data.vertices if not v.groups]
    for i in missing:
        c = o.data.vertices[i].co; o.vertex_groups["lowerarm_l" if c.x > 0 else "lowerarm_r"].add([i], 1.0, "REPLACE")
    return o

TOES = -0.074
def build_wraps(body, arm, leather, strap):
    o, bm = cut_from(body, "FF_FootWraps", lambda c: c.z < 0.175 and abs(c.x) < 0.25, [leather, strap], arm)
    bisect(bm, (0, TOES, 0), (0.0, -1, 0.18)); bisect(bm, (0, 0, 0.165), (0, 0, 1)); relax(bm, 3); bm.normal_update()
    for v in bm.verts:                                             # overlapping turns of the wrap, slanting over the instep
        q = v.co; run = (q.y * 0.85 + q.z * 1.0 + 0.10 * abs(abs(q.x) - 0.114)) / 0.026; step = run - math.floor(run)
        v.co += v.normal * (0.0030 + 0.0028 * (1 - step) * (1 if v.normal.z > -0.5 else 0.2))
    lip(bm, 0.0035); uv = bm.loops.layers.uv.active
    for f in bm.faces:
        for l in f.loops: c = l.vert.co; l[uv].uv = (c.x + c.z * 0.5, c.y * 0.85 + c.z)
    return finish(o, bm)

def lift_feet(body):
    """The base stands 1 cm into the ground; its soles go to floor level."""
    for v in body.data.vertices:
        if v.co.z < 0.07: v.co.z += 0.011 * (1 - smooth((v.co.z + 0.01) / 0.08))

def hide_skin(body):
    """Skin that clothes always cover is removed, so it can never show through them."""
    bm = bmesh.new(); bm.from_mesh(body.data)
    def hidden(c):
        x = abs(c.x)
        if 0.17 < c.z < 1.30 and x < 0.30: return not (c.z > 1.20 and c.y < 0 and x < 0.05)
        if 1.30 <= c.z < 1.52 and x < (0.20 if c.y > 0.05 else 0.17): return c.y > 0.03 or x > edge_x(c.z) + 0.045
        if c.z < 0.17: return c.y > TOES + 0.022
        return 0.665 + W < x < 0.742 + W and abs(c.y - 0.062) < 0.055
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if hidden(f.calc_center_median())], context="FACES")
    bm.to_mesh(body.data); bm.free()

def build(body, arm):
    lift_feet(body); skin = tree(body)
    cloth = B.material("FF_Cloth_Charcoal", (0.074, 0.072, 0.080), 0.95); trim = B.material("FF_Cloth_Trim", (0.105, 0.100, 0.105), 0.95)
    leather = B.material("FF_Armor_Crimson", (0.33, 0.028, 0.026), 0.45); strap = B.material("FF_Cloth_Crimson", (0.36, 0.032, 0.028), 0.45); patch = B.material("FF_Cloth_DarkRed", (0.55, 0.036, 0.026), 0.95)
    gi = build_gi(body, arm, skin, cloth); collar = build_collar(gi, arm, trim)
    emblem(gi, arm, patch, ((0.108, 1.335, 0.082, -1), (0.0, 1.345, 0.180, 1)))
    trousers = build_trousers(body, arm, skin, cloth); build_skirt(trousers, arm, cloth)
    build_sash([gi, trousers], arm, strap)
    build_gloves(body, arm, skin, leather, strap); build_wraps(body, arm, leather, strap)
    hide_skin(body); add_chain_bones(arm)
