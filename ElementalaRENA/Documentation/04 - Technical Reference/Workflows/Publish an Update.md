# Publish an Update
Sends the current game to every friend's launcher. **Public**: only when the owner asks. Close the game first.
```bash
bash tools/publish_update.sh "Steel sword throw" "Shadow combo fixes"   # each argument is one "what's new" line
bash tools/publish_update.sh --dry-run "test"                           # builds and packs into build/feed/, uploads nothing
```
- First rewrite `UPDATE` and `NOTES` in `scripts/ui/patch_notes.gd` (menu tag and patch notes).
- Builds the exe ([[Rebuild the Exe]]) and the launcher, numbers the version (last release + 1), uploads to GitHub Releases of `Nanocrat/Elemental-Arena`. It goes live once every file is up.
- New friends: https://github.com/Nanocrat/Elemental-Arena/releases/latest/download/ElementalArenaLauncher.exe.
- **Undo a bad version:** delete that release on GitHub; launchers go back to the one before.
- The version lives in `version.txt` beside the exe (only launcher installs have it). Local builds are "dev" and can't join friends on a published version (D66).
- Launcher: `tools/launcher/` (C#, built by `build.sh` with the compiler that ships with Windows). Installs to `%LOCALAPPDATA%\ElementalArena`. Test: `python tools/launcher/test_launcher.py`.
- The launcher updates itself (D99) from the `launcher` entry in `manifest.json`. Friends whose launcher came with version 6 or earlier must download it once more from the link above; theirs keeps updating the game but not itself.
- `build.sh` recompiles only when an input changed, so an unchanged launcher isn't downloaded again. A local launcher with unpublished changes replaces itself with the published one when started normally; to look at it, start it with `--feed` and a local folder's URL.
- The launcher's headline is `UPDATE` from `scripts/ui/patch_notes.gd`; the lines under it are the arguments (long ones scroll).
- Launcher pictures: `$GV --path . res://tools/launcher/art/launcher_art.tscn` (needs a window) paints them into `tools/launcher/art/`: it poses Fire, measures the hill and stands him where both soles touch. Run it again after a change to Fire's model or the menu landscape, then `build.sh`.
- **Repair** rechecks every game file and downloads only the bad ones. **Report a problem** zips the game's logs (`%APPDATA%\Godot\app_userdata\Elemental Arena\logs`) and versions onto the desktop; ask for it soon after a crash, the game keeps only its last few logs.
- A new file the game needs beside the exe must be added to `FILES` in `make_feed.py`.
