# RDE-rename

Native Mac-App (Swift 6, SwiftUI, nur Apple-Chip, ab macOS 27), die Film- und Seriendateien umbenennt und auf Wunsch in Ablageordner verschiebt. Anforderungen und Phasen stehen in [Plan.md](Plan.md) und sind verbindlich.

## Befehle

```bash
scripts/test.sh --ohne-oberflaeche    # Skripte und Logik testen
scripts/test.sh                       # zusätzlich Oberflächentests, übernimmt kurz Maus und Tastatur
mkdir -p build && xcodegen generate   # Xcode-Projekt erzeugen
scripts/build.sh 0.0.0 0              # App nach build/RDE-rename.app bauen
scripts/bilder.sh                     # README-Bilder neu aufnehmen, übernimmt kurz Maus und Tastatur
scripts/release.sh                    # main als neue Version veröffentlichen
```

Oberflächentests nur nach Ankündigung starten, der Nutzer arbeitet am selben Mac.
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

Kurze Branches, Pull Request, Squash-Merge nur bei grünen Tests (`scripts/test.sh` lokal und CI auf GitHub). Der PR-Titel wird zur Commit-Nachricht: Conventional Commits mit deutscher, für Nutzer verständlicher Beschreibung.

- `feat` → Nebenversion, `fix` und `perf` → Fehlerversion, `feat!` → Hauptversion
- `docs`, `test`, `ci`, `chore`, `refactor` → kein Release

`CHANGELOG.md` schreibt `scripts/release.sh`, nie von Hand. GitHub baut nichts, dort laufen nur Schlüsselprüfung und Skript-Tests.

## Stand

Alle sechs Phasen sind abgeschlossen, der Nutzer hat am 28.12.2026 den Test mit Kopien auf dem NAS sowie Plex und Emby als bestanden gemeldet. Seit 1.1.0 gibt es „Umbenennen und verschieben“; den Test dazu auf dem NAS hat der Nutzer am 28.12.2026 als bestanden gemeldet. Seit Version 1.0.0 erhöht `feat!` die Hauptversion.
