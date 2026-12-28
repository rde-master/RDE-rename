import FileOps
import SwiftUI

/// Zeigt über der Liste, wohin Filme und Serien verschoben werden.
struct DestinationBar: View {
    let library: MediaLibrary

    var body: some View {
        let counts = library.destinationCounts
        HStack(spacing: 10) {
            card(title: "Filme", symbol: "film", folder: library.movieFolder, count: counts.movies,
                 text: counts.movies == 1 ? "1 Film" : "\(counts.movies) Filme", detail: nil, isMissing: counts.movieFolderMissing)
            card(title: "Serien", symbol: "tv", folder: library.seriesFolder, count: counts.episodes,
                 text: counts.episodes == 1 ? "1 Folge" : "\(counts.episodes) Folgen",
                 detail: counts.newSeries == 0 ? nil : "\(counts.newSeries) in neuen Serien", isMissing: counts.seriesFolderMissing)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("destinations")
    }

    private func card(title: String, symbol: String, folder: String?, count: Int, text: String, detail: String?,
                      isMissing: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(folder == nil || isMissing ? AnyShapeStyle(.gray.gradient) : AnyShapeStyle(Theme.gradient), in: .rect(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(title).fontWeight(.semibold)
                    Image(systemName: "arrow.right").imageScale(.small).foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(folder ?? "Noch kein Ordner").foregroundStyle(.secondary).truncationMode(.head).help(folder ?? "")
                }
                if isMissing {
                    Label("Gerade nicht erreichbar", systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                } else {
                    Text(detail.map { "\(text), davon \($0)" } ?? text).font(.caption).foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(count)))
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if folder == nil { SettingsLink { Text("Festlegen …") }.controlSize(.small) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: Theme.cardRadius))
    }
}

/// Ziel einer Zeile, etwa „Serien › Dark › Season 1“ mit „neue Staffel“.
struct DestinationLabel: View {
    let destination: RenamePlan.Destination

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: destination.symbol).accessibilityHidden(true)
            Text(destination.folders.joined(separator: " › ")).truncationMode(.middle)
            if let tag = destination.tag {
                Text(tag)
                    .font(.caption2.bold())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(destination.color.opacity(0.2), in: .capsule)
                    .fixedSize()
            }
            if destination.isCopy {
                Image(systemName: "externaldrive").foregroundStyle(.secondary)
                    .help("Anderes Laufwerk: Die App kopiert, prüft die Kopie und löscht erst dann das Original.")
                    .accessibilityLabel("Anderes Laufwerk")
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(destination.color)
        .lineLimit(1)
    }
}

private extension RenamePlan.Destination {
    var symbol: String {
        switch kind {
        case .movies, .knownSeason: "folder.fill"
        case .newSeason, .newSeries: "folder.fill.badge.plus"
        }
    }

    var tag: String? {
        switch kind {
        case .movies, .knownSeason: nil
        case .newSeason: "neue Staffel"
        case .newSeries: "neue Serie"
        }
    }

    var color: Color {
        switch kind {
        case .movies: .blue
        case .knownSeason: .green
        case .newSeason: .teal
        case .newSeries: .orange
        }
    }
}

/// Einstellung für einen Ablageordner.
struct DestinationSetting: View {
    let title: String
    let note: String
    let folder: String?
    let save: (String?) -> Void

    @State private var isChoosing = false
    @State private var isReachable = true

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                if folder != nil {
                    Button("Entfernen") { save(nil) }.accessibilityLabel("Ablageordner für \(title) entfernen")
                }
                Button("Wählen …") { isChoosing = true }.accessibilityLabel("Ablageordner für \(title) wählen")
            }
            if let folder {
                Label(folder, systemImage: isReachable ? "folder.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(isReachable ? Color.accentColor : .orange)
                    .lineLimit(1).truncationMode(.middle).help(folder)
                if !isReachable { Text("Der Ordner ist gerade nicht erreichbar.").font(.caption).foregroundStyle(.secondary) }
            }
            Text(note).font(.caption).foregroundStyle(.secondary)
        }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { save(url.standardizedFileURL.path) }
        }
        .task(id: folder) {
            guard let folder else { return }
            // Ein getrenntes NAS antwortet manchmal erst nach Sekunden.
            isReachable = await Task.detached { (try? LocalFileSystem().names(in: folder)) != nil }.value
        }
    }
}
