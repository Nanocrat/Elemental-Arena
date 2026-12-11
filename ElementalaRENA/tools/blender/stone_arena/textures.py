"""Stone Arena painted tileables (environment-art stage 6).

Reuses the shared painter (`tools/blender/painted_textures.py`: flat Voronoi facets, upper-left lit
rim, dark mortar, restrained cracks) with the Stone Arena theme colours (brief: Documentation/03 -
Gameplay Systems/Stone Arena.md), plus one new generator here (`strata`) for the banded mesa cliffs.
No baked lighting. The floor is kept cool and low-contrast so Earth's ochre VFX still reads on it.

Outputs individual PNGs to assets/materials/textures/stone_arena/stone_<material>.png and a 3x3 tiling
sheet per texture to build/stone_arena/textures/ for the seam check.

Run: blender -b --factory-startup --python tools/blender/stone_arena/textures.py -- <project_root>
The art script (`build_stone_art.py`) loads these PNGs by material name (TEXTURES below).
"""

import os
import sys

import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
import painted_textures as paint  # noqa: E402


def hexc(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


# (base, lit rim, shadow rim, gap/mortar) in sRGB
FLOOR = (hexc("8F8C84"), hexc("A29E95"), hexc("7C7972"), hexc("5C5A55"))        # calm, cool buff limestone
SANDSTONE = (hexc("9A7A58"), hexc("B8956C"), hexc("7C5F43"), hexc("4A3A2C"))    # retaining walls, low walls
SLATE = (hexc("4E5552"), hexc("67706C"), hexc("3B413F"), hexc("232826"))        # caps, lintels, monoliths
SEAT = (hexc("A88C6A"), hexc("C2A57F"), hexc("8A7052"), hexc("5A4836"))         # seating tiers (paler: distance)
JADE = (hexc("3F7A5A"), hexc("5C9E78"), hexc("2C5A41"), hexc("173326"))         # inlays, glyph plates
BRONZE = (hexc("8A5A30"), hexc("B0703A"), hexc("5E3C20"), hexc("2E1D10"))       # braziers
MESA = [hexc(h) for h in ("7A4A34", "8E5A3E", "6A3E2C", "9C6A48", "84543A", "5E3626")]   # strata bands
MESA_LIGHT, MESA_DARK = hexc("B07E58"), hexc("3A2218")

# material name -> (file stem, metres covered by one tile, used by the art script's UV scale)
TEXTURES = {
    "Stone_Floor": ("stone_floor", 6.0),
    "Stone_Sandstone": ("stone_sandstone", 4.0),
    "Stone_Slate": ("stone_slate", 3.0),
    "Stone_Seat": ("stone_seat", 4.0),
    "Stone_Jade": ("stone_jade", 2.0),
    "Stone_Bronze": ("stone_bronze", 2.0),
    "Stone_Mesa": ("stone_mesa", 24.0),
}


def strata(n, bands, light, dark, rng, count=9):
    """Horizontal rock strata: bands of uneven thickness, each a few flat facets of one tone, a lit lip on
    each band's top edge and a dark notch under it, sparse vertical cracks. Seamless both ways."""
    heights = rng.uniform(0.6, 1.6, count)
    edges = np.concatenate([[0], np.cumsum(heights / heights.sum() * n)]).astype(int)
    edges[-1] = n
    val, edge = paint.voronoi(n, 7, 11, rng)
    out = np.zeros((n, n, 3))
    lip_mask = np.zeros((n, n), bool)
    notch_mask = np.zeros((n, n), bool)
    for b in range(count):
        y0, y1 = edges[b], edges[b + 1]
        tone = np.asarray(bands[int(rng.integers(0, len(bands)))])
        out[y0:y1] = tone[None, None, :] * (1 + 0.07 * val[y0:y1])[..., None]
        lip_mask[max(y1 - 7, y0):y1] = True        # row 0 is the bottom: the band's top edge is y1
        notch_mask[y0:min(y0 + 4, y1)] = True
    out[lip_mask] = paint._mix(out[lip_mask], light, np.full(lip_mask.sum(), 0.4))
    out[notch_mask] = paint._mix(out[notch_mask], dark, np.full(notch_mask.sum(), 0.55))
    cracks = (edge < 1.3) & (val > 0.45)          # a few facet borders read as fissures
    out[cracks] = paint._mix(out[cracks], dark, np.full(cracks.sum(), 0.6))
    return np.clip(out, 0, 1)


def make_all(seed=31):
    rng = np.random.default_rng(seed)
    return {
        # Big flagstones, very soft facets and few cracks: the calmest surface in the map.
        "Stone_Floor": paint.blocks(1024, 4, (200, 380), FLOOR, rng, chamfer=10, rim=5, mortar=7,
                                    cells=(10, 10), facet=0.04, tile_var=0.03, cracks=0.12),
        # Ashlar courses for the retaining walls (4 m tile: six courses of ~0.67 m).
        "Stone_Sandstone": paint.blocks(1024, 6, (230, 420), SANDSTONE, rng, chamfer=16, rim=7, mortar=9,
                                        cells=(14, 14), facet=0.09, tile_var=0.07, cracks=0.4),
        "Stone_Slate": paint.rock(1024, SLATE, rng),
        "Stone_Seat": paint.blocks(1024, 4, (300, 520), SEAT, rng, chamfer=12, rim=6, mortar=8,
                                   cells=(12, 12), facet=0.06, tile_var=0.05, cracks=0.25),
        "Stone_Jade": paint.faces(JADE[0], 512, rng, (8, 8), 0.12, 0.0),
        "Stone_Bronze": paint.blocks(512, 3, (120, 260), BRONZE, rng, chamfer=6, rim=4, mortar=3,
                                     cells=(8, 8), facet=0.08, tile_var=0.04, cracks=0.0, stagger=False),
        "Stone_Mesa": strata(1024, MESA, MESA_LIGHT, MESA_DARK, rng),
    }


if __name__ == "__main__":
    import bpy

    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    root = args[0] if args else os.getcwd()
    out_dir = os.path.join(root, "assets", "materials", "textures", "stone_arena")
    sheet_dir = os.path.join(root, "build", "stone_arena", "textures")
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
    for mat, arr in textures.items():
        stem = TEXTURES[mat][0]
        save(os.path.join(out_dir, stem + ".png"), arr)
        save(os.path.join(sheet_dir, stem + "_3x3.png"), paint.tiled(arr, 3, 256))
    sheet = np.concatenate([paint.tiled(textures[m], 1, 256) for m in TEXTURES], 1)
    save(os.path.join(sheet_dir, "stone_textures_sheet.png"), sheet)
    print("STONE_TEXTURES " + " ".join(TEXTURES[m][0] for m in textures))
