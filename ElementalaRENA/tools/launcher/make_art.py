"""Composes the launcher background from the game's own fighter splash art.
Usage: python tools/launcher/make_art.py <out.jpg>"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

SPLASH = Path(__file__).resolve().parents[2] / "assets/ui/splash"
W, H = 1920, 1080

image = Image.new("RGB", (W, H), (14, 17, 24))
glow = Image.new("RGB", (W, H), (14, 17, 24))
draw = ImageDraw.Draw(glow)
# Faceted dusk shards behind the fighters, like the game's angular menus.
draw.polygon([(1080, 0), (1920, 0), (1920, 1080), (820, 1080)], fill=(44, 26, 46))
draw.polygon([(1330, 0), (1920, 0), (1920, 1080), (1010, 1080)], fill=(82, 30, 48))
draw.polygon([(1620, 0), (1920, 0), (1920, 1080), (1250, 1080)], fill=(120, 40, 48))
image.paste(glow.filter(ImageFilter.GaussianBlur(3)))


def fighter(name: str, height: int, centre: int, top: int) -> None:
    art = Image.open(SPLASH / f"{name}.png").convert("RGBA")
    art = art.crop(art.getbbox())
    art = art.resize((round(art.width * height / art.height), height), Image.LANCZOS)
    image.paste(art, (centre - art.width // 2, top), art)


fighter("shadow", 1150, 1130, 130)
fighter("water", 1150, 1700, 130)
fighter("fire", 1330, 1420, 60)
# Darken the foot of the picture so the status line and button stay readable.
shade = Image.new("L", (1, H), 0)
for y in range(H):
    shade.putpixel((0, y), max(0, min(235, int((y - 700) * 1.1))))
image.paste((14, 17, 24), (0, 0), shade.resize((W, H)))
image.save(sys.argv[1], quality=88)
