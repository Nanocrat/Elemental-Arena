"""Grand Dojo architecture kit (environment-art stage 5): the major modules, one mesh per piece.

Pieces (origin, facing) — Blender frame, Z up, -Y is the "front" (the side that faces the hall/viewer):
  DOJO_Pillar_Hall_16m / _Storey_4m6 / _Gate_8m  8-sided red lacquer on a stepped stone plinth,
                                                 bracket capital; origin base centre.
  DOJO_Beam_Tie_4m / _Tie_8m (red), DOJO_Beam_Timber_8m (dark)   along +X from the origin (pillar
                                                 centre to pillar centre), bottom at z 0, beam-end noses overhang.
  DOJO_Bracket_Stack                             3-tier bracket (masu/hijiki), origin base centre.
  DOJO_WallBay_Paper / _Window / _Door           4 m bay (door bay 4.6 m: a 4 x 3.5 m opening, as the
                                                 greybox doors), 4 m tall, front face y 0, depth +Y 0.3.
  DOJO_Railing_6m / _4m / _2m                    1 m railing (greybox runs: 6 m segments, 2 m gaps),
                                                 along +X from the origin, centre line y 0.
  DOJO_Stair_Floor / _Balcony / _Dais / _Court   steps over the greybox ramps (same width/run/rise),
                                                 rising along +Y from the origin (bottom edge centre).
  DOJO_Balcony_Slab_4m, DOJO_Landing_3m          deck top at z 0; inner (railing) edge on y 0, deck runs +Y.
  DOJO_Roof_Eave_4m / _Eave_Corner / _Slope_4m / _Ridge_4m / _Pyramid_8m / _Finial
                                                 curved dark roof family: eave profile in 4 bends, upturned
                                                 hip corner; origin on the wall line at the eave's top edge.

Materials are named for the ToonStyle swap: Dojo_LacquerWood, Dojo_Timber, Dojo_Stone, Dojo_Paper,
  Dojo_Glow (emissive windows), Dojo_RoofTile, Dojo_FloorPlanks, Dojo_Gold. Stage 6: each (except Gold,
  a flat trim colour) uses its painted PNG from assets/materials/textures/grand_dojo/ (made by
  textures.py; flat palette colour if the PNG is missing). UVs are metric box projections scaled to
  each texture's tile size; wood grain runs along each face's long axis.

Run headless (kit + two assembly vignettes + validation + preview renders):
  blender -b --factory-startup --python tools/blender/grand_dojo/build_dojo_kit.py -- <project_root> [render_dir] [blend_out]
Run live (BlendRelay / Blender MCP): runpy.run_path(<this file>, run_name="dojo_kit_live")["build_live"]()
  builds into the DOJO_Kit* collections only (rebuilding replaces just those) and leaves other objects alone.
Brief: Documentation/03 - Gameplay Systems/Grand Dojo.md · look: Environment Art Direction.md
"""

import importlib.util
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

# ------------------------------------------------------------------ palette (sRGB hex, theme sheet)
PALETTE = {
    "Dojo_LacquerWood": "8E2620",
    "Dojo_Timber": "3A2418",
    "Dojo_Stone": "74757F",
    "Dojo_Paper": "E6CFB8",
    "Dojo_Glow": "FFD9A0",
    "Dojo_RoofTile": "33354F",
    "Dojo_FloorPlanks": "6A4530",
    "Dojo_Gold": "C9A45C",
    "Dojo_Plaster": "ECE4D6",
    "Dojo_Gravel": "8F8A84",
    "Dojo_PlasterGrey": "8C8A92",
}
EMISSIVE = {"Dojo_Glow": 0.85}   # lit paper: a warm glow, not a bloom (lighting pass)

KIT = "DOJO_Kit"
VIG_IN = "DOJO_Kit_VigInterior"
VIG_OUT = "DOJO_Kit_VigPavilion"

# Roof profile: distance out from the wall line -> height, 4 bends with an upturned lip.
ROOF_S = (0.0, 1.4, 2.6, 3.5, 4.2)
ROOF_Z = (0.0, -0.85, -1.45, -1.72, -1.62)
ROOF_T = 0.25
ROOF_SLOPE = 0.85 / 1.4


def _lin(hex_):
    c = [int(hex_[i:i + 2], 16) / 255.0 for i in (0, 2, 4)]
    return tuple(((x + 0.055) / 1.055) ** 2.4 if x > 0.04045 else x / 12.92 for x in c)


_HERE = os.path.dirname(os.path.abspath(__file__))
TEX_DIR = os.path.normpath(os.path.join(_HERE, "..", "..", "..", "assets", "materials", "textures", "grand_dojo"))
_spec = importlib.util.spec_from_file_location("dojo_textures", os.path.join(_HERE, "textures.py"))
_tex = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_tex)
TEXTURES = _tex.TEXTURES        # material -> (png stem, metres per tile)
WOOD = {"Dojo_LacquerWood", "Dojo_Timber", "Dojo_FloorPlanks"}
UNIQUE_UV = set()               # materials mapped once across the piece (banner cloth), filled by the props script
_configured = set()


def material(name):
    """glTF-safe Principled material: painted PNG -> Base Color (and Emission for Glow), else flat colour.
    Rebuilt once per run so a live rerun picks up new textures."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    if name in _configured:
        return m
    _configured.add(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    col = (*_lin(PALETTE[name]), 1.0)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = 0.85
    m.diffuse_color = col
    png = os.path.join(TEX_DIR, TEXTURES[name][0] + ".png") if name in TEXTURES else None
    tex = None
    if png and os.path.exists(png):
        img = bpy.data.images.load(png, check_existing=True)
        img.reload()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if name in EMISSIVE:
        bsdf.inputs["Emission Color"].default_value = col  # flat: ToonStyle takes the emission colour only
        bsdf.inputs["Emission Strength"].default_value = EMISSIVE[name]
    return m


def roof_z(s):
    s = max(0.0, s)
    for i in range(len(ROOF_S) - 1):
        if s <= ROOF_S[i + 1]:
            t = (s - ROOF_S[i]) / (ROOF_S[i + 1] - ROOF_S[i])
            return ROOF_Z[i] + (ROOF_Z[i + 1] - ROOF_Z[i]) * t
    return ROOF_Z[-1]


# ------------------------------------------------------------------ piece builder
class Piece:
    """Accumulates closed part shells (one material each) into one mesh."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.mats = []
        self.chamfer_scale = 1.0   # 0 makes a cheap far-distance variant (no bevels)

    def _mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def merge(self, tmp, m, face_mats=None):
        vmap = {v: self.bm.verts.new(v.co) for v in tmp.verts}
        for k, f in enumerate(tmp.faces):
            nf = self.bm.faces.new([vmap[v] for v in f.verts])
            nf.material_index = self._mi(face_mats(f) if face_mats else m)
        tmp.free()

    def box(self, x0, x1, y0, y1, z0, z1, m, chamfer=0.0, edges=None):
        """Axis-aligned block; `chamfer` bevels (one segment) all edges or those passing `edges(e)`."""
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        sx, sy, sz = x1 - x0, y1 - y0, z1 - z0
        if min(sx, sy, sz) <= 0:
            raise ValueError("%s: inverted box %s" % (self.name, (x0, x1, y0, y1, z0, z1)))
        for v in tmp.verts:
            v.co = Vector((x0 + (v.co.x + 0.5) * sx, y0 + (v.co.y + 0.5) * sy, z0 + (v.co.z + 0.5) * sz))
        if chamfer > 0 and self.chamfer_scale > 0:
            w = min(chamfer, 0.4 * min(sx, sy, sz))
            es = [e for e in tmp.edges if edges is None or edges(e)]
            bmesh.ops.bevel(tmp, geom=es, offset=w, offset_type="OFFSET", segments=1, profile=0.5,
                            affect="EDGES", clamp_overlap=True)
        self.merge(tmp, m)

    def prism(self, cx, cy, z0, z1, r0, r1, m, sides=8):
        """Upright n-gon prism/frustum with a flat face to the front."""
        tmp = bmesh.new()
        mtx = Matrix.Translation((cx, cy, (z0 + z1) / 2)) @ Matrix.Rotation(math.pi / sides, 4, "Z")
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=sides, radius1=r0, radius2=r1,
                              depth=z1 - z0, matrix=mtx)
        self.merge(tmp, m)

    def hexa(self, corners, m):
        """Closed 8-corner block: corners ordered bottom (4, ccw) then top (4, same order)."""
        tmp = bmesh.new()
        vs = [tmp.verts.new(c) for c in corners]
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            tmp.faces.new([vs[i] for i in f])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        self.merge(tmp, m)

    def taper_box(self, cx, cy, z0, z1, w0, d0, w1, d1, m):
        c = []
        for z, w, d in ((z0, w0, d0), (z1, w1, d1)):
            c += [(cx - w / 2, cy - d / 2, z), (cx + w / 2, cy - d / 2, z), (cx + w / 2, cy + d / 2, z), (cx - w / 2, cy + d / 2, z)]
        self.hexa(c, m)

    def beam_between(self, p0, p1, w, up, down, m):
        """Box along p0->p1 (not vertical), `w` wide, from `down` below to `up` above the line."""
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0).normalized()
        side = d.cross(Vector((0, 0, 1))).normalized()
        upv = side.cross(d).normalized()
        b =[p0 - side * w / 2 - upv * down, p1 - side * w / 2 - upv * down, p1 + side * w / 2 - upv * down, p0 + side * w / 2 - upv * down]
        t = [v + upv * (up + down) for v in b]
        self.hexa(b + t, m)

    def ridge_prism(self, pts, w, h, m):
        """Closed triangular prism following `pts` (a tile ridge lying on a roof): `w` wide at the
        base, `h` tall. One shell with shared vertices along its length, so a 3-segment ridge is
        ~20 triangles instead of three separate boxes (36). D50 performance pass."""
        tmp = bmesh.new()
        P = [Vector(p) for p in pts]
        rings = []
        for i, p in enumerate(P):
            a = P[max(i - 1, 0)]
            b = P[min(i + 1, len(P) - 1)]
            d = (b - a).normalized()
            side = d.cross(Vector((0, 0, 1))).normalized()
            upv = side.cross(d).normalized()
            rings.append([tmp.verts.new(p - side * w / 2), tmp.verts.new(p + side * w / 2), tmp.verts.new(p + upv * h)])
        for r0, r1 in zip(rings, rings[1:]):
            tmp.faces.new((r0[0], r1[0], r1[2], r0[2]))   # left slope
            tmp.faces.new((r0[2], r1[2], r1[1], r0[1]))   # right slope
            tmp.faces.new((r0[1], r1[1], r1[0], r0[0]))   # base (on the roof)
        tmp.faces.new(rings[0])
        tmp.faces.new(rings[-1][::-1])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        self.merge(tmp, m)

    def extrude_yz(self, pts, x0, x1, m):
        """Convex polygon given in (y, z), extruded along x."""
        tmp = bmesh.new()
        a = [tmp.verts.new((x0, y, z)) for y, z in pts]
        b = [tmp.verts.new((x1, y, z)) for y, z in pts]
        tmp.faces.new(a)
        tmp.faces.new(b[::-1])
        n = len(pts)
        for i in range(n):
            j = (i + 1) % n
            tmp.faces.new((a[i], b[i], b[j], a[j]))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        self.merge(tmp, m)

    def extrude_xz(self, pts, y0, y1, m):
        """Convex polygon given in (x, z) (a front profile), extruded along y."""
        tmp = bmesh.new()
        a = [tmp.verts.new((x, y0, z)) for x, z in pts]
        b = [tmp.verts.new((x, y1, z)) for x, z in pts]
        tmp.faces.new(a)
        tmp.faces.new(b[::-1])
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            tmp.faces.new((a[i], b[i], b[j], a[j]))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        self.merge(tmp, m)

    def prism_axis(self, centre, r0, r1, length, m, sides=12, axis="y"):
        """n-gon prism/frustum centred at `centre` along the x or y axis (discs, drums, gongs)."""
        tmp = bmesh.new()
        rot = Matrix.Rotation(math.pi / 2, 4, "X") if axis == "y" else Matrix.Rotation(math.pi / 2, 4, "Y")
        mtx = Matrix.Translation(centre) @ rot @ Matrix.Rotation(math.pi / sides, 4, "Z")
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=sides, radius1=r0, radius2=r1,
                              depth=length, matrix=mtx)
        self.merge(tmp, m)

    def blob(self, centre, radius, scale, m, seed, jitter=0.2, subdiv=1):
        """Faceted organic mass (leaf clumps, rocks, mountains): a jittered low icosphere."""
        import random
        rnd = random.Random(seed)
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
        for v in tmp.verts:
            k = 1.0 + rnd.uniform(-jitter, jitter)
            v.co = Vector((centre[0] + v.co.x * radius * scale[0] * k, centre[1] + v.co.y * radius * scale[1] * k,
                           centre[2] + v.co.z * radius * scale[2] * k))
        self.merge(tmp, m)

    def roof_grid(self, xs, ys, hfun, top_m, side_m, thick=ROOF_T):
        """Solid roof surface over a grid; cells split on the (i,j)-(i+1,j+1) diagonal (the hip line)."""
        tmp = bmesh.new()
        T = [[tmp.verts.new((x, y, hfun(x, y))) for y in ys] for x in xs]
        B = [[tmp.verts.new((x, y, hfun(x, y) - thick)) for y in ys] for x in xs]
        top = set()
        ni, nj = len(xs), len(ys)
        for i in range(ni - 1):
            for j in range(nj - 1):
                for tri in (((i, j), (i + 1, j), (i + 1, j + 1)), ((i, j), (i + 1, j + 1), (i, j + 1))):
                    top.add(tmp.faces.new([T[a][b] for a, b in tri]))
                    tmp.faces.new([B[a][b] for a, b in tri[::-1]])
        ring = [(i, 0) for i in range(ni - 1)] + [(ni - 1, j) for j in range(nj - 1)] + \
               [(i, nj - 1) for i in range(ni - 1, 0, -1)] + [(0, j) for j in range(nj - 1, 0, -1)]
        for k in range(len(ring)):
            (a, b), (c, d) = ring[k], ring[(k + 1) % len(ring)]
            tmp.faces.new((T[a][b], T[c][d], B[c][d], B[a][b]))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
        self.merge(tmp, None, face_mats=lambda f: top_m if f.normal.z > 0.35 else side_m)

    def finish(self, collection):
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        uv = bm.loops.layers.uv.new("UVMap")
        uniq = {}  # unique-UV materials (banners): front (x, z) projection normalised to that material's bounds
        for f in bm.faces:
            mname = self.mats[f.material_index]
            if mname in UNIQUE_UV:
                b = uniq.setdefault(mname, [1e9, -1e9, 1e9, -1e9])
                for v in f.verts:
                    b[0], b[1] = min(b[0], v.co.x), max(b[1], v.co.x)
                    b[2], b[3] = min(b[2], v.co.z), max(b[3], v.co.z)
        for f in bm.faces:
            if self.mats[f.material_index] in UNIQUE_UV:
                f.smooth = False
                b = uniq[self.mats[f.material_index]]
                for lp in f.loops:
                    co = lp.vert.co
                    lp[uv].uv = ((co.x - b[0]) / (b[1] - b[0]), (co.z - b[2]) / (b[3] - b[2]))
                continue
            # Metric box projection scaled to the material's tile size. Wood: grain (texture v) along the
            # face's longer side. Roof tiles: rows (texture v) run down the slope.
            f.smooth = False
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            mname = self.mats[f.material_index]
            tile = TEXTURES.get(mname, (None, 1.0))[1]
            pts = [(co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y)
                   for co in (lp.vert.co for lp in f.loops)]
            swap = False
            if mname in WOOD:
                eu = max(p[0] for p in pts) - min(p[0] for p in pts)
                ev = max(p[1] for p in pts) - min(p[1] for p in pts)
                swap = eu > ev * 1.05
            elif mname == "Dojo_RoofTile" and ax == 2:
                swap = abs(n.x) > abs(n.y)
            for lp, (a, b) in zip(f.loops, pts):
                lp[uv].uv = ((b, a) if swap else (a, b))
                lp[uv].uv = (lp[uv].uv[0] / tile, lp[uv].uv[1] / tile)
        me = bpy.data.meshes.new(self.name)
        bm.to_mesh(me)
        bm.free()
        for m in self.mats:
            me.materials.append(material(m))
        ob = bpy.data.objects.new(self.name, me)
        collection.objects.link(ob)
        return ob


# ------------------------------------------------------------------ edge filters
def _vertical(e):
    return abs((e.verts[0].co - e.verts[1].co).normalized().z) > 0.9


def _horizontal(e):
    return abs((e.verts[0].co - e.verts[1].co).normalized().z) < 0.1


# ------------------------------------------------------------------ pieces
def pillar(name, h, col):
    """8-sided red lacquer pillar on a stepped stone plinth, gold neck band, bracket capital."""
    p = Piece(name)
    big = h >= 8.0
    r = 0.55 if big else 0.42
    p.box(-r - 0.32, r + 0.32, -r - 0.32, r + 0.32, 0.0, 0.35, "Dojo_Stone", 0.07)
    p.box(-r - 0.16, r + 0.16, -r - 0.16, r + 0.16, 0.35, 0.7, "Dojo_Stone", 0.06)
    p.prism(0, 0, 0.7, 0.86, r + 0.1, r + 0.06, "Dojo_Timber")
    cap = 0.95 if big else 0.7
    top = h - cap
    p.prism(0, 0, 0.86, top - 0.36, r, r - 0.05, "Dojo_LacquerWood")
    p.prism(0, 0, top - 0.36, top - 0.22, r + 0.03, r + 0.03, "Dojo_Gold")
    p.prism(0, 0, top - 0.22, top, r - 0.05, r - 0.02, "Dojo_LacquerWood")
    # capital: tapered bearing block, crossed arms with cut-back undersides, flat bearing plate
    bw = 2 * r + 0.1
    z1 = top + cap * 0.38
    z2 = top + cap * 0.8
    p.taper_box(0, 0, top, z1, bw * 0.8, bw * 0.8, bw, bw, "Dojo_Timber")
    arm = bw * 2.0
    p.taper_box(0, 0, z1, z2, arm * 0.7, 0.42, arm, 0.42, "Dojo_Timber")
    p.taper_box(0, 0, z1, z2, 0.42, arm * 0.7, 0.42, arm, "Dojo_Timber")
    p.box(-bw * 0.65, bw * 0.65, -bw * 0.65, bw * 0.65, z2, h, "Dojo_Timber", 0.03, _horizontal)
    return p.finish(col)


def beam(name, length, m, depth=0.42, height=0.55):
    p = Piece(name)
    p.box(0.0, length, -depth / 2, depth / 2, 0.0, height, m, 0.04)
    for x0, x1, tip in ((-0.75, 0.0, -0.75), (length, length + 0.75, length + 0.75)):
        # beam-end nose: a shallower block with an angled underside and a gold end plate
        p.hexa([(x0, -depth * 0.4, height * 0.25), (x1, -depth * 0.4, height * 0.1 if x0 < 0 else height * 0.25),
                (x1, depth * 0.4, height * 0.1 if x0 < 0 else height * 0.25), (x0, depth * 0.4, height * 0.25),
                (x0, -depth * 0.4, height * 0.95), (x1, -depth * 0.4, height * 0.95),
                (x1, depth * 0.4, height * 0.95), (x0, depth * 0.4, height * 0.95)], m)
        px = tip - 0.04 if tip > 0 else tip
        p.box(px, px + 0.04, -depth * 0.42, depth * 0.42, height * 0.3, height * 0.9, "Dojo_Gold")
    return p.finish(col_for(name))


def bracket_stack(name):
    p = Piece(name)
    p.chamfer_scale = 0.0   # 7 m up under the eaves: bevels don't read there (D50)
    p.taper_box(0, 0, 0.0, 0.3, 0.45, 0.45, 0.6, 0.6, "Dojo_Timber")
    p.taper_box(0, 0, 0.3, 0.58, 1.2, 0.36, 1.7, 0.36, "Dojo_Timber")
    for x in (-0.65, 0.0, 0.65):
        p.box(x - 0.17, x + 0.17, -0.2, 0.2, 0.58, 0.8, "Dojo_Timber", 0.03)
    p.taper_box(0, 0, 0.8, 1.08, 2.2, 0.36, 2.7, 0.36, "Dojo_Timber")
    for x in (-1.15, -0.45, 0.45, 1.15):
        p.box(x - 0.17, x + 0.17, -0.2, 0.2, 1.08, 1.3, "Dojo_Gold" if abs(x) > 1 else "Dojo_Timber", 0.03)
    return p.finish(col_for(name))


def wall_bay(name, kind, width=4.0, height=4.0, detail=True):
    """Storey bay (default 4 x 4 m; the assembly makes other widths/heights to fit door spacing).
    Kinds: paper (shoji), window (lit lattice in paper), plaster (exterior: grey base band, white plaster
    with a timber band and stud through the middle), pwindow (a lit lattice window set in white plaster),
    door. Windows sit centred in the panel above the rail."""
    p = Piece(name)
    if not detail:  # far/high variant: no bevels, no lattice or battens
        p.chamfer_scale = 0.0
    hw = 2.3 if kind == "door" else width / 2
    H = height
    upper = kind.endswith("hi")            # exterior upper storeys: white plaster down to the sill
    kind = kind[:-2] if upper else kind
    if kind in ("window", "pwindow") and H < 3.9:
        kind = "paper" if kind == "window" else "plaster"
    exterior = kind in ("plaster", "pwindow")
    if exterior:
        p.chamfer_scale = 0.0   # outer facades are seen from the courtyard / overlook: no bevels (D50)
    frame = "Dojo_Timber" if exterior else "Dojo_LacquerWood"   # dark frames outside, red lacquer inside
    p.box(-hw, -hw + 0.15, 0.0, 0.3, 0.0, H, frame, 0.03, _vertical)
    p.box(hw - 0.15, hw, 0.0, 0.3, 0.0, H, frame, 0.03, _vertical)
    p.box(-hw, hw, -0.02, 0.32, H - 0.32, H, frame, 0.04, _horizontal)
    if kind == "door":
        # 4.0 x 3.5 opening framed by jambs, a lintel just under the head rail
        for x0, x1 in ((-2.3, -2.0), (2.0, 2.3)):
            p.box(x0, x1, -0.04, 0.3, 0.0, 3.5, "Dojo_LacquerWood", 0.03, _vertical)
        p.box(-hw, hw, -0.06, 0.3, 3.5, H - 0.32, "Dojo_LacquerWood", 0.04, _horizontal)
        p.box(-2.0, 2.0, 0.0, 0.3, -0.02, 0.06, "Dojo_Timber")  # threshold
        return p.finish(col_for(name))
    p.box(-hw + 0.15, hw - 0.15, 0.0, 0.3, 0.0, 0.3, "Dojo_Timber", 0.04, _horizontal)
    base = ("Dojo_Plaster" if upper else "Dojo_PlasterGrey") if exterior else "Dojo_Timber"
    p.box(-hw + 0.15, hw - 0.15, 0.12 if not upper else 0.18, 0.3, 0.3, 1.2, base)
    for x in ((-hw * 0.5, 0.0, hw * 0.5) if detail and not exterior else ()):  # wainscot battens
        p.box(x - 0.05, x + 0.05, 0.06, 0.12, 0.3, 1.2, "Dojo_Timber")
    if not upper:
        p.box(-hw + 0.15, hw - 0.15, -0.02, 0.3, 1.2, 1.36, frame, 0.03, _horizontal)
    else:
        p.box(-hw + 0.15, hw - 0.15, 0.18, 0.24, 1.2, 1.36, "Dojo_Plaster")
    z0, z1 = 1.36, H - 0.32
    if kind == "paper":
        p.box(-hw + 0.15, hw - 0.15, 0.2, 0.24, z0, z1, "Dojo_Paper")
        for x in (-hw * 0.31, hw * 0.31):
            p.box(x - 0.06, x + 0.06, 0.05, 0.24, z0, z1, "Dojo_LacquerWood")
        p.box(-hw + 0.15, hw - 0.15, 0.08, 0.2, z1 - 0.5, z1 - 0.42, "Dojo_Timber")
    elif kind == "plaster":
        zc = (z0 + z1) / 2
        p.box(-hw + 0.15, hw - 0.15, 0.18, 0.24, z0, z1, "Dojo_Plaster")
        p.box(-hw + 0.15, hw - 0.15, 0.02, 0.2, zc - 0.12, zc + 0.12, "Dojo_Timber", 0.02, _horizontal)  # nuki band
    else:
        wx = min(1.3, hw - 0.55)
        zc, half = (z0 + z1) / 2, 0.35 * (z1 - z0)
        wz0, wz1 = zc - half, zc + half
        p.box(-hw + 0.15, hw - 0.15, 0.2, 0.24, z0, z1, "Dojo_Plaster" if exterior else "Dojo_Paper")
        p.box(-wx, wx, 0.16, 0.2, wz0, wz1, "Dojo_Glow")
        for x0, x1, a, b in ((-wx - 0.12, -wx, wz0 - 0.12, wz1 + 0.12), (wx, wx + 0.12, wz0 - 0.12, wz1 + 0.12)):
            p.box(x0, x1, -0.03, 0.2, a, b, "Dojo_LacquerWood", 0.025)
        for a, b in ((wz0 - 0.12, wz0), (wz1, wz1 + 0.12)):
            p.box(-wx, wx, -0.03, 0.2, a, b, "Dojo_LacquerWood", 0.025)
        simple = True   # owner: one calm lattice everywhere (3 x 2), matching every storey and building
        for i in (range(2, 5, 2) if simple else range(1, 6)):  # kumiko lattice
            x = -wx + i * (2 * wx / 6)
            p.box(x - 0.03, x + 0.03, 0.06, 0.16, wz0, wz1, "Dojo_Timber")
        for i in ((2,) if simple else range(1, 4)):
            z = wz0 + i * ((wz1 - wz0) / 4)
            p.box(-wx, wx, 0.06, 0.16, z - 0.03, z + 0.03, "Dojo_Timber")
    return p.finish(col_for(name))


def railing(name, length):
    """1 m railing: capped end posts, top rail (kasagi), mid and bottom rails, short struts."""
    p = Piece(name)
    for x in (0.0, length):
        p.box(x - 0.11, x + 0.11, -0.11, 0.11, 0.0, 1.12, "Dojo_LacquerWood", 0.025, _vertical)
        p.taper_box(x, 0, 1.12, 1.2, 0.3, 0.3, 0.26, 0.26, "Dojo_Timber")
        p.taper_box(x, 0, 1.2, 1.36, 0.22, 0.22, 0.06, 0.06, "Dojo_Gold")
    p.box(-0.06, length + 0.06, -0.1, 0.1, 0.92, 1.04, "Dojo_LacquerWood", 0.025, _horizontal)
    p.box(0.11, length - 0.11, -0.05, 0.05, 0.54, 0.62, "Dojo_LacquerWood")
    p.box(0.11, length - 0.11, -0.06, 0.06, 0.06, 0.16, "Dojo_LacquerWood")
    n = max(1, int(round(length / 1.5)))
    for i in range(1, n):
        x = i * length / n
        p.box(x - 0.045, x + 0.045, -0.045, 0.045, 0.62, 0.92, "Dojo_LacquerWood")
        p.box(x - 0.045, x + 0.045, -0.045, 0.045, 0.16, 0.54, "Dojo_LacquerWood")
    return p.finish(col_for(name))


def stair(name, width, run, rise, tread, side, target=0.3, open_=False):
    """Steps over the greybox ramp footprint with angled side stringers. open_: timber stairs as treads and
    risers between deep stringers (no solid mass underneath); otherwise solid stepped masonry."""
    p = Piece(name)
    n = max(1, int(math.ceil(rise / target - 1e-6)))
    h, d = rise / n, run / n
    for i in range(n):
        if open_:
            top = (i + 1) * h
            p.box(-width / 2, width / 2, i * d - 0.03, (i + 1) * d, top - 0.07, top, tread, 0.02, _horizontal)  # tread
            p.box(-width / 2 + 0.05, width / 2 - 0.05, i * d - 0.03, i * d + 0.02, top - h, top - 0.07, side)     # riser
        else:
            p.box(-width / 2, width / 2, i * d, (i + 1) * d, 0.0, (i + 1) * h, tread, 0.03, _horizontal)
    y0 = min(run, 0.7 * run / rise)
    pts = [(0.0, 0.0), (0.0, h + 0.15), (run, rise + 0.15), (run, max(0.0, rise - 0.7)), (y0, 0.0)]
    if rise <= 0.7:
        pts = [(0.0, 0.0), (0.0, h + 0.15), (run, rise + 0.15), (run, 0.0)]
    for sx in (-1, 1):
        x0 = sx * width / 2
        p.extrude_yz(pts, min(x0, x0 + sx * 0.22), max(x0, x0 + sx * 0.22), side)
    if open_ and rise > 2.0:  # a centre carriage beam under long timber stairs
        p.beam_between((0, 0.4, 0.0), (0, run - 0.2, rise - 0.3), 0.3, 0.0, 0.3, "Dojo_Timber")
    return p.finish(col_for(name))


def stair_rail(name, run, rise, post_every=2.0):
    """Sloped dojo railing for a stair side, rising along +Y from the origin (the stair's bottom edge):
    capped newel posts at both ends, intermediate posts, a sloped top rail (kasagi) and mid rail."""
    p = Piece(name)
    n = max(1, int(round(run / post_every)))
    for i in range(n + 1):
        y = i * run / n
        z = rise * y / run
        newel = i in (0, n)
        hw = 0.13 if newel else 0.08
        p.box(-hw, hw, y - hw, y + hw, z - (0.1 if newel else 0.0), z + 1.12, "Dojo_LacquerWood", 0.02, _vertical)
        if newel:
            p.taper_box(0, y, z + 1.12, z + 1.2, 0.34, 0.34, 0.28, 0.28, "Dojo_Timber")
            p.taper_box(0, y, z + 1.2, z + 1.38, 0.24, 0.24, 0.06, 0.06, "Dojo_Gold")
    p.beam_between((0, 0.0, 1.0), (0, run, rise + 1.0), 0.18, 0.06, 0.06, "Dojo_LacquerWood")
    p.beam_between((0, 0.0, 0.58), (0, run, rise + 0.58), 0.1, 0.04, 0.04, "Dojo_LacquerWood")
    return p.finish(col_for(name))


def deck(name, length, depth, sides):
    """Plank deck, top at z 0, inner edge on y 0, running +Y; red fascia on `sides` ('front','left','right')."""
    p = Piece(name)
    p.box(-length / 2, length / 2, 0.0, depth, -0.3, 0.0, "Dojo_FloorPlanks", 0.03, _horizontal)
    if "front" in sides:
        p.box(-length / 2, length / 2, -0.22, 0.04, -0.62, 0.06, "Dojo_LacquerWood", 0.03, _horizontal)
    for sx, key in ((-1, "left"), (1, "right")):
        if key in sides:
            x = sx * length / 2
            p.box(min(x, x + sx * 0.22), max(x, x + sx * 0.22), -0.22, depth, -0.62, 0.06, "Dojo_LacquerWood", 0.03, _horizontal)
    n = max(2, int(round(length)))
    for i in range(n):
        x = -length / 2 + (i + 0.5) * length / n
        p.box(x - 0.1, x + 0.1, 0.04, depth, -0.55, -0.3, "Dojo_Timber")
    return p.finish(col_for(name))


def roof_eave(name, length=4.0):
    p = Piece(name)
    p.roof_grid([0.0, length], [-s for s in ROOF_S], lambda x, y: roof_z(-y), "Dojo_RoofTile", "Dojo_Timber")
    # tile ridges on the lower sweep (rows modelled at the eaves only)
    k = int(round(length / 0.5))
    for i in range(k):
        x = (i + 0.5) * length / k
        # one continuous ridge per row (was three separate boxes, D50)
        p.ridge_prism([(x, -s, roof_z(s)) for s in (2.1, 2.6, 3.5, 4.15)], 0.16, 0.09, "Dojo_RoofTile")
    # rafter tails under the sweep
    for i in range(k):
        x = (i + 0.5) * length / k
        a, b = 2.0, 3.55
        p.beam_between((x, -a, roof_z(a) - ROOF_T), (x, -b, roof_z(b) - ROOF_T), 0.14, 0.02, 0.16, "Dojo_Timber")
    return p.finish(col_for(name))


def roof_corner(name):
    """Hip corner, wall corner at the origin, covering x 0..4.2 (out the side) and y -4.2..0 (out the front)."""
    p = Piece(name)
    smax = ROOF_S[-1]
    lift = lambda x, y: 0.55 * ((x / smax) * (-y / smax)) ** 2
    p.roof_grid(list(ROOF_S), [-s for s in ROOF_S], lambda x, y: roof_z(max(x, -y)) + lift(x, y),
                "Dojo_RoofTile", "Dojo_Timber")
    # hip rib up the diagonal to the upturned tip
    pts = [(s, -s, roof_z(s) + lift(s, -s)) for s in ROOF_S]
    for a, b in zip(pts, pts[1:]):
        p.beam_between(a, b, 0.26, 0.16, 0.0, "Dojo_Timber")
    tip = pts[-1]
    p.beam_between(tip, (tip[0] + 0.35, tip[1] - 0.35, tip[2] + 0.45), 0.2, 0.14, 0.0, "Dojo_Gold")
    return p.finish(col_for(name))


def roof_slope(name, length=4.0, run=4.0):
    p = Piece(name)
    p.roof_grid([0.0, length], [run, 0.0], lambda x, y: y * ROOF_SLOPE, "Dojo_RoofTile", "Dojo_Timber")
    return p.finish(col_for(name))


def roof_pyramid(name, size=8.0):
    """Hip cap over a square, base at z 0 on the wall line ring, same pitch as the eave/slope."""
    p = Piece(name)
    h = size / 2 * ROOF_SLOPE
    tmp = bmesh.new()
    s = size / 2
    base = [tmp.verts.new(c) for c in ((-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0))]
    apex = tmp.verts.new((0, 0, h))
    tmp.faces.new(base[::-1])
    for i in range(4):
        tmp.faces.new((base[i], base[(i + 1) % 4], apex))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces)
    p.merge(tmp, None, face_mats=lambda f: "Dojo_RoofTile" if f.normal.z > 0.35 else "Dojo_Timber")
    for c in ((-s, -s), (s, -s), (s, s), (-s, s)):
        p.beam_between((c[0], c[1], 0.0), (0, 0, h), 0.3, 0.18, 0.0, "Dojo_Timber")
    return p.finish(col_for(name))


def ridge(name, length=4.0):
    p = Piece(name)
    p.box(0.0, length, -0.32, 0.32, 0.0, 0.42, "Dojo_RoofTile", 0.05, _horizontal)
    p.box(0.0, length, -0.18, 0.18, 0.42, 0.6, "Dojo_Timber", 0.03, _horizontal)
    return p.finish(col_for(name))


def finial(name):
    """Angular ridge-end/apex ornament: stepped base and an upswept horn pair."""
    p = Piece(name)
    p.taper_box(0, 0, 0.0, 0.35, 0.9, 0.9, 0.6, 0.6, "Dojo_Timber")
    p.prism(0, 0, 0.35, 0.55, 0.22, 0.22, "Dojo_Gold")
    p.prism(0, 0, 0.55, 1.4, 0.16, 0.02, "Dojo_Gold")
    for sx in (-1, 1):
        p.beam_between((sx * 0.2, 0, 0.3), (sx * 0.75, 0, 0.95), 0.16, 0.1, 0.0, "Dojo_Timber")
    return p.finish(col_for(name))


# ------------------------------------------------------------------ kit + vignettes
_COLS = {}


def col_for(_name):
    return _COLS["current"]


def build_kit(col):
    """One of each piece, laid out in four review rows."""
    _COLS["current"] = col
    rows = [
        [lambda: pillar("DOJO_Pillar_Hall_16m", 16.0, col), lambda: pillar("DOJO_Pillar_Gate_8m", 8.0, col),
         lambda: pillar("DOJO_Pillar_Storey_4m6", 4.6, col), lambda: bracket_stack("DOJO_Bracket_Stack"),
         lambda: beam("DOJO_Beam_Tie_4m", 4.0, "Dojo_LacquerWood"), lambda: beam("DOJO_Beam_Tie_8m", 8.0, "Dojo_LacquerWood"),
         lambda: beam("DOJO_Beam_Timber_8m", 8.0, "Dojo_Timber", 0.5, 0.65)],
        [lambda: wall_bay("DOJO_WallBay_Paper", "paper"), lambda: wall_bay("DOJO_WallBay_Window", "window"),
         lambda: wall_bay("DOJO_WallBay_Door", "door"), lambda: railing("DOJO_Railing_6m", 6.0),
         lambda: railing("DOJO_Railing_4m", 4.0), lambda: railing("DOJO_Railing_2m", 2.0)],
        [lambda: stair("DOJO_Stair_Floor", 6.0, 3.0, 1.0, "Dojo_FloorPlanks", "Dojo_LacquerWood", 0.25),
         lambda: stair("DOJO_Stair_Balcony", 3.0, 8.0, 4.5, "Dojo_FloorPlanks", "Dojo_LacquerWood"),
         lambda: stair("DOJO_Stair_Dais", 10.0, 2.0, 1.5, "Dojo_Stone", "Dojo_Stone"),
         lambda: stair("DOJO_Stair_Court", 16.0, 4.5, 1.5, "Dojo_Stone", "Dojo_Stone"),
         lambda: deck("DOJO_Balcony_Slab_4m", 4.0, 6.0, ("front",)),
         lambda: deck("DOJO_Landing_3m", 3.0, 3.0, ("front", "left", "right"))],
        [lambda: roof_eave("DOJO_Roof_Eave_4m"), lambda: roof_corner("DOJO_Roof_Eave_Corner"),
         lambda: roof_slope("DOJO_Roof_Slope_4m"), lambda: ridge("DOJO_Roof_Ridge_4m"),
         lambda: roof_pyramid("DOJO_Roof_Pyramid_8m"), lambda: finial("DOJO_Roof_Finial")],
    ]
    pieces = []
    for r, row in enumerate(rows):
        x = 0.0
        for make in row:
            ob = make()
            bpy.context.view_layer.update() if bpy.context.view_layer else None
            xs = [v.co.x for v in ob.data.vertices]
            ob.location = (x - min(xs), 30.0 + r * 16.0, 0.0)
            ob["kit_row"] = r
            x += (max(xs) - min(xs)) + 3.0
            pieces.append(ob)
    return pieces


def _inst(col, src, loc, rot_deg=0.0, name=None):
    ob = bpy.data.objects.new(name or ("VIG_" + src.name), src.data)
    ob.location = loc
    ob.rotation_euler = (0.0, 0.0, math.radians(rot_deg))
    col.objects.link(ob)
    return ob


def build_vignettes(kit, col_in, col_out):
    k = {o.name: o for o in kit}
    _COLS["current"] = col_in
    # Interior: two pillar bays of the side balcony (wall at y 6, balcony inner edge y 0, pillars 1 m behind it).
    p = Piece("VIG_Floor")
    p.box(-14.0, 12.0, -10.0, 6.0, -0.3, 0.0, "Dojo_FloorPlanks")
    p.box(-14.0, 12.0, -10.0, -6.0, 0.0, 1.0, "Dojo_FloorPlanks", 0.03, _horizontal)  # edge of the +1 m fighting floor
    p.finish(col_in)
    for x, kind in ((-10, "Paper"), (-6, "Window"), (-2, "Paper"), (2, "Door"), (6, "Paper"), (10, "Window")):
        _inst(col_in, k["DOJO_WallBay_" + kind], (x, 6.0, 0.0))
    for z, kinds in ((4.5, ("Window", "Paper", "Window", "Paper", "Window", "Paper")), (8.5, ("Paper",) * 6)):
        for x, kind in zip((-10, -6, -2, 2, 6, 10), kinds):
            _inst(col_in, k["DOJO_WallBay_" + kind], (x, 6.0, z))
    for x in (-10, -6, -2, 2, 6, 10):
        _inst(col_in, k["DOJO_Balcony_Slab_4m"], (x, 0.0, 4.5))
    for x in (-8.0, 0.0, 8.0):
        _inst(col_in, k["DOJO_Pillar_Hall_16m"], (x, 1.0, 0.0))
    for x in (-8.0, 0.0):
        _inst(col_in, k["DOJO_Beam_Tie_8m"], (x, 1.0, 3.35))
        _inst(col_in, k["DOJO_Beam_Timber_8m"], (x, 1.0, 12.4))
    for x0, length in ((-11.0, 6), (-3.0, 6), (5.0, 6)):
        _inst(col_in, k["DOJO_Railing_%dm" % length], (x0, -0.1, 4.5))
    _inst(col_in, k["DOJO_Stair_Balcony"], (-13.0, -1.5, 0.0), -90.0)
    _inst(col_in, k["DOJO_Landing_3m"], (-3.5, -3.0, 4.5))
    _inst(col_in, k["DOJO_Stair_Floor"], (0.0, -6.0, 0.0), 180.0)

    # Exterior: an 8 x 8 m pavilion on a stone podium (the gate/wing family of the concept).
    _COLS["current"] = col_out
    ox = 40.0
    p = Piece("VIG_Podium")
    p.box(ox - 30.0, ox + 30.0, -30.0, 30.0, -1.8, -1.5, "Dojo_Stone")
    p.box(ox - 6.0, ox + 6.0, -6.0, 6.0, -1.5, 0.0, "Dojo_Stone", 0.08, _horizontal)
    p.finish(col_out)
    _inst(col_out, k["DOJO_Stair_Dais"], (ox, -8.0, -1.5))
    for i in (-1, 0, 1):  # pillars on the 8 ring points (corners + mid-sides)
        for j in (-1, 0, 1):
            if i or j:
                _inst(col_out, k["DOJO_Pillar_Storey_4m6"], (ox + 4 * i, 4 * j, 0.0))
    # Walls 0..4, tie beams 4..4.55, pillar capitals to 4.6, bracket stacks (pillars + mid-bay)
    # 4.6..5.9 carry the eave, whose wall-line top edge sits at 6.1 (stack tops stay inside the slab).
    eave_z = 6.1
    for rot in (0, 90, 180, 270):
        R = Matrix.Rotation(math.radians(rot), 3, "Z")
        for bx, kind in ((-2.0, "Window"), (2.0, "Paper" if rot else "Window")):
            pos = R @ Vector((bx, -4.0, 0.0))
            _inst(col_out, k["DOJO_WallBay_" + kind], (ox + pos.x, pos.y, 0.0), rot)
            _inst(col_out, k["DOJO_Bracket_Stack"], (ox + pos.x, pos.y, 4.55), rot)
        for bx in (-4.0, 0.0):
            pos = R @ Vector((bx, -4.0, 0.0))
            _inst(col_out, k["DOJO_Beam_Tie_4m"], (ox + pos.x, pos.y, 4.0), rot)
            _inst(col_out, k["DOJO_Roof_Eave_4m"], (ox + pos.x, pos.y, eave_z), rot)
            if bx == 0.0:  # mid-side pillar; corner pillars keep just their capital (arms would pierce the hip)
                _inst(col_out, k["DOJO_Bracket_Stack"], (ox + pos.x, pos.y, 4.6), rot)
        pos = R @ Vector((4.0, -4.0, 0.0))
        _inst(col_out, k["DOJO_Roof_Eave_Corner"], (ox + pos.x, pos.y, eave_z), rot)
    _inst(col_out, k["DOJO_Roof_Pyramid_8m"], (ox, 0.0, eave_z))
    _inst(col_out, k["DOJO_Roof_Finial"], (ox, 0.0, eave_z + 4.0 * ROOF_SLOPE - 0.15))
    for gx in (-4.0, 4.0):  # gate: pillars, one beam, ridge cap with end finials
        _inst(col_out, k["DOJO_Pillar_Gate_8m"], (ox + gx, -16.0, -1.5))
    _inst(col_out, k["DOJO_Beam_Timber_8m"], (ox - 4.0, -16.0, 6.5))
    for gx in (-4.0, 0.0):
        _inst(col_out, k["DOJO_Roof_Ridge_4m"], (ox + gx, -16.0, 7.15))
    for gx, rot in ((-4.4, 180.0), (4.4, 0.0)):
        _inst(col_out, k["DOJO_Roof_Finial"], (ox + gx, -16.0, 7.5), rot)
    for x0 in (-11.0, 7.0):
        _inst(col_out, k["DOJO_Railing_4m"], (ox + x0, -6.6, 0.0))


# ------------------------------------------------------------------ validation
BUDGET = {"DOJO_Pillar": 1200, "DOJO_Beam": 400, "DOJO_Bracket": 600, "DOJO_WallBay": 1200, "DOJO_Railing": 900,
          "DOJO_Stair": 1500, "DOJO_Balcony": 500, "DOJO_Landing": 500, "DOJO_Roof": 2500}


def validate(kit):
    report = {"pieces": {}, "problems": [], "tris_total": 0}
    for ob in kit:
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        tris = sum(len(f.verts) - 2 for f in bm.faces)
        nonman = sum(1 for e in bm.edges if not e.is_manifold)
        loose = sum(1 for v in bm.verts if not v.link_faces)
        zero = sum(1 for f in bm.faces if f.calc_area() < 1e-7)
        bm.free()
        budget = next((b for pre, b in BUDGET.items() if ob.name.startswith(pre)), 1000)
        mats = [m.name for m in ob.data.materials]
        report["pieces"][ob.name] = {"tris": tris, "budget": budget, "mats": mats}
        report["tris_total"] += tris
        for bad, label in ((tris > budget, "over budget"), (nonman, "non-manifold edges %d" % nonman),
                           (loose, "loose verts %d" % loose), (zero, "zero-area faces %d" % zero),
                           ("UVMap" not in ob.data.uv_layers, "no UVMap"),
                           (any(not m.startswith("Dojo_") for m in mats), "material names"),
                           (any(abs(s - 1) > 1e-6 for s in ob.scale), "scale")):
            if bad:
                report["problems"].append("%s: %s" % (ob.name, label))
    return report


# ------------------------------------------------------------------ preview renders
def _camera(name, loc, target, lens=35.0, ortho=0.0):
    cam = bpy.data.cameras.new(name)
    cam.lens = lens
    cam.clip_end = 600.0
    if ortho:
        cam.type = "ORTHO"
        cam.ortho_scale = ortho
    ob = bpy.data.objects.new(name, cam)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    ob.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    return ob


def setup_workbench():
    """Preview look shared by the kit and props renders: textured Workbench, cavity, outlines."""
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    sh = scene.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_shadows = True
    sh.shadow_intensity = 0.35
    sh.show_cavity = True
    sh.cavity_type = "WORLD"
    sh.show_object_outline = True
    sh.object_outline_color = (0.05, 0.03, 0.03)
    sh.background_type = "VIEWPORT"
    sh.background_color = (0.3, 0.3, 0.36)
    scene.display.light_direction = (-0.45, -0.6, 0.66)
    scene.render.resolution_x, scene.render.resolution_y = 1800, 1000
    bpy.context.view_layer.update()


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    setup_workbench()
    shots = {}
    names = ("kit_row1_pillars_beams", "kit_row2_walls_railings", "kit_row3_stairs_decks", "kit_row4_roofs")
    kit_col = bpy.data.collections[KIT]
    solo = {}  # shot -> kit row shown alone (vignettes and other rows hidden)
    for r, name in enumerate(names):  # frame each kit row from its bounds, front three-quarter
        solo[name] = r
        pts = [o.matrix_world @ Vector(c) for o in kit_col.objects if o.get("kit_row") == r for c in o.bound_box]
        lo = Vector([min(p[i] for p in pts) for i in range(3)])
        hi = Vector([max(p[i] for p in pts) for i in range(3)])
        c = (lo + hi) / 2
        w = max(hi.x - lo.x, (hi.z - lo.z) * 1.8)
        d = 1.0 * w
        shots[name] = (tuple(c + Vector((0.0, -d, d * 0.22))), tuple(c), 35.0, 0.0)
    shots.update({
        "interior_eye_level": ((4, -21, 3.2), (-1, 4, 5.5), 24.0, 0.0),
        "interior_three_quarter": ((16, -22, 11), (-2, 3, 4.5), 24.0, 0.0),
        "pavilion_three_quarter": ((62, -30, 9), (40, -4, 3.0), 28.0, 0.0),
        "pavilion_eave_closeup": ((49, -12, 3.2), (44, -4, 5.0), 28.0, 0.0),
    })
    written = []
    for name, (loc, target, lens, ortho) in shots.items():
        row = solo.get(name)
        for o in bpy.data.objects:
            if o.type == "MESH":
                o.hide_render = row is not None and o.get("kit_row") != row
        cam = _camera("CAM_" + name, loc, target, lens, ortho)
        scene.camera = cam
        scene.render.filepath = os.path.join(out_dir, "%s.png" % name)
        bpy.ops.render.render(write_still=True)
        written.append(scene.render.filepath)
        bpy.data.objects.remove(cam)
    return written


# ------------------------------------------------------------------ entry points
def _fresh_collection(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    for ob in list(col.objects):
        me = ob.data if ob.type == "MESH" else None
        bpy.data.objects.remove(ob)
        if me is not None and me.users == 0:
            bpy.data.meshes.remove(me)
    return col


def build_all():
    # vignettes first (they hold instances of kit meshes), then the kit
    col_in, col_out = _fresh_collection(VIG_IN), _fresh_collection(VIG_OUT)
    kit_col = _fresh_collection(KIT)
    kit = build_kit(kit_col)
    build_vignettes(kit, col_in, col_out)
    for m in list(bpy.data.materials):  # drop our own unused materials (e.g. names from an older run)
        if m.name.startswith("Dojo_") and m.users == 0:
            bpy.data.materials.remove(m)
    return kit


def build_live():
    """Entry for a live session (BlendRelay execute_blender_python)."""
    kit = build_all()
    return validate(kit)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    project = args[0] if args else os.getcwd()
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob)
    kit = build_all()
    report = validate(kit)
    if len(args) > 1:
        report["renders"] = render(args[1])
    if len(args) > 2:
        bpy.ops.wm.save_as_mainfile(filepath=args[2])
        report["blend"] = args[2]
    print("DOJO_KIT_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
