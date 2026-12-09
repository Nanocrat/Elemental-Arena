# Hero Models
```bash
B=/e/SteamLibrary/steamapps/common/Blender/blender.exe
C="assets/characters/Universal Base Characters[Standard]/Base Characters/Godot - UE"
$B -b --factory-startup --python tools/blender/build_heroes.py -- "$C/Superhero_Male_FullBody.gltf" assets/characters/heroes [element ...]
$GV --headless --path . --import
```
Writes `<element>_hero.glb` and `<element>_rival.glb`. Technique: cross-section rings lofted along the skeleton, skinned to the nearest allowed bones; cloth panels get weight gradients; head ×1.2; jointed fingers; `face_*` materials skip outlines. Edit `DESIGNS` in `tools/blender/build_heroes.py`; lineup render with `tools/blender/preview_lineup.py`.

## Remade fighters ([[Character Art Direction]], D14)
Fighters are being remade one at a time as hand-designed models. **Fire**, **Water**, **Earth** and **Lightning** are done; the player uses them, while the other heroes and all rivals still come from `build_heroes.py`.
- Source: `tools/blender/source/fire_fighter.blend` (scene `Fire_Fighter`). Build scripts live inside as Text blocks: `ff_anatomy.py` (body from designed cross-sections), `ff_head.py` (head + projected face), `ff_hair.py`, `ff_clothing.py`, `ff_armor.py`, `ff_rig.py` (skinning + test poses), `ff_review.py` (review renders). `REF_Lightning` in the file is reference only.
- Rig: same 65-bone skeleton as every hero, so the game's runtime retargeting works unchanged. Body = bone heat; tight clothes copy body weights; armour plates are rigid per piece; hanging cloth uses gradients; max 4 bones per vertex.
- Export (any remade fighter): `$B -b tools/blender/source/<element>_fighter.blend --python tools/blender/export_fighter_proto.py -- assets/characters/heroes/prototypes/<element>_fighter_proto.glb`, then `$GV --headless --path . --import`. The file's leftover default scene must not be exported (`use_active_scene`).
- Check in-game: the Fire model is in `player.tscn`, so the test arena shows it; `match_flow_test` checks the Fire model is loaded (`FF_Body`).
- Details and history: [[Session - 2026-12-08 - Fire Fighter Prototype]].
- **Water** (D15): `tools/blender/source/water_fighter.blend` (scene `Water_Fighter`), started as a copy of the Fire file; scripts `wf_anatomy.py` (feminine stations: bust, narrow waist, wide hips, slimmer limbs), `wf_head.py`, `wf_hair.py` (long locks lofted along hand-placed splines), `wf_clothing.py`, `wf_armor.py` (right-shoulder capelet), `wf_rig.py` (long hair hands Head → `spine_03`), `wf_review.py`. `match_flow_test` checks the Water model (`WF_Body`). Details: [[Session - 2026-12-08 - Water Fighter]].
- **Earth** (D16): `earth_fighter.blend` (scene `Earth_Fighter`, `EF_*`, scripts `ef_*`): Fire's stations broadened; short slab hair; forest tunic, baggy olive trousers, plated tassets, two stone pauldrons with green gems, heavy bracers and shin plates.
- **Lightning** (D16): `lightning_fighter.blend` (scene `Lightning_Fighter`, `LF_*`, scripts `lf_*`): Fire's stations a touch leaner; the original Lightning outfit kept and refined (white spiky hair with electric tips, high gold collar, gold zigzag bolt, gold belt, split zigzag-hem tabard, gold-banded boots, banded left gauntlet), plus a right steel pauldron with gold bolt fins, violet/gold zigzag streamers at the left hip, a gold bicep band and glowing boot bands. The original `lightning_hero.glb` is untouched (kept for revert).
- Each remade file also has a `*_uv.py` (Smart UV Project on every part). Next fighter: copy a `.blend`, rename the scene and object prefix, rewrite the station tables and garments; keep the skeleton. Beware `sed` renames hitting `REF_Lightning`. Call `bm.normal_update()` before `bmesh.ops.solidify` on freshly built faces, or the shell gets zero thickness (coincident faces z-fight in Godot and show the lining).
