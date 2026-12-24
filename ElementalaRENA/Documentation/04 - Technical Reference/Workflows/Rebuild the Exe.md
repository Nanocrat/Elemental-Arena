# Rebuild the Exe
Only when the game is closed (`tasklist | grep -i ElementalArena`).
```bash
$GV --headless --path . --export-pack "Windows Desktop" build/ElementalArena/ElementalArena.pck
```
The existing `ElementalArena.exe` (renamed stock Godot runtime) loads the new `.pck`. Fresh full build: `tools/build_windows.sh`. See [[Development Environment]].
- **Game icon** (2026-12-13, owner pick A: Fire's face from the select artwork): `python tools/make_game_icon.py` writes `icon.png` (`config/icon`, window) and `icon.ico` (`config/windows_native_icon`, taskbar; packed via `include_filter`). `tools/build_windows.sh` swaps the stock Godot icon inside the copied exe with `python tools/set_exe_icon.py <exe> icon.ico` (Windows `UpdateResource`, no third-party tools; replaces the `GODOT_ICON` group). A pck-only rebuild keeps the exe, so its icon is already set.
- Keep the pack lean (D33): `build/`, `references/concept_art/`, `references/meshy_models/` and the texture starter pack carry `.gdignore`; `export_presets.cfg` excludes Unity copies, unused hairstyles/mannequin/parkour clips and the old hero/rival models. Anything new that the game never loads belongs in an ignored folder or the exclude filter.
