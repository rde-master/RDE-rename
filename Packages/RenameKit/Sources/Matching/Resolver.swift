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

    private let movies: any MovieProvider
    private let series: any SeriesProvider

    public init(movies: any MovieProvider, series: any SeriesProvider) {
        self.movies = movies
        self.series = series
    }

    public func proposal(for file: File) async throws -> Proposal {
        let match: TitleMatch?
        switch file.parsed {
        case .unknown:
            return Proposal(status: .none, notes: [.nameNotUnderstood])
        case .movie(let name):
            var readings = [TitleMatcher.Reading(title: name.title, year: name.year)]
            if name.yearMayBelongToTitle, let year = name.year {
                readings.append(.init(title: "\(name.title) \(year)", year: nil))
            }
            match = try await TitleMatcher(
                search: { try await movies.searchMovies($0, year: $1, page: $2) },
                details: { try await movies.movie(id: $0) }
            ).match(readings, minutes: file.media?.durationSeconds.map { $0 / 60 })
        case .episode(let name):
            match = try await TitleMatcher(
                search: { query, _, page in try await series.searchSeries(query, page: page) },
                details: { try await series.series(id: $0) }
            ).match([.init(title: name.series, year: name.year)], minutes: nil)
        }
        guard let match, let best = match.candidates.first else {
            return Proposal(status: .none, notes: [.noMatch])
        }
        var note: Proposal.Note?
        if !match.isCertain {
            let title = switch file.parsed {
            case .movie(let name): name.title
            case .episode(let name): name.series
            case .unknown: ""
            }
            let isSame = TitleComparison.isEqual(title, best.displayTitle) || TitleComparison.isEqual(title, best.originalTitle)
            note = isSame ? .severalMatches : .similarTitle
        }
        return try await build(file, chosen: best, choices: match.candidates, doubt: note)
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
            let known = Dictionary(try await series.episodes(of: chosen, season: episode.season).map { ($0.number, $0) },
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
