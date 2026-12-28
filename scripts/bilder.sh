#!/bin/bash
# Erzeugt Beispielvideos in einem temporären Ordner und nimmt damit die Bilder für die README auf.
# Übernimmt kurz Maus und Tastatur. Braucht ffmpeg. Mit --alle laufen dabei alle Oberflächentests.
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/xcodebuild.sh

work=$(mktemp -d /tmp/rde.XXXXXX) # kurz, weil der Pfad auf den Bildern steht
trap 'rm -rf "$work"' EXIT
mkdir "$work/videos"
video() { # Name, Größe, Kanäle
    ffmpeg -v error -f lavfi -i "color=s=$2:d=1:r=5" -f lavfi -i "anullsrc=cl=$3" -t 1 \
        -c:v libx264 -preset ultrafast -c:a ac3 -metadata:s:a:0 language=ger "$work/videos/$1"
}
video "Dune.2021.German.DL.2160p.WEB.x265.mkv" 3840x2160 5.1
video "oldboy.german.bdrip.mkv" 1920x1080 stereo
video "Dark.S01E01.German.1080p.WEB.x264.mkv" 640x360 stereo
video "dark_1x02_german.mkv" 640x360 stereo
video "Dark - S01E03 - Gestern und heute.mkv" 640x360 stereo
video "Urlaub Ostsee.mkv" 640x360 stereo

# Eine kleine Ablage, in der es „Dark“ schon gibt.
mkdir -p "$work/ablage/Neu" "$work/ablage/Filme" "$work/ablage/Serien/Dark/Staffel 1"
touch "$work/ablage/Filme/Alt.mkv" "$work/ablage/Serien/Dark/Staffel 1/Notiz.txt"
cp "$work/videos/Dune.2021.German.DL.2160p.WEB.x265.mkv" "$work/ablage/Neu/"
for name in Dark.S01E01 Dark.S02E02 Winden.S01E03; do
    cp "$work/videos/dark_1x02_german.mkv" "$work/ablage/Neu/$name.mkv"
done

only=(-only-testing:RDE-renameUITests/LaunchTests/testAussehenUndTastatur
      -only-testing:RDE-renameUITests/LaunchTests/testVerschiebenInAblageordner)
[ "${1:-}" = --alle ] && only=()
mkdir -p build
xcodegen generate --quiet
export TEST_RUNNER_RDE_BILDER="$work/videos" TEST_RUNNER_RDE_ABLAGE="$work/ablage"
run_xcodebuild build/xcodetest.log test -project RDE-rename.xcodeproj -scheme RDE-rename \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData ${only[@]+"${only[@]}"}

result=$(ls -dt build/DerivedData/Logs/Test/*.xcresult | head -1)
xcrun xcresulttool export attachments --path "$result" --output-path "$work/bilder" >/dev/null
mkdir -p docs/bilder
python3 - "$work/bilder" docs/bilder <<'P'
import json, shutil, sys
source, target = sys.argv[1:]
for test in json.load(open(f"{source}/manifest.json")):
    for item in test["attachments"]:
        name = item["suggestedHumanReadableName"].split("_")[0]
        if name.startswith(("Vorschau-", "Suche-", "Ablage-")):
            shutil.copy(f"{source}/{item['exportedFileName']}", f"{target}/{name.lower()}.png")
P
