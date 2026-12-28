#!/bin/bash
# Signiert die App. Aufruf: scripts/sign.sh <App>
# Mit SIGNING_CERT_P12 (Base64) und SIGNING_CERT_PASSWORD wird das eigene
# Zertifikat benutzt, sonst wird ad hoc signiert.
set -euo pipefail
app="${1:?App fehlt}"
identity="-"
keychain_args=()

if [[ -n "${SIGNING_CERT_P12:-}" ]]; then
  work="$(mktemp -d)"
  keychain="$work/signing.keychain-db"
  trap 'security delete-keychain "$keychain" 2>/dev/null || true; rm -rf "$work"' EXIT
  keychain_password="$(uuidgen)"
  (umask 077; printf '%s' "$SIGNING_CERT_P12" | base64 -d > "$work/cert.p12")
  security create-keychain -p "$keychain_password" "$keychain"
  security unlock-keychain -p "$keychain_password" "$keychain"
  security import "$work/cert.p12" -k "$keychain" -f pkcs12 \
    -P "${SIGNING_CERT_PASSWORD:?}" -T /usr/bin/codesign >/dev/null
  security set-key-partition-list -S apple-tool:,apple: -s -k "$keychain_password" "$keychain" >/dev/null
  identity="$(security find-identity -p codesigning "$keychain" | awk '/[0-9A-F]{40}/ {print $2; exit}')"
  [[ -n "$identity" ]] || { echo "Kein Zertifikat gefunden" >&2; exit 1; }
  keychain_args=(--keychain "$keychain")
fi

sign() {
  codesign --force --timestamp=none --sign "$identity" ${keychain_args[@]+"${keychain_args[@]}"} "$@"
}

# Von innen nach außen signieren.
sparkle="$app/Contents/Frameworks/Sparkle.framework/Versions/B"
if [[ -d "$sparkle" ]]; then
  sign "$sparkle/XPCServices/Installer.xpc"
  sign --preserve-metadata=entitlements "$sparkle/XPCServices/Downloader.xpc"
  sign "$sparkle/Autoupdate"
  sign "$sparkle/Updater.app"
  sign "$app/Contents/Frameworks/Sparkle.framework"
fi
sign "$app"
codesign --verify --deep --strict "$app"
codesign -dr - "$app" 2>&1 | tail -1
