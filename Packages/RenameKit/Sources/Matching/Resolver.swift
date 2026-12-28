import Foundation
import MediaProbe
import Naming
import Parser
import Providers

/// Führt Namen, Mediendaten und Anbieter zu einem Vorschlag zusammen.
public struct Resolver: Sendable {
    public struct File: Equatable, Sendable {
        public var name: String
        public var parsed: ParsedName
        /// `nil`, wenn die Datei nicht lesbar war. Bei Serien ohne Bedeutung.
        public var media: MediaDetails?

        public init(name: String, parsed: ParsedName, media: MediaDetails?) {
            self.name = name
            self.parsed = parsed
            self.media = media
        }
    }

    private let movies: [any MovieProvider]
    private let series: [any SeriesProvider]
    private let memory: SeriesMemory?

    /// - Parameters: Anbieter in der Reihenfolge, in der sie gefragt werden; der erste ist die Hauptquelle.
    public init(movies: [any MovieProvider], series: [any SeriesProvider], memory: SeriesMemory? = nil) {
        self.movies = movies
        self.series = series
        self.memory = memory
    }

    public init(movies: any MovieProvider, series: any SeriesProvider) {
        self.init(movies: [movies], series: [series])
    }

    public func proposal(for file: File) async throws -> Proposal {
        switch file.parsed {
        case .unknown:
            return Proposal(status: .none, notes: [.nameNotUnderstood])
        case .movie(let name):
            var readings = [TitleMatcher.Reading(title: name.title, year: name.year)]
            if name.yearMayBelongToTitle, let year = name.year {
                readings.append(.init(title: "\(name.title) \(year)", year: nil))
            }
            let minutes = file.media?.durationSeconds.map { $0 / 60 }
            return try await firstCertain(file, title: name.title, sources: movies.map { provider in
                { [readings] in
                    try await TitleMatcher(
                        search: { try await provider.searchMovies($0, year: $1, page: $2) },
                        details: { try await provider.movie(id: $0) }
                    ).match(readings, minutes: minutes)
                }
            })
        case .episode(let name):
            if let remembered = try await remembered(file, name) { return remembered }
            return try await firstCertain(file, title: name.series, sources: series.map { provider in
                {
                    try await TitleMatcher(
                        search: { query, _, page in try await provider.searchSeries(query, year: nil, page: page) },
                        details: { try await provider.series(id: $0) }
                    ).match([.init(title: name.series, year: name.year)], minutes: nil)
                }
            })
        }
    }

    /// Fragt die Anbieter der Reihe nach, bis einer sicher ist. Sonst gilt der beste unsichere Vorschlag.
    private func firstCertain(_ file: File, title: String,
                              sources: [@Sendable () async throws -> TitleMatch?]) async throws -> Proposal {
        var best: Proposal?
        var mainProblem: ProviderError?
        for (index, source) in sources.enumerated() {
            var result = Proposal(status: .none, notes: [.noMatch])
            var match: TitleMatch?
            do {
                match = try await source()
                if let match, let candidate = match.candidates.first {
                    let isSame = [candidate.displayTitle, candidate.originalTitle].contains { TitleComparison.isEqual(title, $0) }
                    let doubt: Proposal.Note? = match.isCertain ? nil : isSame ? .severalMatches : .similarTitle
                    result = try await build(file, chosen: candidate, choices: match.candidates, doubt: doubt)
                    if index > 0 {
                        if let mainProblem {
                            result = Self.withoutMainSource(result, mainProblem)
                        } else {
                            result = await inGerman(result, file, doubt: doubt)
                        }
                    }
                }
            } catch let error as ProviderError {
                if index == 0 { mainProblem = error }
                continue
            }
            try Task.checkCancellation()
            if match?.isCertain == true, result.status != .none { return result }
            if best == nil || (best?.status == Proposal.Status.none && result.status != .none) { best = result }
            if match?.isAmbiguous == true { break }
        }
        // Hat die Hauptquelle versagt, ist „nichts gefunden“ keine verlässliche Auskunft.
        if let mainProblem, best?.chosen == nil { throw mainProblem }
        return best ?? Proposal(status: .none, notes: [.noMatch])
    }

    private static func withoutMainSource(_ proposal: Proposal, _ problem: ProviderError) -> Proposal {
        var proposal = proposal
        proposal.problem = problem
        if proposal.status == .certain || proposal.status == .uncertain {
            proposal.status = .uncertain
            proposal.notes.append(.withoutTMDB)
        }
        return proposal
    }

    /// Sucht den Treffer eines Ersatzanbieters über die IMDb-Nummer bei der Hauptquelle, um den deutschen Titel zu bekommen.
    private func inGerman(_ proposal: Proposal, _ file: File, doubt: Proposal.Note?) async -> Proposal {
        guard let chosen = proposal.chosen, let number = chosen.imdbID else { return proposal }
        let better: Proposal?
        do {
            var details: TitleDetails?
            if case .movie = file.parsed, let main = movies.first, let finder = main as? any IMDbFinder,
               let id = try await finder.find(imdbID: number).movieID {
                details = try await main.movie(id: id)
            } else if case .episode = file.parsed, let main = series.first, let finder = main as? any IMDbFinder,
                      let id = try await finder.find(imdbID: number).seriesID {
                details = try await main.series(id: id)
            }
            guard let details else { return proposal }
            better = try await build(file, chosen: details, choices: [details] + proposal.choices.filter { $0 != chosen }, doubt: doubt)
        } catch {
            return proposal
        }
        // Kennt die Hauptquelle die Folge nicht, bleibt der Ersatz.
        guard let better, better.status != .none else { return proposal }
        return better
    }

    private func remembered(_ file: File, _ name: EpisodeName) async throws -> Proposal? {
        guard let entry = await memory?.entry(for: name),
              let provider = series.first(where: { $0.provider == entry.provider }) else { return nil }
        do {
            let details = try await provider.series(id: entry.titleID)
            return try await build(file, chosen: details, choices: [details], doubt: nil)
        } catch ProviderError.notFound, ProviderError.missingKey {
            return nil
        }
    }

    /// Vorschlag für einen Titel, den der Nutzer selbst gewählt hat.
    public func proposal(for file: File, choosing title: TitleDetails, from choices: [TitleDetails]) async throws -> Proposal {
        try await build(file, chosen: title, choices: choices, doubt: nil)
    }

    private func build(_ file: File, chosen: TitleDetails, choices: [TitleDetails], doubt: Proposal.Note?) async throws -> Proposal {
        let fileExtension = (file.name as NSString).pathExtension
        var notes = doubt.map { [$0] } ?? []
        let name: String
        switch file.parsed {
        case .unknown:
            return Proposal(status: .none, notes: [.nameNotUnderstood])
        case .movie:
            guard let year = chosen.year else {
                return Proposal(status: .none, notes: [.missingYear], chosen: chosen, choices: choices)
            }
            let (resolution, channels) = (file.media?.resolution, file.media?.channels)
            if resolution == nil || channels == nil { notes.append(.unreadableMedia) }
            name = TargetName.movie(title: chosen.displayTitle, year: year, resolution: resolution, channels: channels,
                                    fileExtension: fileExtension)
        case .episode(let episode):
            guard let provider = series.first(where: { $0.provider == chosen.provider }) else {
                throw ProviderError.missingKey(chosen.provider)
            }
            let known = Dictionary(try await provider.episodes(of: chosen, season: episode.season).map { ($0.number, $0) },
                                   uniquingKeysWith: { first, _ in first })
            let episodes = episode.episodes.compactMap { known[$0] }
            guard episodes.count == episode.episodes.count, !episodes.isEmpty else {
                return Proposal(status: .none, notes: [.episodeNotFound], chosen: chosen, choices: choices)
            }
            if episodes.contains(where: \.isPlaceholder) { notes.append(.placeholderTitle) }
            name = TargetName.episode(series: chosen.displayTitle, season: episode.season, episodes: episode.episodes,
                                      titles: episodes.map(\.title), fileExtension: fileExtension)
        }
        // Swift vergleicht kanonisch: „ä“ aus einem oder zwei Zeichen gilt als gleich.
        if name == file.name {
            return Proposal(status: .alreadyCorrect, newName: name, chosen: chosen, choices: choices)
        }
        return Proposal(status: notes.isEmpty ? .certain : .uncertain, newName: name, notes: notes,
                        chosen: chosen, choices: choices)
    }
}
