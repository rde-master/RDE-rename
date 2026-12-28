import Foundation
import Testing

@testable import Providers

/// Antwortet mit gespeicherten Beispielen; braucht weder Internet noch Schlüssel.
final class StubTransport: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [(match: String, status: Int, body: String)]
    private(set) var requests: [URLRequest] = []

    init(_ answers: [(String, Int, String)]) { self.answers = answers.map { ($0.0, $0.1, $0.2) } }

    var count: Int { lock.withLock { requests.count } }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try lock.withLock {
            requests.append(request)
            let url = request.url!
            // Die letzte passende Antwort bleibt stehen, frühere werden verbraucht.
            let matching = answers.indices.filter { url.absoluteString.contains(answers[$0].match) }
            guard let index = matching.first else { throw URLError(.notConnectedToInternet) }
            let answer = answers[index]
            if matching.count > 1 { answers.remove(at: index) }
            return (Data(answer.body.utf8), HTTPURLResponse(url: url, statusCode: answer.status, httpVersion: nil, headerFields: nil)!)
        }
    }
}

@Suite struct TMDBTests {
    private func tmdb(_ transport: StubTransport, cache: ResponseCache? = nil) -> TMDB {
        TMDB(token: " geheim\n", transport: transport, cache: cache, backoff: .milliseconds(1))
    }

    @Test func suchtFilme() async throws {
        let transport = StubTransport([("/search/movie", 200, """
            {"page":1,"total_pages":2,"results":[{"id":438631,"title":"Dune","original_title":"Dune: Part One",
            "release_date":"2021-09-15","overview":"Wüste","poster_path":"/a.jpg","popularity":99.5},
            {"id":2,"title":"Ohne Datum","original_title":"X","release_date":"","poster_path":null}]}
            """)])
        let page = try await tmdb(transport).searchMovies("Dune & Co+", year: 2021, page: 1)
        #expect(page.hasMore)
        #expect(page.results.map(\.year) == [2021, nil])
        #expect(page.results[0].id == "438631")
        let request = try #require(transport.requests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer geheim")
        let url = try #require(request.url?.absoluteString)
        #expect(url.contains("query=Dune%20%26%20Co%2B") && url.contains("primary_release_year=2021"))
        #expect(!url.contains("geheim"))
    }

    @Test(arguments: [
        (#"[{"iso_639_1":"de","iso_3166_1":"DE","data":{"title":"Lügen"}}]"#, "Lügen"),
        (#"[{"iso_639_1":"de","iso_3166_1":"DE","data":{"title":""}}]"#, "Lies"),
        (#"[{"iso_639_1":"fr","iso_3166_1":"FR","data":{"title":"Mensonges"}}]"#, "Lies"),
        (#"[{"iso_639_1":"de","iso_3166_1":"AT","data":{"title":"A"}},{"iso_639_1":"de","iso_3166_1":"DE","data":{"title":"D"}}]"#, "D"),
    ])
    func deutscherTitelSonstOriginal(translations: String, expected: String) async throws {
        let transport = StubTransport([("/movie/1", 200, """
            {"id":1,"original_title":"Lies","original_language":"en","release_date":"2020-01-01","runtime":0,"imdb_id":"tt1",
            "translations":{"translations":\(translations)},"alternative_titles":{"titles":[{"title":"Alt"}]}}
            """)])
        let details = try await tmdb(transport).movie(id: "1")
        #expect(details.displayTitle == expected)
        #expect(details.runtimeMinutes == nil)
        #expect(details.alternativeTitles.contains("Alt"))
    }

    @Test func platzhalterKommenAusDerOriginalsprache() async throws {
        let transport = StubTransport([
            ("language=de-DE", 200, #"{"episodes":[{"episode_number":1,"name":"Geheimnisse"},{"episode_number":2,"name":"Folge 2"},{"episode_number":3,"name":"Episode 3"},{"episode_number":4,"name":""}]}"#),
            ("language=en", 200, #"{"episodes":[{"episode_number":1,"name":"Secrets"},{"episode_number":2,"name":"Lies"},{"episode_number":3,"name":"Episode 3"}]}"#),
        ])
        let series = TitleDetails(provider: .tmdb, id: "9", germanTitle: nil, originalTitle: "X", originalLanguage: "en", year: nil)
        let episodes = try await tmdb(transport).episodes(of: series, season: 1)
        #expect(episodes == [
            EpisodeInfo(number: 1, title: "Geheimnisse"), EpisodeInfo(number: 2, title: "Lies"),
            EpisodeInfo(number: 3, title: "Episode 3", isPlaceholder: true),
            EpisodeInfo(number: 4, title: "Folge 4", isPlaceholder: true),
        ])
    }

    @Test func fehlendeStaffelIstLeer() async throws {
        let series = TitleDetails(provider: .tmdb, id: "9", germanTitle: nil, originalTitle: "X", year: nil)
        #expect(try await tmdb(StubTransport([("/season/7", 404, "{}")])).episodes(of: series, season: 7).isEmpty)
    }

    @Test func wartetBeiZuVielenAbfragen() async throws {
        let transport = StubTransport([("/authentication", 429, ""), ("/authentication", 429, ""), ("/authentication", 200, "{}")])
        try await tmdb(transport).checkToken()
        #expect(transport.count == 3)
        let stuck = StubTransport([("/authentication", 429, "")])
        await #expect(throws: ProviderError.limitReached(.tmdb)) { try await tmdb(stuck).checkToken() }
        #expect(stuck.count == 4)
    }

    @Test func klareFehler() async throws {
        await #expect(throws: ProviderError.invalidKey(.tmdb)) {
            try await tmdb(StubTransport([("/authentication", 401, "{}")])).checkToken()
        }
        await #expect(throws: ProviderError.offline) { try await tmdb(StubTransport([])).checkToken() }
        await #expect(throws: ProviderError.missingKey(.tmdb)) {
            try await TMDB(token: " ", transport: StubTransport([]), cache: nil).checkToken()
        }
        await #expect(throws: ProviderError.unavailable(.tmdb)) {
            try await tmdb(StubTransport([("/search", 200, "kein JSON")])).searchSeries("x", year: nil, page: 1)
        }
    }

    @Test func cacheSpartAbfragenUndLaeuftAb() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "rde-cache-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let transport = StubTransport([("/search/tv", 200, #"{"page":1,"total_pages":1,"results":[]}"#)])
        let cache = try ResponseCache(url: url)
        async let first = tmdb(transport, cache: cache).searchSeries("Dark", year: nil, page: 1)
        _ = try await first
        _ = try await tmdb(transport, cache: cache).searchSeries("Dark", year: nil, page: 1)
        #expect(transport.count == 1)
        let later = try ResponseCache(url: url, now: { .now.addingTimeInterval(31 * 24 * 3600) })
        _ = try await tmdb(transport, cache: later).searchSeries("Dark", year: nil, page: 1)
        #expect(transport.count == 2)
        try await later.clear()
        _ = try await tmdb(transport, cache: later).searchSeries("Dark", year: nil, page: 1)
        #expect(transport.count == 3)
        #expect(!(try Data(contentsOf: url)).contains(Data("geheim".utf8)))
    }

    @Test func gleicheAbfragenLaufenNurEinmal() async throws {
        let transport = StubTransport([("/search/tv", 200, #"{"page":1,"total_pages":1,"results":[]}"#)])
        let provider = tmdb(transport)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<20 { group.addTask { _ = try await provider.searchSeries("Dark", year: nil, page: 1) } }
            try await group.waitForAll()
        }
        #expect(transport.count < 20)
    }

    @Test func limitHaeltDasTempo() async throws {
        let limiter = RateLimiter(count: 5, per: .milliseconds(100))
        let start = ContinuousClock.now
        for _ in 0..<11 { try await limiter.acquire() }
        #expect(ContinuousClock.now - start >= .milliseconds(200))
    }
}
