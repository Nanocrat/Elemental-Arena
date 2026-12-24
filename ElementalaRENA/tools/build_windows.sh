#!/usr/bin/env bash
# Builds a shareable Windows copy of the game into build/ElementalArena/ and zips it.
# Usage: tools/build_windows.sh [path-to-Godot_v4.4-stable_win64.exe]
#
# No export templates needed: the game is exported as a .pck and paired with the stock
# Godot 4.4 runtime renamed to ElementalArena.exe (Godot runs <exe name>.pck automatically).
# Once Godot's export templates are installed, `godot --export-release "Windows Desktop"`
# makes a smaller single-exe build instead.
set -euo pipefail
GODOT_GUI="${1:-/c/Users/celci/Desktop/Godot Engine/Godot_v4.4-stable_win64.exe}"
GODOT_CONSOLE="${GODOT_GUI%.exe}_console.exe"
cd "$(dirname "$0")/.."
OUT=build/ElementalArena
mkdir -p "$OUT"
# Empties the folder instead of removing it: an open Explorer window holds the folder itself.
rm -rf "${OUT:?}"/* build/ElementalArena.zip
"$GODOT_CONSOLE" --headless --export-pack "Windows Desktop" "$OUT/ElementalArena.pck"
cp "$GODOT_GUI" "$OUT/ElementalArena.exe"
# Swap the stock Godot icon in the copied runtime for the game icon (tools/make_game_icon.py).
python tools/set_exe_icon.py "$OUT/ElementalArena.exe" icon.ico
cat > "$OUT/README.txt" <<'TXT'
ELEMENTAL ARENA
===============
Run ElementalArena.exe. Keep ElementalArena.pck in the same folder.

PLAY ONLINE
-----------
Host:  Play Online -> Host, pick the mode (Duel, King of the Hill, Element Draft: 2 players;
       Free-for-all: 3-4; 2 vs 2: 4) and give friends your address.
       Which address, and how to play over the internet: see HOW_TO_PLAY_ONLINE.txt.
       Allow ElementalArena.exe through Windows Firewall when asked.
Join:  Play Online -> type the host's address -> Join. The host presses Start Match.

Windows SmartScreen may warn because the exe isn't signed: More info -> Run anyway.
TXT
cp HOW_TO_PLAY_ONLINE.txt "$OUT/HOW_TO_PLAY_ONLINE.txt"
(cd build && powershell.exe -NoProfile -Command "Compress-Archive -Path 'ElementalArena' -DestinationPath 'ElementalArena.zip' -Force")
echo "Built $OUT and build/ElementalArena.zip"
