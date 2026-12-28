# Wird von sign.sh und create-signing-identity.sh eingebunden.
# Das Zertifikat liegt in einem eigenen Schlüsselbund, dessen Passwort im
# Anmeldeschlüsselbund steht. So fragt codesign nicht bei jedem Build nach.
signing_keychain="$HOME/Library/Keychains/rde-rename-signing.keychain-db"
signing_service="RDE-rename Signaturschlüsselbund"
