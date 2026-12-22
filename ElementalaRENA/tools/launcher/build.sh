#!/usr/bin/env bash
# Builds build/ElementalArenaLauncher.exe with the C# compiler that ships with Windows.
set -euo pipefail
cd "$(dirname "$0")/../.."
CSC=/c/Windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe
mkdir -p build/launcher
python tools/launcher/make_art.py build/launcher/art.jpg
"$CSC" -nologo -target:winexe -optimize+ -warnaserror+ -out:build/ElementalArenaLauncher.exe -win32icon:icon.ico \
	-resource:build/launcher/art.jpg,art.jpg -resource:assets/ui/fonts/Cinzel.ttf,title.ttf \
	-r:System.Web.Extensions.dll -r:System.Windows.Forms.dll -r:System.Drawing.dll \
	'tools\launcher\Launcher.cs' 'tools\launcher\Updater.cs'
echo "Built build/ElementalArenaLauncher.exe"
