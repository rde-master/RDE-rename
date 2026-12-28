import FileOps
import Matching
import SwiftUI

enum PreviewFilter: String, CaseIterable, Identifiable {
    case all = "Alle"
    case certain = "Sicher"
    case uncertain = "Unsicher"
    case none = "Kein Treffer"
    case correct = "Schon korrekt"

    var id: Self { self }

    func includes(_ item: MediaItem) -> Bool {
        switch self {
        case .all: true
        case .certain: item.conflict == nil && item.status == .certain
        case .uncertain: item.conflict == nil && item.status == .uncertain
        case .none:
            // Auch gesperrte Zeilen, denn sie sind ebenso rot.
            if case .failed = item.state { true } else { item.conflict != nil || item.status == Proposal.Status.none }
        case .correct: item.status == .alreadyCorrect
        }
    }
}

/// Dateien und Staffelordner stehen gemeinsam in der Vorschau.
private enum PreviewRow: Identifiable {
    case folder(RenamePlan.Folder, isSelected: Bool)
    case file(MediaItem)

    var id: String {
        switch self {
        case .folder(let folder, _): "Ordner " + folder.path
        case .file(let item): item.url.path
        }
    }

    var oldName: String {
        switch self {
        case .folder(let folder, _): (folder.path as NSString).lastPathComponent
        case .file(let item): item.name
        }
    }

    var path: String {
        switch self {
        case .folder(let folder, _): folder.path
        case .file(let item): item.url.path
        }
    }

    var kind: String {
        switch self {
        case .folder: "Ordner"
        case .file(let item): item.kindText
        }
    }

    var provider: String {
        if case .file(let item) = self { item.proposal?.chosen?.provider.rawValue ?? "" } else { "" }
    }
}

struct PreviewTable: View {
    let library: MediaLibrary
    let filter: PreviewFilter

    private var rows: [PreviewRow] {
        let folders = filter == .all || filter == .certain ? library.plan.folders : []
        return folders.map { .folder($0, isSelected: library.plan.acceptedFolders.contains($0.path)) }
            + library.items.filter(filter.includes).map(PreviewRow.file)
    }

    var body: some View {
        Table(rows, selection: Binding(get: { library.highlighted }, set: { library.highlighted = $0 })) {
            TableColumn("") { row in
                checkbox(row)
                    .labelsHidden()
                    .accessibilityLabel("\(row.oldName) umbenennen")
                    .disabled(library.progress != nil)
            }
            .width(20)
            TableColumn("Status") { row in status(row) }
                .width(min: 90, ideal: 115)
            TableColumn("Alter Name") { row in
                Text(row.oldName).help(row.path)
            }
            .width(min: 180, ideal: 285)
            TableColumn("Neuer Name") { row in
                switch row {
                case .folder(let folder, _): Text((folder.target as NSString).lastPathComponent).help(folder.target)
                case .file(let item): NewNameCell(item: item, library: library)
                }
            }
            .width(min: 200, ideal: 325)
            TableColumn("Typ", value: \.kind).width(50)
            TableColumn("Anbieter", value: \.provider).width(60)
        }
        .accessibilityLabel("Vorschau")
        .contextMenu(forSelectionType: String.self) { ids in
            Button("Manuell suchen …") { library.openManualSearch(for: ids.first) }
                .disabled(library.progress != nil || !library.items.contains { $0.url.path == ids.first })
        } primaryAction: { ids in
            library.openManualSearch(for: ids.first)
        }
    }

    @ViewBuilder private func checkbox(_ row: PreviewRow) -> some View {
        switch row {
        case .folder(let folder, let isSelected):
            Toggle("Umbenennen", isOn: Binding(get: { isSelected }, set: { library.setSelected($0, folder: folder) }))
        case .file(let item):
            Toggle("Umbenennen", isOn: Binding(get: { item.isSelected }, set: { library.setSelected($0, for: item.id) }))
                .disabled(!item.isSelectable)
        }
    }

    @ViewBuilder private func status(_ row: PreviewRow) -> some View {
        switch row {
        case .folder:
            Label {
                Text("Staffelordner")
            } icon: {
                Image(systemName: "folder.fill").foregroundStyle(.blue).accessibilityHidden(true)
            }
            .help("Der ganze Ordner wird umbenannt, sein Inhalt bleibt darin.")
        case .file(let item):
            Label {
                Text(item.statusText)
            } icon: {
                Image(systemName: item.statusSymbol).foregroundStyle(item.statusColor).accessibilityHidden(true)
            }
            .help(item.noteText ?? item.statusText)
        }
    }
}

private struct NewNameCell: View {
    let item: MediaItem
    let library: MediaLibrary

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                if let name = item.newNameText {
                    Text(name).lineLimit(1).truncationMode(.middle).help(item.plan?.target ?? name)
                }
                if let note = item.noteText {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1).help(note)
                }
            }
            Spacer(minLength: 0)
            if let proposal = item.proposal, proposal.choices.count > 1 {
                Menu {
                    ForEach(proposal.choices) { choice in
                        Button {
                            library.choose(choice, for: item.id)
                        } label: {
                            if choice == proposal.chosen {
                                Label(choice.menuText, systemImage: "checkmark")
                            } else {
                                Text(choice.menuText)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "list.bullet")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Anderen Treffer wählen")
                .accessibilityLabel("Anderen Treffer für \(item.name) wählen")
            }
            Button("Manuell suchen", systemImage: "magnifyingglass") { library.openManualSearch(for: item.url.path) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(library.progress != nil)
                .help("Manuell suchen")
                .accessibilityLabel("\(item.name) manuell suchen")
        }
        // Gleich hohe Zeilen: Sonst misst die Tabelle bei jeder Änderung tausend Zeilen nach.
        .frame(height: 32)
    }
}
