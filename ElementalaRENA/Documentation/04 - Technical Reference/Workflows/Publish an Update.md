# Publish an Update
Sends the current game to every friend's launcher. **Public**: only when the owner asks. Close the game first.
```bash
bash tools/publish_update.sh "Steel sword throw" "Shadow combo fixes"   # each argument is one "what's new" line
bash tools/publish_update.sh --dry-run "test"                           # builds and packs into build/feed/, uploads nothing
```
- Builds the exe ([[Rebuild the Exe]]) and the launcher, numbers the version (last release + 1), uploads to GitHub Releases of `Nanocrat/Elemental-Arena`. It goes live once every file is up.
- New friends: https://github.com/Nanocrat/Elemental-Arena/releases/latest/download/ElementalArenaLauncher.exe.
- **Undo a bad version:** delete that release on GitHub; launchers go back to the one before.
- The version lives in `version.txt` beside the exe (only launcher installs have it). Local builds are "dev" and can't join friends on a published version (D66).
- Launcher: `tools/launcher/` (C#, built by `build.sh` with the compiler that ships with Windows). Installs to `%LOCALAPPDATA%\ElementalArena`. Test: `python tools/launcher/test_launcher.py`.
- A new file the game needs beside the exe must be added to `FILES` in `make_feed.py`.
