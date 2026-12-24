#!/usr/bin/env bash
# Builds build/ElementalArenaLauncher.exe with the C# compiler that ships with Windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
CSC=/c/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe
BUILT=build/launcher/ElementalArenaLauncher.exe
BRUSH=assets/ui/fonts/ProtestRevolution-Regular.ttf
PEN=assets/ui/fonts/YuseiMagic-Regular.ttf
PICTURES=()
for picture in background.jpg stroke.png play.png play_lit.png play_off.png; do   # painted by art/launcher_art.tscn
	PICTURES+=("-resource:tools/launcher/art/$picture,$picture")
done
mkdir -p build/launcher
# Every compile gives a different file, and friends download each new one: only rebuild when something changed.
if [ ! -f $BUILT ] || [ -n "$(find tools/launcher/*.cs tools/launcher/art/*.{jpg,png} tools/launcher/build.sh icon.ico $BRUSH $PEN -newer $BUILT)" ]; then
	"$CSC" -nologo -target:winexe -optimize+ -warnaserror+ "-out:$BUILT" -win32icon:icon.ico \
		-resource:$BRUSH,brush.ttf -resource:$PEN,pen.ttf "${PICTURES[@]}" \
		-r:System.Web.Extensions.dll -r:System.Windows.Forms.dll -r:System.Drawing.dll -r:System.IO.Compression.dll \
		'tools\launcher\Launcher.cs' 'tools\launcher\Updater.cs' 'tools\launcher\DesktopFiles.cs' 'tools\launcher\Ink.cs'
fi
# A copy, because a launcher that runs may replace itself with the published one.
cp $BUILT build/ElementalArenaLauncher.exe
echo "Built build/ElementalArenaLauncher.exe"
