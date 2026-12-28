import Foundation
import Testing

@testable import Providers

@Suite struct TVmazeTests {
    private func tvmaze(_ answers: [(String, Int, String)]) -> TVmaze {
        TVmaze(transport: StubTransport(answers), cache: nil, backoff: .milliseconds(1))
    }

    @Test func suchtUndLiestSerien() async throws {
        let show = #"{"id":27436,"name":"La Casa de Papel","language":"Spanish","premiered":"2017-05-02","averageRuntime":50,"weight":97,"externals":{"imdb":"tt6468322"},"image":{"medium":"http://static.tvmaze.com/a.jpg"},"summary":"<p>Raub &amp; Mehr</p>","_embedded":{"akas":[{"name":"Haus des Geldes","country":{"code":"DE"}},{"name":"Money Heist","country":null}]}}"#
        let provider = tvmaze([("/search/shows", 200, "[{\"score\":1,\"show\":\(show)}]"), ("/shows/27436", 200, show)])
        let page = try await provider.searchSeries("Haus des Geldes", year: nil, page: 1)
        #expect(!page.hasMore && page.results.first?.year == 2017 && page.results.first?.overview == "Raub & Mehr")
        #expect(page.results.first?.posterURL?.absoluteString == "https://static.tvmaze.com/a.jpg")
        #expect(try await provider.searchSeries("Haus des Geldes", year: 1999, page: 1).results.isEmpty)
        #expect(try await provider.searchSeries("Haus des Geldes", year: nil, page: 2).results.isEmpty)
        let details = try await provider.series(id: "27436")
        #expect(details.displayTitle == "Haus des Geldes" && details.imdbID == "tt6468322")
        #expect(details.alternativeTitles.contains("Money Heist"))
    }

    @Test func folgenOhneBonusUndPlatzhalter() async throws {
        let provider = tvmaze([("/episodes", 200, #"[{"season":1,"number":1,"name":"Pilot"},{"season":1,"number":null,"name":"Bonus"},{"season":1,"number":2,"name":"TBA"},{"season":2,"number":1,"name":"Episode 1"}]"#)])
        let series = TitleDetails(provider: .tvmaze, id: "1", germanTitle: nil, originalTitle: "X", year: nil)
        #expect(try await provider.episodes(of: series, season: 1) == [
            EpisodeInfo(number: 1, title: "Pilot"), EpisodeInfo(number: 2, title: "Folge 2", isPlaceholder: true),
        ])
        #expect(try await provider.seasons(of: series) == [1, 2])
    }

    @Test func unbekannteNummer() async throws {
        #expect(try await tvmaze([("/lookup", 404, "null")]).find(imdbID: "tt1") == IMDbMatch())
        #expect(try await tvmaze([("/lookup", 200, #"{"id":5,"name":"X"}"#)]).find(imdbID: "tt1").seriesID == "5")
    }
}

@Suite struct OMDbTests {
    private func omdb(_ transport: StubTransport, cache: ResponseCache? = nil, limit: Int = 1000) -> OMDb {
        OMDb(key: " geheim ", transport: transport, cache: cache, backoff: .milliseconds(1), dailyLimit: limit)
    }

    private static let matrix = #"{"Title":"The Matrix","Year":"1999","imdbID":"tt0133093","Type":"movie","Runtime":"136 min","Plot":"N/A","Poster":"N/A","Response":"True"}"#

    @Test func suchtFilme() async throws {
        let transport = StubTransport([("s=", 200, #"{"Search":[{"Title":"The Matrix","Year":"1999","imdbID":"tt0133093","Type":"movie","Poster":"N/A"}],"totalResults":"11","Response":"True"}"#), ("i=", 200, Self.matrix)])
        let page = try await omdb(transport).searchMovies("Matrix", year: 1999, page: 1)
        #expect(page.hasMore && page.results.first?.id == "tt0133093" && page.results.first?.posterURL == nil)
        let details = try await omdb(transport).movie(id: "tt0133093")
        #expect(details.runtimeMinutes == 136 && details.displayTitle == "The Matrix" && details.overview.isEmpty)
        #expect(try await omdb(transport).find(imdbID: "tt0133093") == IMDbMatch(movieID: "tt0133093"))
    }

    @Test func serienUndFolgen() async throws {
        let transport = StubTransport([
            ("Season=1", 200, #"{"Episodes":[{"Title":"Secrets","Episode":"1"},{"Title":"Episode #1.2","Episode":"2"}],"Response":"True"}"#),
            ("Season=9", 200, #"{"Response":"False","Error":"Series or season not found!"}"#),
            ("i=tt5", 200, #"{"Title":"Dark","Year":"2017–2020","imdbID":"tt5","Type":"series","totalSeasons":"3","Response":"True"}"#),
        ])
        let provider = omdb(transport)
        let series = try await provider.series(id: "tt5")
        #expect(series.year == 2017)
        #expect(try await provider.seasons(of: series) == [1, 2, 3])
        #expect(try await provider.episodes(of: series, season: 1) == [
            EpisodeInfo(number: 1, title: "Secrets"), EpisodeInfo(number: 2, title: "Folge 2", isPlaceholder: true),
        ])
        #expect(try await provider.episodes(of: series, season: 9).isEmpty)
    }

    @Test func nichtsGefundenIstKeinFehler() async throws {
        let transport = StubTransport([("s=", 200, #"{"Response":"False","Error":"Movie not found!"}"#), ("i=", 200, #"{"Response":"False","Error":"Incorrect IMDb ID."}"#)])
        #expect(try await omdb(transport).searchMovies("x", year: nil, page: 1) == SearchPage(results: [], hasMore: false))
        #expect(try await omdb(transport).find(imdbID: "tt0") == IMDbMatch())
        await #expect(throws: ProviderError.notFound) { try await omdb(transport).movie(id: "tt0") }
    }

    @Test func schluesselUndTageslimit() async throws {
        await #expect(throws: ProviderError.invalidKey(.omdb)) {
            try await omdb(StubTransport([("i=", 401, #"{"Response":"False","Error":"Invalid API key!"}"#)])).checkKey()
        }
        await #expect(throws: ProviderError.limitReached(.omdb)) {
            try await omdb(StubTransport([("i=", 401, #"{"Response":"False","Error":"Request limit reached!"}"#)])).checkKey()
        }
        await #expect(throws: ProviderError.missingKey(.omdb)) {
            try await OMDb(key: "", transport: StubTransport([]), cache: nil).checkKey()
        }
    }

    @Test func tageslimitUeberstehtNeustartUndSchluesselBleibtGeheim() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "rde-cache-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let transport = StubTransport([("i=", 200, Self.matrix)])
        for _ in 0..<2 { try await omdb(transport, cache: try ResponseCache(url: url), limit: 3).checkKey() }
        let cache = try ResponseCache(url: url)
        try await cache.clear()
        _ = try await omdb(transport, cache: cache, limit: 3).movie(id: "tt0133093")
        await #expect(throws: ProviderError.limitReached(.omdb)) {
            try await omdb(transport, cache: cache, limit: 3).checkKey()
        }
        // Aus dem Cache geht es weiter.
        _ = try await omdb(transport, cache: cache, limit: 3).movie(id: "tt0133093")
        #expect(transport.count == 3)
        for file in [url, URL(filePath: url.path + "-wal")] {
            #expect(!((try? Data(contentsOf: file)) ?? Data()).contains(Data("geheim".utf8)))
        }
    }

    @Test func tmdbFindetPerNummerUndStaffeln() async throws {
        let tmdb = TMDB(token: "x", transport: StubTransport([
            ("/find/tt1", 200, #"{"movie_results":[{"id":7}],"tv_results":[],"tv_episode_results":[]}"#),
            ("/find/tt2", 200, #"{"movie_results":[],"tv_results":[],"tv_episode_results":[{"show_id":8}]}"#),
            ("/tv/9", 200, #"{"original_name":"X","seasons":[{"season_number":2,"episode_count":3},{"season_number":0,"episode_count":1},{"season_number":3,"episode_count":0}]}"#),
        ]), cache: nil, backoff: .milliseconds(1))
        #expect(try await tmdb.find(imdbID: "tt1") == IMDbMatch(movieID: "7"))
        #expect(try await tmdb.find(imdbID: "tt2") == IMDbMatch(seriesID: "8"))
        #expect(try await tmdb.seasons(of: try await tmdb.series(id: "9")) == [0, 2])
    }
}
