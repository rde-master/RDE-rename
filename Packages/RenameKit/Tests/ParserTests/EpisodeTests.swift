import Testing

@testable import Parser

@Suite struct EpisodeTests {
    @Test(arguments: [
        ("Dark - S01E01 - Geheimnisse.mkv", 1, [1]),
        ("Dark - S01E01-E02 - Geheimnisse & Lügen.mkv", 1, [1, 2]),
        ("dark.s1e1.german.1080p.mkv", 1, [1]),
        ("Dark.S01.E01.German.mkv", 1, [1]),
        ("Dark 1x01.mkv", 1, [1]),
        ("Dark 1x01-02.mkv", 1, [1, 2]),
        ("Dark 1x01x02.mkv", 1, [1, 2]),
        ("Dark 1x01-1x02.mkv", 1, [1, 2]),
        ("Dark.S01E01E02.mkv", 1, [1, 2]),
        ("Dark.S01E01-02.mkv", 1, [1, 2]),
        ("Dark.S01E01-E03.mkv", 1, [1, 2, 3]),
        ("Dark.S01E01-720p.mkv", 1, [1]),
        ("Dark.S01E01-24.Stunden.mkv", 1, [1]),
        ("Dark S01E01 - 2 Freunde.mkv", 1, [1]),
        ("Dark Staffel 1 Folge 1.mkv", 1, [1]),
        ("Dark - Season 1 - Episode 10.mkv", 1, [10]),
        ("Dark.S00E03.mkv", 0, [3]),
        ("Dark.S01E01.1920x1080.mkv", 1, [1]),
    ])
    func muster(file: String, season: Int, episodes: [Int]) {
        #expect(NameParser.parse(fileName: file)
            .lowercasedSeries == .episode(EpisodeName(series: "dark", season: season, episodes: episodes)))
    }

    @Test(arguments: [
        ("The.100.S02E05.mkv", "The 100", nil),
        ("1923.S01E01.mkv", "1923", nil),
        ("Doctor Who (2005) - S01E01.mkv", "Doctor Who", 2005),
        ("Doctor.Who.2005.S01E01.mkv", "Doctor Who", 2005),
        ("[GRP] Dark - S01E01.mkv", "Dark", nil),
        ("How I Met Your Mother - 3x07.avi", "How I Met Your Mother", nil),
    ] as [(String, String, Int?)])
    func serienname(file: String, series: String, year: Int?) {
        guard case .episode(let episode) = NameParser.parse(fileName: file) else {
            Issue.record("Keine Folge: \(file)")
            return
        }
        #expect(episode.series == series)
        #expect(episode.year == year)
    }

    @Test(arguments: [
        ("01 - Geheimnisse.mkv", ["Staffel 1", "Dark"], 1, [1]),
        ("Folge 3.mkv", ["Season 01", "Dark"], 1, [3]),
        ("E04.mkv", ["S02", "Dark"], 2, [4]),
        ("Dark - Folge 5.mkv", ["Staffel 2", "Serien"], 2, [5]),
        ("S01E01.mkv", ["Staffel 1", "Dark"], 1, [1]),
        ("S01E01.mkv", ["Dark"], 1, [1]),
        ("02.mkv", ["Dark - Staffel 3", "Serien"], 3, [2]),
        ("Folge 1.mkv", ["Specials", "Dark"], 0, [1]),
    ])
    func ausDemOrdner(file: String, folders: [String], season: Int, episodes: [Int]) {
        #expect(NameParser.parse(fileName: file, folders: folders)
            == .episode(EpisodeName(series: "Dark", season: season, episodes: episodes)))
    }

    @Test(arguments: [
        ("Tagesschau.2024.05.12.mkv", [], .dateOnly),
        ("Tagesschau 12.05.2024.mkv", [], .dateOnly),
        ("Dark Folge 3.mkv", ["Serien"], .missingSeason),
        ("Making of.mkv", ["Staffel 1", "Dark"], .missingEpisode),
        ("101 - Geheimnisse.mkv", ["Staffel 1", "Dark"], .missingEpisode),
        ("S01E01.mkv", [], .missingSeries),
    ] as [(String, [String], UnknownReason)])
    func raetNicht(file: String, folders: [String], reason: UnknownReason) {
        #expect(NameParser.parse(fileName: file, folders: folders) == .unknown(reason))
    }

    @Test(arguments: [("Staffel 1", 1), ("Staffel 01", 1), ("Season 01", 1), ("season 12", 12), ("S03", 3),
                      ("Staffel 0", 0), ("Specials", 0), ("Dark Staffel 2", 2)])
    func staffelordner(name: String, season: Int) {
        #expect(SeasonFolder(name: name)?.season == season)
    }

    @Test(arguments: ["Dark", "Staffellauf", "Filme 2", "Alias 2", "Season"])
    func keinStaffelordner(name: String) {
        #expect(SeasonFolder(name: name) == nil)
    }
}

extension ParsedName {
    fileprivate var lowercasedSeries: ParsedName {
        guard case .episode(var episode) = self else { return self }
        episode.series = episode.series.lowercased()
        return .episode(episode)
    }
}
