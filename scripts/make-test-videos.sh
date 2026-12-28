#!/bin/bash
# Erzeugt die winzigen Testvideos für MediaProbeTests. Braucht ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/../Packages/RenameKit/Tests/MediaProbeTests/Fixtures"
rm -f ./*.mkv ./*.mp4

make() { # Datei Größe Bildrate, danach je Tonspur: Layout Sprache Titel
  local file="$1" size="$2" rate="$3"; shift 3
  local inputs=(-f lavfi -i "color=black:size=$size:rate=$rate") maps=(-map 0:v) meta=() index=0
  while (($#)); do
    inputs+=(-f lavfi -i "anullsrc=channel_layout=$1:sample_rate=48000")
    maps+=(-map "$((index + 1)):a")
    meta+=("-metadata:s:a:$index" "language=$2" "-metadata:s:a:$index" "title=$3")
    index=$((index + 1)); shift 3
  done
  ffmpeg -v error -y "${inputs[@]}" "${maps[@]}" ${meta[@]+"${meta[@]}"} -t 1 \
    -c:v libx264 -preset ultrafast -pix_fmt yuv420p -c:a aac -b:a 32k -bitexact "$file"
}

make "Mehrere Tonspuren.mkv" 1920x800 24 7.1 eng "" 5.1 ger "" stereo ger "Kommentar"
make "Mehrere Tonspuren.mp4" 1280x536 25 5.1 eng "" stereo deu ""
make "Ohne Deutsch ä.mkv" 3840x1608 24 stereo eng "" 5.1 fra ""
make "Ohne Ton.mkv" 720x432 25
printf 'kein Video' > Kaputt.mkv
