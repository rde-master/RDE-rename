<img src="docs/bilder/symbol.png" width="128" align="right" alt="Symbol der App">

# RDE-rename

Native Mac-App, die Film- und Seriendateien anhand kostenloser Online-Datenbanken erkennt und einheitlich umbenennt.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/bilder/vorschau-dunkel.png">
  <img src="docs/bilder/vorschau-hell.png" alt="Übersicht mit Kacheln je Status, darunter jede Datei mit Poster, altem und neuem Namen und Status wie „Sicher“ oder „Unsicher“">
</picture>

- **Filme:** `Dune (2021) [2160p, 6ch].mkv`, mit Auflösung und Tonkanälen aus der Datei
- **Serien:** `Dark - S01E02 - Lügen.mkv`, auf Wunsch in `Dark/Season 1`
- **Verschieben:** Auf Wunsch kommen Filme und Folgen gleich in deine Ablageordner, Folgen in den Ordner ihrer Serie und Staffel.
- **Vorschau zuerst:** Umbenannt wird erst nach deiner Bestätigung. Jeder Durchgang lässt sich im Verlauf rückgängig machen.
- **Quellen:** TMDB, ersatzweise TVmaze und OMDb

Den Umfang beschreibt [Plan.md](Plan.md).

## Voraussetzungen

- Mac mit Apple-Chip
- macOS 27 oder neuer

## Installation

1. Das neueste `RDE-rename-x.y.z.dmg` unter [Releases](https://github.com/rde-master/RDE-rename/releases/latest) laden und öffnen.
2. RDE-rename in den Ordner „Programme“ ziehen. Nur dort funktionieren Updates.
3. Die App starten. macOS blockiert den ersten Start, weil die App nicht bei Apple notarisiert ist.
4. **Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“** wählen und bestätigen. Das ist nur einmal nötig.

## Erster Start

Ein kurzer Assistent führt zum kostenlosen Token für TMDB, die Hauptquelle der App:

1. Bei [TMDB](https://www.themoviedb.org/settings/api) anmelden und unter **Einstellungen → API** den Zugang beantragen.
2. Den **API-Lesezugriffstoken** kopieren und im Assistenten einsetzen. Er bleibt im macOS-Schlüsselbund.

Der Assistent lässt sich über **Hilfe → Einrichtungsassistent** wieder öffnen. Ein Schlüssel für [OMDb](https://www.omdbapi.com/apikey.aspx) ist freiwillig und gehört in die Einstellungen.

## Bedienung

1. Dateien oder Ordner ins Fenster ziehen.
2. Vorschau prüfen: Grün ist sicher und schon ausgewählt, Gelb bitte ansehen, Rot hat keinen Treffer.
3. Passt ein Treffer nicht, über die Lupe selbst suchen, auch per TMDB- oder IMDb-Nummer oder Link.
4. Umbenennen.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/bilder/suche-dunkel.png">
  <img src="docs/bilder/suche-hell.png" alt="Manuelle Suche mit Trefferliste und Auswahl von Staffel und Folge">
</picture>

| Kürzel | Aktion |
| --- | --- |
| ⌘O | Dateien oder Ordner öffnen |
| ⌘F | Markierte Zeile manuell suchen |
| ⌘↩ | Ausgewählte Dateien umbenennen |
| ⌘Z | Letzten Durchgang rückgängig machen, mit Rückfrage |

### Umbenennen und verschieben

1. In den **Einstellungen** unter „Ablageordner“ je einen Ordner für Filme und Serien wählen.
2. Im Hauptfenster **Verschieben** einschalten. Jede Zeile zeigt dann ihr Ziel.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/bilder/ablage-dunkel.png">
  <img src="docs/bilder/ablage-hell.png" alt="Vorschau mit Zielordner je Datei: vorhandene Staffel, neue Staffel und neue Serie">
</picture>

- Filme landen direkt im Filmordner, Folgen in der vorhandenen Serie und Staffel. Eine fehlende Staffel legt die App an.
- Neue Serien sind gelb und werden erst angelegt, wenn du sie auswählst.
- Liegt die Ablage auf einem anderen Laufwerk, kopiert die App, vergleicht die Kopie vollständig und löscht erst dann das Original.
- Untertitel, andere Begleitdateien und der alte Ordner bleiben, wo sie sind.

## Updates

Die App sucht höchstens einmal täglich nach Updates. Von Hand geht es über **RDE-rename → Nach Updates suchen …**. Jedes Update ist signiert; ungültig signierte Updates werden nicht installiert.

## Entwicklung

Befehle zum Bauen und Testen stehen in [CLAUDE.md](CLAUDE.md), technische Entscheidungen in [docs/entscheidungen.md](docs/entscheidungen.md).

## Datenquellen

This product uses the TMDB API but is not endorsed or certified by TMDB. Weitere Daten stammen von [TVmaze](https://www.tvmaze.com) (CC BY-SA) und [OMDb](https://www.omdbapi.com) (CC BY-NC 4.0).

## Lizenz

[MIT](LICENSE). Lizenzen eingebundener Bausteine: [THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
