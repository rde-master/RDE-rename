#!/bin/bash
# Signiert das DMG und schreibt appcast.xml.
# Aufruf: scripts/make-appcast.sh <Version> <Buildnummer> <DMG> <sign_update> <Ziel.xml>
# Der private Schlüssel liegt im Schlüsselbund unter dem Account „rde-rename“.
set -euo pipefail
version="${1:?}"; build="${2:?}"; dmg="${3:?}"; sign_update="${4:?}"; out="${5:?}"

# Ergibt: sparkle:edSignature="…" length="…"
signature="$("$sign_update" --account rde-rename "$dmg")"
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
