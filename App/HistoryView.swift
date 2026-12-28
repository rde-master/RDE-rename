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
                List(library.history) { run in
                    DisclosureGroup(isExpanded: Binding(
                        get: { expanded.contains(run.id) },
                        set: { if $0 { expanded.insert(run.id) } else { expanded.remove(run.id) } }
                    )) {
                        ForEach(run.entries) { entry in EntryRow(entry: entry, library: library) }
                    } label: {
                        HStack {
                            Text(run.date, format: .dateTime.day().month().year().hour().minute())
                            Text(run.title).foregroundStyle(.secondary)
                            Spacer()
                            Button("Rückgängig …") { runToUndo = run }
                                .disabled(!run.canUndo || !library.canUndo)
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
        .frame(minWidth: 520, minHeight: 300)
        .task { await library.loadHistory() }
        .confirmationDialog("Diesen Durchgang rückgängig machen?", isPresented: Binding(
            get: { runToUndo != nil }, set: { if !$0 { runToUndo = nil } }
        ), presenting: runToUndo) { run in
            Button("Rückgängig machen") { library.undo(run: run) }
            Button("Abbrechen", role: .cancel) {}
        } message: { run in
            Text("\(run.title) bekommen ihren alten Namen zurück.")
        }
    }
}

private struct EntryRow: View {
    let entry: HistoryEntry
    let library: MediaLibrary

    var body: some View {
        HStack {
            Image(systemName: entry.kind == .file ? "film" : "folder").foregroundStyle(.secondary)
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
