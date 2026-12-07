# Rebuild the Exe
Only when the game is closed (`tasklist | grep -i ElementalArena`).
```bash
$GV --headless --path . --export-pack "Windows Desktop" build/ElementalArena/ElementalArena.pck
```
The existing `ElementalArena.exe` (renamed stock Godot runtime) loads the new `.pck`. Fresh full build: `tools/build_windows.sh`. See [[Development Environment]].
