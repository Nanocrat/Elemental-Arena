#!/usr/bin/env bash
# Publishes the current game to everyone's launcher (GitHub Releases, public).
# Usage: tools/publish_update.sh [--dry-run] "What's new" ["Another change" ...]
#   --dry-run  builds and packs everything into build/feed/ but uploads nothing.
# Versions count up from the last release. The game must be closed.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=Nanocrat/Elemental-Arena
DRY=0
if [ "${1:-}" = "--dry-run" ]; then DRY=1; shift; fi
[ $# -gt 0 ] || { echo "Say what's new: tools/publish_update.sh \"Steel sword throw\" \"Fixes\""; exit 1; }

LAST=$(gh release list --repo $REPO --limit 100 --json tagName --jq '[.[].tagName | select(test("^v[0-9]+$")) | .[1:] | tonumber] | max // 0')
VERSION=$((LAST + 1))
bash tools/build_windows.sh
bash tools/launcher/build.sh
rm -rf build/feed
python tools/launcher/make_feed.py build/ElementalArena "$VERSION" build/feed "$@"
cp build/ElementalArenaLauncher.exe build/feed/
if [ $DRY = 1 ]; then
	echo "Dry run: version $VERSION is ready in build/feed/, nothing was uploaded."
	exit 0
fi
# Uploads as a draft and goes public only once every file is up.
gh release create "v$VERSION" build/feed/* --repo $REPO --title "Elemental Arena $VERSION" --latest \
	--notes "$(printf -- '- %s\n' "$@")

New here? Download **ElementalArenaLauncher.exe** below and run it."
echo "Version $VERSION is live. Launcher link for new friends:"
echo "https://github.com/$REPO/releases/latest/download/ElementalArenaLauncher.exe"
