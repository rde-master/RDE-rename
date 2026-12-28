import Foundation
import Providers

public enum TitleKind: Sendable, Hashable { case movie, series }

/// Eine Nummer oder ein Link, den der Nutzer statt eines Titels eingibt.
public enum TitleReference: Equatable, Sendable {
    case imdb(String)
    /// `kind` ist `nil`, wenn nur die Nummer bekannt ist.
    case tmdb(String, TitleKind?)
    case tvmaze(String)

    public init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = text.wholeMatch(of: /(?i)tt\d{5,10}/) {
            self = .imdb(match.0.lowercased())
        } else if let match = text.firstMatch(of: /(?i)(?:^|[\/.])imdb\.com\/(?:[a-z\-]+\/)?title\/(tt\d{5,10})/) {
            self = .imdb(match.1.lowercased())
        } else if let match = text.firstMatch(of: /(?i)(?:^|[\/.])themoviedb\.org\/(movie|tv)\/(\d+)/) {
            self = .tmdb(String(match.2), match.1.lowercased() == "tv" ? .series : .movie)
        } else if let match = text.firstMatch(of: /(?i)(?:^|[\/.])tvmaze\.com\/shows\/(\d+)/) {
            self = .tvmaze(String(match.1))
        } else if text.wholeMatch(of: /\d{1,9}/) != nil {
            self = .tmdb(text, nil)
        } else {
            return nil
        }
    }
}

/// Stufe 3: Suche von Hand.
public struct ManualSearch: Sendable {
    public struct Result: Equatable, Sendable, Identifiable {
        public var kind: TitleKind
        public var summary: TitleSummary
        /// Über eine Nummer oder einen Link gefunden.
        public var isReference = false
        public var id: String { "\(summary.provider.rawValue) \(kind) \(summary.id)" }
    }

    public struct Page: Equatable, Sendable {
        public var results: [Result]
        public var hasMore: Bool
    }

    private let movies: [any MovieProvider]
    private let series: [any SeriesProvider]

    public init(movies: [any MovieProvider], series: [any SeriesProvider]) {
        self.movies = movies
        self.series = series
    }

    public func providers(for kind: TitleKind) -> [ProviderID] {
        kind == .movie ? movies.map(\.provider) : series.map(\.provider)
    }

    public func search(_ text: String, kind: TitleKind, provider: ProviderID, year: Int?, page: Int = 1) async throws -> Page {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return Page(results: [], hasMore: false) }
        switch TitleReference(text) {
        case .imdb(let number):
            return Page(results: try await find(imdbID: number, preferred: kind), hasMore: false)
        case .tmdb(let id, let known?):
            return Page(results: [try await reference(id, known, .tmdb)], hasMore: false)
        case .tvmaze(let id):
            return Page(results: [try await reference(id, .series, .tvmaze)], hasMore: false)
        case .tmdb(let id, nil):
            // „1917“ kann ein Titel oder eine Nummer sein, deshalb erscheint beides.
            var found = try await titles(text, kind, provider, year, page)
            if page == 1, provider == .tmdb, let match = try? await reference(id, kind, .tmdb) {
                found.results.removeAll { $0.id == match.id }
                found.results.append(match)
            }
            return found
        case nil:
            return try await titles(text, kind, provider, year, page)
        }
    }

    public func details(_ result: Result) async throws -> TitleDetails {
        try await details(result.summary.id, result.kind, result.summary.provider)
    }

    public func seasons(of title: TitleDetails) async throws -> [Int] {
        try await seriesProvider(title.provider).seasons(of: title)
    }

    public func episodes(of title: TitleDetails, season: Int) async throws -> [EpisodeInfo] {
        try await seriesProvider(title.provider).episodes(of: title, season: season).sorted { $0.number < $1.number }
    }

    // MARK: Hilfen

    private func titles(_ text: String, _ kind: TitleKind, _ provider: ProviderID, _ year: Int?,
                        _ number: Int) async throws -> Page {
        let page = switch kind {
        case .movie: try await movieProvider(provider).searchMovies(text, year: year, page: number)
        case .series: try await seriesProvider(provider).searchSeries(text, year: year, page: number)
        }
        return Page(results: page.results.map { Result(kind: kind, summary: $0) }, hasMore: page.hasMore)
    }

    private func find(imdbID: String, preferred: TitleKind) async throws -> [Result] {
        var problem: ProviderError?
        var asked = Set<ProviderID>()
        let all: [any TitleProvider] = movies.map { $0 as any TitleProvider } + series.map { $0 as any TitleProvider }
        for case let finder as any IMDbFinder in all where asked.insert(finder.provider).inserted {
            do {
                let match = try await finder.find(imdbID: imdbID)
                var results: [Result] = []
                if let id = match.movieID { results.append(try await reference(id, .movie, finder.provider)) }
                if let id = match.seriesID { results.append(try await reference(id, .series, finder.provider)) }
                if !results.isEmpty { return results.sorted { $0.kind == preferred && $1.kind != preferred } }
            } catch let error as ProviderError {
                problem = problem ?? error
            }
        }
        if let problem { throw problem }
        return []
    }

    private func reference(_ id: String, _ kind: TitleKind, _ provider: ProviderID) async throws -> Result {
        Result(kind: kind, summary: try await details(id, kind, provider).summary, isReference: true)
    }

    private func details(_ id: String, _ kind: TitleKind, _ provider: ProviderID) async throws -> TitleDetails {
        switch kind {
        case .movie: try await movieProvider(provider).movie(id: id)
        case .series: try await seriesProvider(provider).series(id: id)
        }
    }

    private func movieProvider(_ id: ProviderID) throws -> any MovieProvider {
        guard let provider = movies.first(where: { $0.provider == id }) else { throw ProviderError.missingKey(id) }
        return provider
    }

    private func seriesProvider(_ id: ProviderID) throws -> any SeriesProvider {
        guard let provider = series.first(where: { $0.provider == id }) else { throw ProviderError.missingKey(id) }
        return provider
    }
}
