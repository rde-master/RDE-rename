import Changelog
import SwiftUI

struct MainView: View {
    @Environment(\.openWindow) private var openWindow
    @AppStorage("lastSeenVersion") private var lastSeenVersion: String?
    @State private var showsLocationHint = false

    var body: some View {
        ContentUnavailableView(
            "Noch keine Dateien",
            systemImage: "film.stack",
            description: Text("Das Einlesen von Filmen und Serien folgt in einer der nächsten Versionen.")
        )
        .frame(minWidth: 700, minHeight: 420)
        .accessibilityIdentifier("mainView")
        .task { handleLaunch() }
        .alert("RDE-rename in den Ordner „Programme“ bewegen", isPresented: $showsLocationHint) {
            Button("OK") {}
        } message: {
            Text("Updates funktionieren nur, wenn die App im Ordner „Programme“ liegt. "
                + "Beende die App, ziehe sie dorthin und starte sie neu.")
        }
    }

    private func handleLaunch() {
        guard !AppInfo.isUITest, !AppInfo.isDevelopmentBuild else { return }
        if UpdateNotice.shouldShow(current: AppInfo.version, lastSeen: lastSeenVersion) {
            openWindow(id: WindowID.changelog)
        }
        lastSeenVersion = AppInfo.version
        showsLocationHint = !AppInfo.isInApplicationsFolder
    }
}
