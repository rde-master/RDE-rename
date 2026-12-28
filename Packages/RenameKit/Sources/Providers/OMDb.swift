import Foundation

/// Ersatz für Filme und zuletzt für Serien. Kennt nur englische Titel.
public struct OMDb: MovieProvider, SeriesProvider, IMDbFinder {
    public let provider = ProviderID.omdb
    static let dailyLimit = 1000
    private static let base = "https://www.omdbapi.com/"
    private let key: String
    private let client: APIClient

    public init(key: String, transport: any HTTPTransport = URLSessionTransport(), cache: ResponseCache?) {
        self.init(key: key, transport: transport, cache: cache, backoff: .seconds(1), dailyLimit: Self.dailyLimit)
    }

    init(key: String, transport: any HTTPTransport, cache: ResponseCache?, backoff: Duration, dailyLimit: Int) {
        self.key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        client = APIClient(provider: .omdb, transport: transport, cache: cache,
                           limiter: RateLimiter(count: 10, per: .seconds(1)), backoff: backoff,
                           quota: DailyQuota(.omdb, limit: dailyLimit, store: cache)) { data in
            guard let answer = try? JSONDecoder().decode(Answer.self, from: data), answer.Response == "False",
                  let error = answer.Error?.lowercased() else { return nil }
            // OMDb meldet beides mit demselben Code 401.
            if error.contains("limit") { return .limitReached(.omdb) }
            if error.contains("api key") { return .invalidKey(.omdb) }
            return nil
        }
    }

    /// Wirft `ProviderError.invalidKey`, wenn OMDb den Schlüssel ablehnt.
    public func checkKey() async throws {
        _ = try await client.get(try request(["i": "tt0133093"]).request, cacheKey: nil)
    }

    public func searchMovies(_ query: String, year: Int?, page: Int) async throws -> SearchPage {
        try await search(query, type: "movie", year: year, page: page)
    }

    public func searchSeries(_ query: String, year: Int?, page: Int) async throws -> SearchPage {
        try await search(query, type: "series", year: year, page: page)
    }

    public func movie(id: String) async throws -> TitleDetails { try await title(id).details }
    public func series(id: String) async throws -> TitleDetails { try await title(id).details }

    public func episodes(of series: TitleDetails, season: Int) async throws -> [EpisodeInfo] {
        let answer: Season = try await load(["i": series.id, "Season": "\(season)"])
        return (answer.Episodes ?? []).compactMap { episode in
            Int(episode.Episode).map { EpisodeInfo(number: $0, rawTitle: episode.Title) }
        }
    }

    public func seasons(of series: TitleDetails) async throws -> [Int] {
        guard let count = try await title(series.id).totalSeasons.flatMap(Int.init), count > 0 else { return [] }
        return Array(1...count)
    }

    public func find(imdbID: String) async throws -> IMDbMatch {
        do {
            let title = try await title(imdbID)
            switch title.type {
            case "movie": return IMDbMatch(movieID: title.imdbID)
            case "series": return IMDbMatch(seriesID: title.imdbID)
            case "episode": return IMDbMatch(seriesID: title.seriesID.flatMap { $0 == "N/A" ? nil : $0 })
            default: return IMDbMatch()
            }
        } catch ProviderError.notFound {
            return IMDbMatch()
        }
    }

    private func search(_ query: String, type: String, year: Int?, page: Int) async throws -> SearchPage {
        var parameters = ["s": query, "type": type, "page": "\(page)"]
        if let year { parameters["y"] = "\(year)" }
        let answer: Search = try await load(parameters)
        let total = answer.totalResults.flatMap(Int.init) ?? 0
        return SearchPage(results: (answer.Search ?? []).map(\.details.summary), hasMore: page * 10 < total)
    }

    private func title(_ id: String) async throws -> Title {
        let answer: Answer = try await load(["i": id])
        guard answer.Response == "True" else { throw ProviderError.notFound }
        return try await load(["i": id])
    }

    private func load<T: Decodable>(_ parameters: [String: String]) async throws -> T {
        let (request, cacheKey) = try request(parameters)
        let data = try await client.get(request, cacheKey: cacheKey)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ProviderError.unavailable(.omdb)
        }
    }

    /// OMDb nimmt den Schlüssel nur in der Adresse an. Im Cache steht die Adresse ohne ihn.
    private func request(_ parameters: [String: String]) throws -> (request: URLRequest, cacheKey: String) {
        guard !key.isEmpty else { throw ProviderError.missingKey(.omdb) }
        guard let url = URL.api(Self.base, parameters.merging(["apikey": key]) { $1 }),
              let plain = URL.api(Self.base, parameters) else { throw ProviderError.notFound }
        return (URLRequest(url: url), plain.absoluteString)
    }
}

// Feldnamen wie in der OMDb-API.
private struct Answer: Decodable { let Response: String; let Error: String? }

private struct Search: Decodable {
    let Search: [Title]?
    let totalResults: String?
}

private struct Season: Decodable {
    struct Entry: Decodable { let Title: String?; let Episode: String }
    let Episodes: [Entry]?
}

private struct Title: Decodable {
    let Title, Year, imdbID: String
    let type, Runtime, Plot, Poster, totalSeasons, seriesID: String?

    enum CodingKeys: String, CodingKey {
        case Title, Year, imdbID, Runtime, Plot, Poster, totalSeasons, seriesID
        case type = "Type"
    }

    var details: TitleDetails {
        let known = { (text: String?) in text == "N/A" ? nil : text }
        return TitleDetails(provider: .omdb, id: imdbID, germanTitle: nil, originalTitle: Title,
                            year: Int(Year.prefix(4)), runtimeMinutes: known(Runtime).flatMap { Int($0.prefix { $0.isNumber }) },
                            imdbID: imdbID, overview: known(Plot) ?? "", posterPath: known(Poster))
    }
}
