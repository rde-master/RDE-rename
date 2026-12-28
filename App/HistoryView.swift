import FileOps
import SwiftUI

struct HistoryView: View {
    let library: MediaLibrary
    @State private var expanded: Set<Int64> = []
    @State private var runToUndo: HistoryRun?

    var body: some View {
        Group {
            if library.history.isEmpty {
                ContentUnavailableView("Noch nichts umbenannt", systemImage: "clock")
            } else {
                List {
                    ForEach(library.history) { run in
                        // Kein DisclosureGroup: Knöpfe in dessen Titel sind für VoiceOver nicht erreichbar.
                        header(run)
                        if expanded.contains(run.id) {
                            ForEach(run.entries) { entry in
                                EntryRow(entry: entry, library: library).padding(.leading, 20)
                            }
                        }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let progress = library.progress {
                Text("\(progress.title): \(progress.done) von \(progress.total)").padding(8)
            } else if let notice = library.notice {
                Label(notice.text, systemImage: notice.isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").padding(8)
            }
        }
        .scrollContentBackground(.hidden)
        .background { FlowingBackground(strength: 0.1).ignoresSafeArea() }
        .frame(minWidth: 520, minHeight: 300)
        .task { await library.loadHistory() }
        .confirmationDialog("Diesen Durchgang rückgängig machen?", isPresented: Binding(
            get: { runToUndo != nil }, set: { if !$0 { runToUndo = nil } }
        ), presenting: runToUndo) { run in
            Button("Rückgängig machen") { library.undo(run: run) }
            Button("Abbrechen", role: .cancel) {}
        } message: { run in
            Text("Alte Namen wiederherstellen: \(run.title).")
        }
    }

    private func header(_ run: HistoryRun) -> some View {
        let isExpanded = expanded.contains(run.id)
        return HStack {
            Button(isExpanded ? "Einzelheiten ausblenden" : "Einzelheiten anzeigen",
                   systemImage: isExpanded ? "chevron.down" : "chevron.right") {
                if isExpanded { expanded.remove(run.id) } else { expanded.insert(run.id) }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .frame(width: 14)
            Image(systemName: run.canUndo ? "checkmark" : "arrow.uturn.backward")
                .font(.callout.bold())
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(run.canUndo ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(.gray.gradient), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(run.title).font(.headline)
                Text(run.date, format: .dateTime.day().month().year().hour().minute()).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Rückgängig …") { runToUndo = run }
                .buttonStyle(.glass)
                .disabled(!run.canUndo || !library.canUndo)
                .accessibilityLabel("Durchgang vom \(run.date.formatted(date: .long, time: .shortened)) rückgängig machen")
                .accessibilityIdentifier("undoRun")
        }
    }
}

private struct EntryRow: View {
    let entry: HistoryEntry
    let library: MediaLibrary

    var body: some View {
        HStack {
            Image(systemName: entry.kind == .file ? "film" : "folder").foregroundStyle(.secondary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if entry.kind == .createFolder {
                    Text("Neuer Ordner: \(entry.shownTarget)")
                } else {
                    Text(entry.shownSource).foregroundStyle(.secondary)
                    Text("→ \(entry.shownTarget)")
                }
            }
            .font(.callout)
            .textSelection(.enabled)
            Spacer()
            if entry.kind == .file && entry.state == .done {
                Button("Rückgängig") { library.undo(entry: entry) }.disabled(!library.canUndo)
                    .accessibilityLabel("\((entry.shownTarget as NSString).lastPathComponent) rückgängig machen")
            } else {
                Text(entry.stateText).foregroundStyle(.secondary)
            }
        }
    }
}

extension HistoryRun {
    var title: String { MediaLibrary.countText(files: fileCount, folders: folderCount) }
}

private extension HistoryEntry {
    var stateText: String {
        switch state {
        case .pending, .undoing: "Ungeklärt"
        case .done: kind == .createFolder ? "Angelegt" : "Umbenannt"
        case .failed: "Fehlgeschlagen"
        case .undone: "Rückgängig gemacht"
        }
    }
}
