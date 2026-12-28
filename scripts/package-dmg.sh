#!/bin/bash
# Verpackt die App. Aufruf: scripts/package-dmg.sh <App> <Ziel.dmg>
set -euo pipefail
app="${1:?App fehlt}"
dmg="${2:?Ziel fehlt}"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/$(basename "$app")"
ln -s /Applications "$stage/Programme"
mkdir -p "$(dirname "$dmg")"
hdiutil create -quiet -ov -format UDZO -fs HFS+ -volname "RDE-rename" -srcfolder "$stage" "$dmg"
