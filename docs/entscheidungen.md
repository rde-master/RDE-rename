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
| 28.12.2026 | Eigenes Skript statt `semantic-release` | Lokal genügt eine einfache Versionsregel; spart rund 200 npm-Pakete und eine bestimmte Node-Version |
| 28.12.2026 | Hauptfenster nimmt nicht an der Fensterwiederherstellung von macOS teil | macOS merkte sich „kein Fenster offen“ und startete die App danach immer ohne Fenster |
| 28.12.2026 | Fehlt das Hauptfenster nach dem Start, öffnet die App es selbst | Die Ausnahme von der Wiederherstellung allein reichte nicht; der genaue Auslöser im System ist ungeklärt |
| 28.12.2026 | MediaInfoLib liegt als arm64-Framework unter `Packages/RenameKit/Vendor` | Swift-Pakete dürfen keine Dateien außerhalb ihres Ordners einbinden; Prüfsumme und Hersteller-Signatur prüft `scripts/vendor-mediainfo.sh` |
| 28.12.2026 | Testvideos sind eingecheckt (wenige KB), erzeugt von `scripts/make-test-videos.sh` | CI braucht dadurch kein ffmpeg |
| 28.12.2026 | „Punkte am Ende entfernen“ gilt für das Ende des ganzen Namens und für Ordner | `E.T. (1982)` behält seinen Punkt; nur ein Name, der auf Punkt endet, macht auf Freigaben Probleme |
| 28.12.2026 | Punkte am Anfang eines Namens entfallen | Die Datei wäre sonst unsichtbar |
| 28.12.2026 | Oberflächentests nur nach Absprache | Sie übernehmen Maus und Tastatur |
| 28.12.2026 | Fehlt das Jahr im Dateinamen oder heißen mehrere Titel gleich, werden weitere Trefferseiten geladen, solange dort noch gleichnamige stehen (höchstens fünf) | Sonst sähe ein häufiger Name wie „Heat“ eindeutig aus |
| 28.12.2026 | Ein Jahr ohne Klammern wird auch als Teil des Titels geprüft | `Wonder.Woman.1984.German` ist ein Film von 2020 |
| 28.12.2026 | Beim Titelvergleich zählen Leerzeichen nicht | „S.W.A.T.“ und „SWAT“, „Spider-Man“ und „Spiderman“ gelten als gleich |
| 28.12.2026 | Selbst gewählte Treffer gelten als bestätigt und sind ausgewählt | Der Nutzer hat den Titel gesehen und entschieden |
| 28.12.2026 | Die Testliste läuft gegen einen nachgebauten Katalog | Tests brauchen weder Internet noch Schlüssel |
| 28.12.2026 | TMDB: höchstens 20 Abfragen je Sekunde, sechs Dateien gleichzeitig | Deutlich unter der Grenze von 40 |
| 28.12.2026 | `scripts/xcodebuild.sh` wertet die Schlussmeldung von xcodebuild aus und wartet danach höchstens etwa zehn Sekunden | xcodebuild (Xcode 27) blieb nach fertigem Build minutenlang hängen; die Ursache ist ungeklärt |
| 28.12.2026 | Umbenannt wird mit `renamex_np` und der Sperre gegen Überschreiben; kennt eine Freigabe sie nicht, prüft die App das Ziel unmittelbar vorher selbst | `FileManager.moveItem` würde über Laufwerke hinweg kopieren |
| 28.12.2026 | Staffelordner werden vor den Dateien umbenannt, tiefe vor höheren | Danach stimmen die Pfade im Verlauf auch für einzelne Dateien |
| 28.12.2026 | Wird ein Ordner umbenannt, wandern die Pfade älterer Vorgänge im Verlauf mit | Sonst ließe sich ein früherer Durchgang nicht mehr rückgängig machen |
| 28.12.2026 | Die Vorschau sperrt auch Ketten und Tausch von Namen innerhalb der Liste | Nie überschreiben geht vor; nach dem ersten Durchgang ist der Name oft frei |
| 28.12.2026 | Die Umbenennung eines Staffelordners ist vorausgewählt, sobald darin eine sichere oder schon korrekte Folge liegt; abgewählt wird der alte Ordner weiterbenutzt | Der Nutzer hat die Option bewusst eingeschaltet und sieht die Zeile vor dem Bestätigen |
| 28.12.2026 | Auch `S01` gilt als Staffelordner; `Dark - Staffel 2` wird benutzt, aber nicht umbenannt | Als `Season 2` ginge der Serienname verloren |
| 28.12.2026 | Liegt eine Folge im Ordner der falschen Staffel, kommt sie in den richtigen daneben | Sonst entstünde ein Serienordner im Staffelordner |
| 28.12.2026 | Gesperrte Zeilen stehen unter dem Filter „Kein Treffer“ | Der Plan sieht fünf Filter vor, und beide sind rot |
| 28.12.2026 | Als „dieselbe Datei“ gilt gleiche Größe und ein Änderungsdatum mit höchstens zwei Sekunden Abweichung | Manche Freigaben runden das Datum |
| 28.12.2026 | Bleibt in einem angelegten Ordner etwas liegen, auch `.DS_Store` oder `@eaDir`, bleibt der Ordner stehen | Die App löscht nie Dateien |
| 28.12.2026 | Der Test für den Verbindungsabbruch trennt ein Laufwerksabbild | Kommt dem NAS näher als ein nachgebauter Fehler |
| 28.12.2026 | Der Verlauf nutzt keine `DisclosureGroup` | Knöpfe in deren Titel sind für VoiceOver und Oberflächentests nicht erreichbar |
| 28.12.2026 | Ersatzanbieter werden nur gefragt, wenn TMDB nichts oder nur Ähnliches findet, nicht bei mehreren gleichnamigen Titeln | Ein Anbieter, der davon nur einen kennt, sähe fälschlich sicher aus |
| 28.12.2026 | Springt ein Ersatz ein, weil TMDB nicht antwortet, ist die Zeile gelb statt grün | Sonst würden bei einer TMDB-Störung viele Dateien unbemerkt englisch benannt |
| 28.12.2026 | Ein selbst gewählter Treffer von TVmaze oder OMDb wird nicht gegen TMDB getauscht | Der Nutzer hat sich bewusst für ihn entschieden |
| 28.12.2026 | Bonusfolgen von TVmaze werden nicht benutzt | TVmaze gibt ihnen keine Folgennummer |
| 28.12.2026 | OMDb: Der Tageszähler liegt in der Cache-Datenbank und bleibt beim Leeren erhalten | Das Limit gilt auch nach einem Neustart |
| 28.12.2026 | Eine reine Zahl in der manuellen Suche zeigt Titel und zusätzlich den Eintrag mit dieser TMDB-Nummer | „1917“ kann beides sein |
| 28.12.2026 | Gemerkte Serien haben eine eigene Datenbank und gelten je Seriennamen samt Jahr | Cache leeren darf sie nicht löschen |
| 28.12.2026 | Beim Einlesen erfährt die Oberfläche höchstens viermal je Sekunde von Änderungen, und alle Zeilen sind gleich hoch | Mit 1000 Dateien baute sich die Tabelle sonst ständig neu auf; das Einlesen dauerte über eine Minute statt 2 bis 4 Sekunden |
| 28.12.2026 | Der Oberflächentest mit 1000 Dateien scheitert, wenn der Hauptthread länger als 1 Sekunde steht | Gemessen sind rund 0,2 Sekunden; der Abstand verhindert Fehlalarme bei ausgelastetem Mac |
| 28.12.2026 | `scripts/bilder.sh` nimmt die Bilder der README im Oberflächentest mit Beispieldaten auf | So bleiben sie aktuell und zeigen keine Dateien des Nutzers |
| 28.12.2026 | Das App-Symbol liegt als `App/AppIcon.icon` (Icon Composer) aus Vektorebenen vor | macOS leitet daraus Hell, Dunkel und Getönt selbst ab |
| 28.12.2026 | Poster lädt die App direkt vom Bilddienst des Anbieters und hält höchstens 400 im Speicher | Sie erscheinen nur bei Dateien mit Treffer; ohne Bild gibt es einen Farbverlauf je Titel |
| 28.12.2026 | Version 1.0.0 wurde mit `scripts/release.sh --version 1.0.0` gesetzt | Aus den Commits ergibt sich unter 1.0.0 nur eine Nebenversion |
| 28.12.2026 | Verschieben auf ein anderes Laufwerk: Kopie unter Zwischennamen im Zielordner, beide Dateien am Zwischenspeicher vorbei neu lesen und vergleichen, exklusiv umbenennen, dann das Original löschen | Das Original verschwindet nie vor einer geprüften Kopie an ihrem Platz |
| 28.12.2026 | Liegen nach einem Absturz Original und Kopie nebeneinander, bleibt das Original und die eigene Kopie wird entfernt | So ist der Ausgangszustand eindeutig; die Datei lässt sich einfach erneut verschieben |
| 28.12.2026 | Der Verlauf speichert zusätzlich das Laufwerk des Ziels; ältere Verläufe bekommen die Spalte beim Öffnen | Nach einem Abbruch müssen beide Laufwerke da sein, bevor die App etwas klärt |
| 28.12.2026 | Unter `/Volumes` prüft die App vor jedem Anlegen, ob das Laufwerk wirklich verbunden ist | Sonst entstünden Ordner auf dem Mac, wenn das NAS getrennt ist |
| 28.12.2026 | In der Ablage behalten Staffelordner ihren Namen, auch `Staffel 1` | Verschieben soll die vorhandene Sammlung nicht verändern |
| 28.12.2026 | Passen mehrere Serienordner, gewinnt der mit dem richtigen Jahr | `Dark (2017)` ist eindeutiger als `Dark` |
| 28.12.2026 | Ein Haken von vorher bestätigt keinen neuen Serienordner | Der Nutzer hat den Ordner da noch nicht gesehen |
