public enum ProviderID: String, Codable, Sendable, CaseIterable {
    case tmdb = "TMDB"
    case tvmaze = "TVmaze"
    case omdb = "OMDb"
}

/// Ein Film oder eine Serie aus einer Trefferliste.
public struct TitleSummary: Equatable, Hashable, Sendable, Identifiable {
    public let provider: ProviderID
    public let id: String
    /// Titel in der abgefragten Sprache, wie der Anbieter ihn liefert.
    public let title: String
    public let originalTitle: String
    public let year: Int?
    public let overview: String
    public let posterPath: String?
    public let popularity: Double

    public init(provider: ProviderID, id: String, title: String, originalTitle: String, year: Int?,
                overview: String = "", posterPath: String? = nil, popularity: Double = 0) {
        self.provider = provider
        self.id = id
        self.title = title
        self.originalTitle = originalTitle
        self.year = year
        self.overview = overview
        self.posterPath = posterPath
        self.popularity = popularity
    }
}

/// Alle Angaben, die für Zuordnung und Zielnamen nötig sind.
public struct TitleDetails: Equatable, Hashable, Sendable, Identifiable {
    public let provider: ProviderID
    public let id: String
    /// `nil`, wenn es keinen deutschen Titel gibt.
    public let germanTitle: String?
    public let originalTitle: String
    public let originalLanguage: String
    public let alternativeTitles: [String]
    public let year: Int?
    public let runtimeMinutes: Int?
    public let imdbID: String?

    public init(provider: ProviderID, id: String, germanTitle: String?, originalTitle: String,
                originalLanguage: String = "", alternativeTitles: [String] = [], year: Int?,
                runtimeMinutes: Int? = nil, imdbID: String? = nil) {
        self.provider = provider
        self.id = id
        self.germanTitle = germanTitle
        self.originalTitle = originalTitle
        self.originalLanguage = originalLanguage
        self.alternativeTitles = alternativeTitles
        self.year = year
        self.runtimeMinutes = runtimeMinutes
        self.imdbID = imdbID
    }

    /// Deutsch, sonst Originaltitel.
    public var displayTitle: String { germanTitle ?? originalTitle }
}

public struct EpisodeInfo: Equatable, Sendable {
    public let number: Int
    public let title: String
    /// Der Anbieter kennt nur „Folge 3“ oder gar keinen Namen.
    public let isPlaceholder: Bool

    public init(number: Int, title: String, isPlaceholder: Bool = false) {
        self.number = number
        self.title = title
        self.isPlaceholder = isPlaceholder
    }
}

public struct SearchPage: Equatable, Sendable {
    public let results: [TitleSummary]
    public let hasMore: Bool

    public init(results: [TitleSummary], hasMore: Bool) {
        self.results = results
        self.hasMore = hasMore
    }
}

public protocol MovieProvider: Sendable {
    func searchMovies(_ query: String, year: Int?, page: Int) async throws -> SearchPage
    func movie(id: String) async throws -> TitleDetails
}

public protocol SeriesProvider: Sendable {
    func searchSeries(_ query: String, page: Int) async throws -> SearchPage
    func series(id: String) async throws -> TitleDetails
    /// Leer, wenn es die Staffel nicht gibt.
    func episodes(of series: TitleDetails, season: Int) async throws -> [EpisodeInfo]
}

public enum ProviderError: Error, Equatable, Sendable {
    case missingKey(ProviderID)
    case invalidKey(ProviderID)
    case offline
    case limitReached(ProviderID)
    case unavailable(ProviderID)
    case notFound
}
