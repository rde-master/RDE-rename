import SwiftUI
import UpdateKit

enum WindowID {
    static let main = "main"
    static let about = "about"
    static let changelog = "changelog"
    static let history = "history"
}

@main
struct RDERenameApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var library = MediaLibrary(services: SearchServices())
    @StateObject private var updater = Updater(start: !AppInfo.isUITest && !AppInfo.isDevelopmentBuild)

    var body: some Scene {
        Window("RDE-rename", id: WindowID.main) {
            MainView(library: library)
        }
        .defaultSize(width: 1080, height: 700)
        .defaultLaunchBehavior(.presented)
        // Sonst merkt sich macOS „kein Fenster offen“ und startet die App künftig ohne Fenster.
        .restorationBehavior(.disabled)
        .commands { AppCommands(updater: updater, library: library) }

        Window("Über RDE-rename", id: WindowID.about) {
            AboutView()
        }
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Window("Verlauf", id: WindowID.history) {
            HistoryView(library: library)
        }
        .defaultSize(width: 760, height: 480)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Window("Versionsverlauf", id: WindowID.changelog) {
            ChangelogView()
        }
        .defaultSize(width: 520, height: 560)
        .restorationBehavior(.disabled)
        .commandsRemoved()

        Settings {
            SettingsView(updater: updater, services: library.services)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var openMainWindow: (() -> Void)?

    /// macOS startet die App manchmal ohne Fenster, etwa beim Öffnen einer Datei oder aus altem Zustand.
    func applicationDidFinishLaunching(_ notification: Notification) {
        #if DEBUG
        if AppInfo.isUITest, let name = UserDefaults.standard.string(forKey: "UITestAppearance") {
            NSApp.appearance = NSAppearance(named: name == "hell" ? .aqua : .darkAqua)
        }
        #endif
        DispatchQueue.main.async {
            guard !NSApp.windows.contains(where: { $0.identifier?.rawValue == WindowID.main && $0.isVisible }) else { return }
            Self.openMainWindow?()
        }
    }
}

private struct AppCommands: Commands {
    @ObservedObject var updater: Updater
    let library: MediaLibrary
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        // Commands gibt es auch ohne offenes Fenster, deshalb holt sich der Delegate die Aktion hier.
        let _ = AppDelegate.openMainWindow = { openWindow(id: WindowID.main) }
        CommandGroup(replacing: .newItem) {
            Button("Öffnen …") {
                openWindow(id: WindowID.main)
                library.showsImporter = true
            }
            .keyboardShortcut("o")
        }
        CommandGroup(replacing: .undoRedo) {
            Button("Letzten Durchgang rückgängig …") {
                // In einem Textfeld soll ⌘Z weiter die Eingabe zurücknehmen.
                if let text = NSApp.keyWindow?.firstResponder as? NSTextView {
                    text.undoManager?.undo()
                    return
                }
                openWindow(id: WindowID.main)
                library.asksForUndo = true
            }
            .keyboardShortcut("z")
            .disabled(!library.canUndo || library.lastUndoable == nil)
            Button("Verlauf") { openWindow(id: WindowID.history) }
        }
        CommandGroup(after: .textEditing) {
            Button("Manuell suchen …") { library.openManualSearch(for: library.highlighted) }
                .keyboardShortcut("f")
                .disabled(library.highlighted == nil || library.progress != nil || library.manualItem != nil)
        }
        CommandGroup(replacing: .appInfo) {
            Button("Über RDE-rename") { openWindow(id: WindowID.about) }
            Button("Nach Updates suchen …") { updater.checkForUpdates() }
                .disabled(!updater.canCheckForUpdates)
        }
        CommandGroup(replacing: .help) {
            Button("Einrichtungsassistent") {
                openWindow(id: WindowID.main)
                library.showsSetup = true
            }
            .disabled(library.manualItem != nil)
            Button("Versionsverlauf") { openWindow(id: WindowID.changelog) }
        }
    }
}
