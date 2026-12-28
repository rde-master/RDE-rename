# RDE-rename

Native Mac-App, die Film- und Seriendateien anhand kostenloser Online-Datenbanken erkennt und einheitlich umbenennt.

**In Entwicklung.** Die App liest Dateien und Ordner ein, sucht Filme und Serien bei TMDB, ersatzweise bei TVmaze und OMDb, und zeigt die neuen Namen in einer Vorschau. Nach der Bestätigung benennt sie um; jeder Durchgang lässt sich im Verlauf rückgängig machen. Der geplante Umfang steht in [Plan.md](Plan.md).

## Voraussetzungen

- Mac mit Apple-Chip
- macOS 27 oder neuer

## Installation

1. Das neueste `RDE-rename-x.y.z.dmg` unter [Releases](https://github.com/rde-master/RDE-rename/releases/latest) laden und öffnen.
2. RDE-rename in den Ordner „Programme“ ziehen. Nur dort funktionieren Updates.
3. Die App starten. macOS blockiert den ersten Start, weil die App nicht bei Apple notarisiert ist.
4. **Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“** wählen und bestätigen. Das ist nur einmal nötig.

## TMDB-Token

Für die Suche braucht die App ein kostenloses Token: bei [TMDB](https://www.themoviedb.org/settings/api) anmelden, unter **Einstellungen → API** den **API-Lesezugriffstoken** kopieren und in der App unter **RDE-rename → Einstellungen** eintragen. Es wird im macOS-Schlüsselbund gespeichert.

This product uses the TMDB API but is not endorsed or certified by TMDB.

## Updates

Die App sucht höchstens einmal täglich nach Updates. Von Hand geht es über **RDE-rename → Nach Updates suchen …**. Jedes Update ist signiert; ungültig signierte Updates werden nicht installiert.

## Entwicklung

Befehle zum Bauen und Testen stehen in [CLAUDE.md](CLAUDE.md), technische Entscheidungen in [docs/entscheidungen.md](docs/entscheidungen.md).

## Lizenz

[MIT](LICENSE). Lizenzen eingebundener Bausteine: [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
