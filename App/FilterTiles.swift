import Matching
import SwiftUI

/// Kacheln über der Liste: zeigen die Anzahl je Status und filtern beim Anklicken.
struct FilterTiles: View {
    let library: MediaLibrary
    @Binding var filter: PreviewFilter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let counts = library.counts
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                ForEach(PreviewFilter.allCases) { item in
                    Button {
                        withAnimation(reduceMotion ? nil : .snappy) { filter = item }
                    } label: {
                        tile(item, count: counts[item] ?? 0)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.rawValue): \(counts[item] ?? 0)")
                    .accessibilityAddTraits(filter == item ? .isSelected : [])
                    .accessibilityIdentifier("filter-\(item.rawValue)")
                }
            }
        }
    }

    private func tile(_ item: PreviewFilter, count: Int) -> some View {
        let isActive = filter == item
        return HStack(spacing: 10) {
            ZStack {
                if item == .all, let share = library.readShare {
                    Circle().stroke(.quaternary, lineWidth: 3)
                    Circle().trim(from: 0, to: share).stroke(Theme.gradient, style: .init(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .animation(reduceMotion ? nil : .smooth, value: share)
                } else {
                    Image(systemName: item.symbol).font(.title2).foregroundStyle(item.color)
                        .symbolEffect(.bounce, value: reduceMotion ? 0 : count)
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(count)")
                    .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: Double(count)))
                    .animation(reduceMotion ? nil : .snappy, value: count)
                Text(item.rawValue).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .contentShape(.rect(cornerRadius: Theme.cardRadius))
        .glassEffect(isActive ? .regular.tint(item.color.opacity(0.28)).interactive() : .regular.interactive(),
                     in: .rect(cornerRadius: Theme.cardRadius))
    }
}

extension PreviewFilter {
    var symbol: String {
        switch self {
        case .all: "square.stack.3d.up.fill"
        case .certain: Proposal.Status.certain.symbol
        case .uncertain: Proposal.Status.uncertain.symbol
        case .none: Proposal.Status.none.symbol
        case .correct: Proposal.Status.alreadyCorrect.symbol
        }
    }

    var color: Color {
        switch self {
        case .all: .accentColor
        case .certain: Proposal.Status.certain.color
        case .uncertain: Proposal.Status.uncertain.color
        case .none: Proposal.Status.none.color
        case .correct: Proposal.Status.alreadyCorrect.color
        }
    }
}
