import FileOps
import SwiftUI

/// Leeres Hauptfenster: Ablagefläche mit schwebenden Karten.
struct StartView: View {
    @Bindable var library: MediaLibrary
    let isDropTarget: Bool
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 22) {
            Spacer(minLength: 0)
            FloatingCards(isOpen: isDropTarget, isWorking: library.isWorking).frame(height: 190)
            VStack(spacing: 8) {
                Text(library.isWorking ? "Ordner werden durchsucht …" : isDropTarget ? "Loslassen zum Einlesen" : "Filme und Serien hierher ziehen")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.isHeader)
                Text("Dateien oder ganze Ordner. Umbenannt wird erst, wenn du die Vorschau bestätigst.")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                if library.unreadableCount > 0 { Text(library.unreadableText).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.center)
            HStack(spacing: 12) {
                Button { library.showsImporter = true } label: {
                    Label("Öffnen …", systemImage: "folder").padding(.horizontal, 8)
                }
                .buttonStyle(.glassProminent)
                if !library.services.hasToken {
                    Button { library.showsSetup = true } label: {
                        Label("TMDB-Token eintragen …", systemImage: "key").padding(.horizontal, 8)
                    }
                    .buttonStyle(.glass)
                }
            }
            .controlSize(.extraLarge)
            .disabled(library.isWorking)
            Spacer(minLength: 0)
            if let run = library.history.first { lastRun(run) }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { FlowingBackground(strength: isDropTarget ? 0.6 : 0.3).ignoresSafeArea() }
        .animation(reduceMotion ? nil : .smooth, value: isDropTarget)
    }

    private func lastRun(_ run: HistoryRun) -> some View {
        Button { openWindow(id: WindowID.history) } label: {
            HStack(spacing: 10) {
                Image(systemName: "clock.arrow.circlepath").foregroundStyle(.tint)
                Text("Zuletzt: \(run.title), \(run.date.formatted(.relative(presentation: .named)))")
                Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityHint("Öffnet den Verlauf")
    }
}

/// Drei Filmkarten, die sanft schweben und sich beim Hineinziehen auffächern.
private struct FloatingCards: View {
    let isOpen: Bool
    let isWorking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activity

    private static let cards: [(symbol: String, colors: [Color])] = [
        ("tv", [.blue, .indigo]), ("sparkles.tv", [.orange, Theme.pink]), ("film", [Theme.violet, Theme.pink]),
    ]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || activity == .inactive)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            ZStack {
                ForEach(Self.cards.indices, id: \.self) { index in
                    // Links, rechts, Mitte: Die letzte Karte liegt vorn.
                    let side = [-1.0, 1.0, 0.0][index]
                    let sway = sin(time * (isWorking ? 4 : 1.3) + Double(index) * 2)
                    card(Self.cards[index])
                        .rotationEffect(.degrees(side * (isOpen ? 20 : 11) + sway * 1.5))
                        .offset(x: side * (isOpen ? 120 : 72), y: abs(side) * (isOpen ? 20 : 12) + sway * 5)
                        .scaleEffect(side == 0 ? 1.08 : 0.94)
                }
            }
            .animation(reduceMotion ? nil : .bouncy, value: isOpen)
        }
        .accessibilityHidden(true)
    }

    private func card(_ card: (symbol: String, colors: [Color])) -> some View {
        RoundedRectangle(cornerRadius: 18)
            .fill(LinearGradient(colors: card.colors, startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 104, height: 150)
            .overlay { Image(systemName: card.symbol).font(.system(size: 42, weight: .medium)).foregroundStyle(.white) }
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.35), lineWidth: 1) }
            .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
    }
}
