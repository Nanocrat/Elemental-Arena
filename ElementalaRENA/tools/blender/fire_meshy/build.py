"""Rebuilds the Fire Fighter that reconstructs the Meshy reference: model in the reference stance -> skeleton, weights,
T-pose -> check poses -> Fire_Fighter.blend + Fire_Fighter.glb + review renders.
Run: blender -b --factory-startup --python tools/blender/fire_meshy/build.py
(or exec this file inside an open, empty Blender scene). A prototype: nothing in the game loads it."""
import bpy, os, sys
FM_DIR = globals().get("FM_DIR") or os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(FM_DIR, "..", "..", ".."))
BLEND = os.path.join(ROOT, "tools", "blender", "source", "fire_fighter_meshy", "Fire_Fighter.blend")
GLB = os.path.join(ROOT, "assets", "characters", "heroes", "prototypes", "fire_meshy", "Fire_Fighter.glb")
SHOTS = os.path.join(os.path.dirname(BLEND), "review")
NS = {"FM_DIR": FM_DIR}
PARTS, MAKERS = ("face", "body", "clothing", "armor", "hair"), ("build_body", "build_clothing", "build_armor", "build_hair")

def part(name, folder=None): exec(compile(open(os.path.join(folder or FM_DIR, name + ".py"), encoding="utf-8").read(), name, "exec"), NS)

def check():
    """Closed, outward-facing, no loose or zero-area geometry, at most four weights that add up to one."""
    import bmesh
    tris = 0
    for o in [o for o in bpy.data.objects if o.type == "MESH"]:
        bm = bmesh.new(); bm.from_mesh(o.data); n = o.name
        assert all(len(e.link_faces) == 2 for e in bm.edges), n + ": open or non-manifold edge"
        assert all(v.link_faces for v in bm.verts), n + ": loose vertex"
        assert all(f.calc_area() > 1e-8 for f in bm.faces), n + ": zero-area face"
        assert bm.calc_volume(signed=True) > 0, n + ": inside out"
        tris += sum(len(f.verts) - 2 for f in bm.faces); bm.free()
        for v in o.data.vertices:
            w = [g.weight for g in v.groups]; assert 0 < len(w) <= 4 and abs(sum(w) - 1) < 1e-3, n + ": weights"
        assert o.parent == NS["ARM"] and o.matrix_world.is_identity and not any(m.node_tree and any(x.type == "TEX_IMAGE" for x in m.node_tree.nodes) for m in o.data.materials), n
    return tris

def build(name="Fire_Fighter", folder=None):
    """Shared pipeline; another fighter passes its own folder, PARTS and MAKERS (see shadow_meshy/build.py)."""
    sc = bpy.context.scene; sc.name = name
    if not bpy.data.collections.get(name): sc.collection.children.link(bpy.data.collections.new(name))
    for n in ("Cube", "Light", "Camera"):          # factory scene leftovers in a background run
        if bpy.app.background and n in bpy.data.objects: bpy.data.objects.remove(bpy.data.objects[n])
    for n in ("kit", "stance"): part(n)
    for n in PARTS: part(n, folder if os.path.exists(os.path.join(folder or FM_DIR, n + ".py")) else None)      # a piece the fighter does not have itself is shared
    for f in MAKERS: NS[f]()
    part("skin"); part("bind", folder); err = NS["bind"](); assert err < 1e-4, err          # posed model == what was modelled
    part("poses"); tris = check()
    for n in NS["HANDS"]: NS["apply_pose"](NS["hand_pose"](n)); NS["store"]("Hand_" + n)
    for n in NS["BODY"]: NS["apply_pose"](NS["body_pose"](n)); NS["store"]("Pose_" + n)
    NS["apply_pose"](NS["STANCE"]); NS["store"]("Pose_reference_stance")
    part("shade"); NS["paint"]([o for o in bpy.data.objects if o.type == "MESH" and o.parent == NS["ARM"] and o.name != NS["PFX"] + "Eyes"], NS["ARM"], NS["PFX"] + "Shade")
    return {"triangles": tris, "bones": len(NS["ARM"].data.bones), "posed_vs_modelled": err}

def export():
    arm = NS["ARM"]; os.makedirs(os.path.dirname(GLB), exist_ok=True); NS["apply_pose"]({})
    for o in bpy.context.view_layer.objects: o.select_set(o == arm or (o.type == "MESH" and o.parent == arm))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=GLB, export_format="GLB", use_selection=True, use_active_scene=True, export_animations=False)
    NS["apply_pose"](NS["STANCE"])

def review():
    os.makedirs(SHOTS, exist_ok=True); o = NS["ortho"]; c = (-.06, 0, .97)
    for kind, mc in (("clay", True), ("colour", False)):
        o(os.path.join(SHOTS, f"front_{kind}.png"), c, (0, 1, 0), 2.0, 1000, 1000, matcap=mc)
        o(os.path.join(SHOTS, f"side_{kind}.png"), (0, .02, .97), (-1, 0, 0), 2.0, 1000, 1000, matcap=mc)
        o(os.path.join(SHOTS, f"three_quarter_{kind}.png"), c, (.7, 1, -.12), 2.0, 1000, 1000, matcap=mc)
        o(os.path.join(SHOTS, f"three_quarter_left_{kind}.png"), c, (-.7, 1, -.12), 2.0, 1000, 1000, matcap=mc)
        o(os.path.join(SHOTS, f"back_{kind}.png"), c, (0, -1, 0), 2.0, 1000, 1000, matcap=mc)

def save():
    for n in ("RefCam",):
        if n in bpy.data.objects: bpy.data.cameras.remove(bpy.data.objects[n].data)
    os.makedirs(os.path.dirname(BLEND), exist_ok=True); bpy.ops.wm.save_as_mainfile(filepath=BLEND)

GAME = ("fire_fighter_meshy.glb", "fire_rival_meshy.glb")
# the AI's colours, so a mirror match reads at a glance: obsidian and gold
RIVAL = {"Red": "2a262d", "DarkRed": "19171c", "Orange": "e8a92f", "Gold": "c79a45", "Hair": "1c1a1f", "Sole": "6b4f1f", "face_eyes": "ffc23a"}
def export_game():
    """What the game loads: every piece joined into <prefix>Body (one draw per colour, not per piece) and the eyes, which blink, on their own;
    then the same in the rival's colours. Run last: it takes the open scene apart."""
    global GLB
    pfx, folder, keep = NS["PFX"], os.path.dirname(os.path.dirname(GLB)), GLB; NS["apply_pose"]({})
    parts = [o for o in bpy.data.objects if o.type == "MESH" and o.parent == NS["ARM"] and o.name != pfx + "Eyes" and o.name not in NS["CFG"].get("own", ())]          # CFG own: pieces that stay meshes of their own in the game file
    for o in bpy.context.view_layer.objects: o.select_set(o in parts)
    bpy.context.view_layer.objects.active = body = next(o for o in parts if o.name == pfx + "Torso")
    bpy.ops.object.join(); body.name = body.data.name = pfx + "Body"
    for file, colours in zip(GAME, ({}, RIVAL)):
        for n, c in colours.items(): NS["tint"](n, c)
        GLB = os.path.join(folder, file); export()
    GLB = keep; return {"game_triangles": sum(len(f.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" and o.parent == NS["ARM"] for f in o.data.polygons), "materials": len(body.data.materials)}

def run():
    r = build(); export(); review(); save(); r.update(export_game()); print("BUILT", r); return r
if __name__ == "__main__" and bpy.app.background: run()
