"""The face every fighter shares: a faceted mask. A brow crease that comes to a point in the middle, one ridge down to a sharp chin,
flat planes to each side. Read off the Shadow reference (his view 9); `dz`, `dy`, `sx` seat it on another fighter's skull."""
def face_rings(dz=0.0, dy=0.0, sx=1.0, back=1.0):          # back < 1 tucks the back of the skull and the crown in under hair
    v = lambda x, y, z: Vector((x * sx * (1 if y < .01 else (1 + back) / 2), (y if y < .01 else .01 + (y - .01) * back) + dy, z + dz - (.10 * (1 - back) if z > 1.8 else 0)))
    half = [[(0, -.010, 1.545), (.038, .000, 1.545), (.050, .034, 1.545), (.036, .066, 1.545), (0, .078, 1.545)],                                  # neck
            [(0, -.016, 1.612), (.038, -.006, 1.618), (.052, .032, 1.630), (.038, .068, 1.630), (0, .080, 1.630)],
            [(0, -.074, 1.619), (.057, -.036, 1.664), (.064, .018, 1.676), (.046, .076, 1.672), (0, .092, 1.668)],                                # chin, jaw line
            [(0, -.090, 1.702), (.081, -.046, 1.722), (.084, .020, 1.724), (.060, .084, 1.722), (0, .104, 1.722)],                                # brow crease
            [(0, -.076, 1.766), (.066, -.046, 1.778), (.075, .020, 1.782), (.054, .078, 1.782), (0, .096, 1.782)],                                # forehead
            [(0, -.044, 1.832), (.040, -.024, 1.838), (.046, .020, 1.842), (.032, .058, 1.838), (0, .068, 1.838)]]
    return [[v(*p) for p in r] + [v(-x, y, z) for x, y, z in r[3:0:-1]] for r in half]
def build_face(skin="Skin", **k):
    bm = bmesh.new(); loft(bm, face_rings(**k), cap0=True, cap1=True); return new_obj("FF_Head", bm, [skin], "Body", 14)
def face_mark(name, quad, polys, mat_, lift=.0015, t=.003, coll="Head"):
    """Thin plates lying on one facet pair of the face. quad(u, v) -> point on the left facet; polys in (u, v), mirrored to the right."""
    bm = bmesh.new()
    for poly in polys:
        for k in (1, -1):
            P = [quad(*p) for p in poly]; n = (quad(1, 0) - quad(0, 0)).cross(quad(0, 1) - quad(0, 0)).normalized(); n = n if n.y < 0 else -n
            P = [p + n * lift for p in P]; P, n = (P, n) if k > 0 else ([mir(p) for p in P], mir(n)); f = tuple(range(len(P)))
            f = f if (P[1] - P[0]).cross(P[2] - P[0]).dot(n) > 0 else f[::-1]; thick(bm, P, [f], t, 0, [n] * len(P))
    return new_obj(name, bm, [mat_], coll, 30)
def facet(rings, lo, hi, side0=0, side1=1):
    """Bilinear patch between two rings: u from the middle to the side, v from ring `lo` to ring `hi`."""
    a, b, c, d = rings[lo][side0], rings[lo][side1], rings[hi][side0], rings[hi][side1]
    return lambda u, v: a.lerp(b, u).lerp(c.lerp(d, u), v)
EYE = [(.24, .10), (.52, .10), (.80, .62), (.48, .40)]          # slits above the brow crease, outer corners up
