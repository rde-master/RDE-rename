import Changelog
import Providers
import SwiftUI

struct MainView: View {
    @Bindable var library: MediaLibrary
    @Environment(\.openWindow) private var openWindow
    @AppStorage("lastSeenVersion") private var lastSeenVersion: String?
    @State private var showsLocationHint = false
    @State private var isDropTarget = false
    @State private var filter = PreviewFilter.all

    var body: some View {
        VStack(spacing: 0) {
            if library.items.isEmpty {
                emptyView
            } else {
                filterBar
                if let problem = library.problem { problemBar(problem) }
                PreviewTable(library: library, filter: filter)
                Divider()
                statusBar
            }
        }
        .frame(minWidth: 700, minHeight: 420)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            library.add(files)
            return true
        } isTargeted: { isDropTarget = $0 }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 10).stroke(.tint, lineWidth: 3).padding(4)
                    .allowsHitTesting(false)
            }
        }
        .fileImporter(isPresented: $library.showsImporter, allowedContentTypes: [.movie, .video, .data, .folder],
                      allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { library.add(urls) }
        }
        .toolbar {
            Button("Öffnen", systemImage: "folder") { library.showsImporter = true }
            Button("Liste leeren", systemImage: "xmark.circle") { library.clear() }
                .disabled(library.items.isEmpty)
        }
        .task { handleLaunch() }
        .onChange(of: library.services.revision) { library.retry() }
        .alert("RDE-rename in den Ordner „Programme“ bewegen", isPresented: $showsLocationHint) {
            Button("OK") {}
        } message: {
            Text("Updates funktionieren nur, wenn die App im Ordner „Programme“ liegt. "
                + "Beende die App, ziehe sie dorthin und starte sie neu.")
        }
    }

    @ViewBuilder private var emptyView: some View {
        if library.isWorking {
            ProgressView("Ordner werden durchsucht …").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label("Filme und Serien hierher ziehen", systemImage: "film.stack")
            } description: {
                Text("Dateien oder ganze Ordner. Die Vorschau zeigt die neuen Namen, umbenannt wird in dieser Version noch nichts.")
                if !library.services.hasToken { Text("Für die Suche fehlt noch das kostenlose TMDB-Token.") }
                if library.unreadableCount > 0 { Text(unreadableText) }
            } actions: {
                Button("Öffnen …") { library.showsImporter = true }
                if !library.services.hasToken { SettingsLink { Text("TMDB-Token eintragen …") } }
            }
        }
    }

    private var filterBar: some View {
        Picker("Filter", selection: $filter) {
            ForEach(PreviewFilter.allCases) { filter in
                Text("\(filter.rawValue) (\(library.items.count(where: filter.includes)))").tag(filter)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .padding(8)
    }

    private func problemBar(_ problem: ProviderError) -> some View {
        HStack {
            Label(problem.germanMessage, systemImage: "exclamationmark.triangle.fill")
            Spacer()
            SettingsLink { Text("Einstellungen …") }
            Button("Erneut suchen") { library.retry() }.disabled(library.isWorking)
        }
        .padding(8)
        .background(.yellow.opacity(0.2))
        .accessibilityElement(children: .contain)
    }

    private var statusBar: some View {
        HStack {
            Text(library.items.count == 1 ? "1 Datei" : "\(library.items.count) Dateien")
                .accessibilityIdentifier("fileCount")
            if library.unreadableCount > 0 {
                Label(unreadableText, systemImage: "exclamationmark.triangle")
            }
            Text("\(library.items.count(where: \.isSelected)) ausgewählt").foregroundStyle(.secondary)
            Spacer()
            if library.isWorking { ProgressView().controlSize(.small) }
            Button("Unsichere auswählen") { library.selectUncertain() }
                .disabled(!library.items.contains { $0.proposal?.status == .uncertain && !$0.isSelected })
        }
        .padding(8)
    }

    private var unreadableText: String {
        library.unreadableCount == 1
            ? "1 Ordner oder Datei war nicht lesbar."
            : "\(library.unreadableCount) Ordner oder Dateien waren nicht lesbar."
    }

    private func handleLaunch() {
        if AppInfo.isUITest, let path = UserDefaults.standard.string(forKey: "UITestOpen") {
            library.add([URL(filePath: path)])
        }
        guard !AppInfo.isUITest, !AppInfo.isDevelopmentBuild else { return }
        if UpdateNotice.shouldShow(current: AppInfo.version, lastSeen: lastSeenVersion) {
            openWindow(id: WindowID.changelog)
        }
        lastSeenVersion = AppInfo.version
        showsLocationHint = !AppInfo.isInApplicationsFolder
    }
}
