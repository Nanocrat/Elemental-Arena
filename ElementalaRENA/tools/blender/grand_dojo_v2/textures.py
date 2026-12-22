"""Grand Dojo v2 textures: quiet painted tileables (low contrast on purpose), banners and maple leaves.

Run (system Python with numpy + Pillow, from the project folder):
  python tools/blender/grand_dojo_v2/textures.py [name ...]
Writes assets/materials/textures/grand_dojo_v2/dojo_<name>.png and one 2x2 seam sheet in build/grand_dojo_rework/.
"""

import importlib.util
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "materials", "textures", "grand_dojo_v2")


def load(name, *path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, "..", *path))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


old = load("dojo_textures", "grand_dojo", "textures.py")          # colour helpers and ink scrolls
valley = load("valley_textures", "verdant_valley", "textures.py")  # leaf clusters
paint, hexc, mix = old.paint, old.hexc, old.paint._mix


def soft(n, gx, gy, rng):
    """Tileable smooth noise in -1..1 over a gx x gy lattice (stretch it by using unequal cell counts)."""
    grid = rng.uniform(-1, 1, (gy, gx))
    ys, xs = np.arange(n) * gy / n, np.arange(n) * gx / n
    y0, x0 = ys.astype(int), xs.astype(int)
    fy, fx = ys - y0, xs - x0
    fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None, :]
    a, b = grid[y0][:, x0 % gx], grid[y0][:, (x0 + 1) % gx]
    c, d = grid[(y0 + 1) % gy][:, x0 % gx], grid[(y0 + 1) % gy][:, (x0 + 1) % gx]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def grain(n, rng, fine=0.5):
    """Wood grain running along y: long soft streaks with a little wander."""
    wander = (soft(n, 3, 4, rng) * n * 0.012).astype(int)
    streaks = soft(n, 48, 3, rng) * 0.6 + soft(n, 150, 5, rng) * fine
    ys, xs = np.mgrid[0:n, 0:n]
    return streaks[ys, (xs + wander) % n]


def boards(n, count, base, rng, gap=2.0, joints=1, vary=0.05, streak=0.045, edge=0.10):
    """Straight planed boards along y: small value shifts, soft grain, thin seams with one lit lip."""
    colour = np.asarray(hexc(base))
    width = n / count
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    k = (xs // width).astype(int)
    at = xs - k * width
    cut = rng.uniform(0, n, (count, max(joints, 1)))
    if joints:
        cut.sort(1)
        piece = (ys[..., None] > cut[k]).sum(-1) % joints
        near = np.abs((ys[..., None] - cut[k] + n / 2) % n - n / 2).min(-1)
    else:
        piece, near = np.zeros_like(k), np.full(xs.shape, 1e9)
    tone = rng.uniform(-1, 1, (count, max(joints, 1)))[k, piece]
    warm = rng.uniform(-1, 1, (count, max(joints, 1)))[k, piece]
    g = grain(n, rng)
    value = 1 + vary * tone + streak * g
    out = colour[None, None] * value[..., None] * (1 + np.array([0.025, 0.0, -0.03])[None, None] * warm[..., None])
    d = np.minimum(np.minimum(at, width - at), near)
    lip = np.clip(1 - np.abs(at - gap * 2.2) / (gap * 1.2), 0, 1) * 0.5
    out = out * (1 + edge * lip)[..., None]
    seam = np.clip(1 - (d - gap * 0.5) / (gap * 0.8), 0, 1)
    return np.clip(out * (1 - 0.62 * seam)[..., None], 0, 1)


def beam_wood(n, base, rng, streak=0.10, knots=3):
    """Solid timber (posts, beams): grain, a few long checks and knots, no seams."""
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    g = grain(n, rng, 0.7)
    for _ in range(knots):
        cx, cy = rng.uniform(0, n, 2)
        dx, dy = (xs - cx + n / 2) % n - n / 2, ((ys - cy + n / 2) % n - n / 2) * 0.45
        r = np.hypot(dx, dy) / (n * 0.022)
        g += np.exp(-(r - 1.2) ** 2 * 3) * -1.1 + np.exp(-r * r * 2) * -1.2
    out = np.asarray(hexc(base))[None, None] * (1 + streak * g + 0.03 * soft(n, 4, 3, rng))[..., None]
    for _ in range(5):                                            # drying checks: thin dark lines along the grain
        x, y, length = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0.15, 0.4) * n
        line = (np.abs((xs - x - 3 * np.sin(ys / 60.0) + n / 2) % n - n / 2) < 1.1) & (((ys - y) % n) < length)
        out[line] *= 0.72
    return np.clip(out, 0, 1)


def tatami(n, rng):
    """6 x 6 m of mats, 1.5 x 3 m each, laid in turned pairs with dark cloth edges."""
    half = n // 2
    straw = np.asarray(hexc("B9B07C"))
    cloth = np.asarray(hexc("33402F"))
    ys, xs = np.mgrid[0:half, 0:half].astype(float)
    tiles = []
    for turn in (0, 1, 1, 0):
        k = (xs // (half / 2)).astype(int)
        at = xs % (half / 2)
        tone = rng.uniform(-0.035, 0.035, 2)[k]
        weave = 0.022 * np.sin(ys * math.tau / 6.0) + 0.012 * np.sin(at * math.tau / 21.0) + 0.018 * rng.normal(0, 1, (half, half))
        fade = 0.03 * soft(half, 3, 4, rng)
        tile = straw[None, None] * (1 + tone + weave + fade)[..., None]
        d = np.minimum(at, half / 2 - at)
        border = d < half * 0.021
        tile[border] = (cloth[None, None] * (1 + 0.10 * np.sign(np.sin(ys * math.tau / 22.0) * np.sin(at * math.tau / 11.0)))[..., None])[border]
        tile[(d < 1.6) | (ys < 1.6) | (ys > half - 1.6)] *= 0.6
        tiles.append(np.rot90(tile) if turn else tile)
    return np.clip(np.concatenate([np.concatenate(tiles[:2], 1), np.concatenate(tiles[2:], 1)], 0), 0, 1)


def plaster(n, base, rng, amount=0.02):
    """Trowelled lime plaster: broad soft clouding only."""
    v = soft(n, 5, 4, rng) * 0.6 + soft(n, 13, 9, rng) * 0.35 + soft(n, 60, 14, rng) * 0.2
    return np.clip(np.asarray(hexc(base))[None, None] * (1 + amount * v)[..., None], 0, 1)


def washi(n, base, rng):
    """Shoji paper: nearly flat, with short pale fibres."""
    out = plaster(n, base, rng, 0.03)
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    for _ in range(70):
        cx, cy, a, length = rng.uniform(0, n), rng.uniform(0, n), rng.uniform(0, math.pi), rng.uniform(0.02, 0.06) * n
        dx, dy = (xs - cx + n / 2) % n - n / 2, (ys - cy + n / 2) % n - n / 2
        hit = (np.abs(dx * math.cos(a) + dy * math.sin(a)) < length) & (np.abs(-dx * math.sin(a) + dy * math.cos(a)) < 0.8)
        out[hit] *= 1.05
    return np.clip(out, 0, 1)


def ashlar(n, rows, widths, base, rng, gap=3.0, vary=0.05, chip=0.03):
    """Dressed stone in even courses: a lit upper edge, a soft lower one, fine joints."""
    colour = np.asarray(hexc(base))
    out = np.zeros((n, n, 3))
    h = n / rows
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    rough = soft(n, 7, 7, rng) * 0.5 + soft(n, 40, 40, rng) * 0.35 + soft(n, 110, 110, rng) * 0.3
    for r in range(rows):
        cuts, x = [], 0.0
        while x < n - 1:
            w = rng.uniform(*widths)
            if n - x - w < widths[0] * 0.8:
                w = n - x
            cuts.append((x, w))
            x += w
        shift = rng.uniform(0, n)
        row = (ys >= r * h) & (ys < (r + 1) * h)
        for x, w in cuts:
            at = (xs - x - shift) % n
            cell = row & (at < w)
            dx, dy = np.minimum(at, w - at), np.minimum(ys - r * h, (r + 1) * h - ys)
            d = np.minimum(dx, dy) + chip * 60 * rough
            v = 1 + vary * rng.uniform(-1, 1) + chip * rough
            v = v + 0.10 * np.clip(1 - np.abs((r + 1) * h - ys - gap * 2.2) / (gap * 1.6), 0, 1)     # lit edge (row 0 is the bottom)
            v = v - 0.07 * np.clip(1 - np.abs(ys - r * h - gap * 2.0) / (gap * 1.8), 0, 1)
            v = np.where(d < gap, 0.52, v)
            out[cell] = (colour[None, None] * v[..., None])[cell]
    return np.clip(out, 0, 1)


def gravel(n, rng):
    """Raked sand: even furrows along y, fine grit."""
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    wave = np.sin((xs + 2.0 * np.sin(ys / n * math.tau * 2)) / n * math.tau * 10)
    grit = rng.normal(0, 1, (n // 2, n // 2)).repeat(2, 0).repeat(2, 1)
    v = 1 + 0.075 * wave + 0.03 * grit + 0.03 * soft(n, 4, 4, rng)
    return np.clip(np.asarray(hexc("C9C2B2"))[None, None] * v[..., None], 0, 1)


def roof(n, rng):
    """Flat pan tiles under the modelled cover rows: overlapping courses across the slope (v runs down it)."""
    ys, xs = np.mgrid[0:n, 0:n].astype(float)
    rows, cols = 8, 4
    course, col = (ys // (n / rows)).astype(int), (xs // (n / cols)).astype(int)
    at = (ys % (n / rows)) / (n / rows)
    tone = rng.uniform(-1, 1, (rows, cols))[course, col]
    v = 1 + 0.09 * tone + 0.18 * (at - 0.5) + 0.04 * soft(n, 24, 24, rng)
    v = np.where(at < 0.07, 0.45, np.where(at > 0.93, 1.32, v))
    return np.clip(np.asarray(hexc("4A5068"))[None, None] * v[..., None], 0, 1)


def bronze(n, rng):
    return np.clip(np.asarray(hexc("9A7440"))[None, None] * (1 + 0.10 * soft(n, 6, 6, rng) + 0.05 * soft(n, 40, 40, rng))[..., None], 0, 1)


def emblem_disc(n):
    """The dojo's inlaid emblem as a mask: ring, nested diamonds and six sparks (the grand banner's sign)."""
    ys, xs = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    r, d = np.hypot(xs, ys), np.abs(xs) + np.abs(ys)
    mask = ((r > 0.93) & (r < 0.985)) | ((r > 0.875) & (r < 0.89)) | ((d > 0.70) & (d < 0.80)) | ((d > 0.60) & (d < 0.625)) | (d < 0.15)
    for i in range(6):
        a = i * math.pi / 3 + math.pi / 6
        mask |= np.hypot(xs - 0.36 * math.cos(a), ys - 0.36 * math.sin(a)) < 0.055
    return mask


def floor_emblem(n, rng):
    """The emblem as wood inlay: the same boards, a little lighter where the pattern lies."""
    big = n * 2
    mask = np.asarray(Image.fromarray((emblem_disc(big) * 255).astype(np.uint8)).resize((n, n), Image.LANCZOS)) / 255.0
    ground = boards(n, 42, "9A7450", rng, gap=1.6, joints=2)
    light = boards(n, 42, "B99567", rng, gap=1.6, joints=2)
    edge = np.clip(np.hypot(*np.gradient(mask)) * 1.4, 0, 1)
    out = ground * (1 - mask[..., None]) + light * mask[..., None]
    return np.clip(out * (1 - 0.22 * edge[..., None]), 0, 1)


def curve(points, steps=10):
    """Closed smooth outline through (x, y) points; a point given twice stays a sharp corner."""
    p, out = [np.asarray(q, float) for q in points], []
    n = len(p)
    for i in range(n):
        a, b, c, d = p[i - 1], p[i], p[(i + 1) % n], p[(i + 2) % n]
        if np.allclose(b, c):
            continue
        for t in np.arange(steps) / steps:
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)))
    return out


def _wave(y):
    return curve([(-0.85, y), (-0.85, y), (-0.45, y + 0.34), (0.0, y + 0.05), (0.45, y + 0.34), (0.85, y), (0.85, y),
                  (0.45, y + 0.12), (0.0, y - 0.2), (-0.45, y + 0.12)])


def _gust(y, x0, x1, hook):
    return curve([(x0, y), (x0, y), (0.0, y + 0.05), (x1, y + 0.1), (x1 + 0.12, y + 0.1 + hook), (x1 - 0.12, y + 0.16 + hook), (x1 - 0.12, y + 0.16 + hook),
                  (x1 + 0.3, y + 0.24 + hook), (x1 + 0.3, y), (x1 - 0.1, y - 0.1), (0.0, y - 0.06)])


# Element emblems in a -1..1 box, y up: (filled outlines, outlines cut back out of them).
SIGNS = {
    "Fire": ([curve([(0.05, 1.0), (0.05, 1.0), (0.32, 0.42), (0.62, -0.1), (0.42, -0.72), (0.0, -0.92), (-0.45, -0.72), (-0.62, -0.18),
                     (-0.44, 0.34), (-0.44, 0.34), (-0.22, 0.0), (-0.12, 0.45)])],
             [curve([(0.06, 0.12), (0.06, 0.12), (0.26, -0.3), (0.16, -0.66), (-0.12, -0.7), (-0.26, -0.44), (-0.1, -0.2)])]),
    "Water": ([_wave(0.42), _wave(-0.08), _wave(-0.58)], []),
    "Earth": ([[(-0.95, -0.6), (-0.22, 0.8), (0.14, 0.12), (0.36, 0.42), (0.95, -0.6)], [(-0.95, -0.9), (0.95, -0.9), (0.95, -0.74), (-0.95, -0.74)]],
              [[(-0.42, 0.13), (-0.22, 0.52), (-0.03, 0.16), (-0.16, 0.24), (-0.24, 0.1), (-0.32, 0.22)]]),
    "Air": ([_gust(0.42, -0.9, 0.35, 0.12), _gust(-0.08, -0.6, 0.55, 0.0), _gust(-0.58, -0.9, 0.2, 0.0)], []),
    "Lightning": ([[(0.28, 1.0), (-0.55, -0.08), (-0.06, -0.08), (-0.32, -1.0), (0.55, 0.2), (0.06, 0.2)]], []),
    "Shadow": ([curve([(0.86 * math.cos(i * math.tau / 24), 0.86 * math.sin(i * math.tau / 24)) for i in range(24)], 4)],
               [curve([(0.34 + 0.68 * math.cos(i * math.tau / 24), 0.16 + 0.68 * math.sin(i * math.tau / 24)) for i in range(24)], 4)]),
    "Steel": ([[(0.0, 1.0), (0.15, 0.76), (0.15, -0.34), (-0.15, -0.34), (-0.15, 0.76)], [(-0.5, -0.36), (0.5, -0.36), (0.42, -0.5), (-0.42, -0.5)],
               [(-0.08, -0.5), (0.08, -0.5), (0.08, -0.86), (-0.08, -0.86)], [(0.0, -0.82), (0.14, -0.94), (0.0, -1.06), (-0.14, -0.94)]],
              [[(-0.018, 0.7), (0.018, 0.7), (0.018, -0.26), (-0.018, -0.26)]]),
}


def banner(element, rng, w=512, h=1024, stretch=1.0):
    """A hanging banner (whole cloth, `stretch` = how much taller the cloth is than this 1:2 picture): deep red,
    one thin gold line round the edge and the element's sign in a ring."""
    s = 3
    img = Image.new("L", (w * s, h * s), 0)
    draw = ImageDraw.Draw(img)
    cx, cy, r = w * s / 2, h * s * 0.36, w * s * 0.33

    def shape(points, fill, size):
        draw.polygon([(cx + x * size, cy - y * size / stretch) for x, y in points], fill=fill)

    def disc(radius, fill):
        draw.ellipse([cx - radius, cy - radius / stretch, cx + radius, cy + radius / stretch], fill=fill)

    m, t = int(w * s * 0.055), int(w * s * 0.012)
    draw.rectangle([m, int(m / stretch), w * s - m, h * s], fill=255)
    draw.rectangle([m + t, int((m + t) / stretch), w * s - m - t, h * s], fill=0)
    disc(r, 255), disc(r * 0.94, 0), disc(r * 0.89, 255), disc(r * 0.875, 0)
    if element == "Grand":
        for k, fill in ((0.80, 255), (0.68, 0), (0.60, 255), (0.565, 0), (0.17, 255)):
            shape([(0, 1), (1, 0), (0, -1), (-1, 0)], fill, r * k)
        for i in range(6):
            a = i * math.tau / 6 + math.pi / 6
            shape([(0.36 * math.cos(a) + 0.055 * math.cos(b * math.tau / 16), 0.36 * math.sin(a) + 0.055 * math.sin(b * math.tau / 16)) for b in range(16)], 255, r)
    else:
        for points in SIGNS[element][0]:
            shape(points, 255, r * 0.62)
        for points in SIGNS[element][1]:
            shape(points, 0, r * 0.62)
    gold = np.asarray(img.resize((w, h), Image.LANCZOS)).astype(float)[::-1] / 255.0
    ys, xs = np.mgrid[0:h, 0:w].astype(float)
    folds = 0.05 * np.sin((xs / w + 0.02 * np.sin(ys / 130.0)) * math.tau * 2.5)
    weave = 0.015 * rng.normal(0, 1, (h, w))
    cloth = np.asarray(hexc("7E2620"))[None, None] * (1 + folds + weave)[..., None]
    thread = np.asarray(hexc("D2AE6E"))[None, None] * (1 + folds + weave * 1.5)[..., None]
    return np.clip(cloth * (1 - gold[..., None]) + thread * gold[..., None], 0, 1)


def scroll(kind, rng):
    return old.scroll(kind, rng)


def recipes():
    """name -> painter(rng). Each texture has its own seed, so one can be repainted without touching the rest."""
    out = {
        "floor": lambda rng: boards(2048, 18, "9A7450", rng, joints=2),          # 6 m: the fighting floor
        "deck": lambda rng: boards(1024, 8, "7C5636", rng, joints=1),            # 3 m: gallery, dais, decks
        "ceiling": lambda rng: boards(1024, 10, "8A6642", rng, joints=1, vary=0.06),
        "tatami": lambda rng: tatami(2048, rng),                                 # 6 m
        "lacquer": lambda rng: beam_wood(512, "703028", rng, 0.05, 0),
        "timber": lambda rng: beam_wood(1024, "5A3D29", rng),
        "plaster": lambda rng: plaster(1024, "E4D9C3", rng),
        "paper": lambda rng: washi(512, "F3E6C8", rng),
        "stone": lambda rng: ashlar(1024, 5, (170, 330), "8D8B8A", rng),         # 4 m
        "paving": lambda rng: ashlar(1024, 4, (240, 420), "A29C92", rng, gap=4.0, vary=0.07),
        "gravel": lambda rng: gravel(1024, rng),                                 # 3 m
        "roof": lambda rng: roof(1024, rng),
        "glow": lambda rng: washi(256, "FFC98A", rng),
        "granite": lambda rng: plaster(512, "8A888A", rng, 0.07),
        "cloth": lambda rng: plaster(256, "39466B", rng, 0.05),
        "iron": lambda rng: plaster(256, "3C3B42", rng, 0.08),
        "rope": lambda rng: beam_wood(256, "C2AD7E", rng, 0.12, 0),
        "bronze": lambda rng: bronze(256, rng),
        "emblem": lambda rng: floor_emblem(2048, rng),                           # 14 m, unique
        "scroll_mountain": lambda rng: scroll("Mountain", rng), "scroll_wave": lambda rng: scroll("Wave", rng),
    }
    for element in ("Fire", "Water", "Earth", "Air", "Lightning", "Shadow", "Steel", "Grand"):
        out["banner_" + element.lower()] = lambda rng, e=element: banner(e, rng)
    return out


def save(name):
    if name == "maple":
        valley.leaf_cluster(np.random.default_rng(9), dark=(134, 34, 26), light=(226, 104, 44)).save(os.path.join(OUT, "dojo_maple.png"))
        return
    arr = recipes()[name](np.random.default_rng(sum(map(ord, name))))
    Image.fromarray((arr[::-1] * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "dojo_%s.png" % name))        # row 0 is the bottom


def seam_sheet(names):
    sheet = Image.new("RGB", (5 * 520, 6 * 520), (30, 30, 34))
    for i, name in enumerate(names):
        img = Image.open(os.path.join(OUT, "dojo_%s.png" % name)).convert("RGB")
        square = img.width == img.height
        small = img.resize((256, 256), Image.LANCZOS) if square else img.resize((512, 512))
        for ox, oy in ((0, 0), (256, 0), (0, 256), (256, 256)) if square else ((0, 0),):
            sheet.paste(small, (i % 5 * 520 + ox, i // 5 * 520 + oy))
    sheet.save(os.path.join(ROOT, "build", "grand_dojo_rework", "textures_sheet.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    everything = [*recipes(), "maple"]
    with ProcessPoolExecutor(6) as pool:
        list(pool.map(save, sys.argv[1:] or everything))
    seam_sheet(everything)
    print("DOJO_TEXTURES", len(sys.argv[1:] or everything))
