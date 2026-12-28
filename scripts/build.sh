#!/bin/bash
# Baut die App als Release. Aufruf: scripts/build.sh <Version> <Buildnummer>
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
version="${1:?Version fehlt}"
build="${2:?Buildnummer fehlt}"

mkdir -p build
xcodegen generate --quiet
source scripts/xcodebuild.sh
run_xcodebuild build/xcodebuild.log -project RDE-rename.xcodeproj -scheme RDE-rename -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/DerivedData \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build" \
  build

rm -rf build/RDE-rename.app
ditto build/DerivedData/Build/Products/Release/RDE-rename.app build/RDE-rename.app
