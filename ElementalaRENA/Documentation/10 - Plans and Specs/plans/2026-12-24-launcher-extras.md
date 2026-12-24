# Launcher extras: design and plan

Approved by the owner 2026-12-24 ("Build those four"). Extends [2026-12-22-launcher.md](2026-12-22-launcher.md).

**Why:** the launcher can't update itself, so every launcher feature would need a new manual download. Friends also have no way to fix a damaged file or send a crash log.

**Approaches:** the launcher swaps its own exe (picked: no extra program, one download); a tiny starter exe that updates the real launcher (a second program to keep); an installer (heavier, more warnings from Windows).

**Rules**
- Self-update: `manifest.json` gets an optional `launcher` entry; older launchers ignore it. Checked before the game files. Downloaded beside the exe as `.new`, SHA-256 verified, swapped by rename, restarted. Any failure keeps the running launcher and carries on with the game.
- `build.sh` rebuilds only when an input changed: the compiler's output differs every time, and friends would re-download an unchanged launcher.
- Repair: hashes every installed file instead of trusting `installed.json`, downloads only the bad ones.
- Report: a zip on the desktop with the game's logs, version and Windows version. Nothing is sent. No settings or player name file.
- Shortcut: asked once. Copies the launcher to the install folder and links there, so clearing Downloads doesn't break it.
- PLAY stays the only big button; Repair and Report a problem are small links under the bar.
- Left out: crash notice, version history, smaller updates, invite links.

**Look** (owner picked A of three previews, 2026-12-24): the main menu's scroll; Fire from behind, feet wide, fists low, both soles on the hill; Play as the red seal; progress as a brush stroke; the update's name as headline over a scrolling notes sheet. The other two: a featured fighter in a brush circle (a new launcher download per picture), seven seals (busier).

**Tasks** (test first, in `tools/launcher/test_launcher.py`)
1. Self-update: `Updater.cs`, `Program` in `Launcher.cs`, `make_feed.py`, `build.sh`, `publish_update.sh`. Tests: an old launcher replaces itself, restarts and installs the game; a damaged or unsafe launcher entry changes nothing.
2. Repair: `Updater.Update(repair)`. Test: same-size damage is missed by a normal start and fixed by repair, downloading only that file.
3. Report and shortcut: `DesktopFiles.cs`. Tests: zip contents, also while a log is open in the game; a shortcut in a non-Latin folder.
4. Window: links, one-time question. Checked by screenshot.
5. The launcher friends have today still installs from the new feed.
