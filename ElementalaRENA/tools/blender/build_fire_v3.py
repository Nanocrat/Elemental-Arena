"""Fire v3: a sculpted martial artist in the owner's reference build and outfit (2026-12-22): fair realistic face, layered crimson
hair, torn black gi, red leather sash, gloves and foot wraps. Separate from Fire v1/v2; nothing of theirs is touched.
Parts: tools/blender/fire_v3/ (body.py, hair.py, outfit.py); textures: fire_v3/make_textures.py (run that first).
Run from the project root:
blender -b --factory-startup --python tools/blender/build_fire_v3.py -- tools/blender/source/fire_fighter_v3.blend <out.glb>"""
import bpy, math, os, sys
from mathutils import Vector, noise
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "fire_v3"))
import body as B, hair, outfit
OUT_BLEND, OUT_GLB = [os.path.abspath(p) for p in sys.argv[sys.argv.index("--") + 1:][:2]]
TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", "textures", "fire_v3")
smooth = B.smooth

body, arm = B.load_base()
O = bpy.data.objects                          # after load_base: it resets the file, which invalidates earlier handles
rest = {b.name: b.matrix_local.to_3x3() for b in arm.data.bones}
scene = bpy.context.scene; scene.name = "Fire_Fighter"
B.sculpt_head(body); B.sculpt_body(body); B.broaden_all(body, arm); B.subdivide(body); B.close_mouth(body)
eyes = B.build_eyes(arm); B.build_lashes_and_brows(body, eyes, arm); hair.build(body, arm)
body.data.materials.clear(); body.data.materials.append(B.material("FF_Skin", (1.0, 1.0, 1.0), 0.6)); body.data.materials.append(B.material("face_skin_fire", (1.0, 1.0, 1.0), 0.6))
for f in body.data.polygons:                    # face_*: no ink outline, which blots under the nose and round the lids
    f.material_index = 1 if f.center.z > 1.60 and abs(f.center.x) < 0.12 else 0
outfit.build(body, arm)
for name, ratio in (("FF_Body", 0.5), ("FF_Gloves", 0.5), ("FF_Trousers", 0.6), ("FF_Gi", 0.75), ("FF_FootWraps", 0.45), ("FF_HairCap", 0.35), ("FF_Sash", 0.8)):
    B.lighten(O[name], ratio)
parts = [o for o in scene.objects if o.type == "MESH"]

# ---------------------------------------------------------------- textures: material -> (colour map, normal map, tiles per metre)
MAPS = {"FF_Skin": ("skin", "skin_n", None), "face_skin_fire": ("skin", "skin_n", None), "FF_Cloth_Charcoal": ("cloth", "cloth_n", 7.0), "FF_Cloth_Trim": ("cloth", "cloth_n", 7.0), "FF_Cloth_DarkRed": ("cloth", "cloth_n", 7.0),
        "FF_Armor_Crimson": ("leather", "leather_n", 8.0), "FF_Cloth_Crimson": ("strap", "strap_n", 8.0),
        "face_hair_crimson": ("hair", None, None), "face_hair_ember": ("hair", None, None), "face_hair_dark": ("hair", None, None)}

def image(name, data=False):
    im = bpy.data.images.load(os.path.join(TEX, name + ".png"), check_existing=True); im.colorspace_settings.name = "Non-Color" if data else "sRGB"; return im

for name, (col, nor, _) in MAPS.items():
    m = bpy.data.materials[name]; t = m.node_tree; p = t.nodes["Principled BSDF"]
    tex = t.nodes.new("ShaderNodeTexImage"); tex.image = image(col); tint = t.nodes.new("ShaderNodeMix"); tint.name = "Tint"
    tint.data_type = "RGBA"; tint.blend_type = "MULTIPLY"; tint.inputs[0].default_value = 1.0
    tint.inputs[6].default_value = p.inputs["Base Color"].default_value[:]; t.links.new(tex.outputs[0], tint.inputs[7]); t.links.new(tint.outputs[2], p.inputs["Base Color"])
    if nor:
        n = t.nodes.new("ShaderNodeTexImage"); n.image = image(nor, True); nm = t.nodes.new("ShaderNodeNormalMap")
        t.links.new(n.outputs[0], nm.inputs["Color"]); t.links.new(nm.outputs[0], p.inputs["Normal"])
for m in bpy.data.materials: m.use_backface_culling = m.name not in ("FF_Cloth_Charcoal", "FF_Cloth_Trim")      # single-layer cloth shows both sides

for o in parts:                                                    # metres -> tiles; straps keep v (it runs across them)
    me = o.data; uv = me.uv_layers.active or me.uv_layers.new(name="UVMap")
    for f in me.polygons:
        name = me.materials[f.material_index].name
        if name not in MAPS or MAPS[name][2] is None: continue
        k = MAPS[name][2]
        for li in f.loop_indices: u, v = uv.data[li].uv; uv.data[li].uv = (u * k, v if name == "FF_Cloth_Crimson" else v * k)

# ---------------------------------------------------------------- vertex colours: contact shading baked by Cycles, dust and wear on cloth
scene.render.engine = "CYCLES"; scene.cycles.samples = 24; scene.cycles.device = "CPU"
world = bpy.data.worlds.new("World"); scene.world = world; world.light_settings.distance = 0.10
for o in parts:
    while o.data.color_attributes: o.data.color_attributes.remove(o.data.color_attributes[0])      # the base's own, or they'd be exported instead
    o.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER"); o.data.color_attributes.active_color_index = 0; o.data.color_attributes.render_color_index = 0
for o in bpy.context.selected_objects: o.select_set(False)
for o in parts:
    if o.name in ("FF_Eyes", "FF_Brows"): continue
    o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS"); o.select_set(False)

def lerp(a, b, t): return tuple(x + (y - x) * t for x, y in zip(a, b))
for o in parts:
    me = o.data; col = me.color_attributes["Col"]; n = len(me.vertices); acc = [0.0] * n; cnt = [0] * n
    for l in me.loops: acc[l.vertex_index] += col.data[l.index].color[0]; cnt[l.vertex_index] += 1
    ao = [a / max(c, 1) for a, c in zip(acc, cnt)]
    near = [[] for _ in range(n)]
    for e in me.edges: a, b = e.vertices; near[a].append(b); near[b].append(a)
    for _ in range({"FF_Body": 6, "FF_Gloves": 5}.get(o.name, 2)):      # bake noise would show as facets
        ao = [(ao[i] + sum(ao[j] for j in near[i])) / (1 + len(near[i])) for i in range(n)]
    if o.name in ("FF_Eyes", "FF_Brows"): ao = [1.0] * n
    for f in me.polygons:
        name = me.materials[f.material_index].name
        for li in f.loop_indices:
            v = me.loops[li].vertex_index; p = me.vertices[v].co; a = smooth(ao[v] * 1.15)
            if "skin" in name.lower():
                # shading baked in the T-pose: kept faint where the sleeve and the hair move off the skin
                a = max(a, 0.80 if abs(p.x) > 0.16 else 0.62 if p.z > 1.64 else 0.0); c = lerp((0.52, 0.27, 0.22), (1, 1, 1), a ** 0.8)
            elif name.startswith("FF_Cloth_C") and name != "FF_Cloth_Crimson" or name == "FF_Cloth_Trim":
                dust = max(0.0, noise.noise(p * 9) + 0.5 * noise.noise(p * 23)) * 0.55 + 0.50 * smooth((0.34 - p.z) / 0.26)
                c = tuple(x * (0.35 + 0.65 * a) for x in lerp((0.50, 0.53, 0.62), (1.0, 0.90, 0.76), min(dust, 1.0)))
            elif name in ("FF_Cloth_Crimson", "FF_Armor_Crimson"):
                if o.name == "FF_Gloves": a = max(a, 0.55)
                w = 0.6 + 0.5 * noise.noise(p * 16); c = tuple(x * (0.35 + 0.65 * a) for x in lerp((0.62, 0.55, 0.58), (1, 1, 1), smooth(w)))
            elif name.startswith("face_hair"): c = (0.42 + 0.58 * a,) * 3
            else: c = (0.4 + 0.6 * a,) * 3
            if name.startswith("face") and "hair" not in name and "skin" not in name: c = (1, 1, 1)
            col.data[li].color = (*c, 1.0)

# ---------------------------------------------------------------- checks, save, export
total = 0
for o in parts:
    assert o.parent == arm, o.name
    names = {g.index: g.name for g in o.vertex_groups}
    if any(len(v.groups) > 4 or abs(sum(g.weight for g in v.groups) - 1) > 1e-3 for v in o.data.vertices): outfit.rewrite(o, lambda co, w: w)
    for v in o.data.vertices: assert 0 < len(v.groups) <= 4 and all(names[g.group] in arm.data.bones for g in v.groups), (o.name, v.index)
    total += sum(len(p.vertices) - 2 for p in o.data.polygons)
turned = max(max(abs(c) for row in (arm.data.bones[n].matrix_local.to_3x3() - m) for c in row) for n, m in rest.items())
assert len(rest) == 65 and turned < 1e-4, f"a body bone turned by {turned}: animations would bend him"
for o in scene.objects: o.select_set(o in parts or o == arm)
bpy.context.view_layer.objects.active = arm
if OUT_BLEND.endswith(".blend"): bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND, relative_remap=True)
bpy.ops.export_scene.gltf(filepath=OUT_GLB, export_format="GLB", use_selection=True, use_active_scene=True, export_animations=False, export_vertex_color="ACTIVE", export_image_format="JPEG", export_image_quality=90)
print("BUILT", OUT_GLB, os.path.getsize(OUT_GLB) // 1024, "KB tris", total, "parts", len(parts), "chains", len(outfit.CHAINS))
