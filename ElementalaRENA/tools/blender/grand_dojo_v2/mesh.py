"""A small polygon builder for the Grand Dojo v2 art, in Godot metres (x east, y up, z south).

Parts are lists of flat polygons per material with metric UVs (wood grain follows the long side) and a tone
per piece. A part built once can be placed many times with `add`; `finish` turns it into one Blender object.
"""

import math

import numpy as np

# material -> metres one picture covers (0 = the UVs are given 0..1 by hand)
TILE = {"Floor": 6.0, "Deck": 3.0, "Ceiling": 3.6, "Tatami": 6.0, "Lacquer": 2.0, "Timber": 2.4, "Plaster": 5.0, "Paper": 2.0,
        "Stone": 4.0, "Paving": 4.8, "Gravel": 3.0, "Roof": 3.2, "Bronze": 1.0, "Glow": 1.0,
        "Granite": 3.0, "Cloth": 1.5, "Rope": 0.5, "Moss": 5.0, "Water": 1.0, "Iron": 1.0, "Bark": 1.5}
GRAIN = {"Lacquer", "Timber", "Deck", "Ceiling"}
CUBE = [((0, 1), 2), ((1, 2), 0), ((2, 0), 1)]


class Part:
    def __init__(self, seed=1):
        self.chunks = {}                         # material -> [(points, uvs, tones, corner counts)]
        self.rng = np.random.default_rng(seed)

    def _tone(self, tone):
        return 1.0 + self.rng.uniform(-0.05, 0.05) if tone is None else tone

    def polys(self, mat, polys, uvs=None, tone=None, centre=None, grain=None):
        """Flat polygons; with `centre` they are turned to face away from it. `grain` = the axis wood runs along."""
        tone = self._tone(tone)
        shift = self.rng.uniform(0, 1, 2) if mat in GRAIN else np.zeros(2)
        points, coords = [], []
        for i, poly in enumerate(polys):
            p = np.asarray(poly, float)
            uv = None if uvs is None else np.asarray(uvs[i], float)
            n = _normal(p)
            if centre is not None and np.dot(n, p.mean(0) - centre) < 0:
                p, n = p[::-1], -n
                uv = None if uv is None else uv[::-1]
            points.append(p)
            coords.append(_box_uv(mat, p, n, grain) + shift if uv is None else uv)
        self._store(mat, np.concatenate(points), np.concatenate(coords), tone, [len(p) for p in points])
        return self

    def _store(self, mat, p, uv, tone, counts):
        self.chunks.setdefault(mat, []).append((p, uv, np.full(len(p), tone) if np.ndim(tone) == 0 else tone, list(counts)))

    # ---------------------------------------------------------------- solids

    def box(self, mat, x0, x1, y0, y1, z0, z1, bevel=0.0, tone=None, skip="", grain=None):
        """Block between corners; `bevel` cuts every edge once; `skip` leaves out hidden faces ("-y", "+z" ...)."""
        lo, hi = np.minimum((x0, y0, z0), (x1, y1, z1)).astype(float), np.maximum((x0, y0, z0), (x1, y1, z1)).astype(float)
        size = hi - lo
        b = min(bevel, 0.4 * size.min())
        grain = int(np.argmax(size)) if grain is None else grain
        polys = []
        for (a, c), n in CUBE:
            for side in (0, 1):
                if ("-+"[side] + "xyz"[n]) in skip:
                    continue
                q = []
                for u, v in ((0, 0), (1, 0), (1, 1), (0, 1)):
                    p = np.empty(3)
                    p[n] = (lo, hi)[side][n]
                    p[a] = lo[a] + b if u == 0 else hi[a] - b
                    p[c] = lo[c] + b if v == 0 else hi[c] - b
                    q.append(p)
                polys.append(q)
        if b > 0:
            for (a, c), n in CUBE:                                 # edges along n, then the corners
                for sa in (0, 1):
                    for sc in (0, 1):
                        if ("-+"[sa] + "xyz"[a]) in skip or ("-+"[sc] + "xyz"[c]) in skip:
                            continue
                        q = []
                        for end, which in ((0, a), (0, c), (1, c), (1, a)):
                            p = np.empty(3)
                            p[n] = lo[n] + b if end == 0 else hi[n] - b
                            p[a] = (lo, hi)[sa][a] + (0 if which == a else (b if sa == 0 else -b))
                            p[c] = (lo, hi)[sc][c] + (0 if which == c else (b if sc == 0 else -b))
                            q.append(p)
                        polys.append(q)
            if not skip:
                for k in range(8):
                    s = [(k >> i) & 1 for i in range(3)]
                    corner = np.array([(lo, hi)[s[i]][i] for i in range(3)])
                    inner = np.array([b if s[i] == 0 else -b for i in range(3)])
                    polys.append([corner + inner * (np.arange(3) != i) for i in range(3)])
        return self.polys(mat, polys, tone=tone, centre=(lo + hi) / 2, grain=grain)

    def beam(self, mat, p0, p1, w, h, bevel=0.0, tone=None, up=(0, 1, 0)):
        """Squared timber from p0 to p1 (its centre line), `w` wide and `h` deep."""
        p0, p1 = np.asarray(p0, float), np.asarray(p1, float)
        length = np.linalg.norm(p1 - p0)
        part = Part(int(self.rng.integers(1 << 30)))
        part.box(mat, -w / 2, w / 2, -h / 2, h / 2, 0, length, bevel, self._tone(tone))
        f = (p1 - p0) / length
        r = np.cross(np.asarray(up, float), f)
        r /= np.linalg.norm(r)
        return self.add(part, p0, basis=np.stack([r, np.cross(f, r), f], 1))

    def lathe(self, mat, x, z, profile, sides=12, tone=None, turn=0.5, caps=True, squash=1.0):
        """Turned solid about a vertical axis through (y, radius) points; sides=4 gives a square taper."""
        k = 1 / math.cos(math.pi / sides) if sides <= 8 else 1.0
        rings = [[(x + math.cos((i + turn) * math.tau / sides) * r * k, y, z + math.sin((i + turn) * math.tau / sides) * r * k * squash) for i in range(sides)]
                 for y, r in profile]
        tone = self._tone(tone)
        tile = TILE.get(mat) or 1.0
        around = max(1, round(math.tau * max(r for _, r in profile) / tile * 2)) / 2
        shift = self.rng.uniform(0, 1)
        polys, uvs, run = [], [], 0.0
        for j in range(len(rings) - 1):
            step = math.hypot(profile[j + 1][0] - profile[j][0], profile[j + 1][1] - profile[j][1])
            for i in range(sides):
                m = (i + 1) % sides
                q = [rings[j][i], rings[j][m], rings[j + 1][m], rings[j + 1][i]]
                u = [(i / sides * around, run / tile + shift), ((i + 1) / sides * around, run / tile + shift),
                     ((i + 1) / sides * around, (run + step) / tile + shift), (i / sides * around, (run + step) / tile + shift)]
                keep = [n for n, r in zip(range(4), (profile[j][1], profile[j][1], profile[j + 1][1], profile[j + 1][1])) if r > 1e-4 or n in (0, 2)]
                polys.append([q[n] for n in keep])
                uvs.append([u[n] for n in keep])
            run += step
        out = [_away(p, np.array([x, np.mean([v[1] for v in p]), z]), profile, i // sides) for i, p in enumerate(polys)]
        self.polys(mat, [p if not flip else p[::-1] for p, flip in zip(polys, out)], [u if not flip else u[::-1] for u, flip in zip(uvs, out)], tone)
        if caps:
            for ring, (y, r), way in ((rings[0], profile[0], -1), (rings[-1], profile[-1], 1)):
                if r > 1e-3:
                    self.polys(mat, [ring], tone=tone, centre=np.array([x, y - way, z]))
        return self

    def extrude(self, mat, outline, axis, a, b, tone=None, caps=True, grain=None):
        """Outline (any simple polygon) pushed from a to b along x ("x": outline is z, y), y ("y": x, z) or z ("z": x, y)."""
        o = np.asarray(outline, float)
        area = 0.5 * np.sum(o[:, 0] * np.roll(o[:, 1], -1) - np.roll(o[:, 0], -1) * o[:, 1])
        if area < 0:
            o = o[::-1]
        put = {"x": lambda q, t: (t, q[1], q[0]), "y": lambda q, t: (q[0], t, q[1]), "z": lambda q, t: (q[0], q[1], t)}[axis]
        lo, hi = min(a, b), max(a, b)
        flip = axis != "z"                                         # handedness of (outline plane, axis)
        polys = []
        for i in range(len(o)):
            q, r = o[i], o[(i + 1) % len(o)]
            side = [put(q, lo), put(r, lo), put(r, hi), put(q, hi)]
            polys.append(side[::-1] if flip else side)
        if caps:
            front, back = [put(q, hi) for q in o], [put(q, lo) for q in o][::-1]
            polys += [front[::-1], back[::-1]] if flip else [front, back]
        return self.polys(mat, polys, tone=tone, grain=grain)

    def sweep(self, mat, path, radius, sides=6, tone=None, squash=1.0, caps=True):
        """Round bar, rope or rib along a path; `radius` a number or one per point."""
        path = [np.asarray(p, float) for p in path]
        radius = np.broadcast_to(radius, len(path))
        rings, runs, run, side = [], [], 0.0, None
        for i, p in enumerate(path):
            axis = path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]
            axis /= np.linalg.norm(axis)
            ref = side if side is not None else np.array([0, 1.0, 0]) if abs(axis[1]) < 0.9 else np.array([1.0, 0, 0])
            u = ref - axis * ref.dot(axis)
            u /= np.linalg.norm(u)
            v, side = np.cross(axis, u), u
            rings.append([p + (u * math.cos((k + 0.5) * math.tau / sides) * squash + v * math.sin((k + 0.5) * math.tau / sides)) * radius[i] for k in range(sides)])
            run += np.linalg.norm(p - path[i - 1]) if i else 0.0
            runs.append(run)
        tile = TILE.get(mat) or 1.0
        polys, uvs, tone = [], [], self._tone(tone)
        for j in range(len(rings) - 1):
            for i in range(sides):
                m = (i + 1) % sides
                polys.append([rings[j][i], rings[j][m], rings[j + 1][m], rings[j + 1][i]])
                uvs.append([(i / sides, runs[j] / tile), ((i + 1) / sides, runs[j] / tile), ((i + 1) / sides, runs[j + 1] / tile), (i / sides, runs[j + 1] / tile)])
                if _normal(np.array(polys[-1])).dot(np.mean(polys[-1], 0) - (path[j] + path[j + 1]) / 2) < 0:
                    polys[-1], uvs[-1] = polys[-1][::-1], uvs[-1][::-1]
        self.polys(mat, polys, uvs, tone)
        if caps:
            self.polys(mat, [rings[0]], tone=tone, centre=path[1])
            self.polys(mat, [rings[-1]], tone=tone, centre=path[-2])
        return self

    def sheet(self, mat, corners, uv=None, tone=1.0, both=False):
        """One quad as given (counter-clockwise from its front); `both` adds the back."""
        self.polys(mat, [corners] + ([corners[::-1]] if both else []), None if uv is None else [uv] + ([uv[::-1]] if both else []), tone)
        return self

    # ---------------------------------------------------------------- placing

    def add(self, other, at=(0, 0, 0), yaw=0.0, scale=1.0, basis=None):
        """A copy of another part at `at`, turned `yaw` degrees about y (0 keeps its front to +z, 90 turns it to +x)."""
        if basis is None:
            c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
            basis = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
        m = basis * scale
        for mat, chunks in other.chunks.items():
            for p, uv, tone, counts in chunks:
                shift = self.rng.uniform(0, 1, 2) if mat in GRAIN else 0.0
                self.chunks.setdefault(mat, []).append((p @ m.T + np.asarray(at, float), uv + shift, tone, counts))
        return self

    def triangles(self):
        return sum(c - 2 for chunks in self.chunks.values() for _, _, _, counts in chunks for c in counts)

    def finish(self, name):
        """One Blender object: a material slot per surface, UVMap, and vertex colour: r = tone,
        g b a = the direction the ink outline grows in (shaders/dojo/outline.gdshader)."""
        import bpy
        points, uvs, tones, counts, slots, mats = [], [], [], [], [], []
        for mat, chunks in self.chunks.items():
            for p, uv, tone, c in chunks:
                points.append(p), uvs.append(uv), tones.append(tone), counts.extend(c), slots.extend([len(mats)] * len(c))
            mats.append(mat)
        p = np.concatenate(points)
        total = np.array(counts, np.int32)
        me = bpy.data.meshes.new(name)
        me.vertices.add(len(p))
        me.vertices.foreach_set("co", np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1).astype(np.float32).ravel())
        me.loops.add(len(p))
        me.loops.foreach_set("vertex_index", np.arange(len(p), dtype=np.int32))
        me.polygons.add(len(total))
        me.polygons.foreach_set("loop_start", np.concatenate([[0], np.cumsum(total)[:-1]]).astype(np.int32))
        me.polygons.foreach_set("material_index", np.array(slots, np.int32))
        me.update(calc_edges=True)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(uvs).astype(np.float32).ravel())
        layer = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        t = np.clip(np.concatenate(tones) * 0.5, 0, 1)
        colour = np.concatenate([t[:, None], _hull_normals(p, total) * 0.5 + 0.5], 1)
        layer.data.foreach_set("color", colour.astype(np.float32).ravel())
        me.color_attributes.active_color = layer
        me.shade_flat()
        for mat in mats:
            me.materials.append(_material("Verdant_Water" if mat == "Water" else "Dojo_" + mat))
        problems = me.validate(verbose=False)
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        if problems:
            print("MESH_FIXED", name)
        return ob


def _material(name):
    import bpy
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m.use_backface_culling = True
    return m


def _hull_normals(p, counts):
    """Per corner, the mean direction of all faces meeting at that point, so the outline hull has no gaps at edges."""
    face = np.repeat(np.arange(len(counts)), counts)
    after = np.arange(len(p)) + 1
    ends = np.cumsum(counts)
    after[ends - 1] = ends - counts
    n = np.zeros((len(counts), 3))
    np.add.at(n, face, np.cross(p, p[after]))
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    _, point = np.unique(np.round(p, 3), axis=0, return_inverse=True)
    point = point.ravel()
    total = np.zeros((point.max() + 1, 3))
    np.add.at(total, point, n[face])
    out = total[point]
    length = np.linalg.norm(out, axis=1, keepdims=True)
    return np.where(length > 0.05, out / np.maximum(length, 1e-9), n[face])


def _normal(p):
    n = np.zeros(3)
    for i in range(len(p)):                                       # Newell: safe for any flat polygon
        a, b = p[i], p[(i + 1) % len(p)]
        n += np.cross(a, b)
    length = np.linalg.norm(n)
    return n / length if length > 1e-12 else np.array([0.0, 1.0, 0.0])


def _away(p, axis_point, profile, ring):
    """True when a lathe face must be flipped: outward is left of the profile's direction of travel."""
    (y0, r0), (y1, r1) = profile[ring], profile[ring + 1]
    p = np.asarray(p, float)
    out = p.mean(0) - axis_point
    out[1] = 0
    out /= np.linalg.norm(out) + 1e-12
    want = out * (y1 - y0) + np.array([0, r0 - r1, 0])
    return _normal(p).dot(want) < 0


def _box_uv(mat, p, n, grain):
    tile = TILE.get(mat) or 1.0
    axis = int(np.argmax(np.abs(n)))
    u, v = [(2, 1), (0, 2), (0, 1)][axis]
    if mat in GRAIN:
        along = grain if grain is not None and grain != axis else (u if np.ptp(p[:, u]) > np.ptp(p[:, v]) * 1.05 else v)
        if along == u:
            u, v = v, u
    return p[:, [u, v]] / tile
