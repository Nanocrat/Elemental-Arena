"""Generates the shared VFX texture set and element ramps (VFX revamp part 1, task 2).

    python tools/generate_vfx_textures.py --out assets/vfx/shared [--preview build/vfx_preview/kit/textures.png]

Channel convention (read by shaders/vfx/*):
  * Noise / erosion textures: greyscale in RGB, alpha 1, tileable.
  * Flipbook sheets and sprites: R = value (lookup into the element ramp: 0 dark edge -> 1 white core),
    G = dissolve order (low dissolves first), B = R, A = coverage.
Painted look: hard cel bands with soft-ish edges, crisp silhouettes, white-hot rims, dark accents.
Deterministic (fixed seeds), so the art rebuilds identically.
"""
import argparse
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

RNG = np.random.default_rng(20261222)


# ---------------------------------------------------------------- helpers

def periodic_noise(size: int, beta: float, seed: int, stretch_x: float = 1.0) -> np.ndarray:
    """Tileable fractal noise in [0, 1] from a 1/f^beta spectrum (FFT, so it wraps perfectly).
    `stretch_x` > 1 stretches features along x (columns) while staying tileable."""
    rng = np.random.default_rng(seed)
    fy = np.fft.fftfreq(size)[:, None]
    fx = np.fft.fftfreq(size)[None, :] * stretch_x
    f = np.sqrt(fx * fx + fy * fy)
    f[0, 0] = 1.0
    spectrum = (rng.normal(size=(size, size)) + 1j * rng.normal(size=(size, size))) / f ** beta
    spectrum[0, 0] = 0.0
    field = np.real(np.fft.ifft2(spectrum))
    return normalise(field)


def normalise(a: np.ndarray) -> np.ndarray:
    lo, hi = np.percentile(a, 0.5), np.percentile(a, 99.5)
    return np.clip((a - lo) / max(hi - lo, 1e-6), 0.0, 1.0)


def voronoi_cells(size: int, count: int, seed: int) -> tuple[np.ndarray, np.ndarray]:
    """Tileable F1 and F2 distances (in tile units) for `count` random points."""
    rng = np.random.default_rng(seed)
    pts = rng.random((count, 2))
    ys, xs = np.mgrid[0:size, 0:size] / size
    f1 = np.full((size, size), 9.0)
    f2 = np.full((size, size), 9.0)
    for px, py in pts:
        dx = np.abs(xs - px)
        dy = np.abs(ys - py)
        dx = np.minimum(dx, 1.0 - dx)
        dy = np.minimum(dy, 1.0 - dy)
        d = np.sqrt(dx * dx + dy * dy)
        f2 = np.where(d < f1, f1, np.minimum(f2, d))
        f1 = np.minimum(f1, d)
    return f1, f2


def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def bands(x: np.ndarray, levels: list[float], values: list[float], soft: float = 0.03) -> np.ndarray:
    """Cel bands: maps x through hard-ish steps at `levels` to `values` (len(values) = len(levels) + 1)."""
    out = np.full_like(x, values[0])
    for level, value, prev in zip(levels, values[1:], values[:-1]):
        out = out + (value - prev) * smoothstep(level - soft, level + soft, x)
    return out


def sample_wrap(field: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """Bilinear lookup in a tileable field at fractional pixel coords (wrapping)."""
    h, w = field.shape
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = x - x0
    fy = y - y0
    x0 %= w
    y0 %= h
    x1 = (x0 + 1) % w
    y1 = (y0 + 1) % h
    top = field[y0, x0] * (1 - fx) + field[y0, x1] * fx
    bottom = field[y1, x0] * (1 - fx) + field[y1, x1] * fx
    return top * (1 - fy) + bottom * fy


def rgba(value: np.ndarray, order: np.ndarray, coverage: np.ndarray) -> Image.Image:
    v = np.clip(value, 0, 1)
    stack = np.stack([v, np.clip(order, 0, 1), v, np.clip(coverage, 0, 1)], axis=-1)
    return Image.fromarray((stack * 255.0 + 0.5).astype(np.uint8), "RGBA")


def grey(a: np.ndarray) -> Image.Image:
    g = (np.clip(a, 0, 1) * 255.0 + 0.5).astype(np.uint8)
    return Image.fromarray(np.stack([g, g, g, np.full_like(g, 255)], axis=-1), "RGBA")


def sheet(frames: list[Image.Image], grid: int = 4, cell: int = 256) -> Image.Image:
    out = Image.new("RGBA", (grid * cell, grid * cell), (0, 0, 0, 0))
    for i, frame in enumerate(frames[: grid * grid]):
        out.paste(frame.resize((cell, cell), Image.LANCZOS), ((i % grid) * cell, (i // grid) * cell))
    return out


# ---------------------------------------------------------------- tileables

def erode_cells(size: int = 512) -> Image.Image:
    """Cell holes for the eroded fireball shell: cell centres dissolve first, cell walls last."""
    f1, f2 = voronoi_cells(size, 34, 3)
    wall = normalise(f2 - f1)            # 0 on walls, high in cell centres
    detail = periodic_noise(size, 1.6, 4)
    value = 1.0 - normalise(wall * 0.8 + detail * 0.2)
    return grey(value)


def erode_wisps(size: int = 512) -> Image.Image:
    """Streaky, stretched wisps for smoke, ink and trailing tails (stretched along U)."""
    base = periodic_noise(size, 1.9, 5, stretch_x=4.0)
    ys, xs = np.mgrid[0:size, 0:size].astype(float)
    warp = periodic_noise(size, 2.2, 6)
    v = sample_wrap(base, xs + warp * 40.0, ys + warp * 25.0)
    return grey(normalise(v))


def flow(size: int, seed: int, beta: float) -> Image.Image:
    return grey(periodic_noise(size, beta, seed))


# ---------------------------------------------------------------- flipbooks (256 px cells)

def _grid(cell: int) -> tuple[np.ndarray, np.ndarray]:
    ys, xs = np.mgrid[0:cell, 0:cell].astype(float)
    return xs / (cell - 1) * 2.0 - 1.0, 1.0 - ys / (cell - 1) * 2.0   # x in [-1,1], y up in [-1,1]


def flame_licks(cell: int = 256, count: int = 16) -> list[Image.Image]:
    """A looping cluster of licking, curling flame tongues: crisp cel bands, white-hot core, dark
    inner curl lines and a bright rim (after the owner's fire references)."""
    x, y = _grid(cell)
    noise = periodic_noise(256, 1.7, 7)
    noise2 = periodic_noise(256, 2.3, 8)
    order = periodic_noise(256, 1.4, 9)
    # (centre x, height, width, phase, lean): a tall middle tongue and smaller side licks.
    tongues = [(0.0, 1.0, 0.55, 0.0, 0.0), (-0.32, 0.72, 0.34, 0.37, -0.25), (0.3, 0.78, 0.36, 0.71, 0.22),
               (-0.12, 0.55, 0.3, 0.15, -0.1), (0.16, 0.6, 0.28, 0.55, 0.12)]
    frames = []
    for i in range(count):
        t = i / count
        u = (y + 1.0) * 0.5
        nx = (x + 1.0) * 64.0
        ny = (1.0 - u) * 128.0 + t * 256.0
        warp = sample_wrap(noise, nx, ny) - 0.5
        density = np.full_like(x, -1.0)
        for cx, height, width, phase, lean in tongues:
            uu = u / height
            w = width * (1.0 - np.clip(uu, 0, 1)) ** 0.9 + 0.02
            sway = (0.16 * np.sin(uu * 4.5 + (t + phase) * math.tau) + lean * uu) * uu
            dx = np.abs(x - cx - sway - warp * 0.5 * uu) / np.maximum(w, 1e-3)
            d = (1.0 - dx) * (1.0 - np.clip(uu, 0, 1.2) * 0.6) - 0.08 * uu
            density = np.maximum(density, np.where(uu < 1.05, d, -1.0))
        detail = sample_wrap(noise2, nx * 1.5 + 40.0, ny * 1.5) - 0.5
        density = density + detail * 0.22 * u
        density = np.where(y < -0.9, density * smoothstep(-1.0, -0.9, y), density)
        coverage = smoothstep(0.0, 0.04, density)
        value = bands(density, [0.16, 0.38, 0.62], [0.4, 0.62, 0.84, 1.0], soft=0.02)
        # Dark curl lines inside the body (contours of the warp field), as in the hand-drawn refs.
        curls = np.abs(np.sin(sample_wrap(noise2, nx * 0.8, ny * 0.8 + 17.0) * 18.0))
        value = np.where((curls < 0.12) & (density > 0.2) & (density < 0.55), value - 0.22, value)
        rim = smoothstep(0.0, 0.025, density) - smoothstep(0.04, 0.08, density)
        value = np.maximum(value, rim * 0.95)
        frames.append(rgba(value, sample_wrap(order, nx, ny), coverage))
    return frames


def smoke_toon(cell: int = 256, count: int = 16) -> list[Image.Image]:
    """A billowing cel-shaded smoke puff: many lumpy blobs with a noisy edge, 3 flat light bands;
    it swells, rises and is eaten by crisp-edged holes (not dirty noise) as it fades."""
    x, y = _grid(cell)
    rng = np.random.default_rng(10)
    blobs = []
    for k in range(13):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.15, 0.5) if k else 0.0
        blobs.append((math.cos(a) * d, math.sin(a) * d * 0.9, rng.uniform(0.26, 0.4) if k else 0.5))
    order = periodic_noise(256, 1.3, 11)
    edge = periodic_noise(256, 1.9, 16)
    light = np.array([-0.55, 0.65, 0.52])
    light /= np.linalg.norm(light)
    frames = []
    for i in range(count):
        t = i / (count - 1)
        grow = 0.62 + 0.36 * (1.0 - (1.0 - t) ** 2.2)
        rise = t * 0.1
        height = np.full_like(x, -1.0)
        nx = np.zeros_like(x)
        ny = np.zeros_like(x)
        wobble = (sample_wrap(edge, (x + 1) * 128.0, (y + 1) * 128.0 + t * 40.0) - 0.5) * 0.12
        for bx, by, br in blobs:
            r = br * grow * 1.45
            cx, cy = bx * grow * 1.3, by * grow * 1.3 + rise - 0.1
            d2 = ((x - cx) ** 2 + (y - cy) ** 2) / (r * r) - wobble * 2.0
            h = np.sqrt(np.clip(1.0 - d2, 0.0, 1.0))
            take = (h > height) & (d2 < 1.0)
            nx = np.where(take, (x - cx) / r, nx)
            ny = np.where(take, (y - cy) / r, ny)
            height = np.maximum(height, np.where(d2 < 1.0, h, -1.0))
        # Shade from the merged height field (a smooth union reads as one billowing mass).
        hf = np.asarray(Image.fromarray((np.clip(height, 0, 1) * 255).astype(np.uint8)).filter(
            ImageFilter.GaussianBlur(cell / 40))).astype(float) / 255.0
        gy, gx = np.gradient(hf)
        field_n = np.stack([-gx * cell / 2.5, gy * cell / 2.5, np.ones_like(hf)], axis=-1)
        field_n /= np.linalg.norm(field_n, axis=-1, keepdims=True)
        blob_n = np.stack([nx, ny, np.clip(height, 0.0, 1.0)], axis=-1)
        n = field_n * 0.55 + blob_n * 0.45
        n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)
        lit = np.clip(n[..., 0] * light[0] + n[..., 1] * light[1] + n[..., 2] * light[2], 0.0, 1.0)
        value = bands(lit, [0.45, 0.78], [0.22, 0.5, 0.82], soft=0.015)
        holes = sample_wrap(order, (x + 1) * 96.0, (y + 1) * 96.0 + t * 30.0)
        eat = smoothstep(0.5, 1.0, t) * 1.02
        eaten = smoothstep(eat - 0.02, eat + 0.02, holes) if eat > 0.0 else np.ones_like(holes)
        coverage = smoothstep(0.0, 0.05, height) * eaten
        frames.append(rgba(value, holes, coverage))
    return frames


def ink_splat(cell: int = 256, count: int = 16) -> list[Image.Image]:
    """An ink splash: a blot that bursts out with droplets and tendrils, glossy rim, then drips."""
    x, y = _grid(cell)
    r = np.sqrt(x * x + y * y)
    a = np.arctan2(y, x)
    noise = periodic_noise(256, 1.8, 12)
    order = periodic_noise(256, 1.5, 13)
    rng = np.random.default_rng(14)
    spikes = rng.uniform(0.0, math.tau, 9)
    drops = [(rng.uniform(0, math.tau), rng.uniform(0.55, 0.9), rng.uniform(0.04, 0.09)) for _ in range(12)]
    frames = []
    for i in range(count):
        t = i / (count - 1)
        burst = 1.0 - (1.0 - min(t * 2.5, 1.0)) ** 3
        edge_noise = sample_wrap(noise, (a / math.tau + 0.5) * 256.0, r * 40.0)
        radius = (0.32 + 0.16 * edge_noise) * burst
        for s in spikes:
            da = np.angle(np.exp(1j * (a - s)))
            radius = radius + 0.5 * burst * np.exp(-(da / 0.09) ** 2) * (1.0 - r * 0.4)
        blot = radius - r
        for da_, dist, size in drops:
            dx = x - np.cos(da_) * dist * burst
            dy = y - np.sin(da_) * dist * burst - t * t * 0.3
            blot = np.maximum(blot, size * burst - np.sqrt(dx * dx + dy * dy))
        coverage = smoothstep(0.0, 0.02, blot) * (1.0 - smoothstep(0.7, 1.0, t))
        gloss = smoothstep(0.0, 0.02, blot) - smoothstep(0.03, 0.07, blot)
        value = 0.12 + 0.75 * gloss
        frames.append(rgba(value, sample_wrap(order, (x + 1) * 128, (y + 1) * 128), coverage))
    return frames


def shard_star(cell: int = 256, count: int = 16) -> list[Image.Image]:
    """The hit flash: sharp white shards radiating with one long spike; pops by frame 2, scatters,
    gone by frame 12 (20 fps). Drawn as polygons at 4x and downsampled for crisp edges."""
    rng = np.random.default_rng(15)
    shards = []
    for k in range(9):
        angle = math.tau * k / 9 + rng.uniform(-0.25, 0.25)
        shards.append((angle, rng.uniform(0.4, 0.72), rng.uniform(0.12, 0.22)))
    for k in range(10):
        shards.append((rng.uniform(0, math.tau), rng.uniform(0.3, 0.6), rng.uniform(0.03, 0.06)))
    shards.append((math.radians(78), 1.0, 0.16))
    big = cell * 4
    frames = []
    for i in range(count):
        if i >= 12:
            frames.append(Image.new("RGBA", (cell, cell), (0, 0, 0, 0)))
            continue
        pop = min((i + 1) / 2.0, 1.0)
        spread = max(0.0, (i - 2) / 9.0)
        fade = 1.0 - max(0.0, (i - 6) / 6.0)
        img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
        draw = ImageDraw.Draw(img)
        cx = cy = big / 2
        scale = big * 0.48
        for angle, length, width in shards:
            inner = (0.05 + spread * 0.45) * scale
            outer = (0.1 + length * pop * (1.0 + spread * 0.25)) * scale
            w = width * scale * (1.0 - spread * 0.7)
            dx, dy = math.cos(angle), -math.sin(angle)
            px, py = -dy, dx
            pts = [(cx + dx * inner + px * w * 0.5, cy + dy * inner + py * w * 0.5),
                   (cx + dx * outer, cy + dy * outer),
                   (cx + dx * inner - px * w * 0.5, cy + dy * inner - py * w * 0.5)]
            draw.polygon(pts, fill=(255, 255, 255, int(255 * fade)))
        if i < 3:
            core = (0.18 - 0.05 * i) * scale
            draw.ellipse((cx - core, cy - core, cx + core, cy + core), fill=(255, 255, 255, 255))
        small = img.resize((cell, cell), Image.LANCZOS)
        arr = np.asarray(small).astype(float) / 255.0
        cov = arr[..., 3]
        value = np.where(cov > 0, 1.0, 0.0)
        frames.append(rgba(value, np.full_like(cov, 0.5), cov))
    return frames


# ---------------------------------------------------------------- sprites

def streak(w: int = 64, h: int = 256) -> Image.Image:
    """A thin tapered streak along +V (velocity-aligned sparks and embers)."""
    ys, xs = np.mgrid[0:h, 0:w].astype(float)
    u = ys / (h - 1)
    x = np.abs(xs / (w - 1) * 2.0 - 1.0)
    width = 0.08 + 0.5 * np.sin(u * math.pi) ** 1.5 * (1.0 - u * 0.6)
    cov = smoothstep(width, width * 0.4, x) * smoothstep(0.0, 0.08, u) * smoothstep(1.0, 0.75, u)
    value = 0.6 + 0.4 * smoothstep(width * 0.6, 0.0, x)
    return rgba(value, np.full_like(u, 0.5), cov)


def ember(size: int = 64) -> Image.Image:
    ys, xs = np.mgrid[0:size, 0:size].astype(float)
    x = xs / (size - 1) * 2 - 1
    y = ys / (size - 1) * 2 - 1
    d = np.sqrt((x / 0.45) ** 2 + (y / 0.9) ** 2)
    cov = smoothstep(1.0, 0.7, d)
    value = 0.7 + 0.3 * smoothstep(0.6, 0.0, d)
    return rgba(value, np.full_like(d, 0.5), cov)


def soft_dot(size: int = 64) -> Image.Image:
    ys, xs = np.mgrid[0:size, 0:size].astype(float)
    d = np.sqrt((xs / (size - 1) * 2 - 1) ** 2 + (ys / (size - 1) * 2 - 1) ** 2)
    cov = np.clip(1.0 - d, 0, 1) ** 2
    return rgba(np.ones_like(d), np.full_like(d, 0.5), cov)


# ---------------------------------------------------------------- ramps

RAMPS: dict[str, list[tuple[float, str]]] = {
    # Fire reads "hot", not "red": white-hot -> pale yellow -> amber -> orange, dark only at the very edge.
    "fire": [(0.0, "#3A1206"), (0.3, "#E8601A"), (0.6, "#FFA62B"), (0.85, "#FFE08A"), (1.0, "#FFFBEA")],
    "fire_tail": [(0.0, "#2A0804"), (0.45, "#B3200C"), (0.8, "#FF8A1E"), (1.0, "#FFE7B0")],
    "fire_charged": [(0.0, "#0B2A5C"), (0.5, "#3FA9FF"), (0.85, "#BDE6FF"), (1.0, "#F2FBFF")],
    "water": [(0.0, "#06213F"), (0.4, "#1C6FD1"), (0.75, "#5FC4FF"), (1.0, "#F0FCFF")],
    "earth": [(0.0, "#22160C"), (0.4, "#6B4A2B"), (0.75, "#C08A4E"), (1.0, "#FFE9C2")],
    "air": [(0.0, "#3E5A66"), (0.45, "#9FD3E6"), (0.8, "#DDF4FB"), (1.0, "#FFFFFF")],
    "lightning": [(0.0, "#140C3A"), (0.4, "#5A3CFF"), (0.75, "#A9B8FF"), (1.0, "#F7F9FF")],
    "shadow": [(0.0, "#07020C"), (0.45, "#3A0F5C"), (0.8, "#9C4DFF"), (1.0, "#F1E2FF")],
    "steel": [(0.0, "#1B1E24"), (0.45, "#8A95A8"), (0.8, "#FFD9A0"), (1.0, "#FFFDF5")],
}


def write_ramp(path: str, stops: list[tuple[float, str]]) -> None:
    offsets = ", ".join(f"{o:.3f}" for o, _ in stops)
    colors = []
    for _, hexcode in stops:
        r, g, b = (int(hexcode[i:i + 2], 16) / 255.0 for i in (1, 3, 5))
        colors.append(f"{r:.4f}, {g:.4f}, {b:.4f}, 1")
    text = (
        '[gd_resource type="GradientTexture1D" load_steps=2 format=3]\n\n'
        '[sub_resource type="Gradient" id="Gradient_1"]\n'
        f"offsets = PackedFloat32Array({offsets})\n"
        f"colors = PackedColorArray({', '.join(colors)})\n\n"
        "[resource]\n"
        'gradient = SubResource("Gradient_1")\n'
        "width = 256\n"
    )
    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)


# ---------------------------------------------------------------- main

def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="assets/vfx/shared")
    parser.add_argument("--preview", default="")
    args = parser.parse_args()
    tex = os.path.join(args.out, "tex")
    ramps = os.path.join(args.out, "ramps")
    os.makedirs(tex, exist_ok=True)
    os.makedirs(ramps, exist_ok=True)
    images = {
        "erode_cells": erode_cells(),
        "erode_wisps": erode_wisps(),
        "noise_flow_a": flow(512, 21, 1.7),
        "noise_flow_b": flow(512, 22, 2.2),
        "flame_licks": sheet(flame_licks()),
        "smoke_toon": sheet(smoke_toon()),
        "ink_splat": sheet(ink_splat()),
        "shard_star": sheet(shard_star()),
        "streak": streak(),
        "ember": ember(),
        "soft_dot": soft_dot(),
    }
    for name, image in images.items():
        image.save(os.path.join(tex, name + ".png"))
    for name, stops in RAMPS.items():
        write_ramp(os.path.join(ramps, name + ".tres"), stops)
    if args.preview:
        _preview(images, args.preview)
    print("VFX textures:", sorted(images), "ramps:", sorted(RAMPS))


def _preview(images: dict, path: str) -> None:
    """Contact sheet: each texture shown with the fire ramp applied over dark grey."""
    stops = RAMPS["fire"]
    lut = np.zeros((256, 3))
    for i in range(256):
        t = i / 255.0
        for (o0, c0), (o1, c1) in zip(stops, stops[1:]):
            if o0 <= t <= o1:
                k = (t - o0) / max(o1 - o0, 1e-6)
                a = np.array([int(c0[j:j + 2], 16) for j in (1, 3, 5)])
                b = np.array([int(c1[j:j + 2], 16) for j in (1, 3, 5)])
                lut[i] = a + (b - a) * k
    tiles = []
    for name, image in images.items():
        im = image.convert("RGBA").resize((384, 384), Image.LANCZOS)
        arr = np.asarray(im).astype(float)
        col = lut[arr[..., 0].astype(int)]
        alpha = arr[..., 3:4] / 255.0
        bg = np.full_like(col, 40.0)
        out = (col * alpha + bg * (1 - alpha)).astype(np.uint8)
        tiles.append(Image.fromarray(out, "RGB"))
    cols = 4
    rows = math.ceil(len(tiles) / cols)
    board = Image.new("RGB", (cols * 392, rows * 392), (20, 20, 20))
    for i, tile in enumerate(tiles):
        board.paste(tile, ((i % cols) * 392 + 4, (i // cols) * 392 + 4))
    os.makedirs(os.path.dirname(path), exist_ok=True)
    board.save(path)


if __name__ == "__main__":
    main()
