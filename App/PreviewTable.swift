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
        case .certain: item.proposal?.status == .certain
        case .uncertain: item.proposal?.status == .uncertain
        case .none:
            if case .failed = item.state { true } else { item.proposal?.status == Proposal.Status.none }
        case .correct: item.proposal?.status == .alreadyCorrect
        }
    }
}

struct PreviewTable: View {
    let library: MediaLibrary
    let filter: PreviewFilter

    var body: some View {
        Table(library.items.filter(filter.includes)) {
            TableColumn("") { item in
                Toggle("Umbenennen", isOn: Binding(
                    get: { item.isSelected },
                    set: { library.setSelected($0, for: item.id) }
                ))
                .labelsHidden()
                .disabled(!item.isSelectable)
                .accessibilityLabel("\(item.name) umbenennen")
            }
            .width(20)
            TableColumn("Status") { item in
                Label {
                    Text(item.statusText)
                } icon: {
                    Image(systemName: item.statusSymbol).foregroundStyle(item.statusColor)
                }
                .help(item.noteText ?? item.statusText)
            }
            .width(min: 90, ideal: 115)
            TableColumn("Alter Name") { item in
                Text(item.name).help(item.url.path)
            }
            .width(min: 180, ideal: 285)
            TableColumn("Neuer Name") { item in
                NewNameCell(item: item, library: library)
            }
            .width(min: 200, ideal: 325)
            TableColumn("Typ", value: \.kindText).width(50)
            TableColumn("Anbieter") { item in
                Text(item.proposal?.chosen?.provider.rawValue ?? "")
            }
            .width(60)
        }
    }
}

private struct NewNameCell: View {
    let item: MediaItem
    let library: MediaLibrary

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 1) {
                if let name = item.proposal?.newName {
                    Text(name).help(name)
                }
                if let note = item.noteText {
                    Text(note).font(.caption).foregroundStyle(.secondary)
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
        }
    }
}
