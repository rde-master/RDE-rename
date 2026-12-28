#!/bin/bash
# Erstellt einmalig das selbst signierte Zertifikat für Releases.
# Ein neues Zertifikat gibt der App eine neue Identität; macOS fragt dann nach dem
# nächsten Update erneut nach Schlüsselbund und NAS-Zugriff.
set -euo pipefail
source "$(dirname "$0")/signing-keychain.sh"
[[ ! -e "$signing_keychain" ]] || { echo "Zertifikat ist schon vorhanden." >&2; exit 1; }

umask 077
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
password="$(/usr/bin/openssl rand -hex 24)"
/usr/bin/openssl req -x509 -newkey rsa:3072 -nodes -days 7300 -subj "/CN=RDE-rename" \
  -addext keyUsage=critical,digitalSignature -addext extendedKeyUsage=critical,codeSigning \
  -keyout "$work/key" -out "$work/cert" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$work/key" -in "$work/cert" -out "$work/p12" -passout "pass:$password"

security add-generic-password -U -a rde-rename -s "$signing_service" -w "$password" -T /usr/bin/security
security create-keychain -p "$password" "$signing_keychain"
security unlock-keychain -p "$password" "$signing_keychain"
security import "$work/p12" -k "$signing_keychain" -f pkcs12 -P "$password" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$password" "$signing_keychain" >/dev/null
security lock-keychain "$signing_keychain"
echo "Zertifikat angelegt."
