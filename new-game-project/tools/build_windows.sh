#!/usr/bin/env bash
# Builds a shareable Windows copy of the game into build/ElementalArena/ and zips it.
# Usage: tools/build_windows.sh [path-to-Godot_v4.4-stable_win64.exe]
#
# No export templates needed: the game is exported as a .pck and paired with the stock
# Godot 4.4 runtime renamed to ElementalArena.exe (Godot runs <exe name>.pck automatically).
# Once Godot's export templates are installed, `godot --export-release "Windows Desktop"`
# makes a smaller single-exe build instead.
set -euo pipefail
GODOT_GUI="${1:-/c/Users/celci/Desktop/Godot_v4.4-stable_win64.exe}"
GODOT_CONSOLE="${GODOT_GUI%.exe}_console.exe"
cd "$(dirname "$0")/.."
OUT=build/ElementalArena
rm -rf "$OUT" build/ElementalArena.zip
mkdir -p "$OUT"
"$GODOT_CONSOLE" --headless --export-pack "Windows Desktop" "$OUT/ElementalArena.pck"
cp "$GODOT_GUI" "$OUT/ElementalArena.exe"
cat > "$OUT/README.txt" <<'TXT'
ELEMENTAL ARENA
===============
Run ElementalArena.exe. Keep ElementalArena.pck in the same folder.

PLAY ONLINE
-----------
Host:  Play Online -> Host. Tell your friend your IP address.
       Over the internet you need to forward UDP port 7777 on your router to this PC
       (or both join the same LAN / a VPN such as Tailscale or ZeroTier).
       Allow ElementalArena.exe through Windows Firewall when asked.
Join:  Play Online -> type the host's IP -> Join. The host presses Start Duel.

Windows SmartScreen may warn because the exe isn't signed: More info -> Run anyway.
TXT
(cd build && powershell.exe -NoProfile -Command "Compress-Archive -Path 'ElementalArena' -DestinationPath 'ElementalArena.zip' -Force")
echo "Built $OUT and build/ElementalArena.zip"
