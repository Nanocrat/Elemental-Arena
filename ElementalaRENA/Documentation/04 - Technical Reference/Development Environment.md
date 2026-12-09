# Development Environment

| Tool | Location |
|---|---|
| Godot 4.4 console | `C:/Users/celci/Desktop/Godot_v4.4-stable_win64_console.exe` |
| Blender | `E:/SteamLibrary/steamapps/common/Blender/blender.exe` |
| Python 3 + Pillow | `python` |
| Build output | `build/ElementalArena/ElementalArena.exe` + `.pck` (gitignored) |

- Git root is `E:\Godot`, one level above the Godot project.
- Import: `$GV --headless --path . --import`. Run a scene: `$GV --path . res://<scene>.tscn` (windowed for screenshots).
- Export templates are not installed → [[Rebuild the Exe]].
- Generators in `tools/`: `blender/build_heroes.py`, `blender/build_bending_anims.py`, `blender/build_props.py`, `blender/build_castle_kit.py`, `blender/painted_textures.py`, `blender/preview_lineup.py`, `blender/export_fighter_proto.py` (exports a fighter from `blender/source/<element>_fighter.blend`), `blender/build_valley_textures.py`, `blender/inspect_character.py`, `generate_ability_icons.py`, `generate_fire_flipbook.py`, `generate_placeholder_sfx.py`, `build_windows.sh`, `run_online_test.sh`.
