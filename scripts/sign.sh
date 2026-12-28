#!/bin/bash
# Signiert die App mit dem eigenen Zertifikat. Aufruf: scripts/sign.sh <App>
set -euo pipefail
app="${1:?App fehlt}"
source "$(dirname "$0")/signing-keychain.sh"
[[ -e "$signing_keychain" ]] || { echo "Zuerst scripts/create-signing-identity.sh ausführen." >&2; exit 1; }

security unlock-keychain -p "$(security find-generic-password -a rde-rename -s "$signing_service" -w)" "$signing_keychain"
trap 'security lock-keychain "$signing_keychain"' EXIT
identity="$(security find-identity -p codesigning "$signing_keychain" | awk '/[0-9A-F]{40}/ {print $2; exit}')"
[[ -n "$identity" ]] || { echo "Kein Zertifikat gefunden" >&2; exit 1; }

sign() {
  codesign --force --timestamp=none --sign "$identity" --keychain "$signing_keychain" "$@"
}

# Von innen nach außen signieren.
sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
sign "$sparkle/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/XPCServices/Downloader.xpc"
sign "$sparkle/Autoupdate"
sign "$sparkle/Updater.app"
for framework in "$app/Contents/Frameworks/"*.framework; do sign "$framework"; done
sign "$app"
codesign --verify --deep --strict "$app"
codesign -dr - "$app" 2>&1 | tail -1
