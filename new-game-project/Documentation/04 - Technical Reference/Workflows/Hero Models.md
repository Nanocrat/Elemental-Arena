# Hero Models
```bash
B=/e/SteamLibrary/steamapps/common/Blender/blender.exe
C="assets/characters/Universal Base Characters[Standard]/Base Characters/Godot - UE"
$B -b --factory-startup --python tools/blender/build_heroes.py -- "$C/Superhero_Male_FullBody.gltf" assets/characters/heroes [element ...]
$GV --headless --path . --import
```
Writes `<element>_hero.glb` and `<element>_rival.glb`. Technique: cross-section rings lofted along the skeleton, skinned to the nearest allowed bones; cloth panels get weight gradients; head ×1.2; jointed fingers; `face_*` materials skip outlines. Edit `DESIGNS` in `tools/blender/build_heroes.py`; lineup render with `tools/blender/preview_lineup.py`.
