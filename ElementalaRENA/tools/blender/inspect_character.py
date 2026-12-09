import bpy, sys
argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=argv[0])
for ob in bpy.context.scene.objects:
    info = f"{ob.type:9} {ob.name:30} parent={ob.parent.name if ob.parent else '-'}"
    if ob.type == 'MESH':
        me = ob.data
        info += f" verts={len(me.vertices)} groups={len(ob.vertex_groups)} mats={[m.name for m in me.materials]} dims={tuple(round(d,3) for d in ob.dimensions)}"
        mods = [m.type for m in ob.modifiers]
        info += f" mods={mods}"
    if ob.type == 'ARMATURE':
        info += f" bones={len(ob.data.bones)} scale={tuple(ob.scale)} rot={tuple(round(r,3) for r in ob.rotation_euler)}"
        for b in ob.data.bones:
            if b.name in ("pelvis","spine_01","spine_03","neck_01","Head","upperarm_l","lowerarm_l","hand_l","thigh_l","calf_l","foot_l","clavicle_l"):
                print(f"   bone {b.name:12} head={tuple(round(v,3) for v in b.head_local)} tail={tuple(round(v,3) for v in b.tail_local)}")
    print(info)
