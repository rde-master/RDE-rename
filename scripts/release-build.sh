#!/bin/bash
# Baut, signiert und verpackt ein Release. Wird von semantic-release aufgerufen,
# nachdem CHANGELOG.md den neuen Eintrag enthält.
# Aufruf: scripts/release-build.sh <Version> <Buildnummer>
set -euo pipefail
cd "$(dirname "$0")/.."
version="${1:?Version fehlt}"
build="${2:?Buildnummer fehlt}"
dmg="build/release/RDE-rename-$version.dmg"

scripts/build.sh "$version" "$build"
scripts/sign.sh build/RDE-rename.app
scripts/package-dmg.sh build/RDE-rename.app "$dmg"
scripts/make-appcast.sh "$version" "$build" "$dmg" \
  build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update build/release/appcast.xml
