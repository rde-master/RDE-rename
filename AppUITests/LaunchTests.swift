import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    func testUeberFensterZeigtVersion() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES"]
        app.launch()
        XCTAssertTrue(app.windows["RDE-rename"].waitForExistence(timeout: 20))

        attach(app.windows["RDE-rename"], "Start")
        app.menuBars.menuBarItems["RDE-rename"].click()
        app.menuItems["Über RDE-rename"].click()
        let version = app.staticTexts["versionText"]
        XCTAssertTrue(version.waitForExistence(timeout: 10))
        attach(app.windows["Über RDE-rename"], "Ueber")
    }

    func testOrdnerWirdEingelesen() throws {
        continueAfterFailure = false
        let folder = FileManager.default.temporaryDirectory.appending(path: "rde-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["dune.2021.german.mkv", "Dark S01E01.mkv", "Oldboy.mkv", "Dark - S01E02 - Lügen.mkv", "Unbekannt.mkv", "Notiz.txt"] {
            try Data("x".utf8).write(to: folder.appending(path: name))
        }
        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES", "-UITestDemo", "YES", "-UITestOpen", folder.path]
        app.launch()
        let count = app.staticTexts["fileCount"]
        XCTAssertTrue(count.waitForExistence(timeout: 20))
        XCTAssertEqual(count.value as? String, "5 Dateien")
        for text in ["Dark - S01E01 - Geheimnisse.mkv", "Schon korrekt", "Unsicher", "Kein Treffer"] {
            let match = app.staticTexts.matching(NSPredicate(format: "value == %@", text)).firstMatch
            XCTAssertTrue(match.waitForExistence(timeout: 10), text)
        }
        let screenshot = XCTAttachment(screenshot: app.windows["RDE-rename"].screenshot())
        screenshot.name = "Hauptfenster"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    func testUmbenennenUndRueckgaengig() throws {
        continueAfterFailure = false
        let folder = FileManager.default.temporaryDirectory.appending(path: "rde-ui-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["Dark/Staffel 1/Dark S01E01.mkv", "Dark/Staffel 1/Notiz.txt", "Dark S01E02.mkv", "Oldboy.mkv"] {
            let url = folder.appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(name.utf8).write(to: url)
        }
        func tree() throws -> [String] { try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted() }
        let before = try tree()

        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES", "-UITestDemo", "YES", "-seriesFolders", "YES", "-UITestOpen", folder.path]
        app.launch()
        let rename = app.buttons["2 Dateien und 1 Ordner umbenennen"]
        XCTAssertTrue(rename.waitForExistence(timeout: 20))
        XCTAssertEqual(try tree(), before, "Vor der Bestätigung darf sich nichts ändern.")
        let preview = XCTAttachment(screenshot: app.windows["RDE-rename"].screenshot())
        preview.name = "Vorschau"
        preview.lifetime = .keepAlways
        add(preview)
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: rename)
        waitForExpectations(timeout: 10)
        rename.click()

        let notice = app.staticTexts.matching(NSPredicate(format: "value == %@", "2 Dateien und 1 Ordner umbenannt.")).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        XCTAssertEqual(try tree(), ["Dark", "Dark/Season 1", "Dark/Season 1/Dark - S01E01 - Geheimnisse.mkv",
                                    "Dark/Season 1/Dark - S01E02 - Lügen.mkv", "Dark/Season 1/Notiz.txt", "Oldboy.mkv"].sorted())

        app.toolbars.buttons["Verlauf"].firstMatch.click()
        let history = app.windows["Verlauf"]
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        history.buttons["Einzelheiten anzeigen"].firstMatch.click()
        let shot = XCTAttachment(screenshot: history.screenshot())
        shot.name = "Verlauf"
        shot.lifetime = .keepAlways
        add(shot)
        history.buttons["undoRun"].firstMatch.click()
        let confirm = history.sheets.buttons["Rückgängig machen"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10))
        confirm.click()
        let undone = app.staticTexts.matching(NSPredicate(format: "value == %@", "2 Dateien und 1 Ordner wiederhergestellt.")).firstMatch
        XCTAssertTrue(undone.waitForExistence(timeout: 10))
        XCTAssertEqual(try tree(), before)
    }

    func testManuelleSucheFuerGanzeSerie() throws {
        continueAfterFailure = false
        let folder = FileManager.default.temporaryDirectory.appending(path: "rde-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["Finsternis S01E01.mkv", "Finsternis S01E02.mkv"] { try Data("x".utf8).write(to: folder.appending(path: name)) }

        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES", "-UITestDemo", "YES", "-seriesFolders", "NO", "-UITestOpen", folder.path]
        app.launch()
        let open = app.buttons["Finsternis S01E01.mkv manuell suchen"]
        XCTAssertTrue(open.waitForExistence(timeout: 20))
        open.click()
        let query = app.textFields["manualQuery"]
        XCTAssertTrue(query.waitForExistence(timeout: 10))
        query.click()
        query.typeKey("a", modifierFlags: .command)
        query.typeText("Dark\r")
        let result = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", "Dark (2017)", "Dark (2017)")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10))
        result.click()
        let all = app.checkBoxes["Für alle 2 Dateien von „Finsternis“ übernehmen und merken"]
        XCTAssertTrue(all.waitForExistence(timeout: 10))
        all.click()
        let apply = app.buttons["manualApply"]
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: apply)
        waitForExpectations(timeout: 10)
        let shot = XCTAttachment(screenshot: app.windows["RDE-rename"].screenshot())
        shot.name = "Suche"
        shot.lifetime = .keepAlways
        add(shot)
        apply.click()
        for name in ["Dark - S01E01 - Geheimnisse.mkv", "Dark - S01E02 - Lügen.mkv"] {
            let match = app.staticTexts.matching(NSPredicate(format: "value == %@", name)).firstMatch
            XCTAssertTrue(match.waitForExistence(timeout: 10), name)
        }
        XCTAssertTrue(app.buttons["2 Dateien umbenennen"].waitForExistence(timeout: 10))
    }

    private func makeFolder(_ names: [String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appending(path: "rde-ui-\(UUID().uuidString)")
        for name in names {
            let url = folder.appending(path: name)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        return folder
    }

    private func attach(_ element: XCUIElement, _ name: String) {
        let shot = XCTAttachment(screenshot: element.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testAssistent() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES", "-UITestSetup", "YES"]
        app.launch()
        let next = app.buttons["Weiter"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        attach(app.windows["RDE-rename"], "Willkommen")
        next.click()
        let check = app.buttons["Prüfen und sichern"]
        XCTAssertTrue(app.secureTextFields["setupToken"].waitForExistence(timeout: 10))
        XCTAssertFalse(check.isEnabled)
        attach(app.windows["RDE-rename"], "Token")
        app.buttons["Später"].click()
        XCTAssertTrue(app.buttons["TMDB-Token eintragen …"].waitForExistence(timeout: 10))
    }

    /// Tausend Dateien einlesen, umbenennen und zurücknehmen, ohne dass die Oberfläche spürbar steht.
    func testTausendDateien() throws {
        let films = (0..<500).map { "Film \($0)/dune.2021.german.mkv" }
        let episodes = (0..<500).map { "Dark/Staffel \($0 / 10 + 1)/dark.s\($0 / 10 + 1)e\($0 % 10 + 1).mkv" }
        let folder = try makeFolder(films + episodes)
        let result = FileManager.default.temporaryDirectory.appending(path: "rde-messung-\(UUID().uuidString).txt")
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: result)
        }
        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES", "-UITestDemo", "YES", "-seriesFolders", "YES",
                               "-UITestOpen", folder.path, "-UITestStress", result.path]
        app.launch()
        let written = expectation(for: NSPredicate { _, _ in FileManager.default.fileExists(atPath: result.path) }, evaluatedWith: nil)
        wait(for: [written], timeout: 80)
        let text = try String(contentsOf: result, encoding: .utf8)
        print("Messung:\n\(text)")
        XCTAssertTrue(text.contains("Dateien: 1000,"), text)
        XCTAssertEqual(text.matches(of: /fertig true/).count, 3, text)
        for pause in text.matches(of: /längste Pause (\d+) ms/) {
            XCTAssertLessThan(Int(pause.1) ?? .max, 1000, text)
        }
    }

    /// Hell und Dunkel, dazu Tastenkürzel und die Prüfung der Bedienungshilfen. Liefert auch die Bilder für die README.
    func testAussehenUndTastatur() throws {
        // Mit echten Videos zeigen die Bilder Auflösung und Kanäle, siehe scripts/bilder.sh.
        let given = ProcessInfo.processInfo.environment["RDE_BILDER"].map { URL(filePath: $0) }
        let folder = try given ?? makeFolder(["Dune.2021.German.1080p.mkv", "Dark.S01E01.German.mkv", "Oldboy.mkv", "Urlaub.mkv"])
        defer { if given == nil { try? FileManager.default.removeItem(at: folder) } }
        for look in ["hell", "dunkel"] {
            let app = XCUIApplication()
            app.launchArguments = ["-UITest", "YES", "-UITestDemo", "YES", "-seriesFolders", "NO",
                                   "-UITestAppearance", look, "-UITestOpen", folder.path]
            app.launch()
            let window = app.windows["RDE-rename"]
            let episode = app.staticTexts.matching(NSPredicate(format: "value == %@", "Dark - S01E01 - Geheimnisse.mkv")).firstMatch
            XCTAssertTrue(episode.waitForExistence(timeout: 20))
            let rename = app.buttons["renameButton"]
            expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: rename)
            waitForExpectations(timeout: 10)
            attach(window, "Vorschau-\(look)")
            try app.performAccessibilityAudit { issue in
                print("Bedienungshilfen: \(issue.compactDescription) – \(issue.element?.debugDescription.prefix(300) ?? "?")")
                // Zellen und Menüknöpfe baut SwiftUI selbst, Kontraste folgen den Systemfarben. Alles andere ist unser Fehler.
                let ownedBySystem: [XCUIElement.ElementType] = [.group, .menuButton]
                return issue.auditType == .contrast || issue.element.map { ownedBySystem.contains($0.elementType) } ?? true
            }

            episode.click()
            app.typeKey("f", modifierFlags: .command)
            XCTAssertTrue(app.textFields["manualQuery"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Dark (2017)' OR value CONTAINS 'Dark (2017)'"))
                .firstMatch.waitForExistence(timeout: 10))
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Dark (2017)' OR value CONTAINS 'Dark (2017)'")).firstMatch.click()
            XCTAssertTrue(app.checkBoxes["1. Geheimnisse"].waitForExistence(timeout: 10))
            attach(window, "Suche-\(look)")
            app.typeKey(.escape, modifierFlags: [])

            let before = try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted()
            app.typeKey(.return, modifierFlags: .command)
            let done = app.staticTexts.matching(NSPredicate(format: "value ENDSWITH 'umbenannt.'")).firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            XCTAssertNotEqual(try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted(), before)
            app.typeKey("z", modifierFlags: .command)
            let confirm = app.buttons["Rückgängig machen"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 10))
            confirm.click()
            let undone = app.staticTexts.matching(NSPredicate(format: "value ENDSWITH 'wiederhergestellt.'")).firstMatch
            XCTAssertTrue(undone.waitForExistence(timeout: 10))
            XCTAssertEqual(try FileManager.default.subpathsOfDirectory(atPath: folder.path).sorted(), before)
            app.terminate()
        }
    }

    func testVerschiebenInAblageordner() throws {
        continueAfterFailure = false
        let given = ProcessInfo.processInfo.environment["RDE_ABLAGE"].map { URL(filePath: $0) }
        let folder = try given ?? makeFolder(["Neu/Dune.2021.mkv", "Neu/Dark.S01E01.mkv", "Neu/Dark.S02E02.mkv", "Neu/Winden.S01E03.mkv",
                                              "Filme/Alt.mkv", "Serien/Dark/Staffel 1/Notiz.txt"])
        defer { if given == nil { try? FileManager.default.removeItem(at: folder) } }
        func tree() throws -> [String] { try FileManager.default.subpathsOfDirectory(atPath: folder.path).filter { $0.contains(".") }.sorted() }
        let before = try tree()
        for look in ["hell", "dunkel"] {
            let app = XCUIApplication()
            app.launchArguments = ["-UITest", "YES", "-UITestDemo", "YES", "-UITestAppearance", look, "-movesFiles", look == "hell" ? "NO" : "YES",
                                   "-movieFolder", folder.appending(path: "Filme").path, "-seriesFolder", folder.appending(path: "Serien").path,
                                   "-UITestOpen", folder.appending(path: "Neu").path]
            app.launch()
            let winden = app.checkBoxes["Winden.S01E03.mkv umbenennen"]
            XCTAssertTrue(winden.waitForExistence(timeout: 20))
            if look == "hell" {
                // Ein Haken von vorher zählt nicht als Bestätigung für einen neuen Serienordner.
                expectation(for: NSPredicate(format: "isEnabled == true AND value == 1"), evaluatedWith: winden)
                waitForExpectations(timeout: 20)
                winden.click()
                winden.click()
                let toggle = app.switches["movesFiles"]
                XCTAssertEqual(toggle.label, "Verschieben")
                toggle.click()
            }
            // Vorausgewählt sind nur Ziele, die es schon gibt; der Film ohne lesbare Bilddaten ist gelb.
            for text in ["Serien › Dark › Staffel 1", "Serien › Dark › Season 2", "neue Staffel", "Serien › Winden › Season 1", "neue Serie"] {
                let match = app.staticTexts.matching(NSPredicate(format: "value == %@", text)).firstMatch
                XCTAssertTrue(match.waitForExistence(timeout: 20), text)
            }
            XCTAssertEqual(try tree(), before, "Vor der Bestätigung darf sich nichts ändern.")
            XCTAssertEqual(winden.value as? Int, 0, "Eine neue Serie muss der Nutzer bestätigen.")
            attach(app.windows["RDE-rename"], "Ablage-\(look)")
            app.buttons["Unsichere auswählen"].click()
            let rename = app.buttons["4 Dateien umbenennen und verschieben"]
            XCTAssertTrue(rename.waitForExistence(timeout: 10))
            expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: rename)
            waitForExpectations(timeout: 10)
            rename.click()
            let done = app.staticTexts.matching(NSPredicate(format: "value == %@", "4 Dateien umbenannt und verschoben.")).firstMatch
            XCTAssertTrue(done.waitForExistence(timeout: 10))
            let moved = try tree()
            for path in ["Serien/Dark/Staffel 1/Dark - S01E01 - Geheimnisse.mkv", "Serien/Dark/Season 2/Dark - S02E02 - Lügen.mkv",
                         "Serien/Winden/Season 1/Winden - S01E03 - Gestern und heute.mkv"] {
                XCTAssertTrue(moved.contains(path), "\(path) fehlt in \(moved)")
            }
            XCTAssertTrue(moved.contains { $0.hasPrefix("Filme/Dune (2021)") })
            XCTAssertFalse(moved.contains { $0.hasPrefix("Neu/") })
            app.typeKey("z", modifierFlags: .command)
            let confirm = app.buttons["Rückgängig machen"].firstMatch
            XCTAssertTrue(confirm.waitForExistence(timeout: 10))
            confirm.click()
            let undone = app.staticTexts.matching(NSPredicate(format: "value == %@", "4 Dateien wiederhergestellt.")).firstMatch
            XCTAssertTrue(undone.waitForExistence(timeout: 10))
            XCTAssertEqual(try tree(), before)
            if look == "dunkel" {
                app.typeKey(",", modifierFlags: .command)
                let choose = app.buttons["Ablageordner für Filme wählen"]
                XCTAssertTrue(choose.waitForExistence(timeout: 10))
                attach(app.windows.containing(.button, identifier: "Ablageordner für Filme wählen").firstMatch, "Einstellungen")
            }
            app.terminate()
        }
    }
}
