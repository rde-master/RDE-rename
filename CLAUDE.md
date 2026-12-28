# RDE-rename

Native Mac-App (Swift 6, SwiftUI, nur Apple-Chip, ab macOS 27), die Film- und Seriendateien umbenennt. Anforderungen und Phasen stehen in [Plan.md](Plan.md) und sind verbindlich.

## Befehle

```bash
swift test --package-path Packages/RenameKit      # Logik testen
node --test scripts/*.test.mjs                    # Release-Skripte testen
mkdir -p build && xcodegen generate               # Xcode-Projekt erzeugen
scripts/build.sh 0.0.0 0                          # App nach build/RDE-rename.app bauen
xcodebuild test -project RDE-rename.xcodeproj -scheme RDE-rename -destination 'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData
```

Zeigt `xcode-select -p` auf die CommandLineTools, vorher `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` setzen.
Das `.xcodeproj` wird erzeugt und nicht eingecheckt; Änderungen gehören in `project.yml`.

## Arbeitsregeln

- Phasen aus Plan.md, Abschnitt 13, der Reihe nach; Erledigtes dort abhaken.
- Bei offenen fachlichen Fragen nachfragen, nichts annehmen. Technische Entscheidungen in `docs/entscheidungen.md` festhalten.
- Nie an echten Mediendateien testen (`/Volumes/Filme`, `/Volumes/Serien`), nur an selbst erzeugten Dateien in temporären Ordnern.
- Schlüssel, Zertifikate und Tokens nie ins Repo, in Logs, Commits oder den Chat.
- Nichts als funktionierend melden, was nicht geprüft wurde.
- Logik gehört nach `Packages/RenameKit` und wird dort getestet.

## Commits

Kurze Branches, Pull Request, Squash-Merge nur bei grünen Tests. Der PR-Titel wird zur Commit-Nachricht: Conventional Commits mit deutscher, für Nutzer verständlicher Beschreibung.

- `feat` → Nebenversion, `fix` und `perf` → Fehlerversion, `feat!` → bis 1.0.0 nur Nebenversion
- `docs`, `test`, `ci`, `chore`, `refactor` → kein Release

`CHANGELOG.md` wird vom Release-Workflow geschrieben, nie von Hand.

## Stand

Phase 1 in Arbeit.
