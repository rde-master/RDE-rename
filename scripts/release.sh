#!/bin/bash
# Veröffentlicht den Stand von main als neue Version.
# Aufruf: scripts/release.sh [--ohne-oberflaeche] [--version x.y.z]
# Ohne --version ergibt sich die Version aus den Commits seit dem letzten Tag.
set -euo pipefail
cd "$(dirname "$0")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
repo="rde-master/RDE-rename"
test_options=()
version=""
while (($#)); do
  case "$1" in
    --ohne-oberflaeche) test_options+=("$1"); shift ;;
    --version) version="${2:?Version fehlt}"; shift 2 ;;
    *) echo "Unbekannte Option: $1" >&2; exit 2 ;;
  esac
done

[[ "$(git branch --show-current)" == main ]] || { echo "Nur von main aus veröffentlichen." >&2; exit 1; }
[[ -z "$(git status --porcelain)" ]] || { echo "Es gibt nicht eingecheckte Änderungen." >&2; exit 1; }
git fetch --quiet --tags origin main
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || { echo "main ist nicht auf dem Stand von GitHub." >&2; exit 1; }

version="${version:-$(node scripts/release-notes.mjs version)}"
[[ -n "$version" ]] || { echo "Nichts zu veröffentlichen."; exit 0; }
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Ungültige Version: $version" >&2; exit 1; }
# Steigt mit jedem Commit auf main; Sparkle vergleicht anhand dieser Nummer.
build="$(git rev-list --count HEAD)"
dmg="build/release/RDE-rename-$version.dmg"
echo "Version $version (Build $build)"

scripts/test.sh ${test_options[@]+"${test_options[@]}"}

# Scheitert etwas vor dem Hochladen, bleibt das Repo unverändert.
trap 'git checkout --quiet -- CHANGELOG.md' ERR
rm -rf build/release
mkdir -p build/release
node scripts/release-notes.mjs notes "$version" > build/release/notes.md
node scripts/release-notes.mjs write "$version"
scripts/build.sh "$version" "$build"
scripts/sign.sh build/RDE-rename.app
scripts/package-dmg.sh build/RDE-rename.app "$dmg"
scripts/make-appcast.sh "$version" "$build" "$dmg" \
  build/DerivedData/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update build/release/appcast.xml

# Erst als Entwurf hochladen, dann Commit und Tag, zuletzt freigeben. So zeigt
# „latest“ nie auf ein unvollständiges Release.
gh release create "v$version" --repo "$repo" --draft --target main --title "v$version" \
  --notes-file build/release/notes.md "$dmg" build/release/appcast.xml
trap - ERR
git commit --quiet -m "chore: Version $version" -- CHANGELOG.md
git tag "v$version"
git push --quiet --atomic origin main "v$version"
gh release edit "v$version" --repo "$repo" --draft=false --latest
echo "Veröffentlicht: https://github.com/$repo/releases/tag/v$version"
