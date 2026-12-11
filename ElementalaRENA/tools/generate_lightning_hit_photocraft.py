"""Draws the lightning hit flipbook with PhotoCraft (photocraft-cli serve): anime cel impact.

Four white 1024x1024 layers (4x4 cells of 256 px, 16 frames, left-to-right, top-to-bottom),
tinted in game by Vfx.ELEMENT_TINTS[&"lightning"] and stacked back to front:

  glow  soft halo behind everything (blurred wide strokes)
  rim   the dark outline shapes: widest bolts, impact star, shock ring, spark shards
  mid   the same shapes one step thinner
  core  the white-hot centre lines

Timeline (played once over ~0.55 s):
  F0      pinpoint flash
  F1-F3   impact star snaps open, bolts fork out, shock ring expands
  F4-F7   bolts re-strike (new shape every 2 frames), star collapses
  F8-F11  bolts break into detached outer segments, shards fly
  F12-F15 shards slow, shrink and fade to nothing

Nothing is drawn within MARGIN px of a cell edge (checked after export).

Usage: python tools/generate_lightning_hit_photocraft.py [out_dir]
  out_dir defaults to assets/vfx/lightning. Needs PhotoCraft 0.24+ (photocraft-cli.exe).
"""
from __future__ import annotations

import json
import math
import os
import random
import subprocess
import sys
from pathlib import Path

PHOTOCRAFT_CLI = Path(os.environ.get(
    "PHOTOCRAFT_CLI", r"C:\Users\celci\AppData\Local\Programs\ArtCraft\PhotoCraft\photocraft-cli.exe"))
SIZE = 1024
CELL = 256
GRID = 4
FRAMES = GRID * GRID
MARGIN = 4
SAFE_RADIUS = 104.0          # geometry stays inside this radius of the cell centre
GLOW_BLUR = 7.0
SEED = 7031
LAYERS = ["glow", "rim", "mid", "core"]
# Stroke width per layer for bolts / rings; shapes scale per layer (rim biggest).
BOLT_WIDTH = {"glow": 26.0, "rim": 13.0, "mid": 7.5, "core": 3.0}
SHAPE_SCALE = {"glow": 1.08, "rim": 1.0, "mid": 0.8, "core": 0.52}


class PhotoCraft:
    """Minimal JSON-lines client for `photocraft-cli serve` over stdio."""

    def __init__(self, write_root: Path) -> None:
        self._proc = subprocess.Popen(
            [str(PHOTOCRAFT_CLI), "serve", "--automation-write-root", str(write_root)],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, encoding="utf-8")
        self._next_id = 0

    def call(self, method: str, params: dict) -> dict:
        self._next_id += 1
        self._proc.stdin.write(json.dumps({"id": self._next_id, "method": method, "params": params}) + "\n")
        self._proc.stdin.flush()
        reply = json.loads(self._proc.stdout.readline())
        if not reply.get("ok"):
            raise RuntimeError(f"{method} {params.get('command', '')} failed: {reply.get('error')}")
        return reply["result"]

    def run(self, command: str, **params) -> dict:
        return self.call("engine.execute", {"command": command, "params": params})

    def close(self) -> None:
        self._proc.stdin.close()
        self._proc.wait(timeout=30)


# ---------------------------------------------------------------- geometry (cell-local, centre = 0,0)

def clamp_radius(x: float, y: float, limit: float = SAFE_RADIUS) -> tuple[float, float]:
    r = math.hypot(x, y)
    if r <= limit:
        return x, y
    return x * limit / r, y * limit / r


def jagged(start: tuple[float, float], end: tuple[float, float], rnd: random.Random,
           depth: int = 3, roughness: float = 0.42) -> list[tuple[float, float]]:
    """Midpoint-displacement bolt from start to end (sharp zig-zag, never mirrored)."""
    points = [start, end]
    for level in range(depth):
        refined = [points[0]]
        for a, b in zip(points, points[1:]):
            dx, dy = b[0] - a[0], b[1] - a[1]
            length = math.hypot(dx, dy)
            nx, ny = -dy / (length or 1.0), dx / (length or 1.0)
            offset = rnd.uniform(-1.0, 1.0) * length * roughness
            refined.append(((a[0] + b[0]) / 2 + nx * offset, (a[1] + b[1]) / 2 + ny * offset))
            refined.append(b)
        points = refined
    return [clamp_radius(x, y) for x, y in points]


def bolts_for(frame: int) -> list[dict]:
    """Bolt set for a frame: re-struck every 2 frames, growing then breaking apart."""
    strike = frame // 2
    rnd = random.Random(SEED * 31 + strike)
    count = 5 if frame < 6 else 4
    reach = {0: 0.0, 1: 0.62, 2: 0.9, 3: 1.0}.get(frame, 1.0)
    reach *= 1.0 if frame < 10 else max(0.0, 1.0 - (frame - 9) * 0.25)
    if reach <= 0.0 or frame >= 12:
        return []
    base_angle = rnd.uniform(0, math.tau)
    bolts = []
    for index in range(count):
        angle = base_angle + index * math.tau / count + rnd.uniform(-0.35, 0.35)
        length = SAFE_RADIUS * reach * rnd.uniform(0.72, 0.97)
        end = (math.cos(angle) * length, math.sin(angle) * length)
        path = jagged((0.0, 0.0), end, rnd)
        # From F8 the bolt detaches from the centre: keep only its outer part.
        if frame >= 8:
            cut = int(len(path) * min(0.8, 0.35 + (frame - 8) * 0.12))
            path = path[cut:]
        bolts.append({"path": path, "taper": frame < 8})
        # One fork per bolt, branching off two-thirds out.
        if frame < 10 and len(path) > 6:
            pivot = path[len(path) * 2 // 3]
            fork_angle = angle + rnd.choice([-1, 1]) * rnd.uniform(0.45, 0.8)
            fork_len = length * rnd.uniform(0.28, 0.4)
            fork_end = clamp_radius(pivot[0] + math.cos(fork_angle) * fork_len, pivot[1] + math.sin(fork_angle) * fork_len)
            bolts.append({"path": jagged(pivot, fork_end, rnd, depth=2), "taper": True, "fork": True})
    return bolts


STAR_RADIUS = {0: 22.0, 1: 84.0, 2: 100.0, 3: 88.0, 4: 66.0, 5: 44.0, 6: 24.0}


def impact_star(frame: int, scale: float) -> list[tuple[float, float]] | None:
    """Anime hit-spark: an uneven many-pointed star that snaps open and collapses."""
    outer = STAR_RADIUS.get(frame)
    if outer is None:
        return None
    rnd = random.Random(SEED + frame // 2 * 97)
    spikes = 9
    turn = rnd.uniform(0, math.tau)
    points = []
    for index in range(spikes * 2):
        angle = turn + index * math.pi / spikes
        if index % 2 == 0:
            radius = outer * scale * rnd.uniform(0.55, 1.0)
        else:
            radius = outer * scale * rnd.uniform(0.26, 0.34)
        points.append(clamp_radius(math.cos(angle) * radius, math.sin(angle) * radius))
    return points


def shock_ring(frame: int) -> tuple[float, float] | None:
    """(radius, width) of the expanding ring on F1-F5."""
    table = {1: (46.0, 10.0), 2: (70.0, 8.0), 3: (86.0, 5.5), 4: (96.0, 3.5), 5: (100.0, 2.0)}
    return table.get(frame)


def shards(frame: int) -> list[tuple[list[tuple[float, float]], float]]:
    """Spark shards (thin diamonds along their flight line) from F3 on; return (polygon, alpha)."""
    if frame < 3:
        return []
    rnd = random.Random(SEED * 7)
    t = (frame - 3) / 12.0                       # 0..1 over F3..F15
    travel = 1.0 - (1.0 - t) ** 2.4              # fast out, then slows
    alpha = 1.0 if frame < 12 else max(0.0, 1.0 - (frame - 11) / 4.0)
    result = []
    for _ in range(10):
        angle = rnd.uniform(0, math.tau)
        start = rnd.uniform(24, 40)
        distance = start + (rnd.uniform(70, 86) - start) * travel
        length = rnd.uniform(24, 36) * (1.0 - t * 0.7)
        width = rnd.uniform(4.5, 7.0) * (1.0 - t * 0.55)
        ux, uy = math.cos(angle), math.sin(angle)
        cx, cy = ux * distance, uy * distance
        tip = clamp_radius(cx + ux * length * 0.6, cy + uy * length * 0.6)
        tail = (cx - ux * length * 0.4, cy - uy * length * 0.4)
        side_a = (cx - uy * width, cy + ux * width)
        side_b = (cx + uy * width, cy - ux * width)
        result.append(([tip, side_a, tail, side_b], alpha))
    return result


def frame_alpha(frame: int) -> float:
    return 1.0 if frame < 13 else max(0.0, 1.0 - (frame - 12) / 4.0)


# ---------------------------------------------------------------- drawing

def cell_origin(frame: int) -> tuple[float, float]:
    return (frame % GRID) * CELL + CELL / 2, (frame // GRID) * CELL + CELL / 2


def to_canvas(points, origin, scale: float = 1.0):
    return [[round(origin[0] + x * scale, 2), round(origin[1] + y * scale, 2)] for x, y in points]


def draw_layer(pc: PhotoCraft, layer: str) -> None:
    soft = layer == "glow"
    hardness = 0.0 if soft else 1.0
    scale = SHAPE_SCALE[layer]
    for frame in range(FRAMES):
        origin = cell_origin(frame)
        fade = frame_alpha(frame)
        if fade <= 0.0:
            continue
        # Pinpoint flash on F0, bright centre dot while the star is open.
        if frame <= 5:
            dot = {0: 30.0, 1: 34.0, 2: 30.0, 3: 22.0, 4: 14.0, 5: 8.0}[frame] * scale
            pc.run("paint.stroke", points=[[origin[0], origin[1]]], size=max(dot * 2, 1.0),
                   hardness=hardness, opacity=fade, color="#ffffff")
        star = impact_star(frame, scale)
        if star is not None and (layer != "core" or frame <= 4):
            pc.run("paint.stroke", points=to_canvas(star, origin), fill=True,
                   hardness=hardness, opacity=fade * (0.75 if soft else 1.0), color="#ffffff")
            if layer in ("rim", "glow"):
                # Cel outline: trace the star so the rim shows as a solid band around the fill.
                outline = star + star[:1]
                pc.run("paint.stroke", points=to_canvas(outline, origin), size=7.0 if layer == "rim" else 16.0,
                       hardness=hardness, opacity=fade, color="#ffffff", spacing=0.05)
        ring = shock_ring(frame)
        if ring is not None and layer in ("glow", "rim", "mid"):
            radius, width = ring
            width *= {"glow": 2.2, "rim": 1.0, "mid": 0.5}[layer]
            circle = [(math.cos(a / 48 * math.tau) * radius, math.sin(a / 48 * math.tau) * radius) for a in range(49)]
            pc.run("paint.stroke", points=to_canvas(circle, origin), size=width, hardness=hardness,
                   opacity=fade * (0.6 if soft else 0.9), color="#ffffff", spacing=0.05)
        for bolt in bolts_for(frame):
            width = BOLT_WIDTH[layer] * (0.62 if bolt.get("fork") else 1.0)
            if frame >= 8:
                width *= max(0.35, 1.0 - (frame - 7) * 0.14)
            path = bolt["path"]
            n = len(path)
            points = []
            for i, (x, y) in enumerate(path):
                pressure = 1.0 - 0.75 * (i / max(n - 1, 1)) if bolt["taper"] else 0.8
                points.append([round(origin[0] + x, 2), round(origin[1] + y, 2), round(pressure, 3)])
            pc.run("paint.stroke", points=points, size=width, hardness=hardness,
                   opacity=fade, color="#ffffff", spacing=0.05)
        for polygon, alpha in shards(frame):
            grown = polygon if layer != "glow" else [(x * 1.0, y * 1.0) for x, y in polygon]
            if layer == "core":
                cx = sum(p[0] for p in polygon) / 4
                cy = sum(p[1] for p in polygon) / 4
                grown = [(cx + (x - cx) * 0.55, cy + (y - cy) * 0.55) for x, y in polygon]
            elif layer == "mid":
                cx = sum(p[0] for p in polygon) / 4
                cy = sum(p[1] for p in polygon) / 4
                grown = [(cx + (x - cx) * 0.8, cy + (y - cy) * 0.8) for x, y in polygon]
            pc.run("paint.stroke", points=to_canvas(grown, origin), fill=True, hardness=hardness,
                   opacity=alpha * fade if frame >= 12 else alpha, color="#ffffff")
    if soft:
        pc.run("filter.blur.gaussianBlur", radius=GLOW_BLUR)


def clear_cell_borders(pc: PhotoCraft) -> None:
    """Hard guarantee for the margin rule: erase every pixel within MARGIN of a cell edge."""
    first = True
    for line in range(GRID + 1):
        p = line * CELL - MARGIN
        for x, y, w, h in ((max(p, 0), 0, MARGIN * 2, SIZE), (0, max(p, 0), SIZE, MARGIN * 2)):
            pc.run("select.rect", x=x, y=y, width=w, height=h, mode="replace" if first else "add", antiAlias=False)
            first = False
    pc.run("edit.clear")
    pc.run("select.deselect")


def main() -> None:
    out_dir = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent / "assets/vfx/lightning").resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    pc = PhotoCraft(out_dir)
    try:
        pc.call("doc.new", {"width": SIZE, "height": SIZE, "background": "transparent", "name": "lightning_hit"})
        ids = {}
        for layer in LAYERS:
            ids[layer] = pc.run("layer.new.layer", name=layer)["layer"]
            draw_layer(pc, layer)
            clear_cell_borders(pc)
        for layer in LAYERS:
            for other in LAYERS:
                pc.run("layer.setProps", layer=ids[other], visible=other == layer)
            target = out_dir / f"lightning_{layer}.png"
            pc.call("doc.save", {"path": str(target)})
            print("wrote", target)
    finally:
        pc.close()


if __name__ == "__main__":
    main()
