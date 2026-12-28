# Technische Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 28.12.2026 | Sparkle hängt am lokalen Paket `UpdateKit` statt direkt in `project.yml` | Dependabot findet Swift-Abhängigkeiten über eine `Package.swift` |
| 28.12.2026 | Eigenes Skript `release-notes.mjs` statt des Standard-Plugins | Deutsche Überschriften und Datumsangaben, einfaches Format für die Anzeige in der App |
| 28.12.2026 | Buildnummer ist die Anzahl der Commits auf `main` | Sie steigt mit jeder Version; Sparkle vergleicht Versionen anhand dieser Nummer |
| 28.12.2026 | `appcast.xml` enthält nur die neueste Version | Die Datei liegt im jeweils neuesten Release, ältere Einträge braucht Sparkle nicht |
| 28.12.2026 | Selbst erstelltes Zertifikat in einem eigenen Schlüsselbund | `codesign` akzeptiert es ohne Vertrauenseinstellung; die App behält über Updates hinweg dieselbe Identität |
| 28.12.2026 | Lokale Builds (Version 0.0.0) suchen nicht nach Updates | Sonst würde sich ein Entwicklungsbuild durch das Release ersetzen |
| 28.12.2026 | Kein erzwungener Branch-Schutz auf `main` | `scripts/release.sh` schreibt den Changelog direkt auf `main`; die Regel „nur bei grünen Tests“ gilt als Arbeitsregel |
| 28.12.2026 | Tests und Releases laufen lokal statt auf GitHub-Runnern | Wunsch des Nutzers: Runner mit Xcode 27 waren überlastet; außerdem blieb `xcodebuild` dort aus ungeklärter Ursache hängen |
| 28.12.2026 | Eigenes Skript statt `semantic-release` | Lokal genügt eine einfache Versionsregel; spart rund 300 npm-Pakete und eine bestimmte Node-Version |
