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
}
