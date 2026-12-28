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
}

/// Die Vorschau als Liste mit Poster, altem und neuem Namen.
struct PreviewList: View {
    let library: MediaLibrary
    let filter: PreviewFilter

    private var rows: [PreviewRow] {
        let folders = filter == .all || filter == .certain ? library.plan.folders : []
        return folders.map { .folder($0, isSelected: library.plan.acceptedFolders.contains($0.path)) }
            + library.items.filter(filter.includes).map(PreviewRow.file)
    }

    var body: some View {
        let rows = rows
        List(rows, selection: Binding(get: { library.highlighted }, set: { library.highlighted = $0 })) { row in
            Group {
                switch row {
                case .folder(let folder, let isSelected): FolderRow(folder: folder, isSelected: isSelected, library: library)
                case .file(let item): FileRow(item: item, library: library)
                }
            }
            // Gleich hohe Zeilen: Sonst misst die Liste bei jeder Änderung tausend Zeilen nach.
            .frame(height: 66)
        }
        .scrollContentBackground(.hidden)
        .accessibilityLabel("Vorschau")
        .overlay {
            if rows.isEmpty {
                ContentUnavailableView("Hier ist nichts", systemImage: filter.symbol, description: Text("Keine Datei mit „\(filter.rawValue)“."))
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            Button("Manuell suchen …") { library.openManualSearch(for: ids.first) }
                .disabled(library.progress != nil || !library.items.contains { $0.url.path == ids.first })
        } primaryAction: { ids in
            library.openManualSearch(for: ids.first)
        }
    }
}

private struct FolderRow: View {
    let folder: RenamePlan.Folder
    let isSelected: Bool
    let library: MediaLibrary

    private var name: String { (folder.path as NSString).lastPathComponent }

    var body: some View {
        HStack(spacing: 12) {
            Toggle("\(name) umbenennen", isOn: Binding(get: { isSelected }, set: { library.setSelected($0, folder: folder) }))
                .labelsHidden()
                .disabled(library.progress != nil)
            Image(systemName: "folder.fill").font(.system(size: 30)).foregroundStyle(.blue.gradient)
                .frame(width: 38).accessibilityHidden(true)
            NameChange(old: name, new: (folder.target as NSString).lastPathComponent, isActive: isSelected)
                .help(folder.target)
            Spacer(minLength: 0)
            Badge(text: "Staffelordner").help("Der ganze Ordner wird umbenannt, sein Inhalt bleibt darin.")
        }
        .padding(.horizontal, 6)
    }
}

/// Neuer Name groß, darunter der alte.
private struct NameChange: View {
    let old: String
    let new: String?
    let isActive: Bool
    var note: String?
    var destination: RenamePlan.Destination?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let new {
                Text(new).font(.body.weight(.semibold)).foregroundStyle(isActive ? .primary : .secondary)
            }
            if new != old {
                HStack(spacing: 4) {
                    if new != nil { Image(systemName: "arrow.turn.left.up").imageScale(.small).accessibilityHidden(true) }
                    Text(old)
                }
                .font(new == nil ? .body : .callout)
                .foregroundStyle(new == nil ? .primary : .secondary)
            }
            if destination != nil || note != nil {
                HStack(spacing: 8) {
                    if let destination { DestinationLabel(destination: destination).layoutPriority(1) }
                    if let note { Text(note).font(.caption).foregroundStyle(.secondary).help(note) }
                }
            }
        }
        .lineLimit(1)
        .truncationMode(.middle)
    }
}

private struct FileRow: View {
    let item: MediaItem
    let library: MediaLibrary
    @State private var isHovered = false

    private var isWaiting: Bool { item.state == .reading || item.state == .searching }

    var body: some View {
        HStack(spacing: 12) {
            Toggle("\(item.name) umbenennen", isOn: Binding(get: { item.isSelected }, set: { library.setSelected($0, for: item.id) }))
                .labelsHidden()
                .disabled(!item.isSelectable || library.progress != nil)
            PosterView(url: item.proposal?.chosen?.summary.posterURL, title: item.proposal?.chosen?.displayTitle,
                       isMovie: item.episodeName == nil)
            NameChange(old: item.name, new: item.newNameText, isActive: !isWaiting, note: item.noteText,
                       destination: item.plan?.isUnchanged == true || item.conflict != nil ? nil : item.plan?.destination)
                .help(item.plan?.target ?? item.url.path)
                .layoutPriority(1)
            Spacer(minLength: 0)
            badges
            status
            buttons
        }
        .padding(.horizontal, 6)
        .onHover { isHovered = $0 }
    }

    private var badges: some View {
        HStack(spacing: 5) {
            Badge(text: item.kindText, symbol: item.episodeName == nil ? "film" : "tv")
            if let resolution = item.media?.resolution { Badge(text: resolution) }
            if let provider = item.proposal?.chosen?.provider { Badge(text: provider.rawValue) }
        }
    }

    private var status: some View {
        HStack(spacing: 5) {
            Image(systemName: item.statusSymbol)
                .foregroundStyle(item.statusColor)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.pulse, isActive: isWaiting)
                .accessibilityHidden(true)
            Text(item.statusText).font(.callout.weight(.medium)).lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(item.statusColor.opacity(0.14), in: .capsule)
        .frame(width: 132, alignment: .leading)
        .help(item.noteText ?? item.statusText)
    }

    private var buttons: some View {
        HStack(spacing: 6) {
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
                .foregroundStyle(isHovered ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .disabled(library.progress != nil)
                .help("Manuell suchen")
                .accessibilityLabel("\(item.name) manuell suchen")
        }
        .frame(width: 62, alignment: .trailing)
    }
}
