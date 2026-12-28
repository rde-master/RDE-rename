#!/bin/bash
# Alle Tests auf dem Mac. Aufruf: scripts/test.sh [--ohne-oberflaeche]
# Die Oberflächentests übernehmen kurz Maus und Tastatur.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

node --test scripts/*.test.mjs
xcrun swift test --package-path Packages/RenameKit
if [[ "${1:-}" != "--ohne-oberflaeche" ]]; then
  mkdir -p build
  xcodegen generate --quiet
  xcodebuild test -quiet -project RDE-rename.xcodeproj -scheme RDE-rename \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData
fi
echo "Alle Tests grün."
