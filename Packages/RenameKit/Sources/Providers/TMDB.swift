import Foundation

public struct TMDB: MovieProvider, SeriesProvider, IMDbFinder {
    public let provider = ProviderID.tmdb
    private static let base = "https://api.themoviedb.org/3"
    private let token: String
    private let client: APIClient

    /// - Parameter token: API-Lesezugriffstoken aus dem TMDB-Konto.
    public init(token: String, transport: any HTTPTransport = URLSessionTransport(), cache: ResponseCache?) {
        self.init(token: token, transport: transport, cache: cache, backoff: .seconds(1))
    }

    init(token: String, transport: any HTTPTransport, cache: ResponseCache?, backoff: Duration) {
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        client = APIClient(provider: .tmdb, transport: transport, cache: cache,
                           limiter: RateLimiter(count: 20, per: .seconds(1)), backoff: backoff)
    }

    /// Wirft `ProviderError.invalidKey`, wenn TMDB das Token ablehnt.
    public func checkToken() async throws {
        _ = try await client.get(try request("/authentication", [:]), cacheKey: nil)
    }

    // MARK: Filme

    public func searchMovies(_ query: String, year: Int?, page: Int) async throws -> SearchPage {
        var parameters = ["query": query, "language": "de-DE", "page": "\(page)", "include_adult": "false"]
        if let year { parameters["primary_release_year"] = "\(year)" }
        let response: SearchResponse<MovieResult> = try await load("/search/movie", parameters)
        return SearchPage(results: response.results.map { result in
            TitleSummary(provider: .tmdb, id: "\(result.id)", title: result.title ?? "",
                         originalTitle: result.original_title ?? "", year: Self.year(result.release_date),
                         overview: result.overview ?? "", posterPath: result.poster_path,
                         popularity: result.popularity ?? 0)
        }, hasMore: response.page < response.total_pages)
    }

    public func movie(id: String) async throws -> TitleDetails {
        let result: MovieDetails = try await load("/movie/\(id)", [
            "language": "de-DE", "append_to_response": "translations,alternative_titles",
        ])
        return TitleDetails(
            provider: .tmdb, id: id, germanTitle: Self.german(result.translations) { $0.title },
            originalTitle: result.original_title, originalLanguage: result.original_language ?? "",
            alternativeTitles: Self.titles(result.translations, result.alternative_titles?.titles),
            year: Self.year(result.release_date), runtimeMinutes: result.runtime.flatMap { $0 > 0 ? $0 : nil },
            imdbID: result.imdb_id, overview: result.overview ?? "", posterPath: result.poster_path)
    }

    // MARK: Serien

    public func searchSeries(_ query: String, year: Int?, page: Int) async throws -> SearchPage {
        var parameters = ["query": query, "language": "de-DE", "page": "\(page)", "include_adult": "false"]
        if let year { parameters["first_air_date_year"] = "\(year)" }
        let response: SearchResponse<SeriesResult> = try await load("/search/tv", parameters)
        return SearchPage(results: response.results.map { result in
            TitleSummary(provider: .tmdb, id: "\(result.id)", title: result.name ?? "",
                         originalTitle: result.original_name ?? "", year: Self.year(result.first_air_date),
                         overview: result.overview ?? "", posterPath: result.poster_path,
                         popularity: result.popularity ?? 0)
        }, hasMore: response.page < response.total_pages)
    }

    private func seriesDetails(_ id: String) async throws -> SeriesDetails {
        try await load("/tv/\(id)", ["language": "de-DE", "append_to_response": "translations,alternative_titles"])
    }

    public func seasons(of series: TitleDetails) async throws -> [Int] {
        (try await seriesDetails(series.id).seasons ?? []).filter { $0.episode_count > 0 }.map(\.season_number).sorted()
    }

    public func series(id: String) async throws -> TitleDetails {
        let result = try await seriesDetails(id)
        return TitleDetails(
            provider: .tmdb, id: id, germanTitle: Self.german(result.translations) { $0.name },
            originalTitle: result.original_name, originalLanguage: result.original_language ?? "",
            alternativeTitles: Self.titles(result.translations, result.alternative_titles?.results),
            year: Self.year(result.first_air_date), overview: result.overview ?? "", posterPath: result.poster_path)
    }

    public func find(imdbID: String) async throws -> IMDbMatch {
        let result: FindResult = try await load("/find/\(imdbID)", ["external_source": "imdb_id", "language": "de-DE"])
        // Auch die IMDb-Nummer einer einzelnen Folge führt zu ihrer Serie.
        let series = result.tv_results.first?.id ?? result.tv_episode_results?.first?.show_id
        return IMDbMatch(movieID: result.movie_results.first.map { "\($0.id)" }, seriesID: series.map { "\($0)" })
    }

    public func episodes(of series: TitleDetails, season: Int) async throws -> [EpisodeInfo] {
        let german = try await seasonTitles(series.id, season, language: "de-DE")
        guard german.contains(where: { Self.isPlaceholder($0.title) }), !series.originalLanguage.isEmpty,
              series.originalLanguage != "de"
        else { return german.map(Self.episode) }
        let original = Dictionary(
            try await seasonTitles(series.id, season, language: series.originalLanguage).map { ($0.number, $0.title) },
            uniquingKeysWith: { first, _ in first })
        return german.map { entry in
            if Self.isPlaceholder(entry.title), let title = original[entry.number], !Self.isPlaceholder(title) {
                return EpisodeInfo(number: entry.number, title: title)
            }
            return Self.episode(entry)
        }
    }

    private static func episode(_ entry: (number: Int, title: String)) -> EpisodeInfo {
        let title = entry.title.isEmpty ? "Folge \(entry.number)" : entry.title
        return EpisodeInfo(number: entry.number, title: title, isPlaceholder: isPlaceholder(entry.title))
    }

    private func seasonTitles(_ id: String, _ season: Int, language: String) async throws -> [(number: Int, title: String)] {
        do {
            let result: Season = try await load("/tv/\(id)/season/\(season)", ["language": language])
            return result.episodes.map { ($0.episode_number, ($0.name ?? "").trimmingCharacters(in: .whitespaces)) }
        } catch ProviderError.notFound {
            return []
        }
    }

    // MARK: Hilfen

    private static func isPlaceholder(_ title: String) -> Bool { EpisodeInfo.isPlaceholder(title) }

    private static func year(_ date: String?) -> Int? {
        date.flatMap { Int($0.prefix(4)) }
    }

    /// Ein leerer Eintrag heißt bei TMDB: gleicher Titel wie das Original.
    private static func german(_ translations: Translations?, _ title: (Translations.Fields) -> String?) -> String? {
        let german = (translations?.translations ?? []).filter { $0.iso_639_1 == "de" }
        let preferred = german.filter { $0.iso_3166_1 == "DE" } + german.filter { $0.iso_3166_1 != "DE" }
        return preferred.compactMap { title($0.data) }.first { !$0.isEmpty }
    }

    private static func titles(_ translations: Translations?, _ alternatives: [AlternativeTitle]?) -> [String] {
        let translated = (translations?.translations ?? []).compactMap { $0.data.title ?? $0.data.name }
        return Array(Set(translated + (alternatives ?? []).map(\.title)).subtracting([""])).sorted()
    }

    private func load<T: Decodable>(_ path: String, _ parameters: [String: String]) async throws -> T {
        let request = try request(path, parameters)
        let data = try await client.get(request, cacheKey: request.url?.absoluteString)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw ProviderError.unavailable(.tmdb)
        }
    }

    private func request(_ path: String, _ parameters: [String: String]) throws -> URLRequest {
        guard !token.isEmpty else { throw ProviderError.missingKey(.tmdb) }
        guard let url = URL.api(Self.base + path, parameters) else { throw ProviderError.notFound }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}

// Feldnamen wie in der TMDB-API.
private struct SearchResponse<Result: Decodable>: Decodable {
    let page: Int
    let results: [Result]
    let total_pages: Int
}

private struct MovieResult: Decodable {
    let id: Int
    let title, original_title, release_date, overview, poster_path: String?
    let popularity: Double?
}

private struct SeriesResult: Decodable {
    let id: Int
    let name, original_name, first_air_date, overview, poster_path: String?
    let popularity: Double?
}

private struct Translations: Decodable {
    struct Fields: Decodable { let title, name: String? }
    struct Entry: Decodable {
        let iso_639_1, iso_3166_1: String?
        let data: Fields
    }
    let translations: [Entry]
}

private struct AlternativeTitle: Decodable { let title: String }

private struct FindResult: Decodable {
    struct Entry: Decodable { let id: Int }
    struct Episode: Decodable { let show_id: Int }
    let movie_results, tv_results: [Entry]
    let tv_episode_results: [Episode]?
}

private struct MovieDetails: Decodable {
    struct Alternatives: Decodable { let titles: [AlternativeTitle] }
    let original_title: String
    let original_language, release_date, imdb_id, overview, poster_path: String?
    let runtime: Int?
    let translations: Translations?
    let alternative_titles: Alternatives?
}

private struct SeriesDetails: Decodable {
    struct SeasonEntry: Decodable { let season_number, episode_count: Int }
    struct Alternatives: Decodable { let results: [AlternativeTitle] }
    let original_name: String
    let original_language, first_air_date, overview, poster_path: String?
    let seasons: [SeasonEntry]?
    let translations: Translations?
    let alternative_titles: Alternatives?
}

private struct Season: Decodable {
    struct Episode: Decodable {
        let episode_number: Int
        let name: String?
    }
    let episodes: [Episode]
}
