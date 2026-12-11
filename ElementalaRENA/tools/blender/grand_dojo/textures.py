"""Grand Dojo painted tileables (environment-art stage 6).

Reuses the shared painter (`tools/blender/painted_textures.py`: flat Voronoi facets, upper-left lit
rim, dark gaps, restrained cracks) with the Grand Dojo theme-sheet colours, plus one new generator
here (`paper`) for the shoji/plaster panels. No baked lighting.

Outputs individual PNGs to assets/materials/textures/grand_dojo/dojo_<material>.png and a 3x3 tiling
sheet per texture to build/grand_dojo/textures/ for the seam check.

Run: blender -b --factory-startup --python tools/blender/grand_dojo/textures.py -- <project_root>
The kit (`build_dojo_kit.py`) loads these PNGs by material name (TEXTURES below) when they exist.
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import painted_textures as paint  # noqa: E402


def hexc(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


# (base, lit rim, shadow rim, gap/mortar) in sRGB, from the theme sheet in Environment Art Direction.md
LACQUER = (hexc("8E2620"), hexc("B8402F"), hexc("5E1814"), hexc("3A0E0C"))
TIMBER = (hexc("3A2418"), hexc("5A3A26"), hexc("26170F"), hexc("150C08"))
FLOOR = (hexc("6A4530"), hexc("7E5638"), hexc("553724"), hexc("2E1D12"))   # low contrast: the floor stays calm
STONE = (hexc("74757F"), hexc("8A8B96"), hexc("5E5F6A"), hexc("3A3A44"))
ROOF = (hexc("33354F"), hexc("4A4C6E"), hexc("26273B"), hexc("15161F"))
PAPER = (hexc("E6CFB8"), hexc("F2E0CC"), hexc("CDB59C"), hexc("B39C84"))
GLOW = (hexc("FFD9A0"), hexc("FFE8C2"), hexc("F0BE7A"), hexc("D9A060"))

# material name -> (file stem, metres covered by one tile, used by the kit's UV scale)
TEXTURES = {
    "Dojo_LacquerWood": ("dojo_lacquer_wood", 2.0),
    "Dojo_Timber": ("dojo_timber", 2.0),
    "Dojo_FloorPlanks": ("dojo_floor_planks", 4.0),
    "Dojo_Stone": ("dojo_stone", 4.0),
    "Dojo_RoofTile": ("dojo_roof_tile", 4.0),
    "Dojo_Paper": ("dojo_paper", 2.0),
    "Dojo_Glow": ("dojo_glow", 2.0),
}
for _e in ("Fire", "Water", "Earth", "Air", "Lightning", "Shadow", "Grand"):   # unique-UV banners (props stage)
    TEXTURES["Dojo_Banner_" + _e] = ("dojo_banner_" + _e.lower(), 1.0)
TEXTURES.update({  # props stage 2: material -> (png stem, metres per tile; 1.0 for unique-UV pieces)
    "Dojo_FloorBoards": ("dojo_floor_boards", 4.0), "Dojo_FloorInlay": ("dojo_floor_inlay", 4.0),
    "Dojo_Water": ("dojo_water", 6.0), "Dojo_Maple": ("dojo_maple", 3.0), "Dojo_Pine": ("dojo_pine", 3.0),
    "Dojo_Bark": ("dojo_bark", 2.0), "Dojo_Grass": ("dojo_grass", 4.0), "Dojo_Rock": ("dojo_rock", 6.0),
    "Dojo_Mountain": ("dojo_mountain", 60.0), "Dojo_Waterfall": ("dojo_waterfall", 12.0),
    "Dojo_Scroll_Mountain": ("dojo_scroll_mountain", 1.0), "Dojo_Scroll_Wave": ("dojo_scroll_wave", 1.0),
    "Dojo_Gravel": ("dojo_gravel", 1.5), "Dojo_Plaster": ("dojo_plaster", 2.0), "Dojo_PlasterGrey": ("dojo_plaster_grey", 2.0),
})


def paper(n, colours, rng, fibres=140):
    """Shoji paper / plaster: broad soft facets, a few long pale fibres, faint panel mottling. Seamless."""
    base, light, shadow, _ = colours
    out = paint.faces(base, n, rng, (6, 6), 0.035, 0.0)
    big, _ = paint.voronoi(n, 3, 3, rng)
    out = out * (1 + 0.025 * big)[..., None]
    ys, xs = np.mgrid[0:n, 0:n].astype(float) + 0.5
    for _ in range(fibres):  # short straight fibres, wrapped so the texture tiles
        cx, cy = rng.uniform(0, n, 2)
        ang = rng.uniform(0, np.pi)
        length = rng.uniform(n * 0.03, n * 0.09)
        dx = (xs - cx + n / 2) % n - n / 2
        dy = (ys - cy + n / 2) % n - n / 2
        along = dx * np.cos(ang) + dy * np.sin(ang)
        across = -dx * np.sin(ang) + dy * np.cos(ang)
        m = (np.abs(along) < length / 2) & (np.abs(across) < 0.9)
        tone = light if rng.random() < 0.7 else shadow
        out[m] = paint._mix(out[m], tone, np.full(m.sum(), 0.35))
    return np.clip(out, 0, 1)


BANNER = (hexc("A1281F"), hexc("C2402F"), hexc("6E1812"), hexc("3E0C09"))
EMBLEM = hexc("E8C98A")
STRETCH = 1.41   # the 1.4 x 3.95 m cloth is taller than the 1:2 texture; keeps emblems square in the world
ELEMENTS = ("Fire", "Water", "Earth", "Air", "Lightning", "Shadow")

# Original angular element emblems, polygons in a -1..1 box (y up). Shapes echo our element icons
# (flame, wave, peak, wind streaks, bolt, crescent) without copying them.
GLYPHS = {
    "Fire": [[(0.1, 1.0), (0.5, 0.35), (0.5, -0.35), (0.15, -0.85), (-0.3, -0.8), (-0.55, -0.25), (-0.4, 0.35),
              (-0.2, 0.05), (-0.12, 0.5)]],
    "Water": [[(-0.9, -0.05), (-0.45, 0.55), (0.0, 0.15), (0.45, 0.75), (0.9, 0.3), (0.9, 0.0), (0.45, 0.4),
               (0.0, -0.2), (-0.45, 0.2), (-0.9, -0.4)],
              [(-0.9, -0.65), (-0.45, -0.05), (0.0, -0.45), (0.45, 0.15), (0.9, -0.3), (0.9, -0.6), (0.45, -0.2),
               (0.0, -0.8), (-0.45, -0.4), (-0.9, -1.0)]],
    "Earth": [[(-0.95, -0.55), (-0.25, 0.85), (0.15, 0.1), (0.4, 0.45), (0.95, -0.55)],
              [(-0.95, -0.85), (0.95, -0.85), (0.95, -0.68), (-0.95, -0.68)]],
    "Air": [[(-0.9, 0.55), (0.55, 0.55), (0.85, 0.8), (0.75, 0.4), (-0.9, 0.4)],
            [(-0.6, 0.08), (0.75, 0.08), (0.95, 0.3), (0.9, -0.08), (-0.6, -0.08)],
            [(-0.9, -0.4), (0.35, -0.4), (0.6, -0.15), (0.55, -0.55), (-0.9, -0.55)]],
    "Lightning": [[(0.25, 1.0), (-0.55, 0.0), (-0.05, 0.0), (-0.35, -1.0), (0.55, 0.15), (0.05, 0.15)]],
    "Shadow": "crescent",
    "Grand": "emblem",
}


def _inside(px, py, poly):
    """Even-odd point-in-polygon for pixel grids."""
    inside = np.zeros(px.shape, bool)
    n = len(poly)
    for i in range(n):
        x0, y0 = poly[i]
        x1, y1 = poly[(i + 1) % n]
        cond = (y0 > py) != (y1 > py)
        xint = x0 + (py - y0) * (x1 - x0) / ((y1 - y0) + 1e-12)
        inside ^= cond & (px < xint)
    return inside


def banner_cloth(element, rng, w=512, h=1024):
    """Unique-UV banner (whole cloth in 0..1): crimson cloth with vertical folds as flat facets, a cream
    border, and the element emblem inside a diamond frame. Row 0 is the bottom (swallow-tail end)."""
    base, light, shadow, dark = BANNER
    facet, _ = paint.voronoi(h, 5, 9, rng)
    facet = facet[:, :w] if facet.shape[1] >= w else np.resize(facet, (h, w))
    xs = (np.arange(w) + 0.5) / w
    folds = 0.06 * np.sign(np.sin(xs * np.pi * 5))[None, :]          # 5 flat fold bands, lit / shadow
    out = np.asarray(base)[None, None, :] * (1 + 0.05 * facet + folds)[..., None]
    yy, xx = np.mgrid[0:h, 0:w].astype(float) + 0.5
    u, v = xx / w, yy / h
    border = (u < 0.05) | (u > 0.95) | (v > 0.965)
    out[border] = EMBLEM
    inner = ((u > 0.07) & (u < 0.075)) | ((u > 0.925) & (u < 0.93)) | ((v > 0.94) & (v < 0.945))
    out[inner] = dark
    # emblem: diamond frame centred in the upper half
    cx, cy, r = 0.5, 0.64, 0.36
    gx, gy = (u - cx) / r, (v - cy) * (h / w) * STRETCH / r
    dist = np.abs(gx) + np.abs(gy)
    out[(dist > 0.92) & (dist < 1.0)] = EMBLEM
    out[(dist > 0.84) & (dist < 0.88)] = EMBLEM
    g = GLYPHS[element]
    sx, sy = gx / 0.55, gy / 0.55
    if g == "emblem":  # the dojo's own emblem: nested diamonds around a six-point star of element sparks
        d = np.abs(sx) + np.abs(sy)
        mask = ((d > 0.62) & (d < 0.74)) | (d < 0.22)
        for k in range(6):
            a = k * np.pi / 3 + np.pi / 6
            mask |= np.hypot(sx - 0.42 * np.cos(a), sy - 0.42 * np.sin(a)) < 0.09
    elif g == "crescent":
        mask = (np.hypot(sx, sy) < 0.9) & ~(np.hypot(sx - 0.38, sy - 0.15) < 0.72)
        mask |= (np.hypot(sx - 0.15, sy - 0.05) < 0.14)  # the eye within the crescent
    else:
        mask = np.zeros(sx.shape, bool)
        for poly in g:
            mask |= _inside(sx, sy, poly)
    out[mask] = EMBLEM
    # small lower diamond accent above the tails
    d2 = np.abs((u - 0.5) / 0.08) + np.abs((v - 0.22) * (h / w) * STRETCH / 0.08)
    out[d2 < 1.0] = EMBLEM
    return np.clip(out, 0, 1)


def roof_tiles(n, colours, rng, rows=10, courses=5):
    """Pan-and-cover tile rows running down the slope (v), crossed by overlapping courses. Seamless."""
    out = paint.planks(n, rows, colours, rng, gap=14, rim=10, splits=0)
    _, light, _, gap = colours
    ys = np.arange(n)
    step = n // courses
    for k in range(courses):
        y0 = k * step + int(rng.integers(-3, 4))
        shadow = (ys - y0) % n < 6            # dark lip under the course above (rows run bottom-up)
        lit = ((ys - y0) % n >= 6) & ((ys - y0) % n < 11)
        out[shadow] = paint._mix(out[shadow], gap, np.full(out[shadow].shape[:2], 0.7))
        out[lit] = paint._mix(out[lit], light, np.full(out[lit].shape[:2], 0.3))
    return np.clip(out, 0, 1)


# --- props stage 2 (owner: richer floor and decoration, 2026-12-10) ---------------------
INLAY = (hexc("A8743F"), hexc("C48D52"), hexc("8A5C31"), hexc("4E3218"))
WATER = (hexc("2C5662"), hexc("4F8C94"), hexc("1D3B45"), hexc("163039"))
MAPLE = (hexc("B8323A"), hexc("DA5444"), hexc("7E1E28"), hexc("4E1018"))
PINE = (hexc("2F4A38"), hexc("4A6B4E"), hexc("1E3326"), hexc("142219"))
BARK = (hexc("4A3428"), hexc("6A4C3A"), hexc("33231A"), hexc("1E140E"))
GRASS = (hexc("4E6B34"), hexc("6E8C46"), hexc("37502A"), hexc("23361A"))
ROCK = (hexc("6A6672"), hexc("8C8896"), hexc("4C4954"), hexc("2E2C34"))
MOUNTAIN = (hexc("5E587A"), hexc("8A82A8"), hexc("423D5A"), hexc("2C2840"))
FALL = (hexc("BFE4EE"), hexc("F2FBFF"), hexc("8CC4D6"), hexc("6AA8BE"))
INK = hexc("2A2426")
PLASTER = (hexc("ECE4D6"), hexc("F7F1E6"), hexc("D6CCBC"), hexc("C2B6A4"))       # white exterior plaster
GRAVEL = (hexc("8F8A84"), hexc("A9A49D"), hexc("77726C"), hexc("5F5A55"))         # pebble beds around trees
PLASTER_GREY = (hexc("8C8A92"), hexc("A3A1AA"), hexc("74727B"), hexc("5C5A63"))  # grey base band


def floor_boards(n, count, colours, rng, joints=2):
    """Floorboards: planks with staggered butt joints (each plank cut at its own heights). Seamless."""
    out = paint.planks(n, count, colours, rng, gap=6, rim=4, splits=2)
    edges = np.linspace(0, n, count + 1).astype(int)
    for k in range(count):
        for _ in range(joints):
            y = int(rng.integers(0, n))
            rows = [(y + i) % n for i in range(-2, 3)]
            out[rows, edges[k] + 3:edges[k + 1] - 3] = colours[3]
            lip = (y + 3) % n
            out[lip, edges[k] + 3:edges[k + 1] - 3] = paint._mix(out[lip, edges[k] + 3:edges[k + 1] - 3], colours[1],
                                                                np.full(edges[k + 1] - edges[k] - 6, 0.4))
    return np.clip(out, 0, 1)


def foliage(n, colours, rng, cells=9):
    """Leaf masses as broad flat facets with small lit leaf flecks (maple, pine). Seamless."""
    val, edge = paint.voronoi(n, cells, cells, rng)
    out = np.asarray(colours[0])[None, None, :] * (1 + 0.16 * val)[..., None]
    out[val > 0.45] = paint._mix(out[val > 0.45], colours[1], np.full((val > 0.45).sum(), 0.45))
    out[edge < 1.6] = paint._mix(out[edge < 1.6], colours[3], np.full((edge < 1.6).sum(), 0.6))
    fleck, fedge = paint.voronoi(n, cells * 4, cells * 4, rng)
    lit = (fleck > 0.7) & (fedge > 2.0)
    out[lit] = paint._mix(out[lit], colours[1], np.full(lit.sum(), 0.5))
    return np.clip(out, 0, 1)


def water(n, colours, rng):
    """Pond water: deep teal facets with a few pale ripple bands. Seamless."""
    val, edge = paint.voronoi(n, 6, 6, rng)
    out = np.asarray(colours[0])[None, None, :] * (1 + 0.1 * val)[..., None]
    ripple = (edge > 3.0) & (edge < 5.0) & (val > 0.2)
    out[ripple] = paint._mix(out[ripple], colours[1], np.full(ripple.sum(), 0.55))
    return np.clip(out, 0, 1)


def waterfall(n, colours, rng):
    """Falling water: vertical pale streaks over a light cyan base. Seamless."""
    xs = np.arange(n)
    out = np.tile(np.asarray(colours[0])[None, None, :], (n, n, 1))
    for _ in range(40):
        x = int(rng.integers(0, n))
        w = int(rng.integers(2, 9))
        tone = colours[1] if rng.random() < 0.6 else colours[2]
        cols = [(x + i) % n for i in range(w)]
        out[:, cols] = paint._mix(out[:, cols], tone, np.full((n, len(cols)), 0.5))
    return np.clip(out, 0, 1)


def scroll(kind, rng, w=384, h=1024):
    """Unique-UV hanging scroll: cream paper, a brushed ink landscape, a red seal."""
    base = np.tile(np.asarray(PAPER[0])[None, None, :], (h, w, 1))
    yy, xx = np.mgrid[0:h, 0:w].astype(float) + 0.5
    u, v = xx / w, yy / h
    out = base * (1 + 0.03 * paint.voronoi(h, 3, 8, rng)[0][:, :w])[..., None]
    if kind == "Mountain":
        for layer, (peak_x, height, tone) in enumerate(((0.35, 0.78, 0.55), (0.7, 0.64, 0.7), (0.2, 0.5, 0.85))):
            ridge = height - np.abs(u - peak_x) * (1.6 + layer * 0.4) - 0.03 * np.sin(u * 40 + layer)
            mask = (v < ridge) & (v > 0.12) & (u > 0.08) & (u < 0.92)
            out[mask] = paint._mix(out[mask], INK, np.full(mask.sum(), 1.0 - tone))
        sun = np.hypot(u - 0.72, (v - 0.84) * h / w) < 0.09
        out[sun] = hexc("B8402F")
    else:  # crashing wave
        for k in range(4):
            crest = 0.25 + k * 0.12 + 0.05 * np.sin(u * 14 + k * 1.7)
            mask = (v < crest) & (v > crest - 0.045) & (u > 0.08) & (u < 0.92)
            out[mask] = paint._mix(out[mask], INK, np.full(mask.sum(), 0.75 - k * 0.12))
        moon = np.hypot(u - 0.5, (v - 0.8) * h / w) < 0.16
        out[moon] = paint._mix(out[moon], INK, np.full(moon.sum(), 0.18))
    seal = (np.abs(u - 0.82) < 0.05) & (np.abs(v - 0.16) < 0.02 * w / h * 3)
    out[seal] = hexc("A1281F")
    border = (u < 0.04) | (u > 0.96) | (v < 0.06) | (v > 0.94)
    out[border] = hexc("6E4A2E")
    return np.clip(out, 0, 1)


def make_all(seed=21):
    rng = np.random.default_rng(seed)
    return {
        "Dojo_LacquerWood": paint.planks(512, 3, LACQUER, rng, gap=4, rim=4, splits=1),
        "Dojo_Timber": paint.planks(512, 4, TIMBER, rng, gap=6, rim=5, splits=3),
        "Dojo_FloorPlanks": paint.planks(1024, 12, FLOOR, rng, gap=6, rim=4, splits=4),
        "Dojo_Stone": paint.blocks(1024, 6, (230, 400), STONE, rng, chamfer=18, rim=7, mortar=9, cracks=0.25),
        "Dojo_RoofTile": roof_tiles(1024, ROOF, rng),
        "Dojo_Paper": paper(512, PAPER, rng),
        "Dojo_Glow": paper(512, GLOW, rng, fibres=90),
        **{"Dojo_Banner_" + e: banner_cloth(e, rng) for e in ELEMENTS},
        "Dojo_Banner_Grand": banner_cloth("Grand", rng),
        "Dojo_Gravel": paint.dirt(512, GRAVEL, rng, pebbles=260),
        "Dojo_Plaster": paper(512, PLASTER, rng, fibres=30),
        "Dojo_PlasterGrey": paper(512, PLASTER_GREY, rng, fibres=30),
        "Dojo_FloorBoards": floor_boards(1024, 10, FLOOR, rng),
        "Dojo_FloorInlay": floor_boards(1024, 10, INLAY, rng, joints=1),
        "Dojo_Water": water(512, WATER, rng),
        "Dojo_Maple": foliage(512, MAPLE, rng),
        "Dojo_Pine": foliage(512, PINE, rng, cells=12),
        "Dojo_Bark": paint.planks(512, 6, BARK, rng, gap=5, rim=3, splits=4),
        "Dojo_Grass": paint.grass(512, GRASS, rng),
        "Dojo_Rock": paint.rock(1024, ROCK, rng),
        "Dojo_Mountain": paint.rock(1024, MOUNTAIN, rng),
        "Dojo_Waterfall": waterfall(512, FALL, rng),
        "Dojo_Scroll_Mountain": scroll("Mountain", rng),
        "Dojo_Scroll_Wave": scroll("Wave", rng),
    }


if __name__ == "__main__":
    import bpy

    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    root = args[0] if args else os.getcwd()
    out_dir = os.path.join(root, "assets", "materials", "textures", "grand_dojo")
    sheet_dir = os.path.join(root, "build", "grand_dojo", "textures")
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(sheet_dir, exist_ok=True)

    def save(path, arr):
        img = bpy.data.images.new(os.path.basename(path), arr.shape[1], arr.shape[0])
        img.pixels.foreach_set(np.concatenate([arr, np.ones(arr.shape[:2] + (1,))], -1).astype(np.float32).ravel())
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)

    textures = make_all()
    written = []
    for mat, arr in textures.items():
        stem = TEXTURES[mat][0]
        save(os.path.join(out_dir, stem + ".png"), arr)
        if not mat.startswith(("Dojo_Banner_", "Dojo_Scroll_")):  # unique-UV, not tiled
            save(os.path.join(sheet_dir, stem + "_3x3.png"), paint.tiled(arr, 3, 256))
        written.append(stem)
    banners = [textures["Dojo_Banner_" + e][::2, ::2] for e in ELEMENTS]
    save(os.path.join(sheet_dir, "dojo_banners_sheet.png"), np.concatenate(banners, 1))  # review only
    print("DOJO_TEXTURES " + " ".join(written))
