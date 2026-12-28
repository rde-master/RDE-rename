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
        for name in ["Dune (2021).mkv", "Dark - S01E01.mkv", "Notiz.txt"] {
            try Data("x".utf8).write(to: folder.appending(path: name))
        }
        let app = XCUIApplication()
        app.launchArguments = ["-UITest", "YES", "-UITestOpen", folder.path]
        app.launch()
        let count = app.staticTexts["fileCount"]
        XCTAssertTrue(count.waitForExistence(timeout: 20))
        XCTAssertEqual(count.value as? String, "2 Dateien")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "value == %@", "Dark – S01E01")).firstMatch.exists)
        let screenshot = XCTAttachment(screenshot: app.windows["RDE-rename"].screenshot())
        screenshot.name = "Hauptfenster"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
