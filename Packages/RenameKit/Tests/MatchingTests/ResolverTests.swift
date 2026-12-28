import MediaProbe
import Providers
import Testing

@testable import Matching
@testable import Parser

@Suite struct ResolverTests {
    private let media = MediaDetails(width: 3840, height: 1600, durationSeconds: 155 * 60, audio: [.init(channels: 8, language: "de")])

    private func resolve(_ file: String, media: MediaDetails? = nil, series: Catalog = .series) async throws -> Proposal {
        try await Resolver(movies: Catalog.movies, series: series)
            .proposal(for: .init(name: file, parsed: NameParser.parse(fileName: file), media: media))
    }

    @Test func filmWirdBenannt() async throws {
        let result = try await resolve("dune.2021.german.2160p.mkv", media: media)
        #expect(result.status == .certain && result.newName == "Dune (2021) [2160p, 8ch].mkv")
        #expect(try await resolve("Dune (2021) [2160p, 8ch].mkv", media: media).status == .alreadyCorrect)
    }

    @Test func unlesbareWerteMachenGelb() async throws {
        let result = try await resolve("Dune (2021) x.mkv".replacing(" x", with: ""), media: MediaDetails(width: 1920, height: 1080))
        #expect(result.status == .uncertain && result.notes == [.unreadableMedia])
        #expect(result.newName == "Dune (2021) [1080p].mkv")
    }

    @Test func schreibfehlerIstGelbMitAlternativen() async throws {
        let result = try await resolve("Matrx Reloaded (2003).mkv", media: media)
        #expect(result.status == .uncertain && result.notes == [.similarTitle])
        #expect(result.chosen?.displayTitle == "Matrix Reloaded")
        #expect(result.choices.count > 1 && result.choices.count <= 6)
    }

    @Test func gleichnamigeSindGelbUndDieLaufzeitHilft() async throws {
        let result = try await resolve("Oldboy.mkv", media: MediaDetails(width: 1920, height: 800, durationSeconds: 103 * 60, audio: [.init(channels: 6)]))
        #expect(result.status == .uncertain && result.notes == [.severalMatches])
        #expect(result.chosen?.year == 2013)
    }

    @Test func selbstGewaehltIstSicher() async throws {
        let first = try await resolve("Oldboy.mkv", media: media)
        let other = try #require(first.choices.first { $0 != first.chosen })
        let result = try await Resolver(movies: Catalog.movies, series: Catalog.series).proposal(
            for: .init(name: "Oldboy.mkv", parsed: NameParser.parse(fileName: "Oldboy.mkv"), media: media),
            choosing: other, from: first.choices)
        #expect(result.status == .certain && result.chosen == other && result.choices == first.choices)
    }

    @Test func folgenUndPlatzhalter() async throws {
        var series = Catalog.series
        series.seasons["Dark 1"] = [.init(number: 1, title: "Geheimnisse"), .init(number: 2, title: "Lügen"),
                                    .init(number: 3, title: "Folge 3", isPlaceholder: true)]
        #expect(try await resolve("Dark S01E01E02.mkv", series: series).newName == "Dark - S01E01-E02 - Geheimnisse & Lügen.mkv")
        let placeholder = try await resolve("Dark S01E03.mkv", series: series)
        #expect(placeholder.status == .uncertain && placeholder.notes == [.placeholderTitle])
        #expect(placeholder.newName == "Dark - S01E03 - Folge 3.mkv")
        let missing = try await resolve("Dark S01E01E09.mkv", series: series)
        #expect(missing.status == .none && missing.notes == [.episodeNotFound] && missing.chosen != nil)
    }

    @Test func ohneJahrIstRot() async throws {
        let catalog = Catalog("Zukunftsfilm|||")
        let result = try await Resolver(movies: catalog, series: catalog)
            .proposal(for: .init(name: "Zukunftsfilm.mkv", parsed: NameParser.parse(fileName: "Zukunftsfilm.mkv"), media: media))
        #expect(result.status == .none && result.notes == [.missingYear])
    }

    @Test(arguments: [
        ("Ärger & Öl", "AERGER UND OEL", true), ("S.W.A.T.", "SWAT", true), ("Amélie", "Amelie", true), ("Straße", "Strasse", true),
        ("Law & Order", "Law and Order", true), ("Alien", "Aliens", false), ("Matrix", "Matrix 2", false), ("千と千尋", "千と千尋", true), ("!!!", "???", false),
    ])
    func titelvergleich(first: String, second: String, expected: Bool) {
        #expect(TitleComparison.isEqual(first, second) == expected)
    }

    @Test func bewertung() {
        #expect(Scoring.score(similarity: 1, year: 2000, candidateYear: 2000, minutes: 100, candidateMinutes: 104) == 100)
        #expect(Scoring.score(similarity: 1, year: 2000, candidateYear: 2001, minutes: 100, candidateMinutes: 104) == 92)
        #expect(Scoring.score(similarity: 1, year: nil, candidateYear: 2001) == 100)
        #expect(Scoring.score(similarity: 1, year: 2000, candidateYear: 1990, minutes: 100, candidateMinutes: 120) == 70)
        #expect(TitleComparison.similarity("Ringe der Herr", "Der Herr Ringe") == 1)
    }
}
