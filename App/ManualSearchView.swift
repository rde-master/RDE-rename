import Matching
import Parser
import Providers
import SwiftUI

/// Stufe 3 der Zuordnung: Titel von Hand suchen und einer Datei zuweisen.
struct ManualSearchView: View {
    let library: MediaLibrary
    let item: MediaItem
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var kind = TitleKind.movie
    @State private var provider = ProviderID.tmdb
    @State private var year = ""
    @State private var results: [ManualSearch.Result] = []
    @State private var hasMore = false
    @State private var page = 1
    @State private var selection: ManualSearch.Result.ID?
    @State private var searching: Task<Void, Never>?
    @State private var isBusy = false
    @State private var message: String?

    @State private var title: TitleDetails?
    @State private var seasons: [Int] = []
    @State private var season: Int?
    @State private var episodes: [EpisodeInfo] = []
    @State private var chosenEpisodes: Set<Int> = []
    @State private var appliesToSeries = false

    private var search: ManualSearch { library.services.manual }
    private var selected: ManualSearch.Result? { results.first { $0.id == selection } }
    private var isSeries: Bool { (selected?.kind ?? kind) == .series }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(item.name).font(.headline).lineLimit(2).help(item.url.path)
            controls
            if let message { Label(message, systemImage: "info.circle").foregroundStyle(.secondary) }
            HStack(spacing: 10) {
                resultList
                if isSeries { episodeColumn.frame(width: 260) }
            }
            footer
        }
        .padding(16)
        .frame(width: 820, height: 580)
        .background { FlowingBackground(strength: 0.08) }
        .onAppear(perform: prefill)
        .onChange(of: kind) {
            if !search.providers(for: kind).contains(provider) { provider = search.providers(for: kind).first ?? .tmdb }
            start()
        }
        .onChange(of: provider) { start() }
        .task(id: selection) { await loadTitle() }
        .task(id: season) { await loadEpisodes() }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            HStack {
                TextField("Titel, TMDB- oder IMDb-Nummer oder Link", text: $text)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(start)
                    .accessibilityIdentifier("manualQuery")
                TextField("Jahr", text: $year).textFieldStyle(.roundedBorder).frame(width: 64).onSubmit(start)
                Button("Suchen", action: start)
                if isBusy { ProgressView().controlSize(.small) }
            }
            HStack {
                Picker("Art", selection: $kind) {
                    Text("Film").tag(TitleKind.movie)
                    Text("Serie").tag(TitleKind.series)
                }
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
                Picker("Anbieter", selection: $provider) {
                    ForEach(search.providers(for: kind), id: \.self) { Text($0.rawValue).tag($0) }
                }
                .fixedSize()
            }
        }
    }

    private var resultList: some View {
        List(selection: $selection) {
            ForEach(results) { ResultRow(result: $0).tag($0.id) }
            if hasMore {
                Button("Weitere laden") {
                    page += 1
                    load()
                }
                .buttonStyle(.link)
            }
        }
        .scrollContentBackground(.hidden)
        .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: Theme.cardRadius))
        .overlay {
            if results.isEmpty && !isBusy && message == nil {
                Text("Gib oben einen Titel, eine Nummer oder einen Link ein.").foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("manualResults")
    }

    private var episodeColumn: some View {
        VStack(alignment: .leading) {
            Picker("Staffel", selection: $season) {
                Text("–").tag(Int?.none)
                ForEach(seasons, id: \.self) { Text($0 == 0 ? "Bonusfolgen" : "Staffel \($0)").tag(Int?.some($0)) }
            }
            .disabled(seasons.isEmpty)
            List(episodes, id: \.number) { episode in
                Toggle("\(episode.number). \(episode.title)", isOn: Binding(
                    get: { chosenEpisodes.contains(episode.number) },
                    set: { if $0 { chosenEpisodes.insert(episode.number) } else { chosenEpisodes.remove(episode.number) } }
                ))
            }
            .scrollContentBackground(.hidden)
            .background(.quaternary.opacity(0.35), in: .rect(cornerRadius: Theme.cardRadius))
            if !isRange {
                Text("Eine Doppelfolge muss aus aufeinanderfolgenden Nummern bestehen.").font(.caption).foregroundStyle(.red)
            }
        }
    }

    private var footer: some View {
        HStack {
            if isSeries, let name = item.episodeName {
                let count = library.sameSeries(as: item).count
                Toggle(count == 1 ? "Für „\(name.series)“ merken" : "Für alle \(count) Dateien von „\(name.series)“ übernehmen und merken",
                       isOn: $appliesToSeries)
            }
            Spacer()
            Button("Abbrechen", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.glass)
            Button("Übernehmen") { Task { await apply() } }
                .buttonStyle(.glassProminent)
                .disabled(!canApply)
                .accessibilityIdentifier("manualApply")
        }
    }

    /// Der Zielname nennt nur die erste und letzte Folge.
    private var isRange: Bool {
        guard let first = chosenEpisodes.min(), let last = chosenEpisodes.max() else { return true }
        return last - first + 1 == chosenEpisodes.count
    }

    private var canApply: Bool {
        guard title != nil, !isBusy, library.progress == nil else { return false }
        return !isSeries || (season != nil && !chosenEpisodes.isEmpty && isRange)
    }

    // MARK: Laden

    private func prefill() {
        switch item.parsed {
        case .movie(let name):
            text = name.title
            year = name.year.map(String.init) ?? ""
        case .episode(let name):
            text = name.series
            year = name.year.map(String.init) ?? ""
            chosenEpisodes = Set(name.episodes)
            // Löst über `onChange` die erste Suche aus.
            kind = .series
            return
        case .unknown:
            text = (item.name as NSString).deletingPathExtension
        }
        start()
    }

    private func start() {
        page = 1
        results = []
        hasMore = false
        selection = nil
        load()
    }

    private func load() {
        searching?.cancel()
        isBusy = false
        let (text, kind, provider, page, search) = (text, kind, provider, page, search)
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        isBusy = true
        message = nil
        searching = Task {
            do {
                let found = try await search.search(text, kind: kind, provider: provider, year: Int(year), page: page)
                guard !Task.isCancelled else { return }
                results += found.results.filter { new in !results.contains { $0.id == new.id } }
                hasMore = found.hasMore
                if results.isEmpty { message = "Nichts gefunden. Versuche es ohne Jahr oder bei einem anderen Anbieter." }
            } catch {
                guard !Task.isCancelled else { return }
                message = Self.text(error)
            }
            isBusy = false
        }
    }

    private func loadTitle() async {
        title = nil
        seasons = []
        season = nil
        episodes = []
        guard let selected else { return }
        do {
            let details = try await search.details(selected)
            let known = selected.kind == .series ? try await search.seasons(of: details) : []
            guard !Task.isCancelled else { return }
            title = details
            seasons = known
            if let wanted = item.episodeName?.season, known.contains(wanted) { season = wanted }
        } catch {
            if !Task.isCancelled { message = Self.text(error) }
        }
    }

    private func loadEpisodes() async {
        episodes = []
        guard let title, let season else { return }
        do {
            let known = try await search.episodes(of: title, season: season)
            guard !Task.isCancelled else { return }
            episodes = known
            chosenEpisodes.formIntersection(known.map(\.number))
            if chosenEpisodes.isEmpty, let name = item.episodeName, name.season == season {
                chosenEpisodes = Set(name.episodes).intersection(known.map(\.number))
            }
        } catch {
            if !Task.isCancelled { message = Self.text(error) }
        }
    }

    private func apply() async {
        guard let title, let selected else { return }
        let target: ParsedName
        if selected.kind == .series {
            guard let season else { return }
            // Der Name aus der Datei bleibt, damit weitere Dateien der Serie erkennbar bleiben.
            target = .episode(EpisodeName(series: item.episodeName?.series ?? title.displayTitle, year: item.episodeName?.year,
                                          season: season, episodes: chosenEpisodes.sorted()))
        } else {
            target = .movie(MovieName(title: title.displayTitle, year: title.year))
        }
        isBusy = true
        let problem = await library.assign(title, as: target, toWholeSeries: appliesToSeries && selected.kind == .series, for: item.id)
        isBusy = false
        if let problem { message = problem } else { dismiss() }
    }

    private static func text(_ error: any Error) -> String {
        (error as? ProviderError)?.germanMessage ?? "Die Suche ist fehlgeschlagen."
    }
}

private struct ResultRow: View {
    let result: ManualSearch.Result

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            PosterView(url: result.summary.posterURL, title: result.summary.title, isMovie: result.kind == .movie, width: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.summary.year.map { "\(result.summary.title) (\($0))" } ?? result.summary.title).font(.headline)
                if result.summary.originalTitle != result.summary.title, !result.summary.originalTitle.isEmpty {
                    Text(result.summary.originalTitle).foregroundStyle(.secondary)
                }
                if result.isReference {
                    Text("\(result.kind == .movie ? "Film" : "Serie") bei \(result.summary.provider.rawValue), Nummer \(result.summary.id)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Text(result.summary.overview).font(.caption).foregroundStyle(.secondary).lineLimit(3)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
