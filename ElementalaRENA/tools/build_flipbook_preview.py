"""Builds a timed HTML preview gallery of 4-layer flipbook effects, composited the way Godot draws them.

Godot blends the stacked, tinted layers in linear light; a browser canvas blends in sRGB, which made
faint bright overlays look darker in previews than in game. So every frame is pre-composited here in
linear light over the card's background and the page just plays the finished sheets.

Usage: python tools/build_flipbook_preview.py [--bright] <effects_dir> <out.html> "<title>" [effect ...]
  <effects_dir> holds <effect>/<prefix>_<effect>_<layer>.png and effects.json ({name: {seconds, loop,
  tints, note}}). Effects listed after the title are shown in that order (default: all).
"""
from __future__ import annotations

import base64
import io
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

LAYERS = ["glow", "rim", "mid", "core"]
DARK = (0.09, 0.1, 0.14)
SKY = (0.36, 0.42, 0.53)
## --bright: the arena's pale stone floor, where effects are usually seen in play.
BRIGHT = (0.74, 0.72, 0.76)


def srgb_to_linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(c: np.ndarray) -> np.ndarray:
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def composite(folder: Path, name: str, tints: list, background: tuple) -> Image.Image:
    files = sorted(folder.glob(f"*_{name}_glow.png"))
    prefix = files[0].name[: -len("_glow.png")]
    out = np.zeros((1024, 1024, 3))
    out[:] = srgb_to_linear(np.array(background))
    for index, layer in enumerate(LAYERS):
        rgba = np.asarray(Image.open(folder / f"{prefix}_{layer}.png").convert("RGBA")).astype(float) / 255.0
        tint = tints[index]
        color = srgb_to_linear(rgba[..., :3] * np.array(tint[:3]))
        alpha = rgba[..., 3:4] * (tint[3] if len(tint) > 3 else 1.0)
        out = out * (1.0 - alpha) + color * alpha
    return Image.fromarray((linear_to_srgb(out) * 255).astype("uint8"))  # full size: 256 px per frame


def main() -> None:
    args = sys.argv[1:]
    bright = "--bright" in args
    args = [a for a in args if a != "--bright"]
    root, out_html, title = Path(args[0]), Path(args[1]), args[2]
    meta = json.loads((root / "effects.json").read_text())
    names = args[3:] or list(meta)
    cards = []
    for name in names:
        m = meta[name]
        bg = SKY if m.get("sky") else (BRIGHT if bright else DARK)  # sky effects keep their sky
        sheet = composite(root / name, name, m["tints"], bg)
        buffer = io.BytesIO()
        sheet.save(buffer, "PNG", optimize=True)
        cards.append({"name": name, "seconds": m["seconds"], "loop": m["loop"], "note": m.get("note", ""),
                      "bg": "#%02x%02x%02x" % tuple(int(v * 255) for v in bg),
                      "img": "data:image/png;base64," + base64.b64encode(buffer.getvalue()).decode()})
    html = PAGE.replace("__TITLE__", title).replace("__CARDS__", json.dumps(cards))
    out_html.write_text(html, encoding="utf-8")
    print(f"wrote {out_html} ({len(html) // 1024} KB, {len(cards)} effects)")


PAGE = r"""<!doctype html><html><head><meta charset="utf-8"><title>__TITLE__</title>
<style>
:root{--bg:#14161d;--panel:#1d2029;--ink:#e8eaf2;--dim:#9aa0b4;--acc:#8e86ff}
body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.45 system-ui,sans-serif;padding:16px}
h1{font-size:18px;margin:0 0 4px}p{color:var(--dim);margin:0 0 12px;max-width:860px}
.ctl{margin:0 0 14px}button{background:#2a2e3a;color:var(--ink);border:0;border-radius:6px;padding:6px 10px;font:inherit;cursor:pointer;margin-right:6px}
button.on{background:var(--acc);color:#111}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(276px,1fr));gap:12px}
.card{background:var(--panel);border-radius:10px;padding:10px}.card h2{font-size:13px;margin:0}
.card .u{color:var(--dim);font-size:12px;margin:2px 0 8px;min-height:2.4em}
.card .t{color:var(--dim);font-size:11px;margin-top:6px;font-variant-numeric:tabular-nums}
canvas{display:block;width:256px;max-width:100%;aspect-ratio:1;border-radius:6px}
</style></head><body><h1>__TITLE__</h1>
<p>Each effect plays at its game timing (loops loop, one-shots replay after a short gap). Frames are composited in linear light, the way Godot stacks the four tinted layers, so colours match the game.</p>
<div class="ctl"><button class="s on" data-s="1">1x (game)</button><button class="s" data-s="0.25">0.25x</button><button class="s" data-s="0.1">0.1x</button></div>
<div class="grid" id="g"></div>
<script>
const CARDS=__CARDS__;let sp=1,t0=performance.now();const items=[];
for(const c of CARDS){const d=document.createElement("div");d.className="card";
 d.innerHTML=`<h2>${c.name}</h2><div class="u">${c.note}</div><canvas width="256" height="256" style="background:${c.bg};image-rendering:auto"></canvas><div class="t">${c.seconds}s · ${c.loop?"loop":"one-shot"} · <span></span></div>`;
 document.getElementById("g").appendChild(d);const im=new Image();im.src=c.img;items.push({c,im,cv:d.querySelector("canvas"),lab:d.querySelector("span")});}
document.querySelectorAll(".s").forEach(b=>b.onclick=()=>{sp=+b.dataset.s;document.querySelectorAll(".s").forEach(x=>x.classList.toggle("on",x==b));t0=performance.now();});
function tick(now){const el=(now-t0)/1000*sp;for(const it of items){const c=it.c,g=it.cv.getContext("2d");let f;
 if(c.loop)f=Math.floor(el/c.seconds*16)%16;else{const cy=c.seconds+0.5,t=el%cy;f=t<c.seconds?Math.min(15,Math.floor(t/c.seconds*16)):-1;}
 if(f<0){g.fillStyle=c.bg;g.fillRect(0,0,256,256);it.lab.textContent="(gap)";continue;}
 g.drawImage(it.im,(f%4)*256,Math.floor(f/4)*256,256,256,0,0,256,256);it.lab.textContent=`frame ${f+1}/16`;}
 requestAnimationFrame(tick);}
requestAnimationFrame(tick);
</script></body></html>"""

if __name__ == "__main__":
    main()
