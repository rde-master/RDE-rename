import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    func testUeberFensterZeigtVersion() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UITest"]
        app.launch()
        XCTAssertTrue(app.windows["RDE-rename"].waitForExistence(timeout: 20))

        app.menuBars.menuBarItems["RDE-rename"].click()
        app.menuItems["Über RDE-rename"].click()
        let version = app.staticTexts["versionText"]
        XCTAssertTrue(version.waitForExistence(timeout: 10))
    }
}
