"""Builds the game icon from the owner's select artwork (Fire's face; owner pick A, 2026-12-13).

Writes icon.png (512 px, project/window icon) and icon.ico (16-256 px, Windows window icon
and the exe icon set by tools/set_exe_icon.py). Run from the project folder:
    python tools/make_game_icon.py
"""
from PIL import Image, ImageDraw

SOURCE = "references/concept_art/Character Select Panels.webp"
# Fire's face in the artwork (inside the Fire panel's slant).
FACE = (612, 195, 792, 375)
SIZE = 512
RADIUS = 100
FIRE = (219, 41, 51)
ICO_SIZES = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]


def main() -> None:
    face = Image.open(SOURCE).convert("RGB").crop(FACE).resize((SIZE, SIZE), Image.LANCZOS)
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, SIZE - 1, SIZE - 1), RADIUS, fill=255)
    icon = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    icon.paste(face, (0, 0), mask)
    ImageDraw.Draw(icon).rounded_rectangle((7, 7, SIZE - 8, SIZE - 8), RADIUS - 5, outline=FIRE, width=18)
    icon.save("icon.png")
    icon.save("icon.ico", sizes=ICO_SIZES)
    print("wrote icon.png and icon.ico")


if __name__ == "__main__":
    main()
