import Foundation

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

    /// TMDB liefert nur einen Teil der Adresse, die anderen Anbieter die ganze.
    public var posterURL: URL? {
        guard let posterPath, !posterPath.isEmpty else { return nil }
        if posterPath.hasPrefix("/") { return URL(string: "https://image.tmdb.org/t/p/w154" + posterPath) }
        return URL(string: posterPath.replacing("http://", with: "https://"))
    }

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
    public let overview: String
    public let posterPath: String?

    public init(provider: ProviderID, id: String, germanTitle: String?, originalTitle: String,
                originalLanguage: String = "", alternativeTitles: [String] = [], year: Int?,
                runtimeMinutes: Int? = nil, imdbID: String? = nil, overview: String = "", posterPath: String? = nil) {
        self.provider = provider
        self.id = id
        self.germanTitle = germanTitle
        self.originalTitle = originalTitle
        self.originalLanguage = originalLanguage
        self.alternativeTitles = alternativeTitles
        self.year = year
        self.runtimeMinutes = runtimeMinutes
        self.imdbID = imdbID
        self.overview = overview
        self.posterPath = posterPath
    }

    /// Für die Ergebnisliste, wenn der Titel über eine Nummer gefunden wurde.
    public var summary: TitleSummary {
        TitleSummary(provider: provider, id: id, title: displayTitle, originalTitle: originalTitle, year: year,
                     overview: overview, posterPath: posterPath)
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

    /// Für Anbieter, deren Platzhalter wie `Episode #1.3` oder `TBA` nicht in Dateinamen gehören.
    init(number: Int, rawTitle: String?) {
        let title = (rawTitle ?? "").trimmingCharacters(in: .whitespaces)
        let isPlaceholder = Self.isPlaceholder(title)
        self.init(number: number, title: isPlaceholder ? "Folge \(number)" : title, isPlaceholder: isPlaceholder)
    }

    static func isPlaceholder(_ title: String) -> Bool {
        title.isEmpty || title.wholeMatch(of: /(?i)TB[AD]|N\/A|(?:Folge|Episode|Épisode|Episodio|Episódio|Aflevering|Avsnitt|Afsnit|Odcinek|第)\s*#?\d+(?:\.\d+)?\s*(?:話|集)?/) != nil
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

public protocol TitleProvider: Sendable {
    var provider: ProviderID { get }
}

public protocol MovieProvider: TitleProvider {
    func searchMovies(_ query: String, year: Int?, page: Int) async throws -> SearchPage
    func movie(id: String) async throws -> TitleDetails
}

public protocol SeriesProvider: TitleProvider {
    func searchSeries(_ query: String, year: Int?, page: Int) async throws -> SearchPage
    func series(id: String) async throws -> TitleDetails
    /// Leer, wenn es die Staffel nicht gibt.
    func episodes(of series: TitleDetails, season: Int) async throws -> [EpisodeInfo]
    /// Aufsteigend; 0 steht für Bonusfolgen.
    func seasons(of series: TitleDetails) async throws -> [Int]
}

/// Nummern beim jeweiligen Anbieter zu einer IMDb-Nummer.
public struct IMDbMatch: Equatable, Sendable {
    public var movieID: String?
    public var seriesID: String?

    public init(movieID: String? = nil, seriesID: String? = nil) {
        self.movieID = movieID
        self.seriesID = seriesID
    }
}

public protocol IMDbFinder: TitleProvider {
    func find(imdbID: String) async throws -> IMDbMatch
}

public enum ProviderError: Error, Equatable, Sendable {
    case missingKey(ProviderID)
    case invalidKey(ProviderID)
    case offline
    case limitReached(ProviderID)
    case unavailable(ProviderID)
    case notFound
}
