import Foundation

/// Ersatz für Serien, ohne Schlüssel. Folgentitel meist englisch oder in Originalsprache.
public struct TVmaze: SeriesProvider, IMDbFinder {
    public let provider = ProviderID.tvmaze
    private static let base = "https://api.tvmaze.com"
    private let client: APIClient

    public init(transport: any HTTPTransport = URLSessionTransport(), cache: ResponseCache?) {
        self.init(transport: transport, cache: cache, backoff: .seconds(1))
    }

    init(transport: any HTTPTransport, cache: ResponseCache?, backoff: Duration) {
        client = APIClient(provider: .tvmaze, transport: transport, cache: cache,
                           limiter: RateLimiter(count: 20, per: .seconds(10)), backoff: backoff)
    }

    public func searchSeries(_ query: String, year: Int?, page: Int) async throws -> SearchPage {
        // TVmaze liefert immer nur eine Seite und kennt keine Suche nach Jahr.
        guard page == 1 else { return SearchPage(results: [], hasMore: false) }
        let results: [SearchResult] = try await load("/search/shows", ["q": query])
        return SearchPage(results: results.map { $0.show.details.summary(popularity: $0.show.weight ?? 0) }
            .filter { year == nil || $0.year == year }, hasMore: false)
    }

    public func series(id: String) async throws -> TitleDetails {
        let show: Show = try await load("/shows/\(id)", ["embed": "akas"])
        return show.details
    }

    public func episodes(of series: TitleDetails, season: Int) async throws -> [EpisodeInfo] {
        try await allEpisodes(series).filter { $0.season == season }.compactMap { episode in
            // Bonusfolgen haben bei TVmaze keine Nummer; geraten wird nicht.
            episode.number.map { EpisodeInfo(number: $0, rawTitle: episode.name) }
        }
    }

    public func seasons(of series: TitleDetails) async throws -> [Int] {
        Set(try await allEpisodes(series).filter { $0.number != nil }.map(\.season)).sorted()
    }

    public func find(imdbID: String) async throws -> IMDbMatch {
        do {
            let show: Show = try await load("/lookup/shows", ["imdb": imdbID])
            return IMDbMatch(seriesID: "\(show.id)")
        } catch ProviderError.notFound {
            return IMDbMatch()
        }
    }

    private func allEpisodes(_ series: TitleDetails) async throws -> [Episode] {
        try await load("/shows/\(series.id)/episodes", [:])
    }

    private func load<T: Decodable>(_ path: String, _ parameters: [String: String]) async throws -> T {
        guard let url = URL.api(Self.base + path, parameters) else { throw ProviderError.notFound }
        let data = try await client.get(URLRequest(url: url), cacheKey: url.absoluteString)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ProviderError.unavailable(.tvmaze)
        }
    }
}

private struct SearchResult: Decodable { let show: Show }

private struct Episode: Decodable {
    let season: Int
    let number: Int?
    let name: String?
}

private struct Show: Decodable {
    struct Externals: Decodable { let imdb: String? }
    struct Picture: Decodable { let medium: String? }
    struct Aka: Decodable {
        struct Country: Decodable { let code: String? }
        let name: String
        let country: Country?
    }
    struct Embedded: Decodable { let akas: [Aka]? }

    let id: Int
    let name: String
    let language, premiered, summary: String?
    let averageRuntime: Int?
    let weight: Double?
    let externals: Externals?
    let image: Picture?
    let _embedded: Embedded?

    var details: TitleDetails {
        let akas = _embedded?.akas ?? []
        let german = language == "German" ? name : akas.first { $0.country?.code == "DE" }?.name
        return TitleDetails(provider: .tvmaze, id: "\(id)", germanTitle: german, originalTitle: name,
                            originalLanguage: language == "German" ? "de" : "", alternativeTitles: akas.map(\.name),
                            year: premiered.flatMap { Int($0.prefix(4)) }, runtimeMinutes: averageRuntime,
                            imdbID: externals?.imdb,
                            overview: (summary ?? "").replacing(/<[^>]+>/, with: "").replacing("&amp;", with: "&"),
                            posterPath: image?.medium)
    }
}

extension TitleDetails {
    func summary(popularity: Double) -> TitleSummary {
        TitleSummary(provider: provider, id: id, title: displayTitle, originalTitle: originalTitle, year: year,
                     overview: overview, posterPath: posterPath, popularity: popularity)
    }
}

extension URL {
    static func api(_ address: String, _ parameters: [String: String]) -> URL? {
        var components = URLComponents(string: address)
        if !parameters.isEmpty {
            components?.queryItems = parameters.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
            // URLComponents lässt „+“ stehen; Server lesen es als Leerzeichen.
            let query = components?.percentEncodedQuery?.replacing("+", with: "%2B")
            components?.percentEncodedQuery = query
        }
        return components?.url
    }
}
