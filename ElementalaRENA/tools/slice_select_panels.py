"""Cuts the owner's six-panel character select artwork into one transparent PNG per fighter.

Source: Concept Art/Character Select Panels.webp (1672x941, owner-supplied, 2026-12-13).
Output: assets/ui/select_panels/<element id>.png, each cropped to its panel's bounding box from
x = PANEL_X0 (see ElementSelectScreen.PANEL_DIVIDERS, which must match DIVIDERS here).

Run from the project folder: python tools/slice_select_panels.py
then: $GV --headless --path . --import
"""
from pathlib import Path

from PIL import Image, ImageDraw

SOURCE = Path("Concept Art/Character Select Panels.webp")
OUT = Path("assets/ui/select_panels")
# Left-to-right panels in the artwork.
ORDER = ["air", "earth", "fire", "lightning", "shadow", "water"]
# Slanted panel borders: x at y = 20 and x at y = 920 (measured on the dark divider lines).
DIVIDERS = [(383, 173), (641, 442), (909, 719), (1192, 1007), (1480, 1300)]
# Pixels trimmed from each side of a border so the dark divider line itself is dropped.
INSET = 3


def border_x(divider: tuple[int, int], y: float) -> float:
    top, bottom = divider
    return top + (bottom - top) * (y - 20) / 900


def main() -> None:
    image = Image.open(SOURCE).convert("RGBA")
    width, height = image.size
    OUT.mkdir(parents=True, exist_ok=True)
    for index, name in enumerate(ORDER):
        left = (lambda y: -10_000.0) if index == 0 else (lambda y, d=DIVIDERS[index - 1]: border_x(d, y) + INSET)
        right = (lambda y: 10_000.0) if index == len(ORDER) - 1 else (lambda y, d=DIVIDERS[index]: border_x(d, y) - INSET)
        mask = Image.new("L", image.size, 0)
        ImageDraw.Draw(mask).polygon([(left(0), 0), (right(0), 0), (right(height), height), (left(height), height)], fill=255)
        panel = Image.new("RGBA", image.size, (0, 0, 0, 0))
        panel.paste(image, (0, 0), mask)
        x0 = max(0, int(min(left(0), left(height))))
        x1 = min(width, int(max(right(0), right(height))) + 1)
        panel.crop((x0, 0, x1, height)).save(OUT / f"{name}.png", optimize=True)
        print(name, "x0", x0, "width", x1 - x0)


if __name__ == "__main__":
    main()
