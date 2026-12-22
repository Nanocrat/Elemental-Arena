"""Stylised "hand-painted" tileable textures, generated with numpy (no image tool in the loop).

Style follows ElementalArena_Texture_StarterPack/: one unified hue per material; big chamfered
blocks or planks separated by dark mortar/gaps; a light bevel rim on edges facing the upper-left
light and a dark rim on the others; faces made of broad flat facets (Voronoi cells) instead of noise;
a few restrained cracks with a lit lip. Low-frequency detail only.

Arrays are sRGB 0..1, shape (n, n, 3), row 0 at the BOTTOM (Blender image order). Every tiling
texture wraps seamlessly. Used by tools/blender/build_castle_kit.py.

Preview on its own (writes PNGs and a 3x3 tiling sheet):
  blender -b --factory-startup --python tools/blender/painted_textures.py -- <out_dir>
"""

import math

import numpy as np

LIGHT = np.array([-0.6, 0.8])  # painted light direction: from the upper left


# ------------------------------------------------------------------ building blocks

def voronoi(n, gx, gy, rng, aspect=1.0):
    """Tileable Voronoi over a gx x gy jittered grid: (cell value in -1..1, distance to cell edge in px).
    aspect < 1 stretches the cells along y (bark plates, wood)."""
    pts = rng.random((gy, gx, 2))
    vals = rng.uniform(-1, 1, (gy, gx))
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32) + 0.5
    X, Y = xs * gx / n, ys * gy / n
    ci, cj = np.floor(X).astype(int), np.floor(Y).astype(int)
    sx, sy = n / gx, n / gy * aspect
    d1 = np.full((n, n), np.inf, np.float32)
    d2 = d1.copy()
    val = np.zeros((n, n), np.float32)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            cx, cy = ci + ox, cj + oy
            p = pts[cy % gy, cx % gx]
            d = np.hypot((X - cx - p[..., 0]) * sx, (Y - cy - p[..., 1]) * sy)
            closer = d < d1
            d2 = np.where(closer, d1, np.minimum(d2, d))
            val = np.where(closer, vals[cy % gy, cx % gx], val)
            d1 = np.where(closer, d, d1)
    return val, d2 - d1


def bevel_field(dx, dy, hw, hh, chamfer):
    """Inset distance (px, negative outside) to a chamfered rectangle and the outward normal of the nearest edge."""
    ax, ay = np.abs(dx), np.abs(dy)
    d1, d2 = hw - ax, hh - ay
    d3 = (hw + hh - chamfer - ax - ay) / math.sqrt(2)
    d = np.minimum(np.minimum(d1, d2), d3)
    sx, sy = np.sign(dx), np.sign(dy)
    diag = (d == d3) & (d < d1) & (d < d2)
    nx = np.where(diag, sx / math.sqrt(2), np.where(d == d1, sx, 0.0))
    ny = np.where(diag, sy / math.sqrt(2), np.where(d == d2, sy, 0.0))
    return d, nx, ny


def seg_dist(px, py, a, b):
    vx, vy = b[0] - a[0], b[1] - a[1]
    t = np.clip(((px - a[0]) * vx + (py - a[1]) * vy) / (vx * vx + vy * vy + 1e-9), 0, 1)
    return np.hypot(px - a[0] - t * vx, py - a[1] - t * vy)


def crack(dx, dy, hw, hh, rng, vertical=False):
    """A wandering crack entering from an edge: (dark line mask, lit lip mask)."""
    if vertical:
        pts = [(rng.uniform(-hw, hw) * 0.8, rng.uniform(-hh * 0.4, hh * 0.4))]
        heading = rng.choice([-1, 1]) * math.pi / 2 + rng.uniform(-0.25, 0.25)
    else:
        side = rng.integers(4)
        edge = [(-hw, rng.uniform(-hh, hh)), (hw, rng.uniform(-hh, hh)), (rng.uniform(-hw, hw), -hh), (rng.uniform(-hw, hw), hh)][side]
        pts = [edge]
        heading = math.atan2(-edge[1], -edge[0]) + rng.uniform(-0.6, 0.6)
    size = min(hw, hh) * (1.6 if vertical else 1.0)
    for _ in range(rng.integers(2, 4)):
        heading += rng.uniform(-0.7, 0.7)
        step = size * rng.uniform(0.25, 0.5)
        x, y = pts[-1]
        pts.append((x + math.cos(heading) * step, y + math.sin(heading) * step))
    dist = np.full(dx.shape, np.inf)
    lip = dist.copy()
    for a, b in zip(pts, pts[1:]):
        dist = np.minimum(dist, seg_dist(dx, dy, a, b))
        lip = np.minimum(lip, seg_dist(dx + LIGHT[0] * 2.2, dy + LIGHT[1] * 2.2, a, b))
    line = dist < 1.3
    return line, (lip < 1.3) & ~line


def _mix(a, b, t):
    return a + (np.asarray(b) - a) * t[..., None]


def shade(d, lit, face, colours, rim):
    """Final colour from tile inset distance d (px, <0 = mortar), bevel lighting and the face colour."""
    base, light, shadow, mortar = colours
    band = ((d >= 0) & (d < rim)).astype(float)
    out = _mix(face, light, np.clip(lit, 0, 1) * band * 0.8)
    out = _mix(out, shadow, np.clip(-lit, 0, 1) * band * 0.75)
    out *= (0.84 + 0.16 * np.clip(d / (rim * 3.5), 0, 1))[..., None]  # soft occlusion near the joints
    out[d < 0] = mortar
    return out


def faces(base, n, rng, cells, amount, per_tile):
    """Face colour: base hue, per-tile value shift, broad flat facets."""
    facet, _ = voronoi(n, cells[0], cells[1], rng)
    return np.asarray(base)[None, None, :] * ((1 + per_tile) * (1 + amount * facet))[..., None]


# ------------------------------------------------------------------ materials

def blocks(n, rows, widths, colours, rng, chamfer=14, rim=6, mortar=8, cells=(14, 14), facet=0.08,
           tile_var=0.06, cracks=0.35, stagger=True):
    """Running-bond chamfered blocks (walls, trim, roof slates); stagger=False keeps a straight grid (iron plates)."""
    row_h = n // rows
    d, lit, var = np.empty((n, n)), np.empty((n, n)), np.empty((n, n))
    line, lip = np.zeros((n, n), bool), np.zeros((n, n), bool)
    yy, xx = np.mgrid[0:row_h, 0:n].astype(float) + 0.5
    for r in range(rows):
        rd, rl, rv = np.full((row_h, n), -1.0), np.zeros((row_h, n)), np.zeros((row_h, n))
        rc, rh = np.zeros((row_h, n), bool), np.zeros((row_h, n), bool)
        x = 0
        while x < n:
            w = int(rng.integers(widths[0], widths[1]))
            if n - x - w < widths[0]:
                w = n - x
            sl = slice(x, x + w)
            dx, dy = xx[:, sl] - (x + w / 2), yy[:, sl] - row_h / 2
            hw, hh = w / 2 - mortar / 2, row_h / 2 - mortar / 2
            bd, nx, ny = bevel_field(dx, dy, hw, hh, chamfer)
            rd[:, sl], rl[:, sl] = bd, nx * LIGHT[0] + ny * LIGHT[1]
            rv[:, sl] = rng.uniform(-tile_var, tile_var)
            if rng.random() < cracks:
                c, h = crack(dx, dy, hw, hh, rng)
                rc[:, sl] |= c & (bd > rim)
                rh[:, sl] |= h & (bd > rim)
            x += w
        shift = int(rng.integers(0, n)) if stagger else 0
        rs = slice(r * row_h, (r + 1) * row_h)
        for dst, src in ((d, rd), (lit, rl), (var, rv), (line, rc), (lip, rh)):
            dst[rs] = np.roll(src, shift, 1)
    out = shade(d, lit, faces(colours[0], n, rng, cells, facet, var), colours, rim)
    out[lip] = _mix(out[lip], colours[1], np.full(lip.sum(), 0.45))
    out[line] = np.asarray(colours[3]) * 1.15
    return np.clip(out, 0, 1)


def diamonds(n, per, colours, rng, chamfer=8, rim=7, mortar=8, cells=(10, 10), facet=0.08, tile_var=0.06, cracks=4):
    """Diagonal flagstones (floors): `per` diamonds across the texture."""
    p = n / per
    s2 = math.sqrt(2)
    ys, xs = np.mgrid[0:n, 0:n].astype(float) + 0.5
    a, b = xs + ys, xs - ys
    ia, ib = np.floor(a / p).astype(int), np.floor(b / p).astype(int)
    du, dv = (a - (ia + 0.5) * p) / s2, (b - (ib + 0.5) * p) / s2
    half = p / 2 / s2 - mortar / 2
    d, nu, nv = bevel_field(du, dv, half, half, chamfer)
    lit = ((nu + nv) / s2) * LIGHT[0] + ((nu - nv) / s2) * LIGHT[1]
    table = rng.uniform(-tile_var, tile_var, (per, per))
    out = shade(d, lit, faces(colours[0], n, rng, cells, facet, table[ia % per, ib % per]), colours, rim)
    for _ in range(cracks):
        cell = (ia % per == rng.integers(per)) & (ib % per == rng.integers(per))
        c, h = crack(du, dv, half, half, rng)
        out[h & cell & (d > rim)] = _mix(out[h & cell & (d > rim)], colours[1], np.full((h & cell & (d > rim)).sum(), 0.45))
        out[c & cell & (d > rim)] = np.asarray(colours[3]) * 1.15
    return np.clip(out, 0, 1)


def planks(n, count, colours, rng, gap=8, rim=6, splits=5):
    """Vertical planks with long faceted streaks and a few splits (wood). Seamless both ways."""
    edges = np.linspace(0, n, count + 1)
    edges[1:-1] += rng.uniform(-0.18, 0.18, count - 1) * n / count
    xs = np.arange(n) + 0.5
    ys = np.arange(n)[:, None] + 0.5
    d, lit, var = np.full(n, -1.0), np.zeros(n), np.zeros(n)
    for k in range(count):
        x0, x1 = edges[k], edges[k + 1]
        m = (xs >= x0) & (xs < x1)
        dx = xs[m] - (x0 + x1) / 2
        d[m] = (x1 - x0) / 2 - gap / 2 - np.abs(dx)
        lit[m] = np.sign(dx) * LIGHT[0]
        var[m] = rng.uniform(-0.07, 0.07)
    D, L, V = np.repeat(d[None], n, 0), np.repeat(lit[None], n, 0), np.repeat(var[None], n, 0)
    out = shade(D, L, faces(colours[0], n, rng, (count * 3, 5), 0.12, V), colours, rim)
    # Long painted streaks along the grain (wander is periodic in y, so it still tiles).
    for _ in range(count * 3):
        x = rng.uniform(0, n)
        wobble = x + 6 * np.sin(ys * 2 * math.pi / n * rng.integers(1, 3) + rng.uniform(0, 6))
        dist = np.abs(xs[None, :] - wobble)
        top, bottom = sorted(rng.uniform(0, n, 2))
        seg = (ys >= top) & (ys <= bottom) if rng.random() < 0.6 else np.ones_like(ys, bool)
        streak = (dist < 1.2) & seg & (D > rim)
        out[streak] = _mix(out[streak], colours[2], np.full(streak.sum(), 0.6))
        glint = (np.abs(xs[None, :] - wobble - 2.2) < 1.0) & seg & (D > rim)
        out[glint] = _mix(out[glint], colours[1], np.full(glint.sum(), 0.3))
    # Splits running down from a knot.
    yy, xx = np.mgrid[0:n, 0:n].astype(float) + 0.5
    for _ in range(splits):
        k = rng.integers(count)
        cx, cy = (edges[k] + edges[k + 1]) / 2, rng.uniform(n * 0.25, n * 0.75)
        c, h = crack(xx - cx, yy - cy, (edges[k + 1] - edges[k]) / 2 - gap, n * 0.2, rng, vertical=True)
        out[h & (D > rim)] = _mix(out[h & (D > rim)], colours[1], np.full((h & (D > rim)).sum(), 0.4))
        out[c & (D > rim)] = np.asarray(colours[3])
    return np.clip(out, 0, 1)


def iron(n, colours, rng):
    """Riveted iron plates, 2x2 per tile."""
    out = blocks(n, 2, (n // 2, n // 2 + 1), colours, rng, chamfer=6, rim=4, mortar=5, cells=(8, 8), facet=0.1, tile_var=0.05, cracks=0, stagger=False)
    yy, xx = np.mgrid[0:n, 0:n].astype(float) + 0.5
    r = n / 40
    for cy in (n * 0.06, n * 0.44, n * 0.56, n * 0.94):
        for cx in np.linspace(n * 0.06, n * 0.94, 7):
            dx, dy = xx - cx, yy - cy
            stud = np.abs(dx) + np.abs(dy) < r
            facing = (np.sign(dx) * LIGHT[0] + np.sign(dy) * LIGHT[1]) / math.sqrt(2)
            out[stud] = _mix(np.broadcast_to(np.asarray(colours[0]), out[stud].shape).copy(),
                             np.where(facing[stud][:, None] > 0, colours[1], colours[2]), np.abs(facing[stud]) * 0.9)
    return np.clip(out, 0, 1)


def cloth(n, base, rng):
    """Crimson cloth: soft folds and a faint weave (carpets, cushions)."""
    out = faces(base, n, rng, (4, 4), 0.045, 0.0)
    ys, xs = np.mgrid[0:n, 0:n] + 0.5
    out *= (1 + 0.035 * np.sin(xs * math.pi / 2) * np.sin(ys * math.pi / 2))[..., None]
    return np.clip(out, 0, 1)


def poly_mask(n, pts):
    """Pixels inside a polygon given in 0..1 UV space."""
    ys, xs = np.mgrid[0:n, 0:n]
    u, v = (xs + 0.5) / n, (ys + 0.5) / n
    inside = np.zeros((n, n), bool)
    j = len(pts) - 1
    for i in range(len(pts)):
        (xi, yi), (xj, yj) = pts[i], pts[j]
        inside ^= ((yi > v) != (yj > v)) & (u < (xj - xi) * (v - yi) / (yj - yi + 1e-9) + xi)
        j = i
    return inside


def ring_of(mask, width):
    """The band of a mask within `width` px of its edge."""
    inner = mask.copy()
    for shift in ((width, 0), (-width, 0), (0, width), (0, -width)):
        inner &= np.roll(mask, shift, (0, 1))
    return mask & ~inner


def arch(cx, spring, half, sharp=1.4, steps=8):
    """Pointed (gothic) arch from the left springing point over the apex to the right one."""
    radius = half * sharp
    centre = cx - half + radius
    rise = math.sqrt(radius * radius - (radius - half) ** 2)
    a1 = math.atan2(rise, cx - centre)
    left = [(centre + radius * math.cos(a), spring + radius * math.sin(a)) for a in np.linspace(math.pi, a1, steps)]
    right = [(2 * cx - x, z) for x, z in reversed(left[:-1])]
    return left + right


# Lancet window shape shared by the glass mesh and its texture (half width, springing height, sharpness).
LANCET = (0.7, 2.0, 1.6)


def lancet_outline(scale=1.0):
    half, spring, sharp = LANCET
    pts = [(-half, 0.0), (half, 0.0)] + arch(0.0, spring, half, sharp, 10)[::-1]  # CCW in x-z: faces -y
    return [(x * scale, z * scale) for x, z in pts]


LANCET_TOP = max(z for _, z in lancet_outline())
LEAD = (0.06, 0.03, 0.05)


def glass(n, rng):
    """Crimson stained glass for the lancet: irregular shards, black tracery, glowing centre."""
    half = LANCET[0]
    mask = poly_mask(n, [((x + half) / (2 * half), z / LANCET_TOP) for x, z in lancet_outline()])
    ys, xs = (np.mgrid[0:n, 0:n] + 0.5) / n
    val, edge = voronoi(n, 6, 10, rng)
    glow = np.exp(-((xs - 0.5) ** 2) * 7 - ((ys - 0.48) ** 2) * 4)
    t = np.clip(glow * (0.9 + 0.22 * val) + 0.08 * val, 0, 1)
    dark, mid, hot = np.array([0.36, 0.02, 0.07]), np.array([0.8, 0.07, 0.15]), np.array([1.0, 0.5, 0.52])
    col = np.where((t < 0.5)[..., None], _mix(np.broadcast_to(dark, (n, n, 3)), mid, t * 2), _mix(np.broadcast_to(mid, (n, n, 3)), hot, (t - 0.5) * 2))
    tracery = edge < n / 160
    tracery |= ring_of(mask, n // 28)
    tracery |= (np.abs(xs - 0.5) < 0.022) & (ys < 0.62)
    for cx in (0.27, 0.73):
        sub = poly_mask(n, [(cx - 0.2, 0.0), (cx + 0.2, 0.0)] + arch(cx, 0.42, 0.2, 1.3, 10)[::-1])
        tracery |= ring_of(sub, n // 64) & (ys > 0.04)
    rose = np.hypot(xs - 0.5, (ys - 0.76) * 0.46 * 2.17)
    tracery |= np.abs(rose - 0.13) < 0.016
    tracery |= (rose < 0.13) & ((np.abs(xs - 0.5) < 0.012) | (np.abs(ys - 0.76) < 0.006))
    col[tracery | ~mask] = LEAD
    return np.clip(col, 0, 1)


def banner(n, rng):
    """Unique-UV banner: folded crimson cloth, orange trim, an original flame-and-crown sigil."""
    ys, xs = (np.mgrid[0:n, 0:n] + 0.5) / n
    val, _ = voronoi(n, 4, 6, rng)
    col = np.ones((n, n, 3)) * (0.6, 0.07, 0.1)
    fold = 0.12 * np.cos(xs * math.tau * 2.5) + 0.06 * val
    col *= (1 + fold)[..., None]
    col[(xs < 0.05) | (xs > 0.95) | (ys > 0.96)] = (0.3, 0.03, 0.05)
    trim = (np.abs(xs - 0.1) < 0.012) | (np.abs(xs - 0.9) < 0.012) | (np.abs(ys - 0.91) < 0.01) & (xs > 0.1) & (xs < 0.9)
    col[trim] = (0.88, 0.45, 0.16)
    dark = (0.13, 0.01, 0.03)
    shapes = [
        [(0.5, 0.86), (0.6, 0.66), (0.66, 0.5), (0.58, 0.42), (0.53, 0.52), (0.5, 0.44), (0.47, 0.52), (0.42, 0.42), (0.34, 0.5), (0.4, 0.66)],
        [(0.3, 0.4), (0.7, 0.4), (0.74, 0.48), (0.62, 0.44), (0.5, 0.5), (0.38, 0.44), (0.26, 0.48)],
        [(0.44, 0.4), (0.56, 0.4), (0.5, 0.22)],
        [(0.24, 0.62), (0.34, 0.56), (0.3, 0.68)], [(0.76, 0.62), (0.66, 0.56), (0.7, 0.68)],
    ]
    for pts in shapes:
        col[poly_mask(n, pts)] = dark
    return np.clip(col, 0, 1)


def _rolled_gradient(d):
    """Tileable gradient of a scalar field (wraps at the edges)."""
    gx = (np.roll(d, -1, 1) - np.roll(d, 1, 1)) * 0.5
    gy = (np.roll(d, -1, 0) - np.roll(d, 1, 0)) * 0.5
    length = np.hypot(gx, gy) + 1e-6
    return gx / length, gy / length


def mossy(img, rng, amount=0.14, moss=None):
    """Paints faceted moss patches over a texture, gathering in its dark joints."""
    moss = moss or MOSS
    n = img.shape[0]
    coarse, _ = voronoi(n, 8, 8, rng)
    fine, fine_edge = voronoi(n, 26, 26, rng)
    joints = img.mean(-1) < np.asarray(moss[3]).mean() * 2.2
    mask = ((coarse > 1 - 2 * amount) & (fine > -0.3)) | (joints & (coarse > 0.3) & (fine > 0.1))
    colour = np.asarray(moss[0])[None, None, :] * (1 + 0.07 * fine)[..., None]
    rim = mask & ~np.roll(mask, -3, 0)  # upper edge of each patch catches the light
    out = img.copy()
    out[mask] = colour[mask]
    out[rim] = _mix(out[rim], moss[1], np.full(rim.sum(), 0.5))
    return np.clip(out, 0, 1)


def cobbles(n, colours, rng, cells=7, gap=7, rim=8, fill=None):
    """Rounded cobblestones (Voronoi cells) with dirt and moss in the gaps."""
    val, edge = voronoi(n, cells, cells, rng)
    d = edge * 0.5 - gap / 2
    gx, gy = _rolled_gradient(d)
    lit = -(gx * LIGHT[0] + gy * LIGHT[1])
    out = shade(d, lit, faces(colours[0], n, rng, (cells * 3, cells * 3), 0.07, val * 0.07), colours, rim)
    dirt, _ = voronoi(n, 16, 16, rng)
    fill = fill or (0.17, 0.14, 0.13)
    gaps = d < 0
    out[gaps] = np.where((dirt[gaps] > 0.2)[:, None], np.asarray(MOSS[2]) * 1.2, np.asarray(fill) * (1 + 0.15 * dirt[gaps])[:, None])
    return np.clip(out, 0, 1)


def rock(n, colours, rng):
    """Big flat-shaded rock facets split by thin cracks (cliffs, boulders)."""
    val, edge = voronoi(n, 5, 5, rng)
    small, small_edge = voronoi(n, 13, 13, rng)
    out = np.asarray(colours[0])[None, None, :] * ((1 + 0.2 * val) * (1 + 0.03 * small))[..., None]
    lit = val > 0.35
    out[lit] = _mix(out[lit], colours[1], np.full(lit.sum(), 0.35))
    crack = edge < 2.2
    lip = (np.roll(edge, -2, 0) < 2.2) & ~crack & lit
    out[lip] = _mix(out[lip], colours[1], np.full(lip.sum(), 0.5))
    out[crack] = colours[3]
    return np.clip(out, 0, 1)


def _stamp(img, mask_fn, cx, cy, half, colour_fn):
    """Paints a small shape centred at (cx, cy) with wrap-around, so stamps tile seamlessly."""
    n = img.shape[0]
    ys, xs = np.mgrid[-half:half + 1, -half:half + 1].astype(float)
    mask = mask_fn(xs, ys)
    if not mask.any():
        return
    rows, cols = (np.round(cy).astype(int) + ys.astype(int)) % n, (np.round(cx).astype(int) + xs.astype(int)) % n
    img[rows[mask], cols[mask]] = colour_fn(xs, ys)[mask]


def _triangle(xs, ys, a, b, c):
    def edge(p, q):
        return (q[0] - p[0]) * (ys - p[1]) - (q[1] - p[1]) * (xs - p[0])
    e0, e1, e2 = edge(a, b), edge(b, c), edge(c, a)
    return ((e0 >= 0) & (e1 >= 0) & (e2 >= 0)) | ((e0 <= 0) & (e1 <= 0) & (e2 <= 0))


def grass(n, colours, rng, tufts=230):
    """Muted meadow grass: broad painted patches plus scattered tufts of pointed blades."""
    patches, _ = voronoi(n, 4, 4, rng)
    out = faces(colours[0], n, rng, (7, 7), 0.04, patches * 0.05)
    for _ in range(tufts):
        cx, cy, size = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(n * 0.028, n * 0.05)
        for k in range(rng.integers(3, 6)):
            off = (k - 2) * size * 0.28 + rng.uniform(-2, 2)
            lean = rng.uniform(-0.45, 0.45) * size
            height = size * rng.uniform(0.75, 1.25)
            base_l, base_r, tip = (off - size * 0.14, -size * 0.3), (off + size * 0.14, -size * 0.3), (off + lean, height - size * 0.3)
            lit = rng.random() < 0.55
            shade = colours[1] if lit else colours[2]
            _stamp(out, lambda x, y, a=base_l, b=base_r, c=tip: _triangle(x, y, a, b, c), cx, cy, int(size * 1.6),
                   lambda x, y, sh=shade: _mix(np.broadcast_to(np.asarray(colours[0]), x.shape + (3,)).copy(), sh,
                                                np.clip((y + size * 0.3) / (size * 1.3), 0.2, 1.0) * 0.85))
    return np.clip(out, 0, 1)


def dirt(n, colours, rng, pebbles=55):
    """Packed earth with faceted patches, a few cracks and small lit pebbles (paths, shores)."""
    patches, edge = voronoi(n, 6, 6, rng)
    out = faces(colours[0], n, rng, (12, 12), 0.08, patches * 0.08)
    out[edge < 1.2] = _mix(out[edge < 1.2], colours[3], np.full((edge < 1.2).sum(), 0.35))
    for _ in range(pebbles):
        cx, cy = rng.uniform(0, n), rng.uniform(0, n)
        hw, hh = rng.uniform(8, 20), rng.uniform(6, 13)
        tone = rng.uniform(0.85, 1.15)

        def pebble_mask(x, y, hw=hw, hh=hh):
            return bevel_field(x, y, hw, hh, min(hw, hh) * 0.6)[0] > 0

        def pebble_colour(x, y, hw=hw, hh=hh, tone=tone):
            d, nx, ny = bevel_field(x, y, hw, hh, min(hw, hh) * 0.6)
            lit = nx * LIGHT[0] + ny * LIGHT[1]
            col = np.broadcast_to(np.asarray(ROCK[0]) * tone, x.shape + (3,)).copy()
            col = _mix(col, ROCK[1], np.clip(lit, 0, 1) * (d < 3) * 0.8)
            return _mix(col, ROCK[2], np.clip(-lit, 0, 1) * (d < 3) * 0.8)
        _stamp(out, pebble_mask, cx, cy, int(max(hw, hh)) + 2, pebble_colour)
    return np.clip(out, 0, 1)


# ------------------------------------------------------------------ palettes (base, light rim, shadow rim, mortar)

STONE = ((0.29, 0.23, 0.30), (0.62, 0.47, 0.54), (0.16, 0.11, 0.17), (0.11, 0.08, 0.12))
STONE_LIGHT = ((0.43, 0.37, 0.44), (0.74, 0.62, 0.68), (0.25, 0.19, 0.26), (0.15, 0.11, 0.16))
FLOOR = ((0.30, 0.24, 0.32), (0.6, 0.46, 0.54), (0.17, 0.12, 0.19), (0.1, 0.07, 0.11))
ROOF = ((0.21, 0.18, 0.27), (0.44, 0.38, 0.52), (0.11, 0.09, 0.15), (0.07, 0.05, 0.09))
WOOD = ((0.38, 0.21, 0.18), (0.68, 0.42, 0.31), (0.2, 0.1, 0.1), (0.12, 0.05, 0.06))
IRON = ((0.22, 0.21, 0.25), (0.52, 0.5, 0.56), (0.11, 0.1, 0.13), (0.07, 0.06, 0.08))
RUIN = ((0.36, 0.31, 0.37), (0.66, 0.55, 0.6), (0.2, 0.15, 0.21), (0.12, 0.09, 0.12))
MOSS = ((0.27, 0.34, 0.15), (0.44, 0.52, 0.22), (0.15, 0.2, 0.08), (0.1, 0.13, 0.05))
COBBLE = ((0.33, 0.29, 0.35), (0.62, 0.52, 0.58), (0.18, 0.14, 0.2), (0.12, 0.09, 0.12))
ROCK = ((0.33, 0.3, 0.37), (0.56, 0.5, 0.6), (0.2, 0.17, 0.23), (0.11, 0.09, 0.12))
GRASS = ((0.31, 0.43, 0.17), (0.48, 0.6, 0.23), (0.19, 0.29, 0.1), (0.13, 0.19, 0.07))
DIRT = ((0.37, 0.27, 0.2), (0.55, 0.42, 0.3), (0.24, 0.17, 0.12), (0.16, 0.11, 0.08))


def make_all(seed=7):
    rng = np.random.default_rng(seed)
    return {
        "Stone": blocks(1024, 8, (190, 330), STONE, rng),
        "Stone_Light": blocks(1024, 8, (190, 330), STONE_LIGHT, rng, cracks=0.2),
        "Floor": diamonds(1024, 3, FLOOR, rng),
        "Roof": blocks(1024, 16, (90, 150), ROOF, rng, chamfer=16, rim=4, mortar=6, cells=(20, 20), cracks=0.1),
        "Wood": planks(512, 5, WOOD, rng),
        "Iron": iron(512, IRON, rng),
        "Fabric": cloth(512, (0.5, 0.06, 0.09), rng),
        "Banner": banner(512, rng),
        "Glass": glass(512, rng),
        "Stone_Moss": mossy(blocks(1024, 6, (230, 380), RUIN, rng, chamfer=18, rim=7, mortar=10, cracks=0.5), rng),
        "Cobble": cobbles(1024, COBBLE, rng),
        "Rock": rock(1024, ROCK, rng),
        "Grass": grass(1024, GRASS, rng),
        "Dirt": dirt(1024, DIRT, rng),
    }


def tiled(arr, reps=3, size=256):
    """Downsampled reps x reps repeat of a texture, for eyeballing seams."""
    step = max(1, arr.shape[0] // size)
    small = arr[::step, ::step]
    return np.tile(small, (reps, reps, 1))


if __name__ == "__main__":
    import os
    import sys

    import bpy

    out_dir = sys.argv[sys.argv.index("--") + 1]
    os.makedirs(out_dir, exist_ok=True)

    def save(name, arr):
        img = bpy.data.images.new(name, arr.shape[1], arr.shape[0])
        img.pixels.foreach_set(np.concatenate([arr, np.ones(arr.shape[:2] + (1,))], -1).astype(np.float32).ravel())
        img.filepath_raw = os.path.join(out_dir, name + ".png")
        img.file_format = "PNG"
        img.save()

    textures = make_all()
    for name, arr in textures.items():
        save(name, arr)
    tiles = ["Stone", "Stone_Light", "Floor", "Roof", "Wood", "Iron", "Fabric", "Stone_Moss", "Cobble", "Rock", "Grass", "Dirt"]
    rows = [np.concatenate([tiled(textures[k]) for k in tiles[:6]], 1),
            np.concatenate([tiled(textures[k]) for k in tiles[6:]], 1)]
    save("tiling_3x3", np.concatenate(rows[::-1], 0))
    print("TEXTURES", out_dir)
