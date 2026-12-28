# Technische Entscheidungen

| Datum | Entscheidung | Grund |
|---|---|---|
| 28.12.2026 | Sparkle hängt am lokalen Paket `UpdateKit` statt direkt in `project.yml` | Dependabot findet Swift-Abhängigkeiten über eine `Package.swift` |
| 28.12.2026 | Eigenes Skript `release-notes.mjs` statt des Standard-Plugins | Deutsche Überschriften und Datumsangaben, einfaches Format für die Anzeige in der App |
| 28.12.2026 | Buildnummer ist die Laufnummer des Release-Workflows | Sie steigt immer; Sparkle vergleicht Versionen anhand dieser Nummer |
| 28.12.2026 | `appcast.xml` enthält nur die neueste Version | Die Datei liegt im jeweils neuesten Release, ältere Einträge braucht Sparkle nicht |
| 28.12.2026 | Selbst erstelltes Zertifikat, Signatur über einen temporären Schlüsselbund | `codesign` akzeptiert es ohne Vertrauenseinstellung; die App behält über Updates hinweg dieselbe Identität |
| 28.12.2026 | Lokale Builds (Version 0.0.0) suchen nicht nach Updates | Sonst würde sich ein Entwicklungsbuild durch das Release ersetzen |
| 28.12.2026 | Kein erzwungener Branch-Schutz auf `main` | Der Release-Workflow muss den Changelog direkt auf `main` schreiben; die Regel „nur bei grünen Tests“ gilt als Arbeitsregel |
