# RDE-rename – Projektplan

Native Mac-App, die Film- und Seriendateien anhand kostenloser Online-Datenbanken erkennt und einheitlich umbenennt, ähnlich wie FileBot.

Stand: 28.12.2026

---

## 1. Anweisungen für Claude Code

Du setzt dieses Projekt anhand dieser Datei um.

1. Lies diese Datei vollständig, bevor du anfängst.
2. Arbeite die Phasen aus Abschnitt 13 der Reihe nach ab. Jede Phase endet mit einer lauffähigen App und erfüllten Abnahmekriterien.
3. Du arbeitest selbständig: Repo anlegen, committen, Pull Requests mergen und Releases veröffentlichen. Eine Freigabe durch den Nutzer ist dafür nicht nötig.
4. **Bei offenen fachlichen Fragen fragst du nach und nimmst nichts an.** Technische Details entscheidest du selbst und hältst sie in `docs/entscheidungen.md` fest.
5. Teste niemals an echten Mediendateien des Nutzers. Verwende nur selbst erzeugte Testdateien in einem temporären Ordner.
6. API-Schlüssel, Zertifikate und private Schlüssel gehören nie ins Repo, in Logs, in Commits oder in den Chat.
7. Hake erledigte Punkte in Abschnitt 13 ab und halte `CLAUDE.md` aktuell.
8. Behaupte nicht, dass etwas funktioniert, wenn du es nicht geprüft hast. Was nur der Nutzer prüfen kann (NAS, Plex, Emby), listest du ihm am Ende der Phase auf.

---

## 2. Festgelegte Anforderungen

| Thema | Entscheidung |
|---|---|
| Name | RDE-rename |
| Plattform | Nur Macs mit Apple-Chip, ab macOS 27 |
| Oberfläche | Nur Deutsch |
| Filme | `Name (Jahr) [1080p, 6ch].mkv` |
| Serien | `Name - S01E01 - Name der Folge.mkv`, ohne Auflösung und Kanäle |
| Doppelfolgen | `S01E01-E02`, mit beiden Folgennamen: `Dark - S01E01-E02 - Geheimnisse & Lügen` |
| 4K | `2160p` |
| Titelsprache | Deutsch, sonst Originaltitel |
| Namensschema | Fest, nicht einstellbar |
| Tonkanäle | Deutsche Spur; ohne deutsche Spur zählt die mit den meisten Kanälen |
| Doppelpunkt im Titel | Wird zu ` - ` (`Mission - Impossible`) |
| Dateien | Am Ort umbenennen, auf Wunsch zusätzlich in Ablageordner verschieben (seit 1.1.0) |
| Serienordner | Option: `Serienname/Season 1/`, angelegt im Ordner der Datei |
| Vorhandene Staffelordner | Werden bei aktiver Option umbenannt: `Staffel 1` → `Season 1` |
| Bonusfolgen (Staffel 0) | Ordner `Specials` |
| Filmordner | Keine |
| Begleitdateien | Bleiben unverändert (`.srt`, `.nfo` usw.) |
| Speicherort | NAS-Freigabe, genutzt von Plex und Emby |
| Ablauf | Immer erst Vorschau, dann Bestätigung; unsichere Treffer sind farbig markiert |
| Rückgängig | Verlauf mit Rückgängig-Funktion |
| Anbieter | TMDB, TVmaze und OMDb |
| Schlüssel | Trägt der Nutzer in den Einstellungen ein |
| Kosten | Alles muss kostenlos sein; kein Apple-Entwicklerkonto |
| Repo | Öffentlich, `rde-master/RDE-rename`, MIT-Lizenz |
| Updates | Per Klick in der App, ausgeliefert über GitHub |
| Version | Versionsnummer und Versionsverlauf in der App sichtbar |

### Nicht enthalten

TheTVDB (nicht kostenlos), Untertitel-Download, Cover- oder NFO-Dateien, Umwandeln von Videos, Kommandozeile, Intel-Macs, App Store, frei wählbare Namensschemata.

---

## 3. Technik

| Baustein | Wahl | Grund |
|---|---|---|
| Sprache | Swift 6, SwiftUI | Native Mac-App |
| Projekt | XcodeGen (`project.yml`) | Lesbare Projektdatei, gut für Claude Code |
| Medienanalyse | MediaInfoLib (BSD-2-Clause) | Liest auch MKV; Apples AVFoundation kann das nicht zuverlässig |
| Updates | Sparkle 2 über Swift Package Manager | Kostenlos, funktioniert mit GitHub Releases |
| Schlüsselspeicher | macOS-Schlüsselbund | Keine Klartext-Schlüssel auf der Platte |
| Verlauf und Cache | SQLite im Ordner `Application Support/RDE-rename` | Übersteht Abstürze |
| Tests | Swift Testing, XCUITest für die Hauptabläufe | Standard in Xcode |

- **Keine App-Sandbox**, damit Umbenennen und Ordneranlage auf NAS-Freigaben ohne Umwege funktionieren.
- **Kein Hardened Runtime.** Es ist nur für Apples Notarisierung nötig und würde ohne Entwicklerkonto das Laden von Sparkle und MediaInfo blockieren.
- MediaInfoLib wird in fester Version mit Prüfsumme eingebunden und mit der App ausgeliefert. Der Nutzer muss nichts zusätzlich installieren.

### Projektstruktur

```text
RDE-rename/
├── CLAUDE.md
├── Plan.md
├── README.md
├── CHANGELOG.md            # automatisch erzeugt
├── LICENSE                 # MIT
├── THIRD_PARTY_LICENSES.md
├── project.yml             # XcodeGen
├── .github/workflows/
│   └── ci.yml
├── App/                    # SwiftUI: Fenster, Ansichten, Einstellungen
├── Packages/RenameKit/
│   ├── Sources/
│   │   ├── Parser/         # Dateinamen zerlegen
│   │   ├── MediaProbe/     # MediaInfo-Anbindung
│   │   ├── Providers/      # TMDB, TVmaze, OMDb
│   │   ├── Matching/       # Treffer bewerten
│   │   ├── Naming/         # Zielnamen bilden
│   │   └── FileOps/        # Umbenennen, Verlauf, Rückgängig
│   └── Tests/
├── Vendor/MediaInfo/
├── scripts/                # test.sh, release.sh und ihre Bausteine
└── docs/entscheidungen.md
```

Die gesamte Logik liegt in `RenameKit` und ist ohne Oberfläche testbar.

---

## 4. Ablauf in der App

1. Dateien oder Ordner ins Fenster ziehen oder über „Öffnen“ wählen. Ordner werden mit Unterordnern durchsucht.
2. Die App zerlegt jeden Dateinamen und erkennt Film oder Serie.
3. MediaInfo liest bei Filmen Auflösung, Tonspuren und Laufzeit.
4. Die App sucht bei den Anbietern und bewertet die Treffer.
5. Die Vorschau zeigt alten und neuen Namen nebeneinander.
6. Der Nutzer prüft, korrigiert und bestätigt.
7. Die App benennt um und schreibt den Verlauf.

**Videoformate:** mkv, mp4, m4v, avi, mov, ts, m2ts, mpg, mpeg, wmv, webm.
Übersprungen werden versteckte Dateien, `@eaDir`, `.@__thumb`, `#recycle`, Papierkörbe sowie Dateien mit `sample` im Namen unter 100 MB.

---

## 5. Dateinamen erkennen

### Serienmuster

- `S01E01`, `s1e1`, `S01.E01`, `1x01`
- Doppelfolgen: `S01E01E02`, `S01E01-E02`, `S01E01-02`
- `Staffel 1 Folge 1`, `Season 1 Episode 1`
- Nur Folgennummer im Dateinamen, Staffel aus dem Ordner (`Staffel 1`, `Season 01`)
- Fehlt der Serienname im Dateinamen, wird der Ordnername benutzt

Lässt sich keine Staffel- und Folgennummer bestimmen (z. B. nur Datum oder fortlaufende Nummer), geht die Datei in die manuelle Zuordnung. Die App rät nicht.

### Filme

- Punkte und Unterstriche werden zu Leerzeichen.
- Typische Zusätze werden entfernt: Auflösung, Codec, Quelle, Sprache, Release-Gruppe.
- Das Jahr wird erkannt. Zahlen, die zum Titel gehören, bleiben erhalten.

**Pflicht-Testfälle:** `1917 (2019)`, `2012 (2009)`, `Blade Runner 2049 (2017)`, `Blade.Runner.2049.2017.German.DL.1080p.BluRay.x264-GRP`, Umlaute als `ä` und `ae`, sowie Namen, die schon dem Zielformat entsprechen.

Bereits korrekt benannte Dateien werden als „Schon korrekt“ angezeigt und nicht verändert.

---

## 6. Anbieter

| Anbieter | Einsatz | Schlüssel | Sprache |
|---|---|---|---|
| TMDB | Hauptquelle für Filme und Serien | Kostenlos, Pflicht | Deutsch und Originaltitel |
| TVmaze | Ersatz für Serien | Keiner | Überwiegend Englisch oder Original |
| OMDb | Ersatz für Filme, Suche per IMDb-Nummer | Kostenlos, optional | Englisch |

**Reihenfolge**
- Filme: TMDB → OMDb
- Serien: TMDB → TVmaze → OMDb

Der nächste Anbieter wird nur gefragt, wenn der vorige keinen sicheren Treffer liefert. Findet ein Ersatzanbieter eine IMDb-Nummer, wird damit nochmals TMDB gefragt (`/find/{imdb_id}`), um den deutschen Titel zu bekommen.

### Wichtige Endpunkte

- **TMDB** (`https://api.themoviedb.org/3`): `/search/movie`, `/search/tv`, `/movie/{id}`, `/tv/{id}`, `/tv/{id}/season/{n}`, `/find/{imdb_id}`, alternative Titel; Sprache `de-DE`
- **TVmaze** (`https://api.tvmaze.com`): `/search/shows`, `/shows/{id}/episodes`, `/lookup/shows?imdb=`
- **OMDb** (`https://www.omdbapi.com`): Suche `s=`, IMDb-Nummer `i=`, Staffel und Folge `Season=`, `Episode=`

### Deutsche Titel

1. Deutschen Titel abfragen.
2. Fehlt er, den Originaltitel verwenden.
3. Liefert TMDB für eine Folge nur einen Platzhalter wie „Folge 3“ oder „Episode 3“, wird der Folgenname in der Originalsprache der Serie abgefragt. Gibt es auch dort nur einen Platzhalter, bleibt er stehen und die Zeile wird gelb.

### Regeln für Abfragen

- Limits einhalten: TVmaze höchstens 20 Abfragen je 10 Sekunden, OMDb höchstens 1000 am Tag, TMDB deutlich unter 40 je Sekunde.
- Bei Antwort `429` warten und mit wachsendem Abstand erneut versuchen, höchstens dreimal.
- Antworten 30 Tage zwischenspeichern; Cache in den Einstellungen leerbar.
- Je Serie nur eine Suche, danach ganze Staffeln laden.
- Ohne Internet oder bei ungültigem Schlüssel eine klare deutsche Meldung zeigen.

### Pflichtangaben im Fenster „Über RDE-rename“

- TMDB-Logo und der Satz „This product uses the TMDB API but is not endorsed or certified by TMDB.“
- Nennung und Link zu TVmaze (CC BY-SA) und OMDb
- Lizenzen von MediaInfo und Sparkle

---

## 7. Zuordnung in drei Stufen

### Stufe 1: Genauer Treffer (grün)

Verglichen wird ohne Groß-/Kleinschreibung, Satzzeichen und Akzente; `ä/ae`, `ö/oe`, `ü/ue`, `ß/ss` und `&/und/and` gelten als gleich. Geprüft werden deutscher Titel, Originaltitel und alternative Titel.

- **Film:** Titel gleich und Jahr gleich. Fehlt das Jahr im Dateinamen, ist der Treffer nur grün, wenn genau ein Film so heißt.
- **Serie:** Titel eindeutig gleich und Staffel sowie Folge vorhanden.

### Stufe 2: Annäherungssuche (gelb)

Bewertung von 0 bis 100:

| Kriterium | Gewicht |
|---|---|
| Ähnlichkeit des Titels (Schreibfehler, Wortreihenfolge) | 70 |
| Jahr: gleich 20, ein Jahr Abweichung 12 | 20 |
| Laufzeit laut Datei passt auf ±5 Minuten | 10 |

- Fehlt eine Angabe, wird die Bewertung auf die vorhandenen Kriterien umgerechnet.
- Ab 75 Punkten erscheint der beste Treffer als gelber Vorschlag, mit bis zu fünf Alternativen im Auswahlmenü.
- Die Grenzwerte liegen als Konstanten an einer Stelle und werden mit einer Testliste von mindestens 100 Dateinamen geprüft.
- **Gelbe Zeilen sind nicht vorausgewählt.** Der Nutzer muss sie einzeln oder gesammelt bestätigen.

### Stufe 3: Manuelle Suche (rot)

Ohne brauchbaren Vorschlag öffnet der Nutzer die Suche:

- Freies Suchfeld, Film oder Serie, Anbieter und Jahr wählbar
- Eingabe einer TMDB- oder IMDb-Nummer oder eines Links
- Ergebnisliste mit Poster, Jahr, Originaltitel und Kurzbeschreibung
- Bei Serien Staffel und Folge aus einer Liste wählbar

Die manuelle Suche ist auch bei grünen und gelben Zeilen erreichbar. Eine Serienzuordnung gilt auf Wunsch für alle Dateien derselben Serie und wird für das nächste Mal gemerkt.

---

## 8. Zielnamen bilden

### Beispiele

```text
Dune (2021) [2160p, 8ch].mkv
Mission - Impossible (1996) [1080p, 6ch].mkv
Dark - S01E01 - Geheimnisse.mkv
Dark - S01E01-E02 - Geheimnisse & Lügen.mkv
```

### Auflösung

Gemessen wird das Bild selbst, nicht der Dateiname. Weil Filme oft beschnittene Höhen haben (1920 × 800), zählen Breite **oder** Höhe. Die erste passende Zeile gilt:

| Breite ab | oder Höhe ab | Name |
|---|---|---|
| 3200 | 1800 | 2160p |
| 2400 | 1300 | 1440p |
| 1800 | 1000 | 1080p |
| 1200 | 700 | 720p |
| – | 520, oder 25 Bilder/s | 576p |
| Rest | | 480p |

### Tonkanäle

1. Spuren mit Kommentar oder Audiodeskription ignorieren.
2. Deutsche Spur suchen (`de`, `deu`, `ger`). Bei mehreren zählt die mit den meisten Kanälen.
3. Ohne deutsche Spur zählt die Spur mit den meisten Kanälen.
4. Ausgabe als Zahl mit `ch`: Stereo = `2ch`, 5.1 = `6ch`, 7.1 = `8ch`.
5. Meldet MediaInfo mehrere Werte für eine Spur (z. B. `8 / 6`), gilt der größte.

Lässt sich ein Wert nicht lesen, entfällt er (`[1080p]`) und die Zeile wird gelb. Fehlt das Jahr, wird die Zeile rot.

### Doppelfolgen

Beide Folgennamen werden mit ` & ` verbunden. Sind sie bis auf „Teil 1/2“ gleich, steht der Name nur einmal.

### Unerlaubte Zeichen

| Zeichen | Ersatz |
|---|---|
| `: ` | ` - ` |
| `:` ohne Leerzeichen (`2:22`) | `-` |
| `/` und `\` | `-` |
| `? * " < > \|` | entfernen |
| Punkte und Leerzeichen am Ende | entfernen |

Doppelte Leerzeichen werden zusammengefasst. Namen werden als Unicode NFC geschrieben und auf 255 Byte begrenzt; gekürzt wird der Titel, nie Jahr, Klammer, Folgennummer oder Endung.

### Ordnerstruktur für Serien (Option, anfangs aus)

```text
Dark/
├── Season 1/
│   └── Dark - S01E01 - Geheimnisse.mkv
└── Season 2/
```

- Ausgangspunkt ist der Ordner, in dem die Datei liegt.
- Liegt die Datei schon in einem passenden Serien- oder Staffelordner, wird dieser weiterbenutzt. Es entsteht nie `Dark/Season 1/Dark/Season 1`.
- Vorhandene Staffelordner werden umbenannt: `Staffel 1`, `Staffel 01` und `Season 01` → `Season 1`, `Staffel 0` → `Specials`. Das gilt nur bei eingeschalteter Option.
- Der ganze Ordner wird umbenannt, sein gesamter Inhalt bleibt darin. Jede Ordnerumbenennung steht als eigene Zeile in der Vorschau und muss mit bestätigt werden.
- Gibt es `Staffel 1` und `Season 1` nebeneinander, wird nichts überschrieben: Die ausgewählten Videos kommen nach `Season 1`, der alte Ordner bleibt mit dem Rest bestehen und die Vorschau weist darauf hin.
- Der Name eines vorhandenen Serienordners bleibt unverändert.
- Bonusfolgen (Staffel 0) kommen in den Ordner `Specials`.
- Leere Ordner werden nicht gelöscht.
- Bleiben Untertitel oder andere Begleitdateien zurück, zeigt die Vorschau einen Hinweis mit Anzahl.

### Umbenennen und verschieben (Option, seit 1.1.0)

- Die Ablageordner für Filme und Serien legt der Nutzer in den Einstellungen fest.
- Filme kommen direkt in den Filmordner, ohne Unterordner.
- Folgen kommen in den vorhandenen Ordner ihrer Serie und Staffel. Vorhandene Ordner behalten ihren Namen, eine fehlende Staffel wird als `Season N` angelegt.
- Gibt es die Serie noch nicht, wird `Serienname/Season N` vorgeschlagen. Die Zeile ist gelb und nicht vorausgewählt.
- Jede Zeile zeigt ihr Ziel und ob es vorhanden, eine neue Staffel oder eine neue Serie ist.
- Begleitdateien und der alte Ordner bleiben, wo sie sind.
- Fehlt der Ablageordner oder ist er nicht erreichbar, ist die Zeile gesperrt.
- Ist „Verschieben“ an, gilt die Option „Serienordner“ nicht.

---

## 9. Umbenennen, Sicherheit und Verlauf

- **Nie überschreiben.** Existiert der Zielname oder hätten zwei Dateien denselben, werden die Zeilen rot und gesperrt.
- Auf demselben Laufwerk wird nur umbenannt, nie kopiert.
- Beim Verschieben auf ein anderes Laufwerk wird kopiert, die Kopie Byte für Byte mit dem Original verglichen und erst dann das Original gelöscht. Bei jedem Fehler bleibt das Original.
- Vor jeder Änderung wird der Vorgang im Verlauf gespeichert, danach als erledigt markiert. Nach einem Absturz prüft die App beim Start offene Vorgänge.
- Reine Änderungen der Groß-/Kleinschreibung laufen über einen Zwischennamen, weil NAS-Freigaben das sonst teils ablehnen.
- Fällt das NAS aus, hält die App an, zeigt den Stand und kann fortsetzen.
- Ein Fehler bei einer Datei stoppt nicht die übrigen.
- Medienanalyse auf dem NAS mit höchstens drei Dateien gleichzeitig.

### Verlauf

- Liste aller Durchgänge mit Datum, Anzahl, altem und neuem Pfad
- Rückgängig für einen ganzen Durchgang oder einzelne Dateien
- Vor dem Rückgängigmachen prüft die App, ob die Datei noch dieselbe ist (Größe, Änderungsdatum) und der alte Name frei ist
- Umbenannte Ordner erhalten ihren alten Namen zurück, sofern er frei ist
- Von der App angelegte Ordner werden dabei nur entfernt, wenn sie leer sind

---

## 10. Oberfläche

- **Hauptfenster:** Liste mit Poster, Status, altem Namen, neuem Namen, Typ und Anbieter (auf Wunsch des Nutzers seit 0.7.0 statt der Tabelle); darüber Kacheln mit der Anzahl je Status; Ablagefläche, solange die Liste leer ist
- **Bewegung:** Animationen ruhen, wenn macOS „Bewegung reduzieren“ meldet oder das Fenster im Hintergrund liegt
- **Filter:** Alle, Sicher, Unsicher, Kein Treffer, Schon korrekt
- **Status:** immer Farbe **und** Symbol, damit er auch ohne Farbsehen erkennbar ist
- **Knopf:** „12 Dateien umbenennen“ mit aktueller Anzahl
- **Serienordner** und **Verschieben:** Schalter direkt im Hauptfenster, werden gemerkt
- **Weitere Fenster:** Manuelle Suche, Verlauf, Versionsverlauf, Einstellungen, Über
- **Aussehen:** Hell und Dunkel nach Systemeinstellung
- **Tastatur:** ⌘O öffnen, ⌘F manuelle Suche, ⌘↩ umbenennen, ⌘Z letzten Durchgang rückgängig (mit Rückfrage)

### Einstellungen

- TMDB-Token und OMDb-Schlüssel, jeweils mit „Testen“ und Link zur Anmeldung
- Automatische Suche nach Updates an/aus
- Ablageordner für Filme und Serien
- Gemerkte Serienzuordnungen verwalten
- Cache leeren

Beim ersten Start führt ein kurzer Assistent zum TMDB-Token.

---

## 11. Version, Versionsverlauf und Updates

- **Versionsnummer:** SemVer, beginnt bei `0.1.0`. Sichtbar im Fenster „Über“ und in den Einstellungen, mit Buildnummer.
- **`1.0.0`** wird nach Abschluss aller Phasen und dem Test des Nutzers am NAS veröffentlicht.
- **Versionsverlauf:** `CHANGELOG.md` wird in die App eingebaut und als eigenes Fenster angezeigt, auch offline. Nach einem Update öffnet es sich einmal automatisch.
- **Texte auf Deutsch:** Die Einträge entstehen aus den Commit-Nachrichten. Deshalb sind Commit-Beschreibungen deutsch und für Nutzer verständlich.

### Updates per Klick

- Sparkle prüft beim Start und höchstens einmal täglich, dazu per Menü „Nach Updates suchen …“.
- Die Update-Liste liegt als `appcast.xml` im neuesten Release:
  `https://github.com/rde-master/RDE-rename/releases/latest/download/appcast.xml`
- Jedes Update ist mit einem eigenen EdDSA-Schlüssel signiert. Sparkle installiert nur gültig signierte Updates.

### Ohne Apple-Entwicklerkonto

- Den ersten Start muss der Nutzer einmal erlauben: Systemeinstellungen → Datenschutz & Sicherheit → „Dennoch öffnen“. Die README erklärt das.
- Die App muss vor dem ersten Update im Ordner „Programme“ liegen; startet sie von woanders, weist sie darauf hin.
- **Signatur:** Zuerst ein selbst erstelltes, kostenloses Zertifikat prüfen. Es gibt der App eine gleichbleibende Identität, damit macOS nach Updates möglichst nicht erneut nach Schlüsselbund und NAS-Zugriff fragt. Es liegt in einem eigenen Schlüsselbund auf dem Mac des Nutzers.
- **Der komplette Update-Weg wird schon in Phase 1 mit zwei Testversionen geprüft.** Klappt er nicht, den Nutzer fragen, ob stattdessen ein Hinweis mit Download-Link reicht.

---

## 12. Repo und Build über GitHub

### Repo

- `rde-master/RDE-rename`, öffentlich, MIT-Lizenz, Hauptzweig `main`
- Arbeit in kurzen Branches mit Pull Request, Merge als Squash und nur bei grünen Tests
- Dependabot für GitHub Actions und Swift-Pakete

### Commit-Format

```text
feat: Manuelle Suche nach IMDb-Nummer ergänzt
fix: Doppelfolgen werden jetzt richtig erkannt
```

| Typ | Wirkung | Im Versionsverlauf |
|---|---|---|
| `feat` | Neue Nebenversion (0.**2**.0) | Neu |
| `fix` | Neue Fehlerversion (0.1.**1**) | Behoben |
| `perf` | Neue Fehlerversion | Verbessert |
| `feat!` | Neue Hauptversion | Wichtige Änderung |
| `docs`, `test`, `ci`, `chore`, `refactor` | Kein Release | Nicht angezeigt |

Solange die Version unter 1.0.0 liegt, darf eine wichtige Änderung nur die Nebenversion erhöhen.

### Lokal statt auf GitHub-Runnern

Geändert am 28.12.2026 auf Wunsch des Nutzers: Runner mit Xcode 27 sind zu knapp. Tests und Releases laufen deshalb auf dem Mac des Nutzers, GitHub liefert nur aus.

### `ci.yml` (bei jedem Pull Request)

Linux-Runner: Prüfung auf versehentlich eingecheckte Schlüssel und Tests der Release-Skripte.

### `scripts/test.sh` (vor jedem Merge)

Logik-Tests und Oberflächentests. Letztere übernehmen kurz Maus und Tastatur; mit `--ohne-oberflaeche` entfallen sie.

### `scripts/release.sh` (von Hand auf `main`)

1. Prüfen, dass `main` sauber und auf dem Stand von GitHub ist
2. Version aus den Commits bestimmen; ohne `feat`, `fix` oder `perf` endet der Lauf hier
3. Tests ausführen
4. `CHANGELOG.md` erzeugen, **bevor** gebaut wird, damit der neue Eintrag in der App steckt
5. App nur für `arm64` bauen, mit Version und steigender Buildnummer
6. Signieren und als `RDE-rename-x.y.z.dmg` verpacken
7. Update mit EdDSA signieren und `appcast.xml` erzeugen
8. Release als Entwurf mit DMG und `appcast.xml` hochladen, Changelog committen, Tag setzen, Release freigeben

Als Startpunkt dient der Tag `v0.0.0`.

### Schlüssel

Beide liegen nur auf dem Mac des Nutzers, nicht auf GitHub:

| Schlüssel | Ort |
|---|---|
| Update-Schlüssel (EdDSA) | Anmeldeschlüsselbund, Account `rde-rename` |
| Signaturzertifikat | `~/Library/Keychains/rde-rename-signing.keychain-db`, Passwort im Anmeldeschlüsselbund |

**Der Nutzer muss den Update-Schlüssel zusätzlich sichern**, z. B. im Passwortmanager. Geht er verloren, können installierte Versionen keine Updates mehr einspielen. Ein verlorenes Zertifikat lässt sich mit `scripts/create-signing-identity.sh` ersetzen; macOS fragt dann einmal erneut nach den Zugriffsrechten.

---

## 13. Phasen

### Phase 1: Grundgerüst, Build und Update-Weg

- [x] Repo, Lizenz, README, `CLAUDE.md` und Projektstruktur anlegen
- [x] Leere App mit Hauptfenster und „Über“ mit Versionsnummer
- [x] `ci.yml` und `scripts/release.sh` einrichten
- [x] Sparkle einbauen und Versionsverlauf anzeigen

**Abnahme:** Version A aus dem GitHub-Release ist installiert und aktualisiert sich per Klick auf Version B. Der Versionsverlauf zeigt beide.

### Phase 2: Dateien einlesen und analysieren

- [x] Ziehen, Öffnen und Ordner durchsuchen
- [x] Parser für Filme und Serien
- [x] MediaInfo einbinden, Auflösung und Tonkanäle bestimmen

**Abnahme:** Alle Pflicht-Testfälle aus Abschnitt 5 sind grün. Testvideos in MKV und MP4 mit mehreren Tonspuren liefern die richtigen Werte.

### Phase 3: TMDB, Zuordnung und Vorschau

- [x] Einstellungen mit Schlüsselbund und Testknopf
- [x] TMDB mit deutschen Titeln, Ersatz durch Originaltitel, Cache
- [x] Stufe 1 und 2 der Zuordnung
- [x] Zielnamen bilden und Vorschau mit Status

**Abnahme:** Mindestens 95 % der eindeutigen Namen aus der Testliste werden richtig zugeordnet. **Kein falscher Treffer ist grün.**

### Phase 4: Umbenennen und Rückgängig

- [x] Umbenennen mit allen Schutzregeln
- [x] Verlauf und Rückgängig
- [x] Ordnerstruktur für Serien, vorhandene Staffelordner umbenennen
- [x] Verhalten bei Verbindungsabbruch

**Abnahme:** Umbenennen und Rückgängig stellen den Ausgangszustand exakt wieder her. Namenskonflikte überschreiben nie etwas. Der Nutzer testet mit kopierten Dateien auf dem NAS.

### Phase 5: Manuelle Suche und weitere Anbieter

- [x] Fenster für die manuelle Suche mit Nummer- und Link-Eingabe
- [x] TVmaze und OMDb als Ersatz
- [x] Serienzuordnungen merken

**Abnahme:** Eine Datei ohne automatischen Treffer lässt sich vollständig in der App zuordnen. Fällt TMDB aus, werden Serien weiter über TVmaze gefunden.

### Phase 6: Feinschliff und Version 1.0

- [x] Assistent für den ersten Start, Tastenkürzel, Fehlermeldungen
- [x] Hell und Dunkel, VoiceOver-Beschriftungen
- [x] Test mit 1000 Dateien: Oberfläche bleibt bedienbar
- [x] README mit Installation, Bildern und Hinweis zum ersten Start

**Abnahme:** Der Nutzer hat am NAS getestet. Plex und Emby erkennen umbenannte Filme und Serien richtig. Danach folgt Version 1.0.0. (Vom Nutzer am 28.12.2026 als bestanden gemeldet.)

### Nach 1.0

- [x] Umbenennen und verschieben in Ablageordner (1.1.0)
- [x] Test des Nutzers mit Kopien auf dem NAS (am 28.12.2026 als bestanden gemeldet)

---

## 14. Tests

- Unit-Tests für Parser, Zuordnung, Namensbildung und Kanalwahl
- Anbieter werden mit gespeicherten Beispielantworten getestet; CI braucht weder Internet noch Schlüssel
- Umbenennen und Rückgängig in temporären Ordnern, auch mit simulierten Fehlern
- Testvideos erzeugt ein Skript mit wenigen Sekunden Länge; keine echten Filme im Repo
- Optionaler Test gegen echte Anbieter nur lokal, Schlüssel aus einer Umgebungsvariable

---

## 15. Inhalt der CLAUDE.md

- Kurzbeschreibung und Verweis auf diese Datei
- Befehle zum Erzeugen des Projekts, Bauen und Testen
- Commit-Regeln aus Abschnitt 12, deutsche Commit-Beschreibungen
- Arbeitsregeln aus Abschnitt 1
- Aktueller Stand der Phasen

---

## 16. Das braucht Claude Code vom Nutzer

- [ ] Xcode 27 ist installiert und einmal gestartet
- [ ] GitHub-CLI ist auf dem Mac angemeldet (`gh auth login`), Konto `rde-master`
- [ ] Homebrew ist installiert (für XcodeGen)
- [ ] Ab Phase 3: kostenloses TMDB-Konto mit API-Lesezugriffstoken, Eingabe direkt in der App
- [ ] Ab Phase 5: kostenloser OMDb-Schlüssel, Eingabe direkt in der App
- [ ] Für die Tests: Ordner mit **kopierten** Dateien auf dem NAS

---

## 17. Vorschläge dieses Plans, vom Nutzer änderbar

Diese Details waren nicht vorgegeben:

- Vorhandene Serienordner behalten ihren Namen, nur Staffelordner werden umbenannt
- Gelbe Treffer müssen einzeln oder gesammelt bestätigt werden
- Die Serienordner-Option ist anfangs ausgeschaltet

---

## 18. Startbefehl

```text
Lies Plan.md vollständig. Prüfe die Voraussetzungen aus Abschnitt 16 und nenne mir,
was fehlt. Beginne danach mit Phase 1 und arbeite die Phasen selbständig ab.
Frage nach, wenn fachlich etwas unklar ist.
```
