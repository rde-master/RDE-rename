import SwiftUI
import UpdateKit

enum WindowID {
    static let about = "about"
    static let changelog = "changelog"
}

@main
struct RDERenameApp: App {
    @StateObject private var updater = Updater(start: !AppInfo.isUITest && !AppInfo.isDevelopmentBuild)

    var body: some Scene {
        Window("RDE-rename", id: "main") {
            MainView()
        }
        .defaultSize(width: 1000, height: 620)
        .defaultLaunchBehavior(.presented)
        // Sonst merkt sich macOS „kein Fenster offen“ und startet die App künftig ohne Fenster.
        .restorationBehavior(.disabled)
        .commands { AppCommands(updater: updater) }

        Window("Über RDE-rename", id: WindowID.about) {
            AboutView()
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Window("Versionsverlauf", id: WindowID.changelog) {
            ChangelogView()
        }
        .defaultSize(width: 520, height: 560)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings {
            SettingsView(updater: updater)
        }
    }
}

private struct AppCommands: Commands {
    @ObservedObject var updater: Updater
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("Über RDE-rename") { openWindow(id: WindowID.about) }
            Button("Nach Updates suchen …") { updater.checkForUpdates() }
                .disabled(!updater.canCheckForUpdates)
        }
        CommandGroup(replacing: .help) {
            Button("Versionsverlauf") { openWindow(id: WindowID.changelog) }
        }
    }
}
