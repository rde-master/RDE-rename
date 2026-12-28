import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    func testUeberFensterZeigtVersion() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES"]
        app.launch()
        XCTAssertTrue(app.windows["RDE-rename"].waitForExistence(timeout: 20))

        app.menuBars.menuBarItems["RDE-rename"].click()
        app.menuItems["Über RDE-rename"].click()
        let version = app.staticTexts["versionText"]
        XCTAssertTrue(version.waitForExistence(timeout: 10))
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
        history.buttons["Rückgängig …"].firstMatch.click()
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
        for name in ["Winden S01E01.mkv", "Winden S01E02.mkv"] { try Data("x".utf8).write(to: folder.appending(path: name)) }

        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES", "-UITestDemo", "YES", "-seriesFolders", "NO", "-UITestOpen", folder.path]
        app.launch()
        let open = app.buttons["Winden S01E01.mkv manuell suchen"]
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
        let all = app.checkBoxes["Für alle 2 Dateien von „Winden“ übernehmen und merken"]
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
}
