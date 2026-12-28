import Foundation
import Testing

@testable import Naming

@Suite struct TargetNameTests {
    private func episode(_ series: String, _ season: Int, _ episodes: [Int], _ titles: [String]) -> String {
        TargetName.episode(series: series, season: season, episodes: episodes, titles: titles, fileExtension: "mkv")
    }

    @Test func filme() {
        #expect(TargetName.movie(title: "Dune", year: 2021, resolution: "2160p", channels: 8, fileExtension: "mkv")
            == "Dune (2021) [2160p, 8ch].mkv")
        #expect(TargetName.movie(title: "Mission: Impossible", year: 1996, resolution: "1080p", channels: 6, fileExtension: "mkv")
            == "Mission - Impossible (1996) [1080p, 6ch].mkv")
        #expect(TargetName.movie(title: "Dune", year: 2021, resolution: "1080p", channels: nil, fileExtension: "mp4")
            == "Dune (2021) [1080p].mp4")
        #expect(TargetName.movie(title: "Dune", year: 2021, resolution: nil, channels: nil, fileExtension: "mkv")
            == "Dune (2021).mkv")
    }

    @Test func serien() {
        #expect(episode("Dark", 1, [1], ["Geheimnisse"]) == "Dark - S01E01 - Geheimnisse.mkv")
        #expect(episode("Dark", 1, [1, 2], ["Geheimnisse", "Lügen"]) == "Dark - S01E01-E02 - Geheimnisse & Lügen.mkv")
        #expect(episode("Dark", 0, [12], ["Bonus"]) == "Dark - S00E12 - Bonus.mkv")
        #expect(episode("Dark", 1, [100], ["Und dann..."]) == "Dark - S01E100 - Und dann.mkv")
        #expect(episode("Dark", 1, [1], []) == "Dark - S01E01.mkv")
    }

    @Test(arguments: [
        (["Das Finale, Teil 1", "Das Finale, Teil 2"], "Das Finale"),
        (["Das Finale (1)", "Das Finale (2)"], "Das Finale"),
        (["Das Finale - Part I", "Das Finale - Part II"], "Das Finale"),
        (["Gleich", "Gleich"], "Gleich"),
        (["Teil 1", "Teil 2"], "Teil 1 & Teil 2"),
        (["Apollo 11", "Apollo 13"], "Apollo 11 & Apollo 13"),
        (["Nur eine, Teil 1"], "Nur eine, Teil 1"),
    ])
    func doppelfolgen(titles: [String], expected: String) {
        #expect(TargetName.joined(titles) == expected)
    }

    @Test(arguments: [
        ("Mission: Impossible", "Mission - Impossible"), ("2:22", "2-22"), ("Star Wars : Neu", "Star Wars - Neu"),
        ("Face/Off", "Face-Off"), ("A\\B", "A-B"), ("Wer? *Was* \"Wo\" <x> |y|", "Wer Was Wo x y"),
        ("Zu   viele  Leerzeichen ", "Zu viele Leerzeichen"), ("...und dann", "und dann"), ("Zeile\neins", "Zeile eins"),
    ])
    func unerlaubteZeichen(text: String, expected: String) {
        #expect(FileNameRules.clean(text) == expected)
    }

    @Test func schreibtNFC() {
        let name = TargetName.movie(title: "Lügen".decomposedStringWithCanonicalMapping, year: 2020,
                                    resolution: nil, channels: nil, fileExtension: "mkv")
        #expect(Array(name.utf8) == Array("Lügen (2020).mkv".precomposedStringWithCanonicalMapping.utf8))
    }

    @Test func kuerztNurDenTitel() {
        let long = String(repeating: "ä", count: 300)
        let movie = TargetName.movie(title: long, year: 2020, resolution: "1080p", channels: 6, fileExtension: "mkv")
        #expect(movie.utf8.count <= 255 && movie.utf8.count > 250)
        #expect(movie.hasSuffix("ä (2020) [1080p, 6ch].mkv"))
        let folge = episode("Dark", 1, [1], [long])
        #expect(folge.utf8.count <= 255 && folge.hasPrefix("Dark - S01E01 - ä") && folge.hasSuffix("ä.mkv"))
        let serie = episode(long, 1, [1], ["Titel"])
        #expect(serie.utf8.count <= 255 && serie.hasSuffix(" - S01E01.mkv"))
    }

    @Test func ordner() {
        #expect(TargetName.seasonFolder(0) == "Specials")
        #expect(TargetName.seasonFolder(1) == "Season 1")
        #expect(TargetName.seriesFolder("S.W.A.T.") == "S.W.A.T")
        #expect(TargetName.seriesFolder("Star Trek: Picard") == "Star Trek - Picard")
    }
}
