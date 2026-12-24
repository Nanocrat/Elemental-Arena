"""Bakes the 2D effect sheets (assets/vfx/paint/*.png) for shaders/vfx/vfx_paint.gdshader.

  python tools/vfx/bake_sheets.py [--only name,name] [--out dir] [--preview dir]

Flames, blasts, smoke and ink wisps come from a small 2D fluid simulation, so the shapes curl and
tear like real ones; ink splats, strokes and hit shards are built from tapered strokes. Every sheet
stores smooth FIELDS, not finished pixels, and the shader cuts the crisp edges:
  R = shape (the edge is at 0.5), G = heat (looked up in the element's ramp),
  B = dissolve order, A = soft halo.
Sheets bake in parallel, one process each.
"""
import argparse
import json
import os
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image
from scipy import fft, ndimage as ndi

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "vfx", "paint")


# ---------------------------------------------------------------- helpers

def noise(h, w, scale, seed, octaves=4, gain=0.5):
    """Tileable fractal noise in 0..1; `scale` = features across the width."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(h)[:, None] * h
    fx = np.fft.rfftfreq(w)[None, :] * w
    r = np.sqrt((fx * h / w) ** 2 + fy ** 2) if False else np.sqrt(fx ** 2 + (fy * w / h) ** 2)
    out = np.zeros((h, w))
    amp = 1.0
    for o in range(octaves):
        f = scale * 2 ** o
        spec = np.fft.rfft2(rng.standard_normal((h, w))) * np.exp(-((r - f) / (f * 0.45 + 0.6)) ** 2)
        layer = np.fft.irfft2(spec, s=(h, w))
        out += amp * layer / (layer.std() + 1e-9)
        amp *= gain
    out = out / (out.std() + 1e-9)
    return np.clip(0.5 + out * 0.2, 0, 1)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def blur(a, s, wrap_x=False):
    return ndi.gaussian_filter(a, s, mode=("constant", "wrap" if wrap_x else "constant"))


def grid(n, m=None):
    """Pixel-centre coordinates in -1..1, y up."""
    m = m or n
    y, x = np.mgrid[0:n, 0:m]
    return (x + 0.5) / m * 2 - 1, 1 - (y + 0.5) / n * 2


class Fluid:
    """A 2D fluid on a periodic grid (row 0 is the bottom), projected with an FFT."""

    def __init__(self, h, w, seed=0):
        self.h, self.w = h, w
        self.u = np.zeros((h, w))
        self.v = np.zeros((h, w))
        self.fields = {}
        self.visc = 0.75
        self.yy, self.xx = np.mgrid[0:h, 0:w].astype(float)
        ky = np.fft.fftfreq(h)[:, None] * 2 * np.pi
        kx = np.fft.rfftfreq(w)[None, :] * 2 * np.pi
        self.kx, self.ky = kx, ky
        self.k2 = kx ** 2 + ky ** 2
        self.k2[0, 0] = 1

    def advect(self, a, dt, order=1):
        c = [(self.yy - dt * self.v), (self.xx - dt * self.u)]
        return ndi.map_coordinates(a, c, order=order, mode="grid-wrap")

    def project(self, source=None):
        U, V = fft.rfft2(self.u), fft.rfft2(self.v)
        div = 1j * self.kx * U + 1j * self.ky * V
        if source is not None:
            div = div - fft.rfft2(source)
        p = -div / self.k2
        p[0, 0] = 0
        self.u = fft.irfft2(U - 1j * self.kx * p, s=(self.h, self.w))
        self.v = fft.irfft2(V - 1j * self.ky * p, s=(self.h, self.w))

    def swirl(self, strength, dt):
        """Vorticity confinement: keeps the curls."""
        wz = np.gradient(self.v, axis=1) - np.gradient(self.u, axis=0)
        gy, gx = np.gradient(ndi.gaussian_filter(np.abs(wz), 1.2, mode="wrap"))
        m = np.sqrt(gx ** 2 + gy ** 2) + 1e-5
        self.u += dt * strength * (gy / m) * wz
        self.v -= dt * strength * (gx / m) * wz

    def step(self, dt, swirl=0.0, source=None):
        if swirl:
            self.swirl(swirl, dt)
        self.project(source)
        u, v = self.advect(self.u, dt), self.advect(self.v, dt)
        self.fields = {k: self.advect(a, dt, 3) for k, a in self.fields.items()}
        self.u, self.v = ndi.gaussian_filter(u, self.visc, mode="wrap"), ndi.gaussian_filter(v, self.visc, mode="wrap")


def pack(shape, heat, order, halo):
    return np.stack([np.clip(c, 0, 1) for c in (shape, heat, order, halo)], -1)


def flame_paint(t, p, level, cool, wrap_x=False, web=0.55, base=0.10, soft=0.36):
    """Shape and heat of burning gas: hot filaments along the folds, deep colour between them."""
    mode = ("constant", "wrap" if wrap_x else "constant")
    t = ndi.gaussian_filter(t, 1.25, mode=mode)
    p = ndi.gaussian_filter(p, 1.5, mode=mode)
    ridge = np.clip(1 - np.abs(2 * p - 1), 0, 1) ** 1.6
    d = t * (0.70 + 0.45 * ridge)
    shape = edge_field(d, level, soft)
    core = smooth(level, level + 0.62, d)
    heat = np.clip(base + 0.62 * core + web * (ridge - 0.62) - cool, 0, 1)
    return shape, heat


def edge_field(d, level, soft):
    """Remaps density so its `level` contour is 0.5 with a slope of 1/soft."""
    return np.clip(0.5 + (d - level) / soft, 0, 1)


def loop_blend(frames, count):
    """Makes the last frames flow into the first: keeps `count` frames, blending the overlap."""
    extra = len(frames) - count
    out = []
    for i in range(count):
        if i < extra:
            t = (i + 0.5) / extra
            t = t * t * (3 - 2 * t)
            out.append(frames[count + i] * (1 - t) + frames[i] * t)
        else:
            out.append(frames[i])
    return out


# ---------------------------------------------------------------- fluid sheets

def flame(seed=1, frames=32, n=256, base=0.62, periodic=False, rise=3.4, cool=0.030, sway=0.0, swirl=0.32, ink=False):
    """A flame standing on the bottom edge (or a strip that tiles sideways)."""
    h, w = int(n * 1.35), n
    f = Fluid(h, w)
    f.fields = {"t": np.zeros((h, w)), "p": noise(h, w, 7, seed + 9, 3)}
    x = (np.arange(w) + 0.5) / w * 2 - 1
    y = np.arange(h) / n
    foot = smooth(0.075, 0.0, y)[:, None]
    walls = 1.0 if periodic else smooth(1.0, 0.8, np.abs(x))[None, :]
    jets = noise(256, w, 6 if periodic else 5, seed + 3, 2)
    fresh = noise(256, w, 7, seed + 5, 3)
    out = []
    warm, extra, sub = 34, 9, 3
    for i in range(warm + frames + extra):
        for s in range(sub):
            k = i * sub + s
            a = jets[int(k * 1.1) % 256][None, :]
            width = 1.0 if periodic else smooth(base, base * 0.55, np.abs(x + 0.07 * np.sin(k * 0.09)))[None, :]
            feed = foot * width * smooth(0.30, 0.62, a)
            f.fields["t"] = np.maximum(f.fields["t"], feed)
            f.fields["p"] += (np.roll(fresh, -k, 0)[:1] - f.fields["p"]) * foot
            f.v += f.fields["t"] * rise * 0.34
            f.u += (noise_wind(k, h, w, seed) - 0.5) * 0.55 * smooth(0.05, 0.6, y)[:, None] + sway
            f.u *= 0.985 * walls
            f.v *= 0.975 * walls
            f.v[-14:] *= 0.6
            f.step(1.0, swirl)
            f.fields["t"] = np.maximum(f.fields["t"] - cool * (0.35 + 0.65 * smooth(0.0, 0.9, y))[:, None], 0) * walls
            f.fields["t"][-10:] = 0
        if i >= warm:
            t, p = f.fields["t"][:n], f.fields["p"][:n]
            up = y[:n, None]
            shape, heat = flame_paint(t, p, 0.17, 0.62 * up - 0.12, periodic, web=0.30)
            if ink:
                # Ink in water: a black body, violet only along the thinning edges and folds.
                heat = np.clip(0.06 + 0.42 * np.exp(-((shape - 0.62) / 0.13) ** 2) + 0.20 * smooth(0.90, 1.0, 1 - np.abs(2 * p - 1)) * smooth(0.6, 0.9, shape), 0, 1)
            fade = smooth(0.985, 0.86, up)
            fr = pack(shape * fade, heat, p, blur(smooth(0.42, 0.6, shape), n * 0.045, periodic) * fade)
            out.append(fr[::-1])
    return loop_blend(out, frames)


_WIND = {}


def noise_wind(k, h, w, seed):
    if (h, w, seed) not in _WIND:
        _WIND[(h, w, seed)] = noise(h, w, 3, seed + 21, 2)
    return np.roll(_WIND[(h, w, seed)], (int(k * 2.2), int(k * 0.5)), (0, 1))


def _sample(tile, u, v):
    """Wrapped lookup of a square tiling noise at coordinates in tiles."""
    n = tile.shape[0]
    return ndi.map_coordinates(tile, [(v % 1) * n, (u % 1) * n], order=1, mode="grid-wrap")


def blast(seed=2, frames=16, n=256, lean=0.35, web=1.0, reach=1.25):
    """A burst of torn fire: a white heart throws out long tapered tongues, the body opens into a
    web of hot filaments over deep red, and the filaments part into slivers flying outward."""
    x, y = grid(n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    turn = a / (2 * np.pi)
    rng = np.random.default_rng(seed)
    big, mid, fine = noise(256, 256, 4, seed, 3), noise(256, 256, 6, seed + 1, 3), noise(256, 256, 9, seed + 2, 3)
    order = noise(n, n, 9, seed + 3, 3)
    aim = rng.uniform(0, 6.3)
    side = 1 + lean * np.cos(a - aim)          # reaches further one way, never a clean circle
    # Tongues: sharp angular peaks of uneven length.
    peaks = np.zeros_like(r)
    for i in range(17):
        g = i / 17 * 2 * np.pi + rng.uniform(-0.16, 0.16)
        off = np.abs(np.angle(np.exp(1j * (a + 0.35 * r - g))))
        peaks = np.maximum(peaks, rng.uniform(0.25, 1.0) * np.clip(1 - off / rng.uniform(0.10, 0.24), 0, 1) ** 1.4)
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        go = 1 - (1 - min(t * 1.5 + 0.10, 1)) ** 3.2
        flow = 0.55 * go
        warp = (_sample(big, turn * 2, r * 0.5 - flow) - 0.5)
        u, v = turn + warp * 0.10, r * 0.55 - flow + warp * 0.25
        n1, n2 = _sample(mid, u * 3, v), _sample(fine, u * 4, v * 1.5 + 0.3)
        ridge = np.clip(1 - np.abs(2 * (0.6 * n1 + 0.4 * n2) - 1) * 1.9, 0, 1)
        edge = reach * go * side * (0.40 + 0.52 * peaks + 0.45 * (n1 - 0.5)) / (1 + lean)
        body = (edge - r) / 0.30
        inner = reach * smooth(0.12, 0.95, t) * 0.92 * (0.75 + 0.6 * (_sample(big, turn * 2 + 0.4, r * 0.3) - 0.5))
        hollow = (r - inner) / 0.22
        d = np.minimum(np.clip(body, -1, 1), np.clip(hollow, -1, 1) + 1.2 * (1 - smooth(0.1, 0.4, t)))
        # The body is cut away between the filaments as it ages.
        eat = smooth(0.10, 0.62, t)
        d = d - eat * web * (0.80 - ridge) * 0.95 - smooth(0.55, 1.0, t) * 0.75
        shape = np.clip(0.5 + d * 0.8, 0, 1)
        core = smooth(0.42 * max(1 - t * 1.3, 0.0) + 1e-3, 0.0, r) * smooth(0.75, 0.55, t)
        heat = np.clip(0.16 + 0.62 * ridge ** 1.5 * (1 - 0.55 * t) + 0.95 * core + 0.42 * (1 - smooth(0, 0.28, t)) + 0.22 * smooth(0.5, 0.95, shape) * (1 - t) - 0.22 * t, 0, 1)
        out.append(pack(shape, heat, order, blur(smooth(0.42, 0.6, shape), n * 0.05) * (1 - t * 0.7)))
    return out


def ball(seed=4, frames=32, n=256):
    """A seething ball of flame seen head-on: tongues wrap round a hot heart."""
    f = Fluid(n, n)
    x, y = grid(n)
    y = -y
    r = np.hypot(x, y)
    f.fields = {"t": smooth(0.5, 0.2, r), "p": noise(n, n, 8, seed, 3)}
    n1, n2 = noise(n, n, 6, seed + 1, 3), noise(n, n, 9, seed + 2, 3)
    out = []
    warm, extra = 26, 8
    for i in range(warm + frames + extra):
        for s in range(2):
            k = i * 2 + s
            lick = np.roll(n1, (k * 2, -k), (0, 1))
            f.fields["t"] = np.maximum(f.fields["t"], smooth(0.36 + 0.24 * (lick - 0.3), 0.18, r) * smooth(0.25, 0.6, lick + 0.18))
            f.fields["p"] += (np.roll(n2, (-k, k), (0, 1)) - f.fields["p"]) * 0.06
            f.u += (-y * 1.0 + x * 0.85) * smooth(0.75, 0.3, r)
            f.v += (x * 1.0 + y * 0.85) * smooth(0.75, 0.3, r) + f.fields["t"] * 0.10
            f.u *= 0.93
            f.v *= 0.93
            f.step(1.0, 0.7)
            f.fields["t"] = np.maximum(f.fields["t"] - 0.034 - 0.09 * smooth(0.5, 0.9, r), 0)
        if i >= warm:
            t, p = f.fields["t"], f.fields["p"]
            shape, heat = flame_paint(t, p, 0.2, 0.30 * smooth(0.12, 0.55, r) - 0.10, web=0.85)
            out.append(pack(shape, heat, p, blur(smooth(0.42, 0.6, shape), n * 0.06))[::-1])
    return loop_blend(out, frames)


def comet(seed=6, frames=32, n=256):
    """A flame streaming off a round head: the head is on the right, the tail runs left."""
    h, w = n // 2, n
    f = Fluid(h, w)
    x = (np.arange(w) + 0.5)[None, :] / w
    y = ((np.arange(h) + 0.5) / h * 2 - 1)[:, None]
    f.fields = {"t": np.zeros((h, w)), "p": noise(h, w, 9, seed, 3)}
    n1, n2 = noise(h, w, 5, seed + 1, 3), noise(h, w, 6, seed + 2, 2)
    head = np.hypot((x - 0.83) * 2 * w / h * 0.5 * 2, y * 1.0)
    out = []
    warm, extra = 40, 9
    for i in range(warm + frames + extra):
        for s in range(2):
            k = i * 2 + s
            rag = np.roll(n1, k * 3, 0)
            f.fields["t"] = np.maximum(f.fields["t"], smooth(0.62, 0.42, head) * smooth(0.22, 0.5, rag + 0.1))
            f.fields["p"] += (np.roll(n2, (k * 2, k * 3), (0, 1)) - f.fields["p"]) * 0.30 * smooth(0.9, 0.5, head)
            stream = -5.2 * smooth(1.0, 0.1, np.abs(y))
            f.u += (stream - f.u) * 0.16
            f.v += (np.roll(n1, -k * 5, 1) - 0.5) * 1.25 - y * smooth(0.8, 0.0, x) * 0.12
            f.v *= 0.95
            f.step(1.0, 0.75)
            f.fields["t"] = np.maximum(f.fields["t"] - 0.019, 0) * smooth(0.0, 0.05, x) * smooth(1.0, 0.86, np.abs(y))
            f.fields["t"][:, -4:] = 0
        if i >= warm:
            t, p = f.fields["t"], f.fields["p"]
            p = np.broadcast_to(p, (h, w))
            shape, heat = flame_paint(t, p, 0.17, 0.42 * smooth(0.85, 0.05, x) - 0.34 * smooth(0.6, 0.0, head), web=0.6)
            fr = pack(shape, heat, np.broadcast_to(p, (h, w)), blur(smooth(0.42, 0.6, shape), n * 0.04))
            out.append(fr[::-1])
    return loop_blend(out, frames)


def smoke(seed=8, frames=16, n=256):
    """A soft-banded grey puff: billows roll up out of it, then it thins and tears into wisps.
    Heat = how lit it is (light from the upper left)."""
    x, y = grid(n)
    big, mid, fine = noise(256, 256, 2, seed, 1), noise(256, 256, 4, seed + 1, 1), noise(256, 256, 7, seed + 2, 2)
    order = noise(n, n, 6, seed + 3, 4)
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        grow = 0.42 + 0.44 * (1 - (1 - t) ** 2.2)
        px, py = x / grow * 0.42, (y + 0.14 * t) / grow * 0.42
        wx = _sample(big, px * 0.8 + 0.2, py * 0.8 + t * 0.20) - 0.5
        wy = _sample(big, px * 0.8 + 0.7, py * 0.8 + t * 0.16) - 0.5
        px, py = px + wx * 0.14, py + wy * 0.14
        m = _sample(mid, px * 0.75, py * 0.75 + t * 0.14)
        f = _sample(fine, px * 0.75 + 0.3, py * 0.75 + t * 0.22)
        h = 0.66 * m + 0.34 * f
        rr = np.hypot(x * 1.0, y + 0.05) / grow
        d = (0.90 - rr) * 1.3 + (h - 0.5) * 1.5 - 0.95 * smooth(0.25, 1.0, t)
        shape = np.clip(0.5 + d * 0.95, 0, 1)
        gy, gx = np.gradient(blur(np.clip(d, -0.2, 1) * 0.9 + h * 0.8, 4.0) * n / 14)
        lit = np.clip(0.46 + gy * 0.30 + gx * 0.18 + (h - 0.5) * 0.55, 0, 1)
        out.append(pack(shape, blur(lit, 0.7), order, blur(shape, n * 0.05)))
    return out


# ---------------------------------------------------------------- drawn sheets (strokes, ink)

def stroke(n, pts, widths, m=None):
    """Signed-ish field of a tapered stroke through `pts` (x, y in -1..1): width minus distance."""
    x, y = grid(n, m)
    asp = (m or n) / n
    x = x * asp
    best = np.full(x.shape, -9.0)
    for (ax, ay), (bx, by), wa, wb in zip(pts[:-1], pts[1:], widths[:-1], widths[1:]):
        dx, dy = bx - ax, by - ay
        t = np.clip(((x - ax) * dx + (y - ay) * dy) / (dx * dx + dy * dy + 1e-9), 0, 1)
        best = np.maximum(best, wa + (wb - wa) * t - np.hypot(x - ax - dx * t, y - ay - dy * t))
    return best


def curve_pts(start, angle, length, bend, count=9):
    pts, a, p = [start], angle, np.array(start, float)
    for i in range(count - 1):
        a += bend / count
        p = p + np.array([np.cos(a), np.sin(a)]) * length / (count - 1)
        pts.append(tuple(p))
    return pts


def shards(seed=11, frames=16, n=256, count=17):
    """The hit burst: torn white shards round a hollow centre, one long spike, thin slivers."""
    rng = np.random.default_rng(seed)
    main = rng.uniform(0.9, 1.7)
    spec = []
    for i in range(count):
        a = i / count * 2 * np.pi + rng.uniform(-0.16, 0.16)
        big = rng.random() < 0.38
        spec.append([a, rng.uniform(0.34, 0.6) if big else rng.uniform(0.12, 0.28),
                     rng.uniform(0.035, 0.062) if big else rng.uniform(0.010, 0.026),
                     rng.uniform(-0.5, 0.5), rng.uniform(0.75, 1.2)])
    spec += [[main, 0.80, 0.075, 0.22, 1.0], [main + np.pi + 0.35, 0.58, 0.055, -0.25, 1.0], [main - 1.45, 0.52, 0.05, 0.3, 1.0]]
    rag = noise(n, n, 16, seed + 2, 3) - 0.5
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        grow = 1 - (1 - min(t * 4.2, 1)) ** 3
        d = np.full((n, n), -9.0)
        for a, ln, wd, bend, sp in spec:
            inner = 0.05 + 0.36 * sp * (1 - (1 - t) ** 2.4)
            shrink = np.clip(1.15 - t * (1.05 + 0.35 * sp), 0, 1)
            length = ln * grow * (0.35 + 0.65 * shrink)
            if shrink <= 0 or inner + 0.02 > 0.97:
                continue
            length = min(length, 0.96 - inner)
            p = curve_pts((np.cos(a) * inner, np.sin(a) * inner), a, max(length, 0.02), bend)
            s = np.linspace(0, 1, len(p))
            w = wd * shrink * (0.25 + 0.75 * smooth(0, 0.22, s)) * (1 - s) ** 0.85
            d = np.maximum(d, stroke(n, p, list(w)))
        if t < 0.14:
            x, y = grid(n)
            d = np.maximum(d, 0.20 * (1 - t / 0.14) + 0.04 - np.hypot(x, y))
        d = d + rag * 0.012
        shape = np.clip(0.5 + d * 16, 0, 1)
        heat = np.clip(0.55 + d * 14 - t * 0.35, 0, 1)
        out.append(pack(shape, heat, noise_cached(n, seed), blur(smooth(0.42, 0.6, shape), n * 0.03) * (1 - t)))
    return out


_NC = {}


def noise_cached(n, seed):
    if (n, seed) not in _NC:
        _NC[(n, seed)] = noise(n, n, 8, seed + 40, 3)
    return _NC[(n, seed)]


def gloss(field_px, order, seed, wet=1.0, thick=9.0):
    """Shades a liquid shape: dark body, a thin lit edge, sharp wet highlights. `field_px` is a
    signed field in pixels (positive inside)."""
    inside = field_px > 0
    dist = ndi.distance_transform_edt(inside)
    hgt = np.sqrt(np.clip(1 - (1 - np.clip(dist / thick, 0, 1)) ** 2, 0, 1)) * thick
    hgt = blur(hgt + (order - 0.5) * 5.0 * np.clip(dist / thick, 0, 1), 1.3)
    gy, gx = np.gradient(hgt)
    nz = 1 / np.sqrt(gx ** 2 + gy ** 2 + 1)
    nx, ny = -gx * nz, gy * nz
    spec = np.clip(nx * -0.42 + ny * 0.62 + nz * 0.66, 0, 1) ** 26
    rim = np.exp(-(dist / 2.0) ** 2) * inside
    under = np.clip(nx * 0.5 - ny * 0.6, 0, 1) ** 2 * 0.45
    return np.clip(0.07 + rim * 0.46 + under * 0.5 + spec * 0.95 * wet, 0, 1)


def ink_pack(field, order, seed, halo=0.05, px=None, wet=1.0, thick=9.0):
    n = field.shape[0]
    px = px or n / 2
    f = field * px
    shape = np.clip(0.5 + f / 7.0, 0, 1)
    return pack(shape, gloss(f, order, seed, wet, thick), order, blur(smooth(0.4, 0.6, shape), n * halo))


def ink_splat(seed=21, frames=16, n=256, arms=26):
    """Ink thrown from a point: torn sheets and thin whips stretch out, neck and break into slivers."""
    rng = np.random.default_rng(seed)
    order = noise(n, n, 7, seed, 3)
    x, y = grid(n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    ang_i = ((a / (2 * np.pi)) % 1 * 1024).astype(int) % 1024
    edge, fine = noise(4, 1024, 8, seed + 1, 3)[0], noise(4, 1024, 26, seed + 2, 2)[0]
    lean = rng.uniform(0, 6.3)
    spec = []
    for i in range(arms):
        g = i / arms * 2 * np.pi + rng.uniform(-0.22, 0.22)
        far = 0.55 + 0.45 * np.cos(g - lean)
        ln = rng.uniform(0.45, 0.95) * (0.55 + 0.45 * far) if rng.random() < 0.5 else rng.uniform(0.25, 0.5)
        spec.append((g, ln, rng.uniform(0.010, 0.042), rng.uniform(-0.9, 0.9), rng.uniform(0.6, 1.15)))
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        go = 1 - (1 - min(t * 2.8 + 0.12, 1)) ** 3
        dry = smooth(0.22, 0.95, t)
        torn = (edge[ang_i] - 0.45) * 0.62 + (fine[ang_i] - 0.5) * 0.12
        hole = (0.42 * smooth(0.18, 0.75, t) + torn * 0.45 * t) - r        # the middle opens up
        d = (0.21 + torn) * go * (1 - 0.25 * dry) - r
        d = np.minimum(d, -hole) - dry * 0.10 * (0.4 + order)
        for ang, ln, wd, bend, sp in spec:
            head = min(ln * go * (0.92 + 0.16 * t * sp), 0.94)
            tail = head * smooth(0.12, 0.70, t * sp)
            p = curve_pts((np.cos(ang) * tail, np.sin(ang) * tail), ang, max(head - tail, 0.01), bend)
            p = [(px, py - 0.12 * t * t) for px, py in p]
            s = np.linspace(0, 1, len(p))
            # thick at the root, a slim waist, a slightly loaded tip that ends in a point
            w = wd * (1 - dry) ** 0.7 * ((1 - s) ** 1.3 * 1.5 + 0.75 * np.exp(-((s - 0.84) / 0.10) ** 2) + 0.22) * smooth(1.0, 0.93, s)
            q = stroke(n, p, list(w))
            k = 0.030
            m = np.clip(0.5 + 0.5 * (d - q) / k, 0, 1)
            d = q * (1 - m) + d * m + k * m * (1 - m)
        out.append(ink_pack(d - 0.003 - 0.05 * smooth(0.85, 1, t), order, seed))
    return out


def ink_tendril(seed=31, frames=16, n=256):
    """Ink whips that lash up out of the ground, curl over at the tips and drain back down."""
    rng = np.random.default_rng(seed)
    order = noise(n, n, 6, seed, 3)
    x, y = grid(n)
    # Few and heavy, like arms: a thick wet root, a hooked tip.
    spec = [(-0.10, 1.95, 0.150, 1, 0.4, 0.0), (-0.52, 1.35, 0.100, -1, 2.0, 0.06), (0.34, 1.40, 0.115, 1, 3.6, 0.03),
            (0.14, 0.95, 0.060, -1, 5.0, 0.10)]
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        fall = 1 - smooth(0.68, 1.0, t)
        d = (0.05 * min(t * 5, 1) + 0.02) * fall - np.hypot(np.maximum(np.abs(x) - 0.55 * min(t * 4, 1), 0) * 0.25, y + 1.0) + (order - 0.5) * 0.05
        for bx, ln, wd, side, ph, late in spec:
            up = (1 - (1 - np.clip((t - late) * 4.4, 0, 1)) ** 3) * fall
            if up < 0.02:
                continue
            m = 26
            s = np.linspace(0, 1, m)
            curl = side * (0.55 * np.sin(ph + t * 5) * s + 9.5 * np.clip(s - 0.55, 0, 1) ** 1.45 * (0.75 + 0.25 * np.sin(t * 6 + ph)))
            heading = np.pi / 2 - curl - side * 0.12
            step = ln * up / (m - 1)
            px = bx + np.cumsum(np.cos(heading)) * step
            py = -1.03 + np.cumsum(np.sin(heading)) * step
            w = wd * ((1 - s) ** 0.75 + 0.10 * np.exp(-((s - 0.75) / 0.12) ** 2)) * (0.45 + 0.55 * up) * (1 + 0.10 * np.sin(s * 16 - t * 12 + ph)) + 0.002
            q = stroke(n, list(zip(px, py)), list(w))
            d = np.maximum(d, q)
        d = np.minimum(d, 0.95 - np.abs(x))
        out.append(ink_pack(np.where(fall < 0.01, -1, d), order, seed))
    return out


def ink_stroke(seed=41, frames=16, n=256):
    """A brush slash, laid left to right along a shallow arc: loaded head, dry bristle tail, flicked
    drops. The arc fits a card 2:1."""
    h, w = n // 2, n
    rng = np.random.default_rng(seed)
    order = noise(h, w, 8, seed, 3)
    x, y = grid(h, w)
    along = (x + 1) / 2
    mid = 0.62 - 1.05 * (2 * along - 1) ** 2 * 0.75 - 0.25
    v = (y - mid)
    bristle = ndi.zoom(noise(h, 8, 3, seed + 3, 4), (1, w / 8), order=1)[:, :w]
    lines = np.sin(v * 46 + 2.0 * np.sin(along * 5)) * 0.5 + 0.5
    drops = [(rng.uniform(0.35, 1.0), rng.uniform(-0.5, 0.75), rng.uniform(0.012, 0.045), rng.uniform(0.3, 1.0)) for _ in range(16)]
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        head = 1 - (1 - min(t * 3.6, 1)) ** 2.2
        tail = smooth(0.28, 1.0, t) * 1.04
        wid = 0.30 * np.sqrt(np.clip(along / 0.5, 0, 1)) * np.sqrt(np.clip((0.97 - along) / 0.35, 0, 1)) * (1 - 0.55 * t)
        d = wid - np.abs(v + 0.05 * np.sin(along * 9))
        d = np.minimum(d, (head * 1.03 - along) * 0.9)
        dry = smooth(0.75, 0.0, along - tail * 0.85)
        d = d - dry * (0.10 + 0.20 * (0.6 * lines + 0.4 * order))
        d = np.minimum(d, (along - tail) * 0.8 + 0.10 * lines - 0.05)
        for dx, dy, sz, sp in drops:
            if head > dx:
                age = np.clip(t - dx / 3.6, 0, 1)
                cx, cy = dx + 0.10 * age * sp, dy * (0.35 + age) - age * age * 0.5
                d = np.maximum(d, sz * 1.6 * (1 - smooth(0.4, 0.95, t)) - np.hypot((along - cx) * 2, y - cy))
        out.append(ink_pack(d, order, seed, px=h / 2, thick=7.0))
    return out


def ink_pool(seed=51, frames=32, n=256):
    """A pool of ink seen from above: long flowing fingers and slow glossy swirls (loops)."""
    x, y = grid(n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    big = noise(n, n, 3, seed, 2)
    rng = np.random.default_rng(seed)
    waves = [(k, rng.uniform(0, 6.3), rng.integers(1, 3) * rng.choice([-1, 1]), am) for k, am in ((3, 0.030), (5, 0.034), (8, 0.030), (13, 0.020), (19, 0.010))]
    out = []
    for i in range(frames):
        ph = i / frames * 2 * np.pi
        aa = a + 0.55 * r                      # the fingers sweep round
        lobes = sum(am * np.sin(aa * k + o + ph * sp) for k, o, sp, am in waves)
        d = 0.86 + lobes - np.maximum(lobes, 0) * 0.2 - r
        tw = 3.2 * (1 - r) + 0.25 * np.sin(ph)
        sx = (x * np.cos(tw) - y * np.sin(tw) + 1) / 2 * n + 8 * np.cos(ph)
        sy = (x * np.sin(tw) + y * np.cos(tw) + 1) / 2 * n + 8 * np.sin(ph)
        sw = ndi.gaussian_filter(ndi.map_coordinates(big, [sy, sx], order=1, mode="grid-wrap"), 1.5)
        line = np.exp(-((np.abs((sw * 7 + r * 1.5) % 1 - 0.5)) / 0.055) ** 2) * smooth(0.02, 0.3, d) * smooth(0.05, 0.4, r)
        fr = ink_pack(d, big, seed, thick=9.0, wet=0.45)
        fr[..., 1] = np.clip(fr[..., 1] + line * 0.34 * (0.4 + 0.9 * sw), 0, 1)
        out.append(fr)
    return out


def ink_orb(seed=61, frames=32, n=256):
    """A floating glob of ink: lobes slide over it and ropes lift off its edge (loops)."""
    rng = np.random.default_rng(seed)
    order = noise(n, n, 6, seed, 3)
    x, y = grid(n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    lobes = [(k, rng.uniform(0, 6.3), rng.integers(1, 3) * rng.choice([-1, 1]), rng.uniform(0.014, 0.034)) for k in (2, 3, 5, 7, 8)]
    arms = [(rng.uniform(0, 6.3), rng.uniform(0.28, 0.42), rng.uniform(0.035, 0.06), rng.choice([-1, 1])) for _ in range(7)]
    out = []
    for i in range(frames):
        ph = i / frames * 2 * np.pi
        d = 0.44 - r
        for k, o, sp, am in lobes:
            d = d + am * np.sin(a * k + o + ph * sp)
        for j, (aa, ln, wd, sg) in enumerate(arms):
            reach = ln * (0.5 + 0.5 * np.sin(ph + j * 1.7)) + 0.05
            ang = aa + 0.35 * np.sin(ph + j)
            q = stroke(n, curve_pts((np.cos(ang) * 0.36, np.sin(ang) * 0.36), ang, reach, 1.5 * sg), list(wd * np.linspace(1, 0.0, 9) ** 0.8 + 0.003))
            k = 0.07
            m = np.clip(0.5 + 0.5 * (d - q) / k, 0, 1)
            d = q * (1 - m) + d * m + k * m * (1 - m)
        wo = np.roll(order, (int(i * n / frames), 0), (0, 1))
        out.append(ink_pack(d, wo, seed, thick=22.0))
    return out


# ---------------------------------------------------------------- water, ice, rock, bolts, wind

def watery(fn, round_px=0.0):
    """Repaints an ink-style sheet as water: a clear blue body with long lit currents, a foam lip of
    varying width along the edges, sharp wet highlights. `round_px` melts a ragged shape into liquid."""
    def painted(seed=1, frames=16, n=256, **kw):
        out = []
        froth = None
        for i, a in enumerate(fn(seed=seed, frames=frames, n=n, **kw)):
            h, w = a.shape[:2]
            if froth is None:
                froth, slow = noise(h, w, 7, seed + 90, 2), noise(h, w, 3, seed + 91, 1)
            if round_px:
                soft = blur(a[..., 0], round_px, True)
                a[..., 0] = np.clip(0.5 + (soft - 0.40) * round_px * 0.9, 0, 1)
                a[..., 3] = blur(smooth(0.42, 0.6, a[..., 0]), n * 0.04, True)
            dist = ndi.distance_transform_edt(a[..., 0] > 0.5)
            lip = np.exp(-(dist / (1.6 + 7.0 * smooth(0.40, 0.72, froth))) ** 2)
            # Currents: soft tone changes and a few long lit lines, never a net of veins.
            drift = np.roll(slow, int(i * w / frames) if frames == 32 else i * 3, 1)
            line = np.exp(-((drift - 0.55) / 0.014) ** 2) * smooth(4, 14, dist) * smooth(0.35, 0.6, froth)
            body = 0.17 + 0.20 * smooth(0.30, 0.75, drift) + 0.34 * line + 0.12 * smooth(20, 2, dist)
            a[..., 1] = np.clip(np.maximum(body + 0.45 * smooth(0.60, 0.95, a[..., 1]) * smooth(2, 5, dist), 0.95 * lip), 0, 1)
            out.append(a)
        return out
    return painted


def surge(seed=25, frames=32, n=256):
    """A rearing wall of water that tiles sideways: liquid tongues with foaming lips."""
    def body(**kw):
        fr = flame(periodic=True, rise=2.5, cool=0.020, swirl=0.22, **kw)
        for a in fr:
            a[..., 1] = 0.0
        return fr
    return watery(body, round_px=4.5)(seed=seed, frames=frames, n=n)


def crystals(seed=81, frames=16, n=256, count=15):
    """Ice bursting outward: long faceted blades snap out of a point, hold, then crack away."""
    rng = np.random.default_rng(seed)
    x, y = grid(n)
    spec = [(i / count * 2 * np.pi + rng.uniform(-0.18, 0.18), rng.uniform(0.38, 0.93), rng.uniform(0.045, 0.115), rng.uniform(0, 0.10), rng.uniform(0.5, 0.72)) for i in range(count)]
    order = noise(n, n, 9, seed, 3)
    chips = [(rng.uniform(0, 6.3), rng.uniform(0.5, 1.0), rng.uniform(0.012, 0.035)) for _ in range(18)]
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        d, heat = np.full((n, n), -9.0), np.zeros((n, n))
        for a, ln, wd, late, belly in spec:
            g = 1 - (1 - np.clip((t - late) * 7, 0, 1)) ** 3
            if g <= 0:
                continue
            u, v = x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a)
            L = ln * g
            half = wd * g * np.where(u < L * belly, 0.35 + 0.65 * u / (L * belly + 1e-6), (L - u) / (L * (1 - belly) + 1e-6))
            q = np.minimum(np.minimum(half - np.abs(v), u + 0.02), L - u)
            on = q > d
            facet = np.where(v > half * 0.18, 0.86, np.where(v > -half * 0.45, 0.58, 0.26)) + 0.16 * u / L
            facet = np.where(np.abs(v - half * 0.18) < 0.007, 1.0, facet)
            heat = np.where(on, facet, heat)
            d = np.maximum(d, q)
        for a, far, sz in chips:
            r = far * (1 - (1 - t) ** 3)
            cx, cy = np.cos(a) * r * 0.95, np.sin(a) * r * 0.95 - 0.10 * t * t
            q = sz * (1 - t) * 1.6 - (np.abs((x - cx) * np.cos(a * 3) + (y - cy) * np.sin(a * 3)) * 2.2 + np.abs(-(x - cx) * np.sin(a * 3) + (y - cy) * np.cos(a * 3)))
            heat = np.where(q > d, 0.9, heat)
            d = np.maximum(d, q)
        d = d - 0.16 * smooth(0.62, 1.0, t) * (0.3 + order)
        shape = np.clip(0.5 + d * n / 2 / 6, 0, 1)
        out.append(pack(shape, heat, order, blur(smooth(0.42, 0.6, shape), n * 0.045) * (1 - 0.6 * t)))
    return out


def ice_lance(seed=91, frames=16, n=256):
    """A flying lance of ice, point to the right (card 2:1): cut faces, a glint running along it."""
    h = n // 2
    x, y = grid(h, n)
    x = x * 2
    order = noise(h, n, 9, seed, 3)
    rng = np.random.default_rng(seed)
    barbs = [(rng.uniform(-1.5, 0.2), rng.choice([-1, 1]), rng.uniform(0.35, 0.8), rng.uniform(0.05, 0.10)) for _ in range(7)]
    out = []
    for i in range(frames):
        half = 0.30 * np.where(x < 0.7, 0.30 + 0.70 * (x + 1.85) / 2.55, (1.92 - x) / 1.22)
        d = np.minimum(np.minimum(half - np.abs(y), x + 1.85), 1.92 - x)
        heat = np.where(y > half * 0.25, 0.80, np.where(y > -half * 0.40, 0.56, 0.24))
        heat = np.where(np.abs(y - half * 0.25) < 0.018, 1.0, heat)
        for bx, sd, ln, wd in barbs:       # smaller blades swept back off the body
            a = np.pi - sd * 0.42
            u = (x - bx) * np.cos(a) + y * np.sin(a)
            v = -(x - bx) * np.sin(a) + y * np.cos(a)
            q = np.minimum(np.minimum(wd * np.clip(1 - u / ln, 0, 1) - np.abs(v), u + 0.05), ln - u)
            heat = np.where(q > d, np.where(v > 0, 0.72, 0.38), heat)
            d = np.maximum(d, q)
        run = (i / frames) * 5 - 2.5
        heat = np.clip(heat + 0.5 * np.exp(-((x - run + y * 0.8) / 0.12) ** 2), 0, 1)
        shape = np.clip(0.5 + d * h / 2 / 5, 0, 1)
        out.append(pack(shape, heat, order, blur(smooth(0.42, 0.6, shape), h * 0.06)))
    return out


def rocks(seed=101, frames=16, n=256):
    """Sixteen different angular stones, each cut into lit, middle and shadowed planes."""
    out = []
    x, y = grid(n)
    for i in range(frames):
        rng = np.random.default_rng(seed + i)
        k = rng.integers(6, 9)
        an = np.sort((np.arange(k) + rng.uniform(-0.32, 0.32, k)) / k * 2 * np.pi)
        stretch = rng.uniform(0.62, 1.0)
        d = np.full((n, n), 9.0)
        for a in an:
            d = np.minimum(d, rng.uniform(0.52, 0.74) - (x * np.cos(a) + y * np.sin(a) / stretch))
        d = np.minimum(d, 0.93 - np.maximum(np.abs(x), np.abs(y)))
        # Planes: the nearest of a few random facet normals decides the light on each face.
        best, face = np.full((n, n), -9.0), np.zeros((n, n))
        second = best.copy()
        for j in range(7):
            cx, cy = rng.uniform(-0.45, 0.45), rng.uniform(-0.45, 0.45)
            q = -np.hypot(x - cx, (y - cy) * 1.2)
            lit = np.clip(0.50 + 0.55 * cy - 0.28 * cx + rng.uniform(-0.08, 0.08), 0.08, 0.92)
            on = q > best
            second = np.where(on, best, np.maximum(second, q))
            face = np.where(on, np.round(lit * 5) / 5, face)
            best = np.maximum(best, q)
        edge = np.exp(-((best - second) / 0.016) ** 2)
        g = noise(n, n, 14, seed + i, 3)
        heat = np.clip(0.10 + face * 0.80 + edge * 0.10 + (g - 0.5) * 0.12, 0, 1)
        shape = np.clip(0.5 + d * n / 2 / 6, 0, 1)
        out.append(pack(shape, heat, g, blur(smooth(0.42, 0.6, shape), n * 0.03) * 0.3))
    return out


def cracks(seed=121, frames=16, n=256, arms=11):
    """Ground splitting outward from a point: forked jagged cracks and lifted plates (from above)."""
    rng = np.random.default_rng(seed)
    order = noise(n, n, 8, seed, 3)
    x, y = grid(n)
    paths = []
    for i in range(arms):
        a = i / arms * 2 * np.pi + rng.uniform(-0.2, 0.2)
        p, pts = np.array([np.cos(a), np.sin(a)]) * 0.05, []
        far = rng.uniform(0.72, 0.95)
        while np.hypot(*p) < far:
            pts.append(tuple(p))
            b = a + rng.uniform(-0.75, 0.75)
            p = p + np.array([np.cos(b), np.sin(b)]) * rng.uniform(0.07, 0.14)
            if rng.random() < 0.30 and len(pts) > 1:
                b2 = a + rng.choice([-1, 1]) * rng.uniform(0.6, 1.0)
                q = p + np.array([np.cos(b2), np.sin(b2)]) * rng.uniform(0.08, 0.2)
                paths.append(([tuple(p), tuple((p + q) / 2 + rng.uniform(-0.02, 0.02, 2)), tuple(q)], 0.014, np.hypot(*p)))
        pts.append(tuple(p))
        if len(pts) > 1:
            paths.append((pts, 0.034, 0.05))
    full = []
    for pts, wd, start in paths:
        s = np.linspace(0, 1, len(pts))
        full.append(stroke(n, pts, list(wd * (1 - s) ** 0.8 + 0.002)))
    whole = np.max(full, 0)
    r = np.hypot(x, y)
    hole = 0.13 * (0.7 + 0.6 * order) - r
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        run = 1 - (1 - min(t * 3.2 + 0.08, 1)) ** 2.5
        d = np.maximum(np.minimum(whole, (run - r) * 0.3), np.minimum(hole, run * 0.2))
        lip = np.exp(-(np.clip(-d, 0, 1) / 0.013) ** 2) * (d < 0)
        shape = np.clip(0.5 + (d + 0.010) * n / 2 / 5, 0, 1)
        heat = np.clip(np.where(d > 0, 0.04 + 0.10 * order, 0.75 * lip), 0, 1)
        out.append(pack(shape, heat, order, blur(smooth(0.42, 0.6, shape), n * 0.03) * (1 - t)))
    return out


def jagged(rng, a, b, rough, depth=6):
    """A lightning path between two points: midpoint displacement, sharp kinks."""
    pts = [np.array(a, float), np.array(b, float)]
    for k in range(depth):
        nxt = [pts[0]]
        for p, q in zip(pts[:-1], pts[1:]):
            dx, dy = q - p
            off = rng.normal(0, rough)
            nxt += [(p + q) / 2 + np.array([-dy, dx]) * off, q]
        pts = nxt
    return pts


def bolt_paint(d, order, n, sharp=5.0):
    """White-hot filament in a thin coloured sleeve with a wide glow."""
    f = d * n / 2
    shape = np.clip(0.5 + f / sharp, 0, 1)
    heat = np.clip(0.34 + 0.75 * smooth(0.0, 3.0, f), 0, 1)
    glow = np.exp(-np.clip(-f, 0, None) / (n * 0.045))
    return pack(shape, heat, order, blur(glow, 2) * 0.9)


def bolt(seed=141, frames=16, n=256):
    """A bolt from the left edge's middle to the right edge's (card 2:1), redrawn every frame."""
    h = n // 2
    order = noise(h, n, 10, seed, 3)
    out = []
    x, _ = grid(h, n)
    for i in range(frames):
        rng = np.random.default_rng(seed + i)
        main = jagged(rng, (-1.98, 0), (1.98, 0), 0.20)
        tall = max(abs(p[1]) for p in main) + 1e-6
        env = lambda p: np.array([p[0], p[1] * min(1.0, 0.5 / tall) * np.clip((1.98 - abs(p[0])) / 0.5, 0, 1)])
        main = [env(p) for p in main]
        wd = 0.030 * (0.55 + 0.9 * rng.random(len(main)))
        d = stroke(h, main, list(wd), n)
        for _ in range(5):
            k = rng.integers(6, len(main) - 8)
            p = main[k]
            q = p + np.array([rng.uniform(0.25, 0.7) * rng.choice([-1, 1]), rng.uniform(0.3, 0.7) * rng.choice([-1, 1])])
            q[1] = np.clip(q[1], -0.85, 0.85)
            q[0] = np.clip(q[0], -1.8, 1.8)
            br = jagged(rng, p, q, 0.22, 4)
            d = np.maximum(d, stroke(h, br, list(0.017 * np.linspace(1, 0.1, len(br))), n))
        out.append(bolt_paint(d, order, h))
    return out


def zap(seed=161, frames=16, n=256):
    """Lightning bursting from a point: forked arms redrawn as they run out, then broken sparks."""
    order = noise(n, n, 9, seed, 3)
    x, y = grid(n)
    r = np.hypot(x, y)
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        rng = np.random.default_rng(seed + i // 2)
        base = np.random.default_rng(seed)
        run = 1 - (1 - min(t * 3.0 + 0.25, 1)) ** 3
        d = np.full((n, n), -9.0)
        for j in range(10):
            a = j / 10 * 2 * np.pi + base.uniform(-0.25, 0.25)
            ln = base.uniform(0.5, 0.95) * run
            p = jagged(rng, (np.cos(a) * 0.04, np.sin(a) * 0.04), (np.cos(a) * ln, np.sin(a) * ln), 0.20, 5)
            w = 0.034 * (1 - t) ** 0.7 * np.linspace(1, 0.12, len(p))
            d = np.maximum(d, stroke(n, p, list(w)))
            if base.random() < 0.7:
                k = len(p) // 2
                b = a + rng.choice([-1, 1]) * 0.7
                q = p[k] + np.array([np.cos(b), np.sin(b)]) * ln * 0.38
                br = jagged(rng, p[k], q, 0.2, 3)
                d = np.maximum(d, stroke(n, br, list(0.017 * (1 - t) * np.linspace(1, 0.1, len(br)))))
        d = np.maximum(d, 0.17 * (1 - min(t * 2.6, 1)) - r)
        d = d - 0.05 * smooth(0.5, 1, t) * order - np.where(r < smooth(0.3, 1.0, t) * 0.85, 0.05 * smooth(0.3, 0.5, t), 0)
        d = np.minimum(d, 0.97 - r)
        fr = bolt_paint(d, order, n)
        fr[..., 3] *= (1 - t) ** 1.5 * smooth(1.0, 0.8, r)
        out.append(fr)
    return out


def spark_ball(seed=181, frames=32, n=256):
    """A caged ball of lightning: a white heart with filaments crawling over a round shell."""
    order = noise(n, n, 9, seed, 3)
    x, y = grid(n)
    r = np.hypot(x, y)
    out = []
    for i in range(frames):
        rng = np.random.default_rng(seed + i // 2)
        d = 0.23 + 0.05 * np.sin(np.arctan2(y, x) * 5 + i * 0.9) + (np.roll(order, i * 8, 0) - 0.5) * 0.14 - r
        for j in range(9):
            a = rng.uniform(0, 6.3)
            b = a + rng.uniform(0.7, 1.9)
            p = jagged(rng, (np.cos(a) * 0.12, np.sin(a) * 0.12), (np.cos(b) * rng.uniform(0.6, 0.9), np.sin(b) * rng.uniform(0.6, 0.9)), 0.28, 5)
            p = [q * min(1, 0.92 / (np.hypot(*q) + 1e-6)) for q in p]
            d = np.maximum(d, stroke(n, p, list(0.020 * np.linspace(1, 0.2, len(p)))))
        fr = bolt_paint(d, order, n)
        fr[..., 3] = np.clip(fr[..., 3] + 0.5 * smooth(0.95, 0.1, r), 0, 1) * smooth(1.0, 0.85, r)
        out.append(fr)
    return out


def wind_stroke(s, v, dry, bristle):
    """Shades one broad stroke of wind, like a loaded flat brush. `s` runs from the dry tail (0) to the
    head (1), `v` across it (-1 inner edge .. 1 outer, lit edge). Returns (field in stroke widths, heat)."""
    lift = np.clip((0.75 - s) * 1.3 + dry * 1.2, 0, 1.8)        # how far the bristles have split
    field = 1 - np.abs(v) - lift * (0.06 + 2.4 * np.clip(bristle - 0.47, 0, 1))
    # Three flat tones, cut like cel paint: shaded belly, wash, lit outer edge.
    tone = v + (bristle - 0.5) * 1.1
    heat = 0.16 + 0.34 * smooth(-0.42, -0.30, tone) + 0.42 * smooth(0.38, 0.50, tone)
    return field, heat


def _bristle(seed):
    """Streaks along a stroke: 256 across, 256 along (wraps both ways)."""
    b = ndi.gaussian_filter(np.random.default_rng(seed).standard_normal((256, 256)), (4.5, 70), mode="wrap")
    return np.clip(0.5 + b / b.std() * 0.2, 0, 1)


def _streaks(b, s, v, k):
    return ndi.map_coordinates(b, [(v * 0.5 + 0.5) * 90 + k * 47, s * 120 + k * 31], order=1, mode="grid-wrap")


def wind_band(seed=201, frames=32, n=256, lines=5):
    """A few broad strokes of wind that tile sideways and race round (loops), open gaps between them."""
    rng = np.random.default_rng(seed)
    order = noise(n, n, 6, seed, 3)
    b = _bristle(seed)
    yy, xx = np.mgrid[0:n, 0:n] / n
    spec = [(rng.uniform(0, 1), 0.13 + 0.74 * j / (lines - 1), rng.uniform(0.74, 0.95), [0.085, 0.022, 0.070, 0.018, 0.078][j % 5], rng.uniform(0.02, 0.04), rng.uniform(0, 6.3)) for j in range(lines)]
    out = []
    for i in range(frames):
        d, heat = np.full((n, n), -9.0), np.zeros((n, n))
        for k, (x0, y0, ln, wd, wave, off) in enumerate(spec):
            s = ((xx - x0 - i / frames) % 1) / ln
            mid = y0 + wave * np.sin(2 * np.pi * (xx + off))
            w = wd * (0.12 + 0.88 * np.clip(s, 0, 1) ** 0.9) * np.clip((1 - s) * 3.2, 0, 1) ** 0.75 + 1e-4
            v = (mid - yy) / w
            f, h = wind_stroke(np.clip(s, 0, 1), v, 0.0, _streaks(b, s, np.clip(v, -1, 1), k))
            f = np.where(s < 1, f * w, -9.0)
            heat = np.where(f > d, h, heat)
            d = np.maximum(d, f)
        shape = np.clip(0.5 + d * n / 5, 0, 1)
        out.append(pack(shape, np.clip(heat, 0, 1), order, blur(smooth(0.42, 0.6, shape), n * 0.02, True) * 0.5))
    return out


def _wind_arms(spec, r, a, b, t):
    """Curling strokes round a centre: spec rows (angle, reach, sweep, width, tail reach). `t` 0..1 = how dry."""
    d, heat = np.full(r.shape, -9.0), np.zeros(r.shape)
    for k, (a0, far, arc, wd, root) in enumerate(spec):
        s = ((a - a0) % (2 * np.pi)) / arc
        c = np.clip(s, 0, 1)
        mid = far * (root + (1 - root) * c ** 0.8)
        w = wd * (0.08 + 0.92 * c ** 0.9) * np.clip((1 - s) * 2.6, 0, 1) ** 0.75 + 1e-4
        v = (r - mid) / w
        f, h = wind_stroke(c, v, t, _streaks(b, s, np.clip(v, -1, 1), k))
        f = np.where(s < 1, f * w, -9.0)
        heat = np.where(f > d, h, heat)
        d = np.maximum(d, f)
    return d, np.clip(heat, 0, 1)


def gust(seed=221, frames=16, n=256, count=5):
    """Air bursting out of a point: a few broad strokes that curl round as they open, then dry away."""
    rng = np.random.default_rng(seed)
    order = noise(n, n, 6, seed, 3)
    b = _bristle(seed)
    x, y = grid(n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    spec = [(j / count * 2 * np.pi + rng.uniform(-0.35, 0.35), rng.uniform(0.70, 0.86) if j % 2 == 0 else rng.uniform(0.5, 0.95), rng.uniform(2.5, 3.1) if j % 2 == 0 else rng.uniform(1.6, 2.2),
             rng.uniform(0.17, 0.21) if j % 2 == 0 else rng.uniform(0.035, 0.05), rng.uniform(0.30, 0.45)) for j in range(count)]
    out = []
    for i in range(frames):
        t = i / (frames - 1)
        go = 1 - (1 - min(t * 1.5, 1)) ** 3
        arms = [(a0 + 1.5 * go, far * (0.35 + 0.65 * go), arc * (0.45 + 0.55 * go), wd * smooth(-0.1, 0.18, t) * (1 - 0.55 * t), root) for a0, far, arc, wd, root in spec]
        d, heat = _wind_arms(arms, r, a, b, 1.25 * smooth(0.30, 1.0, t))
        d = np.minimum(d, 0.97 - r)
        shape = np.clip(0.5 + d * n / 2 / 5, 0, 1)
        out.append(pack(shape, heat, order, blur(smooth(0.42, 0.6, shape), n * 0.025) * 0.5 * (1 - t)))
    return out


def wind_orb(seed=241, frames=32, n=256):
    """Wind wound into a ball: three broad commas chasing each other round their eye (loops)."""
    order = noise(n, n, 6, seed, 3)
    b = _bristle(seed)
    x, y = grid(n)
    r, a = np.hypot(x, y), np.arctan2(y, x)
    spec = [(0.0, 0.70, 3.7, 0.22, 0.16), (2.3, 0.66, 3.3, 0.19, 0.18), (4.3, 0.72, 3.5, 0.21, 0.14), (5.6, 0.90, 1.9, 0.035, 0.84)]
    out = []
    for i in range(frames):
        turn = 2 * np.pi * i / frames
        d, heat = _wind_arms([(a0 + turn, far, arc, wd, root) for a0, far, arc, wd, root in spec], r, a, b, 0.0)
        shape = np.clip(0.5 + d * n / 2 / 5, 0, 1)
        out.append(pack(shape, heat, order, blur(smooth(0.42, 0.6, shape), n * 0.03) * 0.5))
    return out


# ---------------------------------------------------------------- tiling fields

def tiles():
    """Tileable fields for ribbons, rings and shells: R = streaks along U, G = torn web, B = soft
    clouds, A = fine grain."""
    n = 512
    warp = noise(n, n, 4, 71, 3) - 0.5
    yy, xx = np.mgrid[0:n, 0:n]
    s = noise(n, n, 9, 72, 3)
    streak = ndi.gaussian_filter(np.random.default_rng(73).standard_normal((n, n)), (3.2, 60), mode="wrap")
    streak += 0.5 * ndi.gaussian_filter(np.random.default_rng(74).standard_normal((n, n)), (1.4, 34), mode="wrap") * 0.7
    streak = np.clip(0.5 + streak / streak.std() * 0.22, 0, 1)
    streak = ndi.map_coordinates(streak, [yy + warp * 34, xx], order=1, mode="grid-wrap")
    web = ndi.map_coordinates(s, [yy + warp * 70, xx * 1.0 + warp * 40], order=1, mode="grid-wrap")
    web = 1 - np.clip(np.abs(2 * web - 1) * 1.9, 0, 1)
    return pack(streak, web, noise(n, n, 4, 75, 5), noise(n, n, 22, 76, 3))


# ---------------------------------------------------------------- the sheet list

# name: (function, columns, rows, keyword arguments)
SHEETS = {
    "flame": (flame, 8, 4, dict(seed=1)),
    "flame_band": (flame, 8, 4, dict(seed=5, periodic=True, cool=0.036)),
    "wisp_band": (flame, 8, 4, dict(seed=15, periodic=True, rise=2.4, cool=0.030, swirl=0.45, ink=True)),
    "blast": (blast, 4, 4, dict(seed=2)),
    "blast_b": (blast, 4, 4, dict(seed=5, lean=0.6, web=1.15)),
    "ball": (ball, 8, 4, dict(seed=4)),
    "comet": (comet, 8, 4, dict(seed=6)),
    "smoke": (smoke, 4, 4, dict(seed=8)),
    "shards": (shards, 4, 4, dict(seed=11)),
    "ink_splat": (ink_splat, 4, 4, dict(seed=21)),
    "ink_splat_b": (ink_splat, 4, 4, dict(seed=27, arms=34)),
    "ink_tendril": (ink_tendril, 4, 4, dict(seed=31)),
    "ink_stroke": (ink_stroke, 4, 4, dict(seed=41)),
    "ink_pool": (ink_pool, 8, 4, dict(seed=51)),
    "ink_orb": (ink_orb, 8, 4, dict(seed=61)),
    "surge_band": (surge, 8, 4, dict(seed=25)),
    "splash": (watery(ink_splat), 4, 4, dict(seed=24, arms=30)),
    "water_pool": (watery(ink_pool), 8, 4, dict(seed=53)),
    "water_orb": (watery(ink_orb), 8, 4, dict(seed=63)),
    "crystals": (crystals, 4, 4, dict(seed=81)),
    "ice_lance": (ice_lance, 4, 4, dict(seed=91)),
    "rocks": (rocks, 4, 4, dict(seed=101)),
    "cracks": (cracks, 4, 4, dict(seed=121)),
    "bolt": (bolt, 4, 4, dict(seed=141)),
    "zap": (zap, 4, 4, dict(seed=161)),
    "spark_ball": (spark_ball, 8, 4, dict(seed=181)),
    "wind_band": (wind_band, 8, 4, dict(seed=201)),
    "gust": (gust, 4, 4, dict(seed=221)),
    "wind_orb": (wind_orb, 8, 4, dict(seed=241)),
}


def measure(sheet, name):
    """How much of its cell the drawing fills (width, height as fractions, over the whole
    animation's typical full size), so recipes can size the drawn edge to a hitbox."""
    if name == "tiles":
        return None
    cols, rows = SHEETS[name][1:3]
    h, w = sheet.shape[0] // rows, sheet.shape[1] // cols
    sizes = []
    for i in range(cols * rows):
        on = sheet[(i // cols) * h:(i // cols + 1) * h, (i % cols) * w:(i % cols + 1) * w, 0] > 0.5
        if on.sum() < 20:
            continue
        cx, cy = np.nonzero(on.any(0))[0], np.nonzero(on.any(1))[0]
        sizes.append(((cx[-1] - cx[0] + 1) / w, (cy[-1] - cy[0] + 1) / h))
    loop = cols * rows == 32
    wide = np.median(np.array(sizes), 0) if loop else np.percentile(np.array(sizes), 80, 0)
    return dict(cols=cols, rows=rows, loop=loop, aspect=w / h, w=round(float(wide[0]), 3), h=round(float(wide[1]), 3))


def bake(job):
    name, out = job
    os.makedirs(out, exist_ok=True)
    if name == "tiles":
        sheet = tiles()
    else:
        fn, cols, rows, kw = SHEETS[name]
        fr = fn(frames=cols * rows, **kw)
        for a in fr:     # keep every cell's edge empty so neighbours never bleed in
            if not (name.endswith("_band")):
                a[:, :2, 0] = a[:, -2:, 0] = 0
                a[:, :2, 3] = a[:, -2:, 3] = 0
            a[:2, :, 0] = 0
            a[:2, :, 3] = 0
        sheet = np.concatenate([np.concatenate(fr[r * cols:(r + 1) * cols], 1) for r in range(rows)], 0)
    Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(out, name + ".png"))
    return name, measure(sheet, name)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--out", default=OUT)
    args = ap.parse_args()
    names = [n for n in args.only.split(",") if n] or list(SHEETS) + ["tiles"]
    os.environ["OMP_NUM_THREADS"] = "1"
    os.makedirs(args.out, exist_ok=True)
    meta_path = os.path.join(args.out, "sheets.json")
    meta = json.load(open(meta_path, encoding="utf8")) if os.path.exists(meta_path) else {}
    with ProcessPoolExecutor(max_workers=8) as pool:
        for done in pool.map(bake, [(n, args.out) for n in names]):
            print("baked", done, flush=True)
            if done[1] is not None:
                meta[done[0]] = done[1]
    with open(meta_path, "w", encoding="utf8", newline="\n") as f:
        json.dump(meta, f, indent=1, sort_keys=True)
