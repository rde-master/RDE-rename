#!/bin/bash
# Signiert das DMG und schreibt appcast.xml.
# Aufruf: scripts/make-appcast.sh <Version> <Buildnummer> <DMG> <sign_update> <Ziel.xml>
# Der private Schlüssel kommt aus SPARKLE_PRIVATE_KEY und wird nur über stdin weitergegeben.
set -euo pipefail
version="${1:?}"; build="${2:?}"; dmg="${3:?}"; sign_update="${4:?}"; out="${5:?}"
: "${SPARKLE_PRIVATE_KEY:?SPARKLE_PRIVATE_KEY fehlt}"

# Ergibt: sparkle:edSignature="…" length="…"
signature="$(printf '%s' "$SPARKLE_PRIVATE_KEY" | "$sign_update" --ed-key-file - "$dmg")"
[[ "$signature" == *edSignature=* ]] || { echo "Signatur fehlgeschlagen" >&2; exit 1; }
repo="https://github.com/rde-master/RDE-rename"

cat > "$out" <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>RDE-rename</title>
    <language>de</language>
    <item>
      <title>Version $version</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <link>$repo/releases/tag/v$version</link>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>27.0</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <sparkle:fullReleaseNotesLink>$repo/blob/main/CHANGELOG.md</sparkle:fullReleaseNotesLink>
      <enclosure url="$repo/releases/download/v$version/$(basename "$dmg")" type="application/octet-stream" $signature />
    </item>
  </channel>
</rss>
XML
xmllint --noout "$out"
