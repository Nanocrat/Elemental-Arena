# Session - 2026-12-08 - Fire Fighter Prototype

## Objective
Build a new Fire fighter in Blender (live, via Blender MCP) following the owner's character art direction: angular faceted anatomy, anime face, unique spiky hair, layered martial-arts clothing, a single left pauldron (kept from the old Fire model), reusing the shared 65-bone skeleton. Prototype only: saved separately, **not exported or integrated** until the owner approves. Lightning and all shipped hero files untouched.

## Changes Made
All in `tools/blender/source/fire_fighter.blend` (scene `Fire_Fighter`). Every part is rebuilt by a script stored in the file as a Text datablock ([[Blender Workflow]] §1a):
- `ff_anatomy.py`: body lofted from hand-designed cross-sections (muscle planes, diagonal borders, explicit neck stations), arms bridged into torso sockets, legs from a split hip ring; one manifold quad mesh. Faceted hands.
- `ff_head.py`: head lofted from designed sections (flat face plane, cheekbones, V-jaw, brow ridge); eyes, brows, nose and mouth projected onto it (`face_*` materials); angular ears.
- `ff_hair.py`: dark scalp shell with a jagged hairline plus 27 flame-blade locks (crimson, ember tips).
- `ff_clothing.py`: garments fitted by offsetting the body stations: trousers, boots (they carry the feet), cropped sleeveless top, belt with buckle, sash with knot and tails, four split coat-tail panels, two-layer scarf with popped collar, chest drape and back tails, fingerless gloves.
- `ff_armor.py`: shin plates, bracers, left pauldron (three lames, three flame blades, ember gem, strap).
- `ff_rig.py`: skinning (see below) and `pose()` test poses; `ff_review.py`: front/side/back/three-quarter and close-up renders.

## Rig
- Body: Blender bone-heat weights (root and leaf bones excluded). Tight clothing copies body weights from the nearest skin point. Head, face, ears and hair: `Head`. Hands/gloves/boots: the house distance scheme from `build_heroes.py`. Bracers/shin plates: rigid.
- Pauldron: each plate rigid with the average weights of the skin under it (top plate leaned halfway to the next) so lames slide like real armour; strap `upperarm_l`.
- Coat tails, sash tails, scarf tails and drape: gradients (pelvis → thigh, spine_03 → spine_02).
- Max 4 bones per vertex, normalised; every vertex weighted.

## Tests Performed
- Renders at every step (front, side, back, three-quarter); back-face-culled render showed no flipped faces.
- Pose test (idle arms down, guard with raised arm and head turn, lunge stance): no detached parts; pauldron and strap stay on the arm.
- Not tested in Godot: nothing exported yet.

## Unresolved Issues
- Not exported or tested with the game's retargeted animations.
- No UVs (flat colours only).
- Coat tails can intersect the legs in extreme poses (no cloth simulation).
- Thin dark band where the scalp shell edge shows between the fringe locks.
- `fire_fighter.blend1` (Blender backup) sits next to the file; don't commit it.

## Follow-up: test export (flat colours, no UVs)
- `tools/blender/export_fire_proto.py` (headless: `blender -b tools/blender/source/fire_fighter.blend --python tools/blender/export_fire_proto.py -- <out.glb>`) → `assets/characters/heroes/prototypes/fire_fighter_proto.glb` (19 meshes, 65-joint skin). Needs `use_active_scene=True`, or the file's leftover default scene (a 2 m cube) is exported too.
- Temporary `scenes/tests/_fire_proto_preview_tmp.tscn` + script: swaps the prototype in as the Fire model at runtime (no production file changed), captures idle (4 angles), the 3-hit combo, run and jump. All animations retarget correctly; ToonStyle outline applies.
- Seen in-game: skin reads paler/greyer than in Blender; in the jump a coat-tail panel kicks out behind the back leg (thigh weight on the hem).
- The temporary preview scene/script was deleted before committing.

## Follow-up: fixes and swap-in (owner approved)
- Skin `FF_Skin`/`face_skin_fire` → (0.6, 0.32, 0.2): the toon light washed the old tone out to grey on the faceted mesh. Coat-tail hem thigh follow 0.55 → 0.35 (no more kick-out in jumps). Verified in the preview captures.
- `player.tscn` Fire model → `prototypes/fire_fighter_proto.glb` (`fire_hero.glb` kept on disk for revert; the AI keeps `fire_rival.glb`). `match_flow_test` now identifies the Fire model by its `FF_Body` mesh.
- All 15 suites + online test pass.

## Recommended Next Steps
Owner review → UVs → export a test GLB and check it in-game with the real animations → replace `fire_hero.glb` only with approval.
