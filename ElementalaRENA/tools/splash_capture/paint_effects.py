"""Paints each element's ink round its fighter: strokes of the brush in the fighter's pigment, placed on
the joints splash_capture wrote (<id>.json, <id>_ink.json).

    python tools/splash_capture/paint_effects.py <splash folder> [id ...]

Writes <id>_back.png (behind the fighter), <id>_front.png (over them) and <id>_ink_back.png (behind the main
menu's silhouette). They reach MARGIN cutout pixels past the cutout on every side and are SCALE times its size
(SplashArt.EFFECT_MARGIN)."""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, map_coordinates
from scipy.spatial import cKDTree

MARGIN = 360
SCALE = 0.6
INK = "14171a"
PAPER = "fdfefd"


def rgb(code):
    return np.array([int(code[i:i + 2], 16) for i in (0, 2, 4)], float) / 255.0


def smooth(low, high, x):
    t = np.clip((x - low) / (high - low), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


class Sheet:
    """A transparent layer. Places are in cutout pixels, lengths in metres of the fighter."""

    def __init__(self, size, points, seed):
        self.w, self.h = [int((s + MARGIN * 2) * SCALE) for s in size]
        self.p = {k: np.array(v) for k, v in points.items() if k != "metre"}
        self.m = points["metre"]
        self.colour = np.zeros((self.h, self.w, 3))
        self.alpha = np.zeros((self.h, self.w))
        self.random = np.random.default_rng(seed)
        self.grain = self.random.random((512, 512))

    def at(self, joint, x=0.0, y=0.0):
        """`x` metres right of and `y` metres above a joint."""
        return self.p[joint] + np.array([x, -y]) * self.m

    def noise(self, x, y, offset=0.0):
        return map_coordinates(self.grain, [np.asarray(y) + offset * 7.3, np.asarray(x) + offset * 13.7], order=1, mode="grid-wrap")

    def lay(self, box, alpha, colour):
        y0, y1, x0, x1 = box
        a = alpha[..., None]
        under = self.alpha[y0:y1, x0:x1][..., None]
        out = a + under * (1.0 - a)
        self.colour[y0:y1, x0:x1] = (rgb(colour) * a + self.colour[y0:y1, x0:x1] * under * (1.0 - a)) / np.maximum(out, 1e-6)
        self.alpha[y0:y1, x0:x1] = out[..., 0]

    def stroke(self, places, width, colour, dry=0.6, ends=(0.25, 0.6), wobble=0.12, corners=False, rim=0.0, opacity=1.0):
        """One stroke of the brush through `places`. `width` in metres at its widest; `ends` = how much of the
        stroke swells at the start and thins out at the end; `dry` = how far the bristles run out of ink."""
        points = np.array(places, float)
        if corners:
            path = np.concatenate([np.linspace(a, b, 60, endpoint=False) for a, b in zip(points[:-1], points[1:])] + [points[-1:]])
        else:
            path = curve(points)
        path = (path + MARGIN) * SCALE
        step = np.linalg.norm(np.diff(path, axis=0), axis=1)
        run = np.concatenate([[0.0], np.cumsum(step)])
        even = np.linspace(0.0, run[-1], max(int(run[-1] / 1.5), 8))
        path = np.stack([np.interp(even, run, path[:, k]) for k in (0, 1)], 1)
        t = even / run[-1]
        unit = self.m * SCALE
        half = 0.5 * width * unit
        shape = np.sqrt(np.clip(t / max(ends[0], 1e-3), 0, 1)) * np.clip((1.0 - t) / max(ends[1], 1e-3), 0, 1) ** 0.75
        seed = self.random.random() * 60.0
        shape = shape * (1.0 + wobble * 2.0 * (self.noise(even / 26.0, 0 * even, seed) - 0.5))
        pad = int(half * 1.3 + rim * unit + 3)
        x0, y0 = np.maximum(np.floor(path.min(0)).astype(int) - pad, 0)
        x1, y1 = np.minimum(np.ceil(path.max(0)).astype(int) + pad, (self.w, self.h))
        if x1 <= x0 or y1 <= y0:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1]
        grid = np.stack([xx.ravel(), yy.ravel()], 1).astype(float)
        far, near = cKDTree(path).query(grid, distance_upper_bound=pad + 2)
        hit = np.isfinite(far)
        near, far = near[hit], far[hit]
        tangent = np.gradient(path, axis=0)
        off = grid[hit] - path[near]
        side = np.sign(tangent[near, 0] * off[:, 1] - tangent[near, 1] * off[:, 0])
        reach = np.maximum(half * shape[near], 0.01)
        across = side * far / reach
        # Bristles: long streaks along the stroke that open up as the brush dries, first at its edges.
        streak = 0.7 * self.noise(across * 5.0 * max(half / 14.0, 0.6) + 40, even[near] / 90.0, seed) + 0.3 * self.noise(across * 12.0 * max(half / 14.0, 0.6) + 90, even[near] / 34.0, seed)
        ragged = far - reach * (1.0 - 0.16 * self.noise(even[near] / 19.0, side * 9.0, seed + 5))
        inside = np.clip(0.5 - ragged, 0, 1)
        gone = dry * smooth(0.25, 1.05, t[near]) + 0.18 * dry * across ** 2
        ink = inside * smooth(gone - 0.05, gone + 0.05, streak + 0.12)
        alpha = np.zeros(xx.size)
        if rim > 0.0:
            alpha[hit] = np.clip(0.5 - (far - reach - rim * unit * np.clip(shape[near] * 3, 0, 1)), 0, 1) * opacity
            self.lay((y0, y1, x0, x1), alpha.reshape(xx.shape), PAPER)
            alpha[:] = 0.0
        alpha[hit] = ink * opacity
        self.lay((y0, y1, x0, x1), alpha.reshape(xx.shape), colour)

    def block(self, corners, colour, outline=0.0, shade=None):
        """A flat piece (stone, steel, feather) with a worn edge, an ink outline and one shaded side."""
        c = (np.array(corners, float) + MARGIN) * SCALE
        pad = int(outline * self.m * SCALE + 4)
        x0, y0 = np.maximum(np.floor(c.min(0)).astype(int) - pad, 0)
        x1, y1 = np.minimum(np.ceil(c.max(0)).astype(int) + pad, (self.w, self.h))
        if x1 - x0 < 2 or y1 - y0 < 2:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1].astype(float)
        inside = np.zeros(xx.shape, bool)
        for a, b in zip(c, np.roll(c, -1, 0)):
            crosses = (a[1] > yy) != (b[1] > yy)
            inside ^= crosses & (xx < (b[0] - a[0]) * (yy - a[1]) / (b[1] - a[1] + 1e-9) + a[0])
        distance = distance_transform_edt(inside) - distance_transform_edt(~inside)
        distance += 2.4 * (self.noise(xx / 6.0, yy / 6.0) - 0.5)
        box = (y0, y1, x0, x1)
        line = outline * self.m * SCALE
        self.lay(box, np.clip(distance + line + 0.5, 0, 1), INK if outline else colour)
        self.lay(box, np.clip(distance + 0.5, 0, 1), colour)
        if shade:
            low = c[:, 1].min() * 0.45 + c[:, 1].max() * 0.55
            lean = (xx - c[:, 0].mean()) * 0.7 + (yy - low)
            worn = smooth(0.32, 0.42, self.noise(xx / 60.0, yy / 7.0, 3.0))
            self.lay(box, np.clip(distance - 1.0, 0, 1) * np.clip(lean * 0.6, 0, 1) * worn, shade)

    def drop(self, place, size, colour, toward=None, rim=0.0):
        """A splash of ink, `size` metres across, drawn out `toward` a direction if one is given."""
        place = np.asarray(place, float)
        if toward is None:
            angle = np.linspace(0, 2 * np.pi, 22, endpoint=False)
            ring = 0.5 * size * self.m * (1.0 + 0.22 * (self.random.random(22) - 0.5))
            corners = place + np.stack([np.cos(angle), np.sin(angle)], 1) * ring[:, None]
            self.block(corners, colour)
        else:
            way = np.asarray(toward, float) / np.linalg.norm(toward) * size * self.m
            self.stroke([place, place + way * 1.2, place + way * 3.0], size, colour, dry=0.1, ends=(0.3, 0.75), rim=rim)

    def spray(self, place, way, count, colours, reach=0.5, spread=0.5, size=0.03, tails=True):
        """Drops thrown from a place: many small ones, a few big."""
        base = np.arctan2(-way[1], way[0])
        for _ in range(count):
            angle = base + self.random.normal(0.0, spread)
            out = np.array([np.cos(angle), np.sin(angle)])
            far = reach * self.random.random() ** 0.8
            big = size * (0.25 + self.random.random() ** 3 * 1.1)
            self.drop(place + out * far * self.m, big, self.random.choice(colours), out if tails and self.random.random() < 0.55 else None)

    def save(self, path):
        out = np.dstack([self.colour, self.alpha])
        # Unpainted pixels keep a neighbour's colour, so scaling draws no dark seam.
        near = distance_transform_edt(self.alpha <= 0.0, return_distances=False, return_indices=True)
        out[..., :3] = self.colour[near[0], near[1]]
        Image.fromarray((np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(path, optimize=True)


def curve(points):
    """A smooth line through the places (Catmull-Rom)."""
    if len(points) < 3:
        return np.linspace(points[0], points[-1], 80)
    p = np.concatenate([[2 * points[0] - points[1]], points, [2 * points[-1] - points[-2]]])
    out = []
    for i in range(1, len(p) - 2):
        t = np.linspace(0, 1, 60, endpoint=False)[:, None]
        a, b, c, d = p[i - 1:i + 3]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.concatenate(out + [points[-1:]])


def fire(back, front, shape):
    """The kick leaves a sweep of flame, tongues licking up off it."""
    s = back
    ground = s.p["ball_l"][1]
    foot, hips = s.at("ball_r"), s.p["pelvis"]
    start = np.array([hips[0] + 0.62 * s.m, ground - 0.42 * s.m])
    low = np.array([hips[0] - 0.05 * s.m, ground - 0.2 * s.m])
    side = np.array([foot[0] + 0.1 * s.m, ground - 0.76 * s.m])
    sweep = [start, low, side, foot + np.array([-0.05, 0.14]) * s.m, foot + np.array([0.1, -0.24]) * s.m]
    line = curve(np.array(sweep))
    for k, (along, tall, lean) in enumerate([(0.14, 0.34, 0.16), (0.3, 0.3, 0.02), (0.42, 0.5, -0.2), (0.52, 0.6, -0.24), (0.62, 0.58, -0.2), (0.72, 0.52, -0.14), (0.82, 0.44, -0.08), (0.93, 0.34, 0.02)]):
        root = line[int(along * (len(line) - 1))]
        way = line[min(int(along * (len(line) - 1)) + 12, len(line) - 1)] - root
        way = way / np.linalg.norm(way) * s.m
        def lick(size, shift=0.0):
            return [root - way * 0.16, root + way * 0.12 * size + np.array([lean * 0.3 + shift, 0.0]) * s.m, root + np.array([lean * 0.85 + shift, -tall * 0.62 * size]) * s.m, root + np.array([lean * 0.7 + 0.05 + shift, -tall * size]) * s.m]
        s.stroke(lick(1.0), 0.25, "e8391b" if k % 2 else "f4771c", dry=0.3, ends=(0.3, 0.75))
        s.stroke(lick(0.72, 0.02), 0.09, "ffc53a", dry=0.3, ends=(0.3, 0.75))
    s.stroke(sweep, 0.34, "c92a12", dry=0.75, ends=(0.55, 0.25), rim=0.018)
    s.stroke([q + np.array([0.03, -0.03]) * s.m for q in sweep], 0.17, "f4771c", dry=0.8, ends=(0.6, 0.3))
    s.stroke([q + np.array([0.06, -0.05]) * s.m for q in sweep[1:]], 0.06, "ffd05a", dry=0.8, ends=(0.6, 0.3))
    if not shape:
        s.stroke([q + np.array([-0.1, 0.1]) * s.m for q in sweep[:-1]], 0.05, INK, dry=0.95, ends=(0.4, 0.5))
    s.spray(foot, (0.1, 1), 26, ["e8391b", "f4771c", "ffc53a"] + ([] if shape else [INK]), reach=0.62, spread=1.0, size=0.04)
    s.spray(line[len(line) // 2], (-0.4, 1), 16, ["e8391b", "ffc53a"], reach=0.7, spread=0.6, size=0.035)
    if front:
        front.stroke([start + np.array([0.02, 0.12]) * s.m, low + np.array([0.12, 0.1]) * s.m, low + np.array([-0.42, 0.02]) * s.m], 0.12, "f4771c", dry=0.9, ends=(0.4, 0.6))


def water(back, front, shape):
    """A wave that follows the hands: up behind the raised one, under the body and curling over before the other."""
    s = back
    high, ahead = s.p["middle_03_l"], s.p["middle_03_r"]
    ground = max(s.p["ball_l"][1], s.p["ball_r"][1])
    hips = s.p["pelvis"]
    wave = [high + np.array([-0.36, -0.12]) * s.m, high + np.array([-0.1, -0.27]) * s.m, high + np.array([0.18, -0.08]) * s.m, high + np.array([0.27, 0.4]) * s.m, high + np.array([0.12, 0.88]) * s.m, np.array([hips[0] + 0.42 * s.m, ground - 0.24 * s.m]),
            np.array([hips[0] - 0.1 * s.m, ground - 0.14 * s.m]), np.array([ahead[0] + 0.18 * s.m, ground - 0.38 * s.m]), ahead + np.array([0.02, 0.14]) * s.m,
            ahead + np.array([0.1, -0.3]) * s.m, ahead + np.array([0.36, -0.3]) * s.m, ahead + np.array([0.36, -0.09]) * s.m]
    for shift, width, colour, dry in [((0, 0), 0.34, "1b5fbd", 0.5), ((0.02, -0.05), 0.17, "4aa3ea", 0.75), ((0.05, -0.1), 0.055, "e4f6fd", 0.6)]:
        s.stroke([q + np.array(shift) * s.m for q in wave], width, colour, dry=dry, ends=(0.35, 0.42), rim=0.018 if width > 0.3 else 0.0)
    s.stroke([q + np.array([-0.06, 0.12]) * s.m for q in wave[3:10]], 0.06, "123a7a" if shape else INK, dry=0.95, ends=(0.4, 0.5))
    # Fingers of foam off the crest.
    for x, y in [(-0.1, 0.0), (0.0, -0.12), (0.12, -0.2)]:
        root = ahead + np.array([0.12 + x, -0.24 + y * 0.3]) * s.m
        s.stroke([root, root + np.array([-0.02, -0.14]) * s.m, root + np.array([0.1, -0.2]) * s.m, root + np.array([0.13, -0.12]) * s.m], 0.07, "4aa3ea", dry=0.2, ends=(0.3, 0.7), rim=0.012)
    s.spray(ahead + np.array([0.15, -0.3]) * s.m, (0.3, 1), 24, ["1b5fbd", "4aa3ea", "9fd8f5"], reach=0.5, spread=0.9, size=0.05)
    s.spray(high + np.array([0, -0.1]) * s.m, (0.1, 1), 18, ["1b5fbd", "4aa3ea"], reach=0.4, spread=1.0, size=0.045)
    if front:
        low = wave[5:8]
        front.stroke([low[0] + np.array([0.1, 0.16]) * s.m, low[1] + np.array([0.1, 0.12]) * s.m, low[1] + np.array([-0.5, 0.1]) * s.m], 0.12, "4aa3ea", dry=0.7, ends=(0.4, 0.6), rim=0.012)
        front.stroke([low[0] + np.array([0.06, 0.12]) * s.m, low[1] + np.array([0.1, 0.08]) * s.m, low[1] + np.array([-0.4, 0.07]) * s.m], 0.035, "e4f6fd", dry=0.6, ends=(0.4, 0.6))


def earth(back, front, shape):
    """The ground answers: slabs drive up behind the lunge and stones fly ahead of the palm."""
    s = back
    ground = max(s.p["ball_l"][1], s.p["ball_r"][1]) + 0.04 * s.m
    left, right = s.p["ball_r"][0], s.p["ball_l"][0]
    if left > right:
        left, right = right, left
    edge = 0.0 if shape else 0.012
    for x, wide, tall, lean, colour in [(right + 0.06 * s.m, 0.34, 1.0, 0.2, "8a5514"), (right - 0.22 * s.m, 0.36, 1.32, 0.16, "a8691c"), (right + 0.24 * s.m, 0.24, 0.6, 0.12, "c08436"),
            (left - 0.22 * s.m, 0.26, 0.58, -0.2, "8a5514"), (left - 0.02 * s.m, 0.24, 0.4, -0.12, "c08436"), (right - 0.5 * s.m, 0.3, 0.82, 0.08, "8a5514")]:
        w, t = wide * s.m, tall * s.m
        foot = np.array([x, ground])
        top = foot + np.array([lean * s.m, -t])
        slab = [foot + [-w * 0.55, 0], foot + [-w * 0.42 + lean * s.m * 0.45, -t * 0.55], top + [-w * 0.24, t * 0.1], top + [w * 0.05, 0], top + [w * 0.3, t * 0.2], foot + [w * 0.5 + lean * s.m * 0.4, -t * 0.4], foot + [w * 0.6, 0]]
        s.block(slab, colour, outline=edge, shade="5e3a10")
        if not shape:
            s.stroke([top + [w * 0.02, t * 0.08], top + [-w * 0.12, t * 0.4], foot + [0, -t * 0.32]], 0.022, INK, dry=0.6, corners=True)
    s.stroke([np.array([left - 0.5 * s.m, ground]), np.array([(left + right) * 0.5, ground + 0.02 * s.m]), np.array([right + 0.52 * s.m, ground - 0.01 * s.m])], 0.14, "5e3a10" if shape else INK, dry=0.85, ends=(0.2, 0.3))
    palm = s.p["middle_03_r"]
    for x, y, size in [(-0.1, 0.34, 0.13), (0.1, 0.42, 0.08), (-0.06, -0.26, 0.1), (0.1, -0.2, 0.06), (0.24, 0.56, 0.1), (-0.17, 0.12, 0.06), (-0.14, -0.05, 0.05), (0.02, 0.62, 0.05), (-0.12, 0.54, 0.045)]:
        turn = np.sort(s.random.random(6)) * 2 * np.pi
        turn = np.linspace(0, 2 * np.pi, 6, endpoint=False) + s.random.normal(0, 0.22, 6)
        ring = np.stack([np.cos(turn), np.sin(turn) * 0.85], 1) * (0.5 * size * s.m * (0.8 + 0.4 * s.random.random(6)))[:, None]
        s.block(palm + np.array([x, -y]) * s.m + ring, "a8691c", outline=edge, shade="5e3a10")
    s.spray(np.array([right, ground - 0.3 * s.m]), (0.3, 1), 26, ["a8691c", "8a5514", "c08436"], reach=0.9, spread=0.8, size=0.045, tails=False)
    if front:
        front.stroke([np.array([left - 0.4 * s.m, ground + 0.05 * s.m]), np.array([left + 0.2 * s.m, ground - 0.0 * s.m]), np.array([right + 0.3 * s.m, ground + 0.05 * s.m])], 0.1, "c08436", dry=1.0, ends=(0.2, 0.5))


def air(back, front, shape):
    """One long breath wound round the body, thin and quick, passing behind and before it."""
    s = back
    hips, head = s.p["pelvis"], s.p["Head"]
    ground = s.p["ball_l"][1]
    centre = np.array([hips[0], 0.0])
    for turn, (y, wide, tall, width) in enumerate([(ground - 0.12 * s.m, 0.46, 0.09, 0.09), (ground - 0.5 * s.m, 0.66, 0.13, 0.12), (hips[1] - 0.02 * s.m, 0.84, 0.17, 0.13), (head[1] + 0.12 * s.m, 0.72, 0.2, 0.12)]):
        def ring(a, b, grow=1.0, lift=0.0):
            angle = np.linspace(a, b, 9)
            return [np.array([centre[0] + np.cos(q) * wide * grow * s.m, y - np.sin(q) * tall * s.m + (q - np.pi / 2) * 0.05 * s.m + lift * s.m]) for q in angle]
        s.stroke(ring(-0.35, np.pi + 0.35), width, "4db8b4", dry=0.7, ends=(0.45, 0.45), rim=0.014)
        s.stroke(ring(-0.1, np.pi + 0.1, 1.04, -0.045), width * 0.4, "a9e2dc", dry=0.7, ends=(0.4, 0.5))
        if not shape:
            s.stroke(ring(0.0, np.pi - 0.5, 1.09, 0.06), 0.022, INK, dry=0.9, ends=(0.4, 0.6))
        if front and turn < 3:
            front.stroke(ring(np.pi + 0.1, 2 * np.pi - 0.15), width * 0.8, "4db8b4", dry=0.85, ends=(0.5, 0.5), rim=0.012)
            front.stroke(ring(np.pi + 0.3, 2 * np.pi - 0.4, 1.0, 0.045), width * 0.3, "d4f3ef", dry=0.7, ends=(0.5, 0.5))
    # Curls that spin off the raised hand and off the low one.
    for joint, way, big in [("middle_03_r", -1, 0.19), ("middle_03_l", 1, 0.16)]:
        root = s.p[joint]
        angle = np.linspace(0, 4.6, 14)
        spiral = [root + np.array([way * (0.05 + big * (1 - q / 6.2) * np.sin(q)), -0.05 - big * 0.9 + big * (1 - q / 6.2) * np.cos(q)]) * s.m for q in angle]
        s.stroke([root + np.array([-way * 0.35, 0.16]) * s.m] + spiral, 0.075, "4db8b4", dry=0.5, ends=(0.4, 0.4), rim=0.012)
    # Leaves on the wind.
    for x, y in [(-0.7, 0.62), (-0.45, 1.05), (0.62, 0.72), (0.8, 0.2), (0.45, 1.0), (-0.78, -0.12), (0.72, -0.4)]:
        way = np.array([s.random.normal(0.8, 0.2), s.random.normal(-0.3, 0.4)])
        s.drop(hips + np.array([x, -y]) * s.m, 0.045, s.random.choice(["4db8b4", "2c8f8d"]), way)


def bolt(s, start, end, width, kinks, colours, spread=0.16, forks=2):
    start, end = np.asarray(start, float), np.asarray(end, float)
    way = end - start
    side = np.array([-way[1], way[0]])
    places = [start]
    for k in range(1, kinks):
        t = (k + s.random.normal(0, 0.1)) / kinks
        places.append(start + way * t + side * spread * (1 if k % 2 else -1) * (0.75 + 0.5 * s.random.random()))
    places.append(end)
    s.stroke(places, width, colours[0], dry=0.12, ends=(0.06, 0.95), corners=True, rim=0.016, wobble=0.1)
    s.stroke(places, width * 0.24, colours[1], dry=0.1, ends=(0.06, 0.6), corners=True)
    for _ in range(forks):
        root = places[int(s.random.integers(1, len(places) - 1))]
        out = way * 0.28 + side * s.random.choice([-1, 1]) * 0.3
        bolt(s, root, root + out, width * 0.45, 3, colours, 0.2, 0)


def lightning(back, front, shape):
    """Bolts off the striking fingers and the heels, and the speed he left behind."""
    s = back
    tip, hips = s.p["middle_03_r"], s.p["pelvis"]
    heel, trail = s.p["ball_l"], s.p["middle_03_l"]
    ground = max(s.p["ball_r"][1], heel[1]) + 0.1 * s.m       # he stands on the tips of his toes
    gold = ("efae00", "fff3a6")
    for y, x, long, width in [(1.42, -0.1, 0.85, 0.05), (1.18, 0.1, 0.8, 0.1), (0.86, 0.2, 0.65, 0.06), (0.62, 0.1, 0.8, 0.11), (0.3, 0.1, 0.75, 0.05), (0.12, -0.2, 0.95, 0.09)]:
        a = np.array([hips[0] + x * s.m, ground - y * s.m])
        s.stroke([a, a + np.array([long * 0.5, 0.01]) * s.m, a + np.array([long, 0.03]) * s.m], width, "efae00", dry=1.0, ends=(0.1, 0.7))
        if not shape:
            s.stroke([a + np.array([0.1, 0.06]) * s.m, a + np.array([long * 0.8, 0.08]) * s.m], width * 0.3, INK, dry=0.9, ends=(0.1, 0.7))
    bolt(s, s.p["Head"] + np.array([0.62, -0.5]) * s.m, np.array([hips[0] - 0.1 * s.m, ground - 0.05 * s.m]), 0.26, 5, gold, 0.13, 2)
    bolt(s, tip, tip + np.array([0.22, -0.72]) * s.m, 0.17, 5, gold, 0.14, 1)
    bolt(s, heel, heel + np.array([0.06, -0.6]) * s.m, 0.12, 4, gold, 0.15, 1)
    s.spray(tip, (-0.2, 0.2), 20, ["efae00", "ffd95a"] + ([] if shape else [INK]), reach=0.3, spread=1.6, size=0.035)
    s.spray(heel, (0.8, 0.6), 18, ["efae00", "ffd95a"], reach=0.4, spread=0.6, size=0.035)
    if front:
        bolt(front, tip + np.array([0.02, 0.0]) * s.m, s.p["upperarm_r"] + np.array([-0.08, 0.1]) * s.m, 0.075, 6, gold, 0.1, 0)


def shadow(back, front, shape):
    """He comes up out of a pool of ink: tendrils off his back, drips off the claws, crow feathers."""
    s = back
    hips, spine = s.p["pelvis"], s.p["spine_03"]
    ground = max(s.p["ball_l"][1], s.p["ball_r"][1])
    dark = "43188a" if shape else INK
    for x, y, tx, ty, width, colour in [(0.1, -0.1, 0.66, 0.42, 0.24, "6a2bb5"), (0.0, 0.02, 0.44, 0.7, 0.22, dark), (0.12, -0.3, 0.76, 0.06, 0.2, dark), (0.0, 0.0, 0.2, 0.8, 0.18, "6a2bb5"),
            (-0.1, -0.05, -0.62, 0.42, 0.15, dark), (0.2, -0.45, 0.72, -0.26, 0.16, "6a2bb5"), (0.05, 0.0, 0.6, 0.62, 0.1, "a874e0")]:
        a = spine + np.array([x, -y]) * s.m
        b = spine + np.array([tx, -ty]) * s.m
        way = b - a
        side = np.array([-way[1], way[0]]) * 0.2
        s.stroke([a, a + way * 0.3 - side, a + way * 0.62 + side * 0.9, b - side * 0.2, b + side * 0.9 - way * 0.03], width, colour, dry=0.45, ends=(0.15, 0.85), rim=0.016)
    s.stroke([np.array([hips[0] - 0.85 * s.m, ground - 0.02 * s.m]), np.array([hips[0], ground + 0.03 * s.m]), np.array([hips[0] + 0.8 * s.m, ground - 0.03 * s.m])], 0.24, dark, dry=0.7, ends=(0.2, 0.35))
    s.stroke([np.array([hips[0] - 0.6 * s.m, ground - 0.03 * s.m]), np.array([hips[0] + 0.1 * s.m, ground - 0.01 * s.m]), np.array([hips[0] + 0.65 * s.m, ground - 0.05 * s.m])], 0.09, "6a2bb5", dry=0.8, ends=(0.2, 0.4))
    for k, (x, y) in enumerate([(-0.74, 0.62), (-0.42, 0.98), (0.62, 0.98), (0.78, 0.34), (-0.7, -0.05)]):
        root = hips + np.array([x, -y]) * s.m
        angle = s.random.random() * 6.28
        way = np.array([np.cos(angle), np.sin(angle)]) * 0.16 * s.m
        side = np.array([-way[1], way[0]])
        s.stroke([root, root + way * 0.6 + side * 0.12, root + way * 1.3], 0.07, dark if k % 2 else "6a2bb5", dry=0.55, ends=(0.35, 0.8), rim=0.01)
        s.stroke([root - way * 0.35, root + way * 0.6 + side * 0.1], 0.014, dark, dry=0.2)
    if front:
        claw = s.p["middle_03_r"]
        for x, long in [(-0.05, 0.3), (0.0, 0.46), (0.045, 0.24)]:
            a = claw + np.array([x, 0.0]) * s.m
            front.stroke([a, a + np.array([0.005, long * 0.5]) * s.m, a + np.array([0.0, long]) * s.m], 0.026, INK, dry=0.05, ends=(0.05, 0.35))
            front.drop(a + np.array([0.0, long + 0.03]) * s.m, 0.036, INK)


def steel(back, front, shape):
    """The cut itself: a broad crescent of the blade, thin cuts across it and sparks."""
    s = back
    tip, grip, hips = s.p["tip"], s.p["hand_r"], s.p["pelvis"]
    ground = max(s.p["ball_l"][1], s.p["ball_r"][1])
    head = s.p["Head"]
    arc = [tip + np.array([0.06, 0.06]) * s.m, np.array([(tip[0] * 0.6 + head[0] * 0.4), head[1] - 0.42 * s.m]), np.array([head[0] + 0.25 * s.m, head[1] - 0.36 * s.m]),
           np.array([head[0] + 0.58 * s.m, head[1] + 0.4 * s.m]), np.array([hips[0] + 0.44 * s.m, ground - 0.4 * s.m]), np.array([hips[0] - 0.15 * s.m, ground - 0.1 * s.m])]
    s.stroke(arc, 0.36, "6d7f90", dry=0.7, ends=(0.6, 0.55), rim=0.018)
    s.stroke([q + (hips - q) * 0.06 for q in arc], 0.15, "b9c6d1", dry=0.8, ends=(0.6, 0.55))
    s.stroke([q - (hips - q) * 0.09 for q in arc[:-1]], 0.05, "3c4853" if shape else INK, dry=0.85, ends=(0.6, 0.5))
    for (x0, y0), (x1, y1), width in [((-1.15, 0.12), (-0.25, -0.42), 0.055), ((-1.0, -0.02), (-0.35, -0.44), 0.03), ((0.25, 0.95), (0.8, 0.5), 0.04), ((-0.95, -0.34), (-0.5, -0.62), 0.04)]:
        a, b = hips + np.array([x0, -y0]) * s.m, hips + np.array([x1, -y1]) * s.m
        s.stroke([a, (a + b) / 2, b], width, "3c4853" if shape else INK, dry=0.4, ends=(0.5, 0.5))
    along = curve(np.array([tip, grip]))
    s.spray(tip, (0.3, 1), 22, ["6d7f90", "3c4853", "e8a23a"], reach=0.5, spread=0.9, size=0.035)
    s.spray(np.array([hips[0] - 0.2 * s.m, ground - 0.1 * s.m]), (-1, 0.5), 18, ["6d7f90", "e8a23a"], reach=0.6, spread=0.45, size=0.035)
    if front:
        front.stroke([along[8] + np.array([0, 0.17]) * s.m, along[40] + np.array([0, 0.2]) * s.m, along[70] + np.array([0, 0.16]) * s.m], 0.03, "b9c6d1", dry=0.6, ends=(0.4, 0.5))


PAINT = {"fire": fire, "water": water, "earth": earth, "air": air, "lightning": lightning, "shadow": shadow, "steel": steel}


def main():
    folder = Path(sys.argv[1])
    for element in sys.argv[2:] or PAINT:
        for name, shape in ((element, False), (element + "_ink", True)):
            size = Image.open(folder / (name + ".png")).size
            points = json.loads((folder / (name + ".json")).read_text())
            seed = sum(map(ord, element)) * 7
            back = Sheet(size, points, seed)
            front = None if shape else Sheet(size, points, seed + 1)
            PAINT[element](back, front, shape)
            back.save(folder / (name + "_back.png"))
            if front:
                front.save(folder / (name + "_front.png"))
        print("painted", element, flush=True)


if __name__ == "__main__":
    main()
