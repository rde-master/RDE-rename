#!/bin/bash
# Alle Tests auf dem Mac. Aufruf: scripts/test.sh [--ohne-oberflaeche]
# Die Oberflächentests übernehmen kurz Maus und Tastatur.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

# Voneinander unabhängig, deshalb gleichzeitig.
node --test scripts/*.test.mjs &
scripts_pid=$!
xcrun swift test --package-path Packages/RenameKit &
logic_pid=$!
failed=0
if [[ "${1:-}" != "--ohne-oberflaeche" ]]; then
  mkdir -p build
  source scripts/xcodebuild.sh
  { xcodegen generate --quiet && run_xcodebuild build/xcodetest.log test -project RDE-rename.xcodeproj -scheme RDE-rename \
    -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData; } || failed=1
fi
wait "$scripts_pid" || failed=1
wait "$logic_pid" || failed=1
((failed == 0)) || { echo "Tests fehlgeschlagen." >&2; exit 1; }
echo "Alle Tests grün."
