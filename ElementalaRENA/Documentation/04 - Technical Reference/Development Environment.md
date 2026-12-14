# Development Environment

| Tool | Location |
|---|---|
| Godot 4.4 console | `C:/Users/celci/Desktop/Godot Engine/Godot_v4.4-stable_win64_console.exe` |
| Blender | `E:/SteamLibrary/steamapps/common/Blender/blender.exe` |
| Python 3 + Pillow | `python` |
| Build output | `build/ElementalArena/ElementalArena.exe` + `.pck` (gitignored) |

- Git root is `E:\Godot`, one level above the Godot project.
- Import: `"$GV" --headless --path . --import`. Run a scene: `"$GV" --path . res://<scene>.tscn` (windowed for screenshots).
- Export templates are not installed → [[Rebuild the Exe]].
- Generators in `tools/`: `blender/build_heroes.py`, `blender/build_bending_anims.py`, `blender/build_props.py`, `blender/build_castle_kit.py`, `blender/painted_textures.py`, `blender/preview_lineup.py`, `blender/export_fighter_proto.py` (exports a fighter from `blender/source/<element>_fighter.blend`), `blender/build_valley_textures.py`, `blender/inspect_character.py`, `generate_ability_icons.py`, `generate_fire_flipbook.py`, `generate_placeholder_sfx.py`, `build_windows.sh`, `run_online_test.sh`.

## BlendRelay (live Blender MCP, 2026-12-10, D27)
- Source: [shefq/blendrelay-mcp](https://github.com/shefq/blendrelay-mcp) (MIT; add-on GPL-3). Add-on v1.0.0 installed as a Blender 5.3 extension (`blendrelay_mcp`); N-panel → **BlendRelay** → **Connect**.
- Claude Code: `claude mcp add blendrelay --scope local -- uvx blendrelay-mcp==1.0.0 mcp` (stored in `~/.claude.json` for project `E:/Godot`; tools appear as `mcp__blendrelay__*` in **new** sessions). Keep the pinned version equal to the add-on's; update both with `uvx --refresh blendrelay-mcp setup`.
- A shared runtime (`%LOCALAPPDATA%\BlendRelayMCP`) sits between agents and Blender. It only accepts reference images under the folder it was **started from** (`--allow-source-root`). If `blendrelay_register_source` says `SOURCE_NOT_ALLOWED`, stop the `blendrelay_runtime.cli` processes, let a server started from `E:\Godot` restart it, then reconnect the add-on (panel **Connect**, or `bpy.ops.blendrelay.refresh()`).
- Its asset providers (Poly Haven, Poly Pizza) are enabled by default; we don't use them (Owner Preferences). Turning them off in the panel's asset settings is the owner's call.
- Diagnostics: `uvx blendrelay-mcp doctor`. The official Blender MCP (`mcp__Blender__*`) remains a fallback.
