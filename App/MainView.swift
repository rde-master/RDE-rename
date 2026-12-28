import Changelog
import Providers
import SwiftUI

struct MainView: View {
    @Bindable var library: MediaLibrary
    @Environment(\.openWindow) private var openWindow
    @AppStorage("lastSeenVersion") private var lastSeenVersion: String?
    @AppStorage("setupShown") private var setupShown = false
    @State private var showsLocationHint = false
    @State private var isDropTarget = false
    @State private var filter = PreviewFilter.all

    var body: some View {
        VStack(spacing: 0) {
            if let notice = library.notice { noticeBar(notice) }
            if library.items.isEmpty {
                emptyView
            } else {
                filterBar
                if let problem = library.problem { problemBar(problem) }
                if let paused = library.paused { pausedBar(paused) }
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
                .disabled(library.items.isEmpty || library.progress != nil)
            Button("Verlauf", systemImage: "clock.arrow.circlepath") { openWindow(id: WindowID.history) }
        }
        .task {
            await library.recover()
            handleLaunch()
        }
        .sheet(isPresented: $library.showsSetup) { SetupView(services: library.services) }
        .sheet(item: $library.manualItem) { ManualSearchView(library: library, item: $0) }
        .confirmationDialog("Letzten Durchgang rückgängig machen?", isPresented: $library.asksForUndo,
                            presenting: library.lastUndoable) { run in
            Button("Rückgängig machen") { library.undo(run: run) }
            Button("Abbrechen", role: .cancel) {}
        } message: { run in
            Text("Alte Namen wiederherstellen: \(run.title).")
        }
        .onChange(of: library.services.revision) { library.retry() }
        .alert("RDE-rename in den Ordner „Programme“ bewegen", isPresented: $showsLocationHint) {
            // Zwei Hinweise zugleich kann das Fenster nicht zeigen, deshalb folgt der Assistent danach.
            Button("OK") { showSetupIfNeeded() }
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
                Text("Dateien oder ganze Ordner. Umbenannt wird erst, wenn du die Vorschau bestätigst.")
                if !library.services.hasToken { Text("Für die Suche fehlt noch das kostenlose TMDB-Token.") }
                if library.unreadableCount > 0 { Text(unreadableText) }
            } actions: {
                Button("Öffnen …") { library.showsImporter = true }
                if !library.services.hasToken { Button("TMDB-Token eintragen …") { library.showsSetup = true } }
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

    private func noticeBar(_ notice: MediaLibrary.Notice) -> some View {
        HStack {
            Label(notice.text, systemImage: notice.isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .accessibilityIdentifier("notice")
            Spacer()
            Button("Schließen", systemImage: "xmark") { library.dismissNotice() }.labelStyle(.iconOnly).buttonStyle(.borderless)
        }
        .padding(8)
        .background((notice.isGood ? Color.green : .yellow).opacity(0.2))
    }

    private func pausedBar(_ paused: MediaLibrary.Paused) -> some View {
        HStack {
            Label("\(paused.stop.text) \(paused.done) von \(paused.done + paused.steps.count) erledigt.",
                  systemImage: "pause.circle.fill")
            Spacer()
            Button("Beenden") { library.discardPaused() }.help("Der Rest bleibt unverändert.")
            Button("Fortsetzen") { library.resume() }
        }
        .padding(8)
        .background(.yellow.opacity(0.2))
        .accessibilityElement(children: .contain)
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
            Toggle("Serienordner", isOn: Binding(get: { library.usesSeriesFolders }, set: { library.setSeriesFolders($0) }))
                .help("Legt Folgen in „Serienname/Season 1“ ab und benennt vorhandene Staffelordner um.")
                .disabled(library.progress != nil || library.paused != nil)
            Spacer()
            if let progress = library.progress {
                ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1))) {
                    Text("\(progress.title): \(progress.done) von \(progress.total)").font(.caption)
                }
                .frame(width: 220)
                Button("Anhalten") { library.stop() }
            } else {
                if library.isWorking { ProgressView().controlSize(.small) }
                Button("Unsichere auswählen") { library.selectUncertain() }
                    .disabled(!library.items.contains { $0.status == .uncertain && $0.isSelectable && !$0.isSelected })
                Button(renameTitle) { library.rename() }
                    .keyboardShortcut(.return)
                    .buttonStyle(.borderedProminent)
                    .disabled(!library.canRename)
                    .accessibilityIdentifier("renameButton")
            }
        }
        .padding(8)
    }

    private var renameTitle: String {
        MediaLibrary.countText(files: library.selectedFiles.count, folders: library.plan.acceptedFolders.count) + " umbenennen"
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
        #if DEBUG
        StressTest.startIfRequested(library)
        #endif
        if AppInfo.isUITest, UserDefaults.standard.bool(forKey: "UITestSetup") { library.showsSetup = true }
        guard !AppInfo.isUITest, !AppInfo.isDevelopmentBuild else { return }
        if UpdateNotice.shouldShow(current: AppInfo.version, lastSeen: lastSeenVersion) {
            openWindow(id: WindowID.changelog)
        }
        lastSeenVersion = AppInfo.version
        showsLocationHint = !AppInfo.isInApplicationsFolder
        if !showsLocationHint { showSetupIfNeeded() }
    }

    private func showSetupIfNeeded() {
        guard !setupShown, !library.services.hasToken else { return }
        setupShown = true
        library.showsSetup = true
    }
}
