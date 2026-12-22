"""Fire v3 textures, painted by script. Run with the system Python (numpy, Pillow):
python tools/blender/fire_v3/make_textures.py   [cloth leather strap hair skin]   -> tools/blender/source/textures/fire_v3/*.png
Cloth, leather and hair are pale and tile, so the material colour (and the player's palettes) tints them."""
import os, sys
import numpy as np
from PIL import Image, ImageFilter
HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, "..", "..", "..")
OUT = os.path.join(HERE, "..", "source", "textures", "fire_v3"); os.makedirs(OUT, exist_ok=True)
BASE = os.path.join(ROOT, "assets/characters/Universal Base Characters[Standard]/Base Characters/Textures")
rng = np.random.default_rng(5)

def tile_noise(n, cells_x, cells_y, octaves=4):
    """Smooth noise 0..1 that repeats at the edges."""
    out = np.zeros((n, n)); amp = 1.0; total = 0.0
    for o in range(octaves):
        cx, cy = cells_x * 2 ** o, cells_y * 2 ** o
        if cx > n or cy > n: break
        g = rng.random((cy, cx)); y = np.arange(n) / n * cy; x = np.arange(n) / n * cx
        yi, xi = y.astype(int), x.astype(int); fy, fx = y - yi, x - xi; fy = (fy * fy * (3 - 2 * fy))[:, None]; fx = (fx * fx * (3 - 2 * fx))[None, :]
        a, b = g[yi % cy][:, xi % cx], g[yi % cy][:, (xi + 1) % cx]; c, d = g[(yi + 1) % cy][:, xi % cx], g[(yi + 1) % cy][:, (xi + 1) % cx]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy); total += amp; amp *= 0.5
    return out / total

def save(name, a, mode="L"):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), mode).save(os.path.join(OUT, name + ".png"), optimize=True)

def save_normal(name, h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); save(name, n * 0.5 + 0.5, "RGB")

N = 1024; yy, xx = np.mgrid[0:N, 0:N] / N

def cloth():                                                       # 10 cm of heavy ribbed weave
    ribs = 36; wob = (tile_noise(N, 6, 3) - 0.5) * 0.35
    rib = 0.5 + 0.5 * np.cos((xx * ribs + wob) * 2 * np.pi)
    knit = 0.5 + 0.5 * np.cos((yy * 64 + np.floor(xx * ribs + wob + 0.5) * 0.5) * 2 * np.pi)
    h = rib ** 0.7 * (0.72 + 0.28 * knit); fuzz = tile_noise(N, 128, 128, 3); worn = tile_noise(N, 5, 5, 5)
    save("cloth", 0.50 + 0.34 * h + 0.16 * (fuzz - 0.5) + 0.22 * (worn - 0.45) * rib); save_normal("cloth_n", h + 0.25 * fuzz, 2.2)

def leather_height():
    a = tile_noise(N, 9, 9, 6); crack = 1 - np.abs(tile_noise(N, 14, 20, 4) - 0.5) * 2; crack = np.clip((crack - 0.90) / 0.10, 0, 1)
    pores = tile_noise(N, 160, 160, 2); return a, crack, pores

def leather():
    a, crack, pores = leather_height()
    save("leather", 0.80 + 0.34 * (a - 0.5) - 0.06 * crack + 0.10 * (pores - 0.5)); save_normal("leather_n", 0.7 * a - 0.10 * crack + 0.05 * pores, 3.0)

def strap():                                                       # v runs across the strap: rolled edges and two rows of stitching
    a, crack, pores = leather_height(); v = yy; edge = np.minimum(v, 1 - v)
    groove = np.exp(-((edge - 0.115) / 0.012) ** 2); dash = np.clip(1.6 * np.cos(xx * 26 * 2 * np.pi) + 0.7, 0, 1); stitch = np.exp(-((edge - 0.115) / 0.007) ** 2) * dash
    roll = np.clip(edge / 0.05, 0, 1); wrinkle = tile_noise(N, 22, 3, 3)
    col = (0.78 + 0.34 * (a - 0.5) - 0.06 * crack + 0.08 * (pores - 0.5) + 0.26 * (wrinkle - 0.5)) * (0.55 + 0.45 * roll) - 0.42 * groove + 0.62 * stitch
    save("strap", col); save_normal("strap_n", 0.6 * a - 0.3 * crack + 0.9 * wrinkle + 1.2 * roll ** 0.5 - 1.0 * groove + 1.3 * stitch, 3.0)

def hair():                                                        # strands along v, darker at the root, paler towards the tip
    n = 512; r = rng.random(n); fine = r; mid = np.interp(np.arange(n), np.arange(0, n + 8, 8), np.append(rng.random(64), 0)[: len(np.arange(0, n + 8, 8))]); wide = np.interp(np.arange(n), np.arange(0, n + 32, 32), np.append(rng.random(16), 0)[: 17])
    s = 0.30 * fine + 0.40 * mid + 0.30 * wide; s = (s - s.min()) / (s.max() - s.min())
    v = (np.arange(n) / n)[:, None]                                # image row 0 = tip (v = 1)
    along = 1 - v; tone = 0.42 + 0.58 * np.clip(along * 1.35, 0, 1) ** 0.8
    gap = np.clip((s - 0.20) / 0.16, 0, 1)[None, :]; sheen = np.exp(-((along - 0.45) / 0.16) ** 2) * 0.22
    c = tone * (0.62 + 0.38 * s[None, :]) * (0.42 + 0.58 * gap) + sheen * s[None, :] ** 2
    save("hair", c); 

def skin():
    """The base body's painted skin, relit: its shapes kept, its ruddy tan, stubble and red nose swapped for fair, even skin."""
    im = Image.open(os.path.join(BASE, "T_Superhero_Male_Ligh.png")).convert("RGB"); t = np.asarray(im).astype(float) / 255
    sat = t.max(-1) - t.min(-1); mean = np.array([0.69, 0.50, 0.35]); mask = sat < 0.10; t[mask] = mean
    im = Image.fromarray((t * 255).astype(np.uint8)); low = np.asarray(im.filter(ImageFilter.GaussianBlur(46))).astype(float) / 255
    lum = lambda a: (a * [0.30, 0.55, 0.15]).sum(-1, keepdims=True)
    ratio = lum(t) / np.maximum(lum(low), 0.05); chroma = (t / np.maximum(lum(t), 0.05)) / np.maximum(low / np.maximum(lum(low), 0.05), 0.05)
    n = t.shape[0]; Yp, Xp = np.mgrid[0:n, 0:n].astype(float)
    def spot(cx, cy, rx, ry): return np.clip(1 - ((Xp - cx) / rx) ** 2 - ((Yp - cy) / ry) ** 2, 0, 1)[..., None] ** 0.8
    fair = np.array([0.875, 0.665, 0.560])
    # muscle and fold relief from the base's normal map, painted in: the toon shader has no normal maps
    nm = np.asarray(Image.open(os.path.join(BASE, "T_Superhero_Male_Normal.png")).convert("RGB").resize((n, n), 3)).astype(float) / 255 * 2 - 1
    def relief(r):
        f = np.exp(-2 * (np.pi * r) ** 2 * (np.fft.fftfreq(n)[:, None] ** 2 + np.fft.rfftfreq(n)[None, :] ** 2))
        blur = lambda a: np.fft.irfft2(np.fft.rfft2(a) * f, s=(n, n))
        curve = np.gradient(blur(nm[..., 0]), axis=1) - np.gradient(blur(nm[..., 1]), axis=0); return np.clip(curve / (curve.std() * 3 + 1e-6), -1, 1)
    bend = (0.6 * relief(4) + 0.6 * relief(14))[..., None]
    face = np.clip(1.6 - np.sqrt(((Xp - 382) / 330) ** 2 + ((Yp - 400) / 330) ** 2), 0, 1)[..., None]
    c = fair * ratio ** (1.7 - 0.95 * face) * (1 + (chroma - 1) * 0.35) * (1 + bend * (0.17 - 0.11 * face) * np.array([0.75, 1.0, 1.05]))
    smudge = spot(382, 292, 120, 60); c = c * (1 - smudge) + fair * 0.97 * smudge                      # frown lines sit under the new brows
    blush = 0.55 * (spot(190, 450, 150, 100) + spot(575, 450, 150, 100)) + 0.45 * spot(382, 470, 80, 60)
    c = c * (1 - blush * np.array([0.02, 0.10, 0.09]))
    for ex in (284, 482): c = c * (1 - spot(ex, 352, 78, 58) * np.array([0.20, 0.30, 0.30]))          # deep-set eyes
    lips = spot(381, 545, 84, 27); c = c * (1 - lips * np.array([0.07, 0.24, 0.20]))
    g = np.asarray(Image.fromarray((rng.random((n, n)) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2))).astype(float) / 255
    c = c * (1 + (g[..., None] - g.mean()) * 0.18)
    Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "skin.png"), optimize=True)
    Image.open(os.path.join(BASE, "T_Superhero_Male_Normal.png")).convert("RGB").resize((1024, 1024), 3).save(os.path.join(OUT, "skin_n.png"), optimize=True)

for f in (cloth, leather, strap, hair, skin):
    if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]: f()
print("textures in", os.path.normpath(OUT))
