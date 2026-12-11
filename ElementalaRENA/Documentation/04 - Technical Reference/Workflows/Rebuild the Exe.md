# Rebuild the Exe
Only when the game is closed (`tasklist | grep -i ElementalArena`).
```bash
$GV --headless --path . --export-pack "Windows Desktop" build/ElementalArena/ElementalArena.pck
```
The existing `ElementalArena.exe` (renamed stock Godot runtime) loads the new `.pck`. Fresh full build: `tools/build_windows.sh`. See [[Development Environment]].
- Keep the pack lean (D33): `build/`, `Concept Art/`, `Models/` and the texture starter pack carry `.gdignore`; `export_presets.cfg` excludes Unity copies, unused hairstyles/mannequin/parkour clips and the old hero/rival models. Anything new that the game never loads belongs in an ignored folder or the exclude filter.
