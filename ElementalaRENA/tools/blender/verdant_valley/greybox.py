"""Verdant Valley greybox: the gameplay blockout of the reworked valley at real size.

A cliff-ringed bowl with a river down its west side, a giant tree on the east rise and a boulder shelf
under the west cliff. Flat-coloured GB_* meshes, plus empties Godot reads as markers: SPAWN_DUEL/FFA/TEAM,
VIEW_* reachability probes, HAZARD_Boulder_##, GRASS_## patches and RIVER_## (the river's centre line,
upstream first: the only definition of its course, shared with VerdantValleyBuilder).

All numbers are in GODOT coordinates (x east, y up, z south, metres), converted in to_blender().

Run:
  blender -b --factory-startup --python tools/blender/verdant_valley/greybox.py -- <project_root> [render_dir]
Brief: Documentation/03 - Gameplay Systems/Verdant Valley.md
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector, noise

# ------------------------------------------------------------------ layout (Godot coordinates)
CLIFF_FOOT = [(-7.2, -40.0), (14.0, -38.8), (27.6, -28.4), (33.6, -11.6), (32.0, 8.4), (23.2, 25.2), (8.0, 36.0),
              (-10.8, 36.4), (-28.0, 27.2), (-37.6, 11.6), (-39.6, -9.6), (-32.8, -26.8), (-21.2, -36.4)]
CLIFF_RUN, CLIFF_TOP = 2.5, 16.0      # the cliff climbs its full height within this many metres
# The cliff face itself: the bowl's foot line opened at the south-west, where the river leaves by a gorge.
CLIFF_LINE = [(-30.0, 58.0), (-27.5, 40.0)] + CLIFF_FOOT[8:] + CLIFF_FOOT[:8] + [(-14.0, 38.5), (-18.0, 58.0)]
PLATEAU = 14.0
GRID_HALF = 58
WATER_Y, BED_Y = -0.5, -1.4
BED_HALF, BANK_HALF = 2.0, 4.2        # river bed half width; bank meets the meadow (32 degrees, walkable)
WATER_HALF = 3.7                      # water sheet tucks just under the banks
POOL = (-5.0, -35.0, 7.0, 4.0)        # x, z, radii of the bed
TREE = (20.4, -4.4)
TREE_RISE, TREE_RISE_R = 1.2, 11.0
TRUNK_R, PLATFORM_R, PLATFORM_Y = 2.2, 4.6, 5.0
ROOT_LEN, ROOT_W = 8.5, 3.8
SHELF_Y = 4.0
SHELF = (-40.0, -29.0, -13.0, 7.0)    # x0, x1, z0, z1
SHELF_RAMP = 8.0
RAIL_T, RAIL_H = 0.35, 1.0
BOULDERS = ((-31.0, -9.0), (-31.0, -3.0), (-31.0, 3.0))
ROCKS = ((-8.0, -7.0, 1.7, 2.4), (8.0, 7.0, 1.7, 2.4), (5.0, -17.0, 1.8, 1.1), (-5.0, 17.0, 1.8, 1.1))
GRASS = ((11.6, 23.0), (11.6, -23.0))
TREES = ((27.0, 17.0), (19.0, 26.5), (-15.0, 30.0), (-24.0, 24.5), (-34.5, -19.0), (-26.0, -29.0),
         (12.0, -34.0), (21.0, -29.0), (28.5, -20.0), (3.0, 33.0))

COLOURS = {"GB_Floor": (0.36, 0.5, 0.26), "GB_Bed": (0.45, 0.38, 0.28), "GB_Wall": (0.46, 0.46, 0.44), "GB_Stair": (0.62, 0.53, 0.36),
           "GB_Cover": (0.56, 0.55, 0.52), "GB_Terrace": (0.55, 0.5, 0.42), "GB_Landmark": (0.4, 0.27, 0.17),
           "GB_Leaf": (0.2, 0.4, 0.2), "GB_Water": (0.2, 0.52, 0.72), "GB_Hazard": (0.75, 0.42, 0.2)}

_mats, _count = {}, {}


def to_blender(x, y, z):
    return Vector((x, -z, y))


def mat(name):
    if name not in _mats:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*COLOURS[name], 1.0)
        bsdf.inputs["Roughness"].default_value = 0.9
        m.diffuse_color = (*COLOURS[name], 1.0)
        _mats[name] = m
    return _mats[name]


# ------------------------------------------------------------------ curves and heights

def bezier(p0, p1, p2, p3, n):
    out = []
    for i in range(n):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3
        out.append(tuple(a * p0[k] + b * p1[k] + c * p2[k] + d * p3[k] for k in (0, 1)))
    return out


RIVER = (bezier((-5.0, -35.0), (-10.0, -24.4), (-24.0, -20.4), (-20.8, -6.4), 10)
         + bezier((-20.8, -6.4), (-18.0, 5.6), (-14.0, 12.0), (-20.0, 32.0), 12)
         + bezier((-20.0, 32.0), (-21.5, 37.0), (-23.0, 44.0), (-24.0, 57.0), 5) + [(-24.0, 57.0)])


def closest_on(points, x, z, closed=False):
    """(distance, segment index, fraction) to a polyline."""
    best = (1e9, 0, 0.0)
    for i in range(len(points) if closed else len(points) - 1):
        ax, az = points[i]
        bx, bz = points[(i + 1) % len(points)]
        dx, dz = bx - ax, bz - az
        t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))
        d = math.hypot(x - ax - dx * t, z - az - dz * t)
        if d < best[0]:
            best = (d, i, t)
    return best


def river_at_z(z):
    """Centre point and unit direction of the river where it crosses this z."""
    for a, b in zip(RIVER, RIVER[1:]):
        if a[1] <= z <= b[1]:
            t = (z - a[1]) / (b[1] - a[1])
            length = math.hypot(b[0] - a[0], b[1] - a[1])
            return (a[0] + (b[0] - a[0]) * t, z), ((b[0] - a[0]) / length, (b[1] - a[1]) / length)
    raise ValueError(z)


def inside_bowl(x, z):
    hit = False
    for i in range(len(CLIFF_FOOT)):
        (ax, az), (bx, bz) = CLIFF_FOOT[i], CLIFF_FOOT[i - 1]
        if (az > z) != (bz > z) and x < (bx - ax) * (z - az) / (bz - az) + ax:
            hit = not hit
    return hit


def height(x, z):
    h = noise.noise(Vector((x * 0.06, z * 0.06, 3.0))) * 0.35
    h *= min(1.0, math.hypot(x, z) / 18.0)                       # calm centre
    rise = max(0.0, 1.0 - math.hypot(x - TREE[0], z - TREE[1]) / TREE_RISE_R)
    h += TREE_RISE * min(1.0, rise * 1.6)
    river = closest_on(RIVER, x, z)[0]
    pool = (math.hypot((x - POOL[0]) / POOL[2], (z - POOL[1]) / POOL[3]) - 1.0) * POOL[3] + BED_HALF
    wet = min(river, pool)
    if z < 0.0 and not inside_bowl(x, z):                        # the pool never cuts into the north cliff
        return h
    if wet < BANK_HALF:
        h = BED_Y + (h - BED_Y) * max(0.0, (wet - BED_HALF) / (BANK_HALF - BED_HALF))
    return h


# ------------------------------------------------------------------ mesh helpers

def _object(role, bm, *materials, exact_name=False):
    _count[role] = _count.get(role, 0) + 1
    name = role if exact_name else "%s_%02d" % (role, _count[role])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in materials:
        me.materials.append(mat(m))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def prism(role, points, y_base, tops, material):
    """Solid over a Godot xz polygon; one top height, or one per point for slopes."""
    if not isinstance(tops, (list, tuple)):
        tops = [tops] * len(points)
    bm = bmesh.new()
    low = [bm.verts.new(to_blender(x, y_base, z)) for x, z in points]
    high = [bm.verts.new(to_blender(x, t, z)) for (x, z), t in zip(points, tops)]
    bm.faces.new(low)
    bm.faces.new(high[::-1])
    for i in range(len(points)):
        j = (i + 1) % len(points)
        bm.faces.new((low[i], low[j], high[j], high[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _object(role, bm, material)


def ring(cx, cz, r, n=8):
    return [(cx + r * math.cos(math.tau * (i + 0.5) / n), cz + r * math.sin(math.tau * (i + 0.5) / n)) for i in range(n)]


def ramp(role, x0, x1, z_top, z_foot, top, foot):
    """Slope along z with a raised edge on both sides, so it is entered from its foot, never over a knee-high side."""
    prism(role, [(x0, z_top), (x1, z_top), (x1, z_foot), (x0, z_foot)], -1.0, [top, top, foot, foot], "GB_Stair")
    for a, b in ((x0, x0 + RAIL_T), (x1 - RAIL_T, x1)):
        prism("GB_Rail", [(a, z_top), (b, z_top), (b, z_foot), (a, z_foot)], -1.0,
              [top + RAIL_H, top + RAIL_H, foot + RAIL_H, foot + RAIL_H], "GB_Cover")


def rock(role, x, z, r, h, material, base):
    """A tapered seven-sided stone."""
    bm = bmesh.new()
    low = [bm.verts.new(to_blender(px, base - 0.4, pz)) for px, pz in ring(x, z, r, 7)]
    high = [bm.verts.new(to_blender(px, base + h, pz)) for px, pz in ring(x, z, r * 0.72, 7)]
    bm.faces.new(low)
    bm.faces.new(high[::-1])
    for i in range(7):
        bm.faces.new((low[i], low[(i + 1) % 7], high[(i + 1) % 7], high[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _object(role, bm, material)


def marker(name, x, y, z):
    e = bpy.data.objects.new(name, None)
    e.location = to_blender(x, y, z)
    bpy.context.scene.collection.objects.link(e)


# ------------------------------------------------------------------ build

def build_terrain():
    bm = bmesh.new()
    size = GRID_HALF * 2 + 1
    verts = [[bm.verts.new(to_blender(x - GRID_HALF, height(x - GRID_HALF, z - GRID_HALF), z - GRID_HALF))
              for x in range(size)] for z in range(size)]
    for z in range(size - 1):
        for x in range(size - 1):
            for tri in ((verts[z][x], verts[z + 1][x], verts[z][x + 1]), (verts[z][x + 1], verts[z + 1][x], verts[z + 1][x + 1])):
                f = bm.faces.new(tri)
                f.normal_update()
                centre = f.calc_center_median()
                f.material_index = 1 if f.normal.z < 0.72 else (2 if centre.z < WATER_Y + 0.2 else 0)
    _object("GB_Terrain", bm, "GB_Floor", "GB_Wall", "GB_Bed")


def build_cliffs():
    """Flat faces between the foot-line corners (clean wall-run surfaces), with a plateau behind."""
    bm = bmesh.new()
    rows = []
    for i, (x, z) in enumerate(CLIFF_LINE):
        ax, az = CLIFF_LINE[max(i - 1, 0)]
        bx, bz = CLIFF_LINE[min(i + 1, len(CLIFF_LINE) - 1)]
        length = math.hypot(bx - ax, bz - az)
        nx, nz = (bz - az) / length, -(bx - ax) / length
        top = CLIFF_TOP + 3.0 * noise.noise(Vector((x * 0.08, z * 0.08, 9.0)))
        rows.append([bm.verts.new(to_blender(x + nx * out, y, z + nz * out)) for out, y in
                     ((-0.2, -2.0), (CLIFF_RUN, top), (CLIFF_RUN + PLATEAU, top + 1.5))])
    for a, b in zip(rows, rows[1:]):
        for k in (0, 1):
            f = bm.faces.new((a[k], b[k], b[k + 1], a[k + 1]))
            f.material_index = k
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for f in bm.faces:
        f.normal_update()
        inward = Vector((-f.calc_center_median().x, -f.calc_center_median().y, 30.0))
        if f.normal.dot(inward) < 0.0:
            f.normal_flip()
    _object("GB_Cliff", bm, "GB_Wall", "GB_Floor")


def build_water():
    """River ribbon and pool disc: one flat sheet, Godot puts its collision on the Water-bender layer."""
    bm = bmesh.new()
    sides = []
    for i, (x, z) in enumerate(RIVER):
        ax, az = RIVER[max(i - 1, 0)]
        bx, bz = RIVER[min(i + 1, len(RIVER) - 1)]
        length = math.hypot(bx - ax, bz - az)
        nx, nz = -(bz - az) / length * WATER_HALF, (bx - ax) / length * WATER_HALF
        sides.append((bm.verts.new(to_blender(x + nx, WATER_Y, z + nz)), bm.verts.new(to_blender(x - nx, WATER_Y, z - nz))))
    for a, b in zip(sides, sides[1:]):
        bm.faces.new((a[0], b[0], b[1], a[1]))
    grow = WATER_HALF - BED_HALF
    disc = [(POOL[0] + (POOL[2] + grow) * math.cos(math.tau * i / 20), POOL[1] + (POOL[3] + grow) * math.sin(math.tau * i / 20)) for i in range(20)]
    bm.faces.new([bm.verts.new(to_blender(x, WATER_Y, z)) for x, z in disc])
    for f in bm.faces:
        f.normal_update()
        if f.normal.z < 0:
            f.normal_flip()
    _object("GB_Water", bm, "GB_Water")


def build_crossings():
    (cx, cz), (dx, dz) = river_at_z(-14.0)
    for off in (-2.4, 0.0, 2.4):
        prism("GB_Stone", ring(cx - dz * off, cz + dx * off, 0.95, 7), BED_Y - 0.3, 0.1, "GB_Cover")
    # Fallen log: a flat-topped deck with sloped ends, one solid so it can break as one piece later.
    (cx, cz), (dx, dz) = river_at_z(13.0)
    ax, az = -dz, dx
    profile = [(-8.5, -0.5), (-8.5, 0.0), (-5.5, 0.8), (5.5, 0.8), (8.5, 0.0), (8.5, -0.5), (5.5, 0.1), (-5.5, 0.1)]
    bm = bmesh.new()
    faces = []
    for side in (-1.1, 1.1):
        faces.append([bm.verts.new(to_blender(cx + ax * u + dx * side, y, cz + az * u + dz * side)) for u, y in profile])
    bm.faces.new(faces[0])
    bm.faces.new(faces[1][::-1])
    for i in range(len(profile)):
        j = (i + 1) % len(profile)
        bm.faces.new((faces[0][i], faces[0][j], faces[1][j], faces[1][i]))
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    _object("GB_Log", bm, "GB_Landmark")
    marker("VIEW_Log", cx, 0.8, cz)


def build_tree():
    x, z = TREE
    prism("GB_Trunk", ring(x, z, TRUNK_R), 0.0, 15.0, "GB_Landmark")
    prism("GB_Platform", ring(x, z, PLATFORM_R), PLATFORM_Y - 0.5, PLATFORM_Y, "GB_Stair")
    for side in (-1.0, 1.0):                                    # root ramps north and south
        near, far = z + side * (PLATFORM_R - 0.5), z + side * (PLATFORM_R - 0.5 + ROOT_LEN)
        foot = height(x, far) - 0.05
        w = ROOT_W / 2
        ramp("GB_Root", x - w, x + w, near, far, PLATFORM_Y, foot)
        marker("VIEW_Root_" + ("N" if side < 0 else "S"), x, height(x, far + side * 1.5), far + side * 1.5)
    prism("GB_Canopy", ring(x, z, 11.0, 9), 12.0, 17.0, "GB_Leaf")
    marker("VIEW_Tree", x - 3.4, PLATFORM_Y, z)


def build_shelf():
    x0, x1, z0, z1 = SHELF
    prism("GB_Shelf", [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], -1.0, SHELF_Y, "GB_Terrace")
    for zt, zb in ((z1, z1 + SHELF_RAMP), (z0, z0 - SHELF_RAMP)):
        a, b = x1 - 4.5, x1
        ramp("GB_Ramp", a, b, zt, zb, SHELF_Y, height((a + b) / 2, zb) - 0.05)
    for i, (x, z) in enumerate(BOULDERS, start=1):
        rock("GB_Boulder", x, z, 1.2, 1.9, "GB_Hazard", SHELF_Y)
        marker("HAZARD_Boulder_%02d" % i, x, SHELF_Y, z)
    marker("VIEW_Shelf", -34.0, SHELF_Y, -6.0)


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    build_terrain()
    build_cliffs()
    build_water()
    build_crossings()
    build_tree()
    build_shelf()
    for x, z, r, h in ROCKS:
        rock("GB_Rock", x, z, r, h, "GB_Cover", height(x, z))
    for x, z in TREES:
        y = height(x, z)
        prism("GB_TreeTrunk", ring(x, z, 0.45, 6), y - 0.4, y + 4.0, "GB_Landmark")
        prism("GB_Canopy", ring(x, z, 2.6, 7), y + 3.6, y + 8.0, "GB_Leaf")

    for i, z in enumerate((22.0, -22.0), start=1):
        marker("SPAWN_DUEL_%d" % i, 0.0, height(0.0, z), z)
    for i, x in enumerate((2.0, 5.0, 8.0), start=1):
        marker("SPAWN_TEAM_A_%02d" % i, x, height(x, 28.0), 28.0)
        marker("SPAWN_TEAM_B_%02d" % i, x, height(x, -28.0), -28.0)
    ffa = ((2.0, 29.0), (6.0, -30.0), (24.0, 16.0), (25.0, -20.0), (-27.0, 21.0), (-27.0, -23.5), (-34.0, 0.0), (4.0, 0.0))
    for i, (x, z) in enumerate(ffa, start=1):
        marker("SPAWN_FFA_%02d" % i, x, SHELF_Y if x < -33.0 else height(x, z), z)
    for i, (x, z) in enumerate(GRASS, start=1):
        marker("GRASS_%02d" % i, x, height(x, z), z)
    for i, (x, z) in enumerate(RIVER, start=1):
        marker("RIVER_%02d" % i, x, WATER_Y, z)
    for i, (x, z) in enumerate(CLIFF_FOOT, start=1):
        marker("CLIFF_%02d" % i, x, 0.0, z)
    marker("VIEW_Meadow", 0.0, height(0.0, 0.0), 0.0)
    marker("VIEW_WestBank", -26.8, height(-26.8, -3.0), -3.0)
    marker("VIEW_Pool", 5.5, height(5.5, -34.0), -34.0)


# ------------------------------------------------------------------ validate, export, preview

def validate():
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    names = {o.name for o in bpy.data.objects if o.type == "EMPTY"}
    problems = ["material " + o.name for o in meshes if not o.data.materials or not o.data.materials[0].name.startswith("GB_")]
    for o in bpy.data.objects:                                  # nobody spawns outside the bowl or in the river
        if o.type == "EMPTY" and o.name.startswith("SPAWN_"):
            x, z = o.location.x, -o.location.y
            if not inside_bowl(x, z) or closest_on(CLIFF_FOOT, x, z, True)[0] < 1.5 or closest_on(RIVER, x, z)[0] < BANK_HALF + 1.0:
                problems.append("spawn " + o.name)
    return {"meshes": len(meshes), "tris": sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons),
            "markers": len(names), "problems": problems}


def export(root):
    out = os.path.join(root, "assets", "environments", "verdant_valley", "verdant_greybox.glb")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True, export_apply=True)
    return out


def render(out_dir):
    os.makedirs(out_dir, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light, shading.color_type = "STUDIO", "MATERIAL"
    shading.show_shadows = shading.show_cavity = True
    scene.render.resolution_x, scene.render.resolution_y = 1600, 1000
    for name, loc, target, ortho in (("top", (0, 150, 0), None, 125.0), ("overview", (38, 48, 62), (-3, 0, -2), 0.0)):
        cam = bpy.data.cameras.new(name)
        cam.clip_end = 500.0
        if ortho:
            cam.type, cam.ortho_scale = "ORTHO", ortho
        else:
            cam.lens = 26.0
        ob = bpy.data.objects.new(name, cam)
        scene.collection.objects.link(ob)
        ob.location = to_blender(*loc)
        if target:
            ob.rotation_euler = (to_blender(*target) - ob.location).to_track_quat("-Z", "Y").to_euler()
        scene.camera = ob
        scene.render.filepath = os.path.join(out_dir, "greybox_%s.png" % name)
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    build()
    report = validate()
    report["glb"] = export(args[0] if args else os.getcwd())
    if len(args) > 1:
        render(args[1])
    print("GREYBOX_REPORT " + json.dumps(report))
    if report["problems"]:
        sys.exit(1)
