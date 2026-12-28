import Changelog
import Foundation
import Storage

enum AppInfo {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
    static let isUITest = ProcessInfo.processInfo.arguments.contains("-UITest")

    /// Lokale Builds tragen die Version 0.0.0 und suchen nicht nach Updates.
    static let isDevelopmentBuild = version == "0.0.0"

    /// Verlauf, Cache und gemerkte Serien. Oberflächentests schreiben nie in die echten Dateien.
    static func dataURL(_ name: String) -> URL {
        if isUITest { return FileManager.default.temporaryDirectory.appending(path: "rde-\(UUID().uuidString)-\(name)") }
        let folder = (try? Database.applicationSupport()) ?? URL.applicationSupportDirectory
        return folder.appending(path: name)
    }

    static var versionText: String { "Version \(version) (Build \(build))" }

    static let changelog: Changelog = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"),
              let text = try? String(contentsOf: url, encoding: .utf8)
        else { return Changelog(markdown: "") }
        return Changelog(markdown: text)
    }()

    static var isInApplicationsFolder: Bool {
        InstallLocation.isApplicationsFolder(bundlePath: Bundle.main.bundlePath, home: NSHomeDirectory())
    }
}
