# Session - 2026-12-08 - Water Fighter

## Objective
Build the Water fighter as a girl with long hair, to the same [[Character Art Direction]] and method as the Fire fighter ([[Session - 2026-12-08 - Fire Fighter Prototype]]), live in Blender via Blender MCP. Preview → owner approval → export → in-game check → owner approval → swap in.

## Changes Made
`tools/blender/source/water_fighter.blend` (scene `Water_Fighter`), made from a copy of `fire_fighter.blend` (Fire file untouched); every part rebuilt by `wf_*` scripts stored inside ([[Blender Workflow]] §1a):
- `wf_anatomy.py`: Fire's station tables reworked: bust (the pec term on the bust line), under-bust crease, narrow waist (0.112 half-width), wide hips and glutes, narrower shoulders, slimmer neck/arms (per-station scale), fuller thighs, slim knees and calves, smaller hands. No ab blocks.
- `wf_head.py`: brow ridge softened, jaw narrowed, chin shortened and pointed; large rounded eyes with a lash line and outer flick, cyan irises with two glints, soft arched brows, small lips (`face_*_water` materials).
- `wf_hair.py`: scalp shell plus 20 locks lofted along Catmull-Rom splines through hand-placed points, faceted ribbon section (centre ridge), widening then tapering to a darker cyan tip. Side part on her left, fringe swept to her right, curtain to mid-back, a long lock in front of her right shoulder, left side tucked behind the ear. Roots leave along the skull (a root along the normal twisted the ribbon into shards).
- `wf_clothing.py`: deep-blue bodysuit with a high pale collar, royal lapel projected from her left collarbone to her right hip, right long sleeve with a pale cuff, left forearm cloth wrap, fingerless gloves, navy leggings, knee boots with a pointed cuff, pale obi with royal cord, back bow and two ribbon tails laid over the skirt, four asymmetric skirt panels (long on her left, short on her right) with wave-cut hems.
- `wf_armor.py`: right-shoulder capelet (three cloth tiers, scalloped hems, silver bezel and water gem), built over the left-arm stations and mirrored.
- `wf_rig.py`: Fire's scheme; long hair hands Head → `spine_03` below the jaw; skirt and obi tails pelvis → thigh gradients; capelet tiers rigid with averaged skin weights.
- `tools/blender/export_water_proto.py` → `assets/characters/heroes/prototypes/water_fighter_proto.glb` (18 meshes, ~8.9k tris).
- `player.tscn`: the player's Water model → the prototype (`water_hero.glb` kept for revert; the AI keeps `water_rival.glb`). `match_flow_test` checks the Water model by `WF_Body`.

## Tests Performed
- Blender review renders (front/side/back/three-quarter, head close-ups) at each step; pose tests idle/guard/stance: no detached parts, every vertex weighted.
- Temporary in-game preview scene (deleted): idle from four angles, the 3-hit Water combo, run, jump. Animations retarget correctly; toon outline applies.
- All 15 suites + online test pass (including the new `match_flow_test` check). Several suites end with the engine's non-fatal "ObjectDB instances leaked at exit" warning; not compared against a pre-change baseline.

## Unresolved Issues
- No UVs. Skin reads pale under the toon light (not yet tuned like Fire's).
- The long left skirt panel swings out behind the leg when running; hair and panels can clip in fast moves (no cloth sim).
- The capelet reads like a puffed sleeve from some angles.
- Not hand-played.

## Recommended Next Steps
Owner hand-play → skin tone tune if needed → UVs → rival variants → Earth fighter.

## Follow-up: open tasks, Earth and Lightning prototypes (same day)
- Committed the Water fighter (`48714b2`) and rebuilt the `.pck`.
- Water: skin (0.74,0.47,0.36) → (0.64,0.37,0.27) (read near-white under the toon light); long skirt panel thigh follow 0.35 → 0.22 (kicked out when running); new `WF_CapeDrape` half-cape from the right shoulder down the back (the capelet alone read as a puffed sleeve), weighted `spine_03` → `spine_02`; `wf_uv.py` Smart UV on every part. Re-exported.
- Earth prototype `tools/blender/source/earth_fighter.blend` and Lightning prototype `lightning_fighter.blend`, both copied from the Fire file, built, rigged (no unweighted vertices), UV'd and pose-tested (idle, guard, stance) in Blender. Not exported; awaiting owner approval.
- Owner approved the previews. Lightning got more character: right steel pauldron with gold bolt fins and an electric gem, violet/gold zigzag streamers at the left hip, a gold bicep band, glowing boot bands.
- **Bug found and fixed in all four fighter files:** `bmesh.ops.solidify` on freshly built faces offset along zero normals, so cloth panels and armour plates had zero thickness; the outside and lining faces coincided and z-fought in Godot (Lightning's tabard and pauldron, Earth's tassets showed their lining colour). Fix: `bm.normal_update()` before every solidify; rebuilt clothing/armour, re-rigged, re-exported. Fire gained Smart UVs (`ff_uv.py`) at the same time.
- One `tools/blender/export_fighter_proto.py` (prefix from the scene name) replaces `export_fire_proto.py` / `export_water_proto.py`. Earth and Lightning exported and swapped into `player.tscn` (D16); `match_flow_test` checks the Earth, Water and Lightning models. In-game captures of all four (idle front/three-quarter/back, combo, run, jump) look right.
