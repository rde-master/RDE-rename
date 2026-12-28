import Changelog
import Providers
import SwiftUI

struct MainView: View {
    @Bindable var library: MediaLibrary
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("lastSeenVersion") private var lastSeenVersion: String?
    @AppStorage("setupShown") private var setupShown = false
    @State private var showsLocationHint = false
    @State private var isDropTarget = false
    @State private var filter = PreviewFilter.all

    var body: some View {
        Group {
            if library.items.isEmpty {
                StartView(library: library, isDropTarget: isDropTarget)
                    .safeAreaInset(edge: .top) { bars }
                    .transition(.opacity)
            } else {
                PreviewList(library: library, filter: filter)
                    .safeAreaInset(edge: .top) {
                        VStack(spacing: 10) {
                            FilterTiles(library: library, filter: $filter).padding(.horizontal, 14)
                            if library.movesFiles {
                                DestinationBar(library: library).padding(.horizontal, 14)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                            bars
                        }
                        .padding(.vertical, 8)
                    }
                    .safeAreaInset(edge: .bottom) { statusBar }
                    .background { FlowingBackground(strength: 0.1).ignoresSafeArea() }
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .smooth, value: library.items.isEmpty)
        .animation(reduceMotion ? nil : .snappy, value: library.notice?.text)
        .animation(reduceMotion ? nil : .snappy, value: library.movesFiles)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didMountNotification)
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didUnmountNotification))) { _ in
            if library.movesFiles && library.progress == nil { library.refresh() }
        }
        .frame(minWidth: 820, minHeight: 520)
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty else { return false }
            library.add(files)
            return true
        } isTargeted: { isDropTarget = $0 }
        .overlay {
            if isDropTarget {
                RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.gradient, lineWidth: 4).padding(6)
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

    @ViewBuilder private var bars: some View {
        VStack(spacing: 8) {
            if let notice = library.notice {
                InfoBar(notice.text, symbol: notice.isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                        color: notice.isGood ? .green : .yellow, textIdentifier: "notice") {
                    Button("Schließen", systemImage: "xmark") { library.dismissNotice() }.labelStyle(.iconOnly).buttonStyle(.borderless)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            if !library.items.isEmpty {
                if let problem = library.problem {
                    InfoBar(problem.germanMessage, symbol: "exclamationmark.triangle.fill", color: .yellow) {
                        SettingsLink { Text("Einstellungen …") }
                        Button("Erneut suchen") { library.retry() }.disabled(library.isWorking)
                    }
                }
                if let paused = library.paused {
                    InfoBar("\(paused.stop.text) \(paused.done) von \(paused.done + paused.steps.count) erledigt.",
                            symbol: "pause.circle.fill", color: .yellow) {
                        Button("Beenden") { library.discardPaused() }.help("Der Rest bleibt unverändert.")
                        Button("Fortsetzen") { library.resume() }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
    }

    private var statusBar: some View {
        HStack(spacing: 14) {
            Text(library.items.count == 1 ? "1 Datei" : "\(library.items.count) Dateien")
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("fileCount")
            if library.unreadableCount > 0 {
                Label(library.unreadableText, systemImage: "exclamationmark.triangle")
            }
            Toggle("Serienordner", isOn: Binding(get: { library.usesSeriesFolders }, set: { library.setSeriesFolders($0) }))
                .accessibilityLabel("Serienordner")
                .accessibilityIdentifier("seriesFolders")
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Legt Folgen in „Serienname/Season 1“ ab und benennt vorhandene Staffelordner um.")
                .disabled(library.progress != nil || library.paused != nil || library.movesFiles)
            Toggle("Verschieben", isOn: Binding(get: { library.movesFiles }, set: { library.setMovesFiles($0) }))
                .accessibilityLabel("Verschieben")
                .accessibilityIdentifier("movesFiles")
                .toggleStyle(.switch)
                .controlSize(.small)
                .help("Verschiebt Filme und Serien in die Ablageordner aus den Einstellungen.")
                .disabled(library.progress != nil || library.paused != nil)
            Spacer()
            if let progress = library.progress {
                ProgressView(value: progress.value, total: Double(max(progress.total, 1))) {
                    Text(progress.text).font(.caption).monospacedDigit()
                }
                .frame(width: 240)
                Button("Anhalten") { library.stop() }.buttonStyle(.glass)
            } else {
                Button("Unsichere auswählen") { library.selectUncertain() }
                    .buttonStyle(.glass)
                    .disabled(!library.items.contains { $0.status == .uncertain && $0.isSelectable && !$0.isSelected })
                Button { library.rename() } label: {
                    Text(renameTitle).contentTransition(.numericText()).padding(.horizontal, 6)
                }
                .keyboardShortcut(.return)
                .buttonStyle(.glassProminent)
                .disabled(!library.canRename)
                .accessibilityIdentifier("renameButton")
            }
        }
        .controlSize(.large)
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 14)
        .padding(.bottom, 12)
        .animation(reduceMotion ? nil : .snappy, value: library.progress == nil)
    }

    private var renameTitle: String {
        MediaLibrary.countText(files: library.selectedFiles.count, folders: library.plan.acceptedFolders.count)
            + (library.movesFiles ? " umbenennen und verschieben" : " umbenennen")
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

/// Hinweis über der Liste mit Symbol und Knöpfen.
private struct InfoBar<Actions: View>: View {
    let text: String
    let symbol: String
    let color: Color
    let textIdentifier: String
    let actions: Actions

    init(_ text: String, symbol: String, color: Color, textIdentifier: String = "", @ViewBuilder actions: () -> Actions) {
        self.text = text
        self.symbol = symbol
        self.color = color
        self.textIdentifier = textIdentifier
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).font(.title3).foregroundStyle(color).accessibilityHidden(true)
                .symbolEffect(.bounce, options: .nonRepeating, value: text)
            Text(text).accessibilityIdentifier(textIdentifier)
            Spacer()
            actions
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(color.opacity(0.14), in: .rect(cornerRadius: Theme.cardRadius))
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.cardRadius))
        .accessibilityElement(children: .contain)
    }
}
