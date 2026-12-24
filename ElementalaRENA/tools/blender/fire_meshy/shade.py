"""Paints drawn-in shadows on a finished fighter: one picture per fighter that darkens each flat colour where hair, cloth and plates
throw shade, in crisp cool tones with a hand-cut edge, and a gentle half-tone on planes that turn down. The picture holds no colour of its
own, so every palette and the rival share it. The game multiplies it in (ToonStyle, albedo texture) on top of its live toon light."""
import bpy, os
import numpy as np
from mathutils import Quaternion

LIGHT, HALF, SHADE, DEEP = (1.0, 1.0, 1.0), (.76, .71, .84), (.52, .46, .64), (.29, .25, .41)      # picture values (sRGB)

def unwrap(obs):
    for o in bpy.context.view_layer.objects: o.select_set(o in obs)
    bpy.context.view_layer.objects.active = obs[0]
    for o in obs:
        if not o.data.uv_layers: o.data.uv_layers.new(name="Shade")
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=.0015, area_weight=0, correct_aspect=True, scale_to_bounds=False)
    bpy.ops.uv.select_all(action="SELECT"); bpy.ops.uv.pack_islands(rotate=True, rotate_method="ANY", scale=True, margin_method="FRACTION", margin=.0012, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")

def bake(obs, size, samples):
    """Red: how much open sky a point sees from above; green: how close the next piece is; blue: how far it faces up."""
    sc = bpy.context.scene; was = sc.render.engine; sc.render.engine = "CYCLES"; sc.cycles.samples = samples; sc.cycles.use_denoising = False; sc.cycles.device = "CPU"
    im = bpy.data.images.new("bake", size, size, float_buffer=True, alpha=True, is_data=True); im.generated_color = (0, 0, 0, 0)
    m = bpy.data.materials.new("bake"); m.use_nodes = True; t = m.node_tree; N = t.nodes; L = t.links; N.clear()
    def node(kind, **k):
        n = N.new(kind)
        for a, b in k.items(): setattr(n, a, b)
        return n
    geo = node("ShaderNodeNewGeometry"); up = node("ShaderNodeVectorMath", operation="ADD"); up.inputs[1].default_value = (0, -.25, .85); L.new(geo.outputs["Normal"], up.inputs[0])
    n = node("ShaderNodeVectorMath", operation="NORMALIZE"); L.new(up.outputs[0], n.inputs[0]); mix = node("ShaderNodeCombineColor")
    for ch, dist, nrm in (("Red", .30, n), ("Green", .06, None)):
        a = node("ShaderNodeAmbientOcclusion", samples=6); a.inputs["Distance"].default_value = dist
        if nrm: L.new(nrm.outputs[0], a.inputs["Normal"])
        if not nrm: L.new(a.outputs["AO"], mix.inputs[ch]); continue
        z = node("ShaderNodeTexNoise"); z.inputs["Scale"].default_value = 14; z.inputs["Detail"].default_value = 1; L.new(geo.outputs["Position"], z.inputs["Vector"])      # the hand-cut wobble
        w = node("ShaderNodeMath", operation="MULTIPLY_ADD"); w.inputs[1].default_value, w.inputs[2].default_value = .07, -.035; L.new(z.outputs[0], w.inputs[0])
        q = node("ShaderNodeMath", operation="ADD"); L.new(a.outputs["AO"], q.inputs[0]); L.new(w.outputs[0], q.inputs[1]); ink = node("ShaderNodeAttribute", attribute_name="ink"); k = node("ShaderNodeMath", operation="MULTIPLY_ADD"); k.inputs[1].default_value = -.95; L.new(ink.outputs["Fac"], k.inputs[0]); L.new(q.outputs[0], k.inputs[2]); L.new(k.outputs[0], mix.inputs[ch])          # shadow painted by hand: a vertex attribute "ink", 0 to 1
    d = node("ShaderNodeVectorMath", operation="DOT_PRODUCT"); d.inputs[1].default_value = (-.31, -.25, .92); L.new(geo.outputs["Normal"], d.inputs[0]); w = node("ShaderNodeMath", operation="MULTIPLY_ADD")
    w.inputs[1].default_value = w.inputs[2].default_value = .5; L.new(d.outputs["Value"], w.inputs[0]); L.new(w.outputs[0], mix.inputs["Blue"]); e = node("ShaderNodeEmission"); o = node("ShaderNodeOutputMaterial"); L.new(mix.outputs[0], e.inputs[0]); L.new(e.outputs[0], o.inputs[0]); tx = node("ShaderNodeTexImage", image=im); N.active = tx
    dg = bpy.context.evaluated_depsgraph_get(); whole = []        # one joined copy, as posed: far quicker than piece by piece
    for ob in obs:
        c = bpy.data.objects.new("bake", bpy.data.meshes.new_from_object(ob.evaluated_get(dg))); c.matrix_world = ob.matrix_world; sc.collection.objects.link(c); whole.append(c); c.data.materials.clear(); c.data.materials.append(m)
        for p in c.data.polygons: p.material_index = 0
        ob.hide_render = True
    for ob in bpy.context.view_layer.objects: ob.select_set(ob in whole)
    bpy.context.view_layer.objects.active = whole[0]; bpy.ops.object.join(); bpy.ops.object.bake(type="EMIT", margin=6, use_clear=True)
    me = whole[0].data; bpy.data.objects.remove(whole[0]); bpy.data.meshes.remove(me)
    for ob in obs: ob.hide_render = False
    px = np.empty(size * size * 4, np.float32); im.pixels.foreach_get(px); bpy.data.images.remove(im); bpy.data.materials.remove(m); sc.render.engine = was
    return px.reshape(size, size, 4)

def step(x, at, soft): t = np.clip((x - at) / soft + .5, 0, 1); return t * t * (3 - 2 * t)
def smooth_grain(px, r=4, like=.16):
    """Evens out the sampling grain without crossing real shadow edges or the gaps between pieces (a bilateral blur)."""
    v = px[..., :2]; ok = px[..., 3] > .5; top = np.zeros_like(v); n = np.zeros(ok.shape, np.float32)
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if dx * dx + dy * dy > r * r: continue
            o = np.roll(v, (dy, dx), (0, 1)); w = np.exp(-((o - v) ** 2).sum(-1) / (2 * like * like)) * np.roll(ok, (dy, dx), (0, 1)); top += o * w[..., None]; n += w
    return top / np.maximum(n, 1e-6)[..., None]
def share(a, r=16):
    """Mean of `a` over the square of half-width r around each pixel."""
    n = 2 * r + 1; s = np.pad(np.pad(a, r, mode="edge"), ((1, 0), (1, 0))).astype(np.float64).cumsum(0).cumsum(1); return (s[n:, n:] - s[:-n, n:] - s[n:, :-n] + s[:-n, :-n]) / n ** 2
def draw(px, shade_at=.54, crease_at=.66, deep_at=.15, half_at=.5):
    """The baked measurements as drawn tones: a shadow shape (little sky, or a fold), and a darker core where pieces nearly touch."""
    for _ in range(2): px = np.dstack([smooth_grain(px), px[..., 2:]])
    sky, near = px[..., 0], px[..., 1]
    lit = step(sky, shade_at, .05) * step(near, crease_at, .05); lit = np.maximum(lit, share(np.where(px[..., 3] > .5, lit, 1)) > .93)[..., None]      # a lone speck is dirt, not drawing
    core = step(np.minimum(sky * 1.6, near), deep_at, .05)[..., None]
    c = np.array(DEEP) * (1 - core) + np.array(SHADE) * core; up = step(px[..., 2], half_at, .02)[..., None]
    return c * (1 - lit) + (np.array(HALF) * (1 - up) + np.array(LIGHT) * up) * lit

def wear(obs, rgb, name):
    """Hangs the picture on every material as colour x picture (glTF: baseColorFactor x baseColorTexture)."""
    h = rgb.shape[0]; im = bpy.data.images.new(name, h, h, alpha=False); im.pixels.foreach_set(np.dstack([rgb, np.ones((h, h))]).astype(np.float32).ravel()); im.update(); im.pack()
    for m in {s.material for o in obs for s in o.material_slots}:
        t = m.node_tree; b = t.nodes["Principled BSDF"]; tx = t.nodes.new("ShaderNodeTexImage"); tx.image = im
        x = t.nodes.new("ShaderNodeMix"); x.name = "Shade"; x.data_type = "RGBA"; x.blend_type = "MULTIPLY"; x.inputs[0].default_value = 1
        x.inputs[7].default_value = b.inputs["Base Color"].default_value; t.links.new(tx.outputs[0], x.inputs[6]); t.links.new(x.outputs[2], b.inputs["Base Color"]); t.nodes.active = tx
    return im

def paint(obs, arm, name, size=2048, samples=8):
    """Everything above in one go, on a fighter standing in his reference stance. The arms are held half out while measuring, so they do not leave their shade on the clothes."""
    was = {b.name: b.matrix_basis.copy() for b in arm.pose.bones}
    for b in arm.pose.bones:
        if b.name.startswith("upperarm"): b.matrix_basis = Quaternion().slerp(b.matrix_basis.to_quaternion(), .5).to_matrix().to_4x4()
        elif any(q.name.startswith("upperarm") for q in b.parent_recursive): b.matrix_basis.identity()
    bpy.context.view_layer.update(); unwrap(obs); px = bake(obs, size, samples)
    for b in arm.pose.bones: b.matrix_basis = was[b.name]
    bpy.context.view_layer.update(); return wear(obs, draw(px), name)
