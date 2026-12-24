"""His bare, muscular arm, sculpted down to the wrist as it is under the glove. A hand-placed cage read off the owner's sculpt (both
sides, front, back and close-ups), rounded once, with the borders of the muscles kept as hard edges:
boxy shoulder cap ending in a V on the front outside / biceps in front / three-headed triceps behind, its tendon a flat between the heads /
elbow with its knob / two forearm bellies either side of the crook's Y, tapering to the wrist.
Rings are level cuts of his right arm in the stance: (height, centre x, centre y, [(azimuth, radius, height offset)]);
azimuth 0 = front, 90 = away from the body, 180 = back, 270 = towards the body."""
AZ12 = [0, 30, 60, 90, 120, 150, 180, 210, 240, 270, 300, 330]
def cage_ring(z, cx, cy, radii, az=None, dz=None): return z, cx, cy, list(zip(az or AZ12, radii, dz or [0] * 12))
CAGE = [cage_ring(1.562, -.172, .056, [.030, .032, .030, .027, .030, .032, .031, .034, .040, .044, .040, .034], None, [0, -.002, -.005, -.006, -.005, -.002, 0, .006, .012, .014, .012, .006]),          # top of the shoulder, falling away from the neck
    cage_ring(1.546, -.188, .057, [.054, .051, .042, .040, .042, .051, .054, .048, .044, .044, .044, .048], None, [.004, 0, -.002, -.002, -.002, 0, .004, .008, .010, .010, .010, .008]),                   # its corner
    cage_ring(1.516, -.198, .057, [.0690, .0600, .0465, .0445, .0465, .0590, .0690, .0600, .0490, .0450, .0490, .0610]),
    cage_ring(1.484, -.206, .055, [.0730, .0650, .0510, .0480, .0500, .0620, .0710, .0600, .0480, .0440, .0480, .0640]),                              # widest
    cage_ring(1.448, -.209, .054, [.0610, .0615, .0530, .0480, .0485, .0580, .0610, .0530, .0450, .0420, .0460, .0560], None, [.018, .004, -.008, .000, .014, .020, .023, .023, .023, .024, .024, .022]),
    cage_ring(1.434, -.211, .054, [.0490, .0485, .0455, .0425, .0425, .0465, .0485, .0450, .0410, .0390, .0390, .0420], None, [.018, .004, -.008, .000, .014, .020, .023, .023, .023, .024, .024, .022]),          # the edge of the cap
    cage_ring(1.414, -.216, .0535, [0.0515, .0335, 0.0451, 0.0432, 0.0499, 0.0560, 0.0480, 0.0535, 0.0437, 0.0369, 0.0423, 0.0520], [-4, 54, 80, 101, 126, 150, 180, 208, 240, 270, 298, 328], [.012, .000, -.002, .002, .008, .012, .014, .014, .012, .012, .012, .012]),
    cage_ring(1.390, -.226, .052, [0.0560, .0330, 0.0466, 0.0442, 0.0523, 0.0580, 0.0435, 0.0565, 0.0456, 0.0378, 0.0451, 0.0560], [-8, 39, 66, 97, 126, 150, 180, 208, 240, 270, 298, 326]),        # bellies of biceps and triceps
    cage_ring(1.358, -.239, .051, [0.0540, .0345, 0.0451, 0.0432, 0.0494, 0.0525, 0.0385, 0.0520, 0.0437, 0.0374, 0.0446, 0.0550], [-14, 25, 53, 90, 123, 150, 180, 208, 240, 270, 296, 322]),
    cage_ring(1.328, -.253, .051, [0.0485, .0360, 0.0427, 0.0414, 0.0437, 0.0440, 0.0365, 0.0440, 0.0398, 0.0365, 0.0428, 0.0505], [-18, 11, 43, 88, 122, 150, 180, 208, 240, 270, 294, 318]),
    cage_ring(1.304, -.266, .052, [.0410, .0375, .0465, .0505, .0445, .0400, .0395, .0390, .0390, .0400, .0440, .0455], [-20, 4, 40, 86, 122, 152, 180, 208, 240, 270, 294, 318]),          # above the crook, where the Y begins
    cage_ring(1.283, -.280, .053, [.0260, .0420, .0545, .0560, .0465, .0400, .0455, .0380, .0375, .0390, .0345, .0310], [0, 24, 54, 88, 122, 152, 180, 208, 240, 270, 300, 330]),           # elbow: crook in front, knob behind
    cage_ring(1.264, -.290, .050, [.0275, .0505, .0575, .0555, .0460, .0385, .0500, .0370, .0400, .0490, .0500, .0450], [0, 24, 54, 88, 122, 152, 180, 208, 240, 270, 302, 336]),
    cage_ring(1.238, -.297, .042, [.0300, .0525, .0555, .0500, .0440, .0405, .0435, .0415, .0445, .0515, .0535, .0485], [0, 24, 54, 88, 122, 152, 180, 208, 240, 270, 302, 336]),           # both bellies of the forearm
    cage_ring(1.200, -.312, .027, [.0365, .0500, .0515, .0455, .0415, .0410, .0445, .0420, .0430, .0475, .0505, .0475], [0, 26, 56, 90, 122, 152, 180, 208, 240, 270, 302, 335]),
    cage_ring(1.155, -.330, .010, [.0395, .0445, .0440, .0395, .0370, .0385, .0415, .0390, .0380, .0405, .0425, .0425]),
    cage_ring(1.108, -.348, -.009, [.0355, .0370, .0350, .0320, .0315, .0340, .0360, .0340, .0320, .0325, .0340, .0355]),
    cage_ring(1.062, -.366, -.027, [.0315, .0315, .0290, .0265, .0270, .0295, .0310, .0295, .0270, .0265, .0285, .0305]),
    cage_ring(1.022, -.381, -.043, [.0290, .0280, .0250, .0235, .0245, .0275, .0290, .0275, .0245, .0235, .0250, .0275])]
EDGE = 5                                                          # index of the ring that is the cap's edge
HARD = {}                                                         # (ring, column) -> hardness of the edge along the ring / down the column
for c_, h_ in enumerate((1, .9, .7, .6, .8, 1, 1, 1, .8, .7, .9, 1)): HARD["ring", EDGE, c_] = h_; HARD["ring", EDGE - 1, c_] = h_ * .45
for r_ in range(6, 10): HARD["col", r_, 2] = .9; HARD["col", r_, 1] = .55          # the ridge of the triceps plane, and the valley beside it
for r_ in (6, 7, 8): HARD["col", r_, 5] = HARD["col", r_, 7] = .6; HARD["col", r_, 6] = .4          # two heads of the triceps, the flat tendon between them
for r_ in (10, 11, 12, 13): HARD["col", r_, 1] = .95; HARD["col", r_, 11] = .95; HARD["col", r_, 0] = .3          # the Y of the crook: two tendons and the hollow
for c_ in (4, 5, 6, 7): HARD["ring", 12, c_] = .9          # the edge of the elbow's tip
for c_ in (10, 11): HARD["ring", 11, c_] = .95; HARD["ring", 10, c_] = .4          # the biceps ends in a lip over the inner forearm
for r_ in (0, 1, 2): HARD["col", r_, 3] = .55                    # the shoulder's middle ridge, between its front and back planes
for c_ in range(6): HARD["ring", 1, c_] = .5
# where shadow is painted on the muscles: ring -> twelve strengths, front round the outside to the back and the body side. Above about .4 it is drawn
INK = {5: [.6, .6, .5, .3, .4, .6, .7, .7, .7, .7, .7, .6], 6: [.75, 1, .30, .15, .30, .75, .9, .8, .8, .9, .8, .75],          # cast by the shoulder cap; the valley starts at its tip
       7: [0, 1, .10, 0, 0, .10, .85, 0, .10, .55, .30, 0], 8: [0, 1, .10, 0, 0, .15, .95, 0, .10, .55, .25, 0], 9: [.05, .95, .10, 0, .05, .30, .85, .20, .15, .50, .25, 0],          # valley, flat tendon of the triceps, inside of the arm
       10: [.55, .55, 0, 0, .10, .45, .30, .40, .40, .70, .35, .20], 11: [1, .10, 0, 0, .15, .60, 0, .60, .40, .50, .95, 1], 12: [1, .05, 0, 0, .10, .65, 0, .50, .30, .30, .15, .10],          # crook of the elbow, and what the biceps throws on the forearm
       13: [1, 0, 0, 0, .15, .65, 0, .45, .30, .30, .05, 0], 14: [.85, 0, 0, 0, .20, .60, .05, .40, .30, .30, .05, .05], 15: [.55, 0, 0, .05, .25, .50, .10, .35, .30, .30, .10, .10]}
def sculpt_arm(bm, s, mat_=0, first=0, grow=1.04):
    """Adds the arm to `bm`. The left one is the right one's mirror image on the left arm's own bones."""
    from bpy import data as D_, context as C_
    b = bmesh.new(); cr = b.edges.layers.float.new("crease_edge"); ink = b.verts.layers.float.new("ink"); R = [[b.verts.new((cx - math.sin(math.radians(a)) * r * grow, cy - math.cos(math.radians(a)) * r * grow, z + dz)) for a, r, dz in q] for z, cx, cy, q in CAGE[first:]]; n = 12
    for i, (p, q) in enumerate(zip(R, R[1:])):
        for j in range(n): b.faces.new((p[j], p[(j + 1) % n], q[(j + 1) % n], q[j]))
    for i, r_ in enumerate(R):
        for j, v_ in enumerate(r_): v_[ink] = INK.get(i + first, [0] * 12)[j]
    b.faces.new(R[0][::-1]); b.faces.new(R[-1]); b.normal_update(); bmesh.ops.recalc_face_normals(b, faces=b.faces)
    for (kind, r, c), h in HARD.items():
        r -= first
        if r < 0 or r >= len(R) - (kind == "col"): continue
        e = b.edges.get((R[r][c], R[r][(c + 1) % n]) if kind == "ring" else (R[r][c], R[r + 1][c]))
        if e: e[cr] = h
    for c in range(n): b.edges.get((R[-1][c], R[-1][(c + 1) % n]))[cr] = 1.0
    me = D_.meshes.new("arm_cage"); b.to_mesh(me); b.free(); ob = D_.objects.new("arm_cage", me); C_.scene.collection.objects.link(ob)
    md = ob.modifiers.new("round", "SUBSURF"); md.levels = md.render_levels = 1; C_.view_layer.update(); ev = ob.evaluated_get(C_.evaluated_depsgraph_get()).to_mesh(); P = [v.co.copy() for v in ev.vertices]; F_ = [tuple(p.vertices) for p in ev.polygons]; I_ = [a.value for a in ev.attributes["ink"].data]
    ob.to_mesh_clear(); D_.objects.remove(ob); D_.meshes.remove(me)
    if s == "l": P = [mir(p) for p in P]; F_ = [f[::-1] for f in F_]
    lay = bm.verts.layers.float.get("ink") or bm.verts.layers.float.new("ink"); vs = [bm.verts.new(p) for p in P]
    for v_, x in zip(vs, I_): v_[lay] = x
    for f in F_: bm.faces.new([vs[i] for i in f]).material_index = mat_
TIP = .034          # the elbow's bony tip lies this far below the joint and stays with the upper arm, so a bent elbow comes to a point instead of a curve
def arm_weights(p):
    """The cap turns with the upper arm, its root stays with the collar bone. At the elbow the hand-over slants: at the joint in the crook, below the tip behind."""
    s = "l" if p.x > 0 else "r"; a, e, w_ = at("upperarm_" + s), at("lowerarm_" + s), at("hand_" + s); ax = (e - a).normalized(); h = (p - a).dot(ax)
    top = mix({"clavicle_" + s: 1.0}, {"upperarm_" + s: 1.0}, .35 + .65 * smooth((h + .06) / .07)); n = (ax + (w_ - e).normalized()).normalized(); back = (Y - n * n.y).normalized()
    b = max(-1, min(1, (p - e).dot(back) / .040)); d = (p - e).dot(n) - TIP * smooth(b); reach = lerp(.020, .006, smooth(b)); return mix(top, {"lowerarm_" + s: 1.0}, smooth((d + reach) / (2 * reach)))
