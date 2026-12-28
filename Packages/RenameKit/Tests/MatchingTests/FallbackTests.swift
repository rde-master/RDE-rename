import Foundation
import MediaProbe
import Parser
import Providers
import Testing

@testable import Matching

@Suite struct FallbackTests {
    private static let media = MediaDetails(width: 1920, height: 1080, audio: [.init(channels: 6, language: "de")])

    private func resolve(_ file: String, _ sources: Catalog..., memory: SeriesMemory? = nil) async throws -> Proposal {
        try await Resolver(movies: sources, series: sources, memory: memory)
            .proposal(for: .init(name: file, parsed: NameParser.parse(fileName: file), media: Self.media))
    }

    private func broken(_ error: ProviderError = .unavailable(.tmdb)) -> Catalog {
        var catalog = Catalog.series
        catalog.problem = error
        return catalog
    }

    @Test func tmdbHatVorrang() async throws {
        let result = try await resolve("Dark S01E01.mkv", .series, Catalog("|Dark|2017", provider: .tvmaze))
        #expect(result.status == .certain && result.chosen?.provider == .tmdb)
    }

    @Test func ersatzFindetWasTMDBNichtKennt() async throws {
        let result = try await resolve("Kleinserie S01E01.mkv", Catalog("Anderes||2000"), Catalog("|Kleinserie|2019", provider: .tvmaze))
        #expect(result.status == .certain && result.chosen?.provider == .tvmaze && result.problem == nil)
    }

    @Test func deutscherTitelKommtUeberDieIMDbNummer() async throws {
        let main = Catalog("Das Geheimnis|Secret Thing|2019|100||tt1")
        let result = try await resolve("Hidden Stuff (2019).mkv", main, Catalog("|Hidden Stuff|2019|100||tt1", provider: .omdb))
        #expect(result.status == .certain && result.chosen?.provider == .tmdb)
        #expect(result.newName == "Das Geheimnis (2019) [1080p, 6ch].mkv")
    }

    @Test func kenntTMDBDieFolgeNichtBleibtDerErsatz() async throws {
        var main = Catalog("Show||2019|0||tt1")
        main.seasons["Show 1"] = [.init(number: 1, title: "Eins")]
        let result = try await resolve("Show S01E02.mkv", main, Catalog("|Show|2019|0||tt1", provider: .tvmaze))
        #expect(result.status == .certain && result.chosen?.provider == .tvmaze)
    }

    @Test func faelltTMDBAusSindSerienGelb() async throws {
        let result = try await resolve("Dark S01E01.mkv", broken(), Catalog("|Dark|2017", provider: .tvmaze))
        #expect(result.status == .uncertain && result.notes == [.withoutTMDB])
        #expect(result.problem == .unavailable(.tmdb) && result.newName == "Dark - S01E01 - Titel 1.mkv")
    }

    @Test func fehlerStattFalscherAuskunft() async throws {
        await #expect(throws: ProviderError.invalidKey(.tmdb)) {
            try await resolve("Dark S01E01.mkv", broken(.invalidKey(.tmdb)), Catalog("|Anderes|2017", provider: .tvmaze))
        }
        // Ein kaputter Ersatz stört TMDB nicht.
        var spare = Catalog("|X|2000", provider: .omdb)
        spare.problem = .invalidKey(.omdb)
        #expect(try await resolve("Gibt es nicht S01E01.mkv", .series, spare).notes == [.noMatch])
        #expect(try await resolve("Dark S01E01.mkv", .series, spare).status == .certain)
    }

    @Test(arguments: ["Oldboy.mkv", "Heat.mkv"]) func ersatzEntscheidetNichtUeberGleichnamige(file: String) async throws {
        let spare = Catalog("|Oldboy|2013\n|Heat|1995", provider: .omdb)
        #expect(try await resolve(file, .movies, spare).status == .uncertain)
    }

    @Test func gemerkteSerie() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "rde-serien-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(try await resolve("Doctor.Who.S01E01.mkv", .series).status == .uncertain)
        let old = try #require(Catalog.series.entries.first { $0.displayTitle == "Doctor Who" && $0.year == 1963 })
        try await SeriesMemory(url: url).remember(old, for: EpisodeName(series: "Doctor Who", season: 1, episodes: [1]))

        let memory = try SeriesMemory(url: url)
        let result = try await resolve("doctor who - S02E03.mkv", .series, memory: memory)
        #expect(result.status == .certain && result.chosen?.year == 1963)
        // Mit Jahr im Namen ist eine andere Serie gemeint.
        #expect(try await resolve("Doctor Who (2005) S01E01.mkv", .series, memory: memory).chosen?.year == 2005)
        let entry = try #require(await memory.entries().first)
        #expect(entry.name == "Doctor Who" && entry.title == "Doctor Who")
        // Ohne den Anbieter wird normal gesucht.
        #expect(try await resolve("Doctor Who S01E01.mkv", Catalog("|Doctor Who|2005", provider: .tvmaze), memory: memory).chosen?.year == 2005)
        try await memory.forget(entry.id)
        #expect(await memory.entries().isEmpty)
    }
}

@Suite struct ManualSearchTests {
    private let search = ManualSearch(movies: [Catalog.movies, Catalog("|Rarität|1950|80||tt0000077", provider: .omdb)],
                                      series: [Catalog.series, Catalog("|Dark|2017", provider: .tvmaze)])

    @Test(arguments: [
        ("tt0133093", TitleReference.imdb("tt0133093")), (" TT0133093 ", .imdb("tt0133093")),
        ("https://www.imdb.com/title/tt0133093/?ref_=x", .imdb("tt0133093")),
        ("https://www.imdb.com/de/title/tt0133093/", .imdb("tt0133093")),
        ("https://www.themoviedb.org/movie/603-the-matrix?language=de-DE", .tmdb("603", .movie)),
        ("themoviedb.org/tv/70523/season/1", .tmdb("70523", .series)),
        ("https://www.tvmaze.com/shows/17861/dark", .tvmaze("17861")), ("603", .tmdb("603", nil)),
    ])
    func nummernUndLinks(text: String, expected: TitleReference) { #expect(TitleReference(text) == expected) }

    @Test(arguments: ["Dark", "2012 Doomsday", "ttt", "https://example.org/movie/603", ""])
    func normalerText(text: String) { #expect(TitleReference(text) == nil) }

    @Test func suchtMitJahrUndAnbieter() async throws {
        let movies = try await search.search("Oldboy", kind: .movie, provider: .tmdb, year: 2013)
        #expect(movies.results.map(\.summary.year) == [2013])
        #expect(try await search.search("Dark", kind: .series, provider: .tvmaze, year: nil).results.map(\.summary.provider) == [.tvmaze])
        #expect(search.providers(for: .movie) == [.tmdb, .omdb])
        #expect(try await search.search("  ", kind: .movie, provider: .tmdb, year: nil).results.isEmpty)
        await #expect(throws: ProviderError.missingKey(.tvmaze)) {
            try await search.search("Dark", kind: .movie, provider: .tvmaze, year: nil)
        }
    }

    @Test func zahlIstTitelUndNummer() async throws {
        let results = try await search.search("1917", kind: .movie, provider: .tmdb, year: nil).results
        #expect(results.map(\.summary.title) == ["1917"])
        let byNumber = try await search.search("4", kind: .movie, provider: .tmdb, year: nil).results
        #expect(byNumber.last?.isReference == true && byNumber.last?.summary.id == "4")
    }

    @Test func imdbNummerFragtAlleAnbieter() async throws {
        let results = try await search.search("tt0000077", kind: .movie, provider: .tmdb, year: nil).results
        #expect(results.first?.summary.title == "Rarität")
        #expect(try await search.search("tt9999999", kind: .movie, provider: .tmdb, year: nil).results.isEmpty)
    }

    @Test func staffelnUndFolgen() async throws {
        let result = try #require(try await search.search("Dark", kind: .series, provider: .tmdb, year: 2017).results.first)
        let title = try await search.details(result)
        #expect(try await search.seasons(of: title) == [0, 1, 2])
        #expect(try await search.episodes(of: title, season: 1).count == 24)
    }
}
