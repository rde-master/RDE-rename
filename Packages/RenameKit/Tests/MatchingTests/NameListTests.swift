import MediaProbe
import Testing

@testable import Matching
@testable import Parser

/// Testliste aus Plan.md: mindestens 100 Namen, 95 % der eindeutigen richtig, kein falscher Treffer grün.
@Suite struct NameListTests {
    /// Eindeutig: müssen automatisch richtig sein (Titel und Jahr).
    static let clear: [(String, String, Int)] = [
        ("Dune (2021).mkv", "Dune", 2021),
        ("Dune.Part.One.2021.German.DL.2160p.UHD.BluRay.x265-GRP.mkv", "Dune", 2021),
        ("Dune (2021) [2160p, 8ch].mkv", "Dune", 2021),
        ("Dune (1984).mkv", "Der Wüstenplanet", 1984),
        ("Der.Wuestenplanet.1984.German.1080p.BluRay.x264-GRP.mkv", "Der Wüstenplanet", 1984),
        ("Dune.Part.Two.2024.1080p.WEB-DL.mkv", "Dune: Part Two", 2024),
        ("Dune 2 (2024).mkv", "Dune: Part Two", 2024),
        ("Blade Runner 2049 (2017).mkv", "Blade Runner 2049", 2017),
        ("Blade.Runner.2049.2017.German.DL.1080p.BluRay.x264-GRP.mkv", "Blade Runner 2049", 2017),
        ("Blade Runner 2049.mkv", "Blade Runner 2049", 2017),
        ("Blade.Runner.1982.Final.Cut.1080p.mkv", "Blade Runner", 1982),
        ("1917 (2019).mkv", "1917", 2019),
        ("1917.2019.German.1080p.mkv", "1917", 2019),
        ("2012 (2009).mkv", "2012", 2009),
        ("2012.German.1080p.BluRay.mkv", "2012", 2009),
        ("2001.A.Space.Odyssey.1968.1080p.mkv", "2001: Odyssee im Weltraum", 1968),
        ("2001 - Odyssee im Weltraum (1968).mkv", "2001: Odyssee im Weltraum", 1968),
        ("Mission - Impossible (1996) [1080p, 6ch].mkv", "Mission: Impossible", 1996),
        ("Mission.Impossible.1996.German.DL.1080p.mkv", "Mission: Impossible", 1996),
        ("Mission Impossible 2 (2000).mkv", "Mission: Impossible II", 2000),
        ("Die fabelhafte Welt der Amelie (2001).mkv", "Die fabelhafte Welt der Amélie", 2001),
        ("Die.fabelhafte.Welt.der.Amélie.2001.German.720p.mkv", "Die fabelhafte Welt der Amélie", 2001),
        ("Tuerkisch.fuer.Anfaenger.2012.German.1080p.mkv", "Türkisch für Anfänger", 2012),
        ("Türkisch für Anfänger (2012).mkv", "Türkisch für Anfänger", 2012),
        ("Das_Boot_1981_German_1080p.mkv", "Das Boot", 1981),
        ("The.English.Patient.1996.German.DL.1080p.mkv", "Der englische Patient", 1996),
        ("The.English.Patient.German.DL.1080p.mkv", "Der englische Patient", 1996),
        ("Der Herr der Ringe - Die Gefährten (2001).mkv", "Der Herr der Ringe: Die Gefährten", 2001),
        ("Der.Herr.der.Ringe.Die.zwei.Tuerme.2002.EXTENDED.German.DL.1080p.mkv", "Der Herr der Ringe: Die zwei Türme", 2002),
        ("The Lord of the Rings The Return of the King (2003).mkv", "Der Herr der Ringe: Die Rückkehr des Königs", 2003),
        ("Harry.Potter.und.der.Stein.der.Weisen.2001.German.mkv", "Harry Potter und der Stein der Weisen", 2001),
        ("Harry Potter and the Sorcerers Stone (2001).mkv", "Harry Potter und der Stein der Weisen", 2001),
        ("Harry Potter & die Kammer des Schreckens (2002).mkv", "Harry Potter und die Kammer des Schreckens", 2002),
        ("Stirb langsam (1988).avi", "Stirb langsam", 1988),
        ("Die.Hard.2.1990.1080p.mkv", "Stirb langsam 2", 1990),
        ("Der König der Löwen (1994).mkv", "Der König der Löwen", 1994),
        ("Der.Koenig.der.Loewen.2019.German.2160p.mkv", "Der König der Löwen", 2019),
        ("Alien (1979).mkv", "Alien - Das unheimliche Wesen aus einer fremden Welt", 1979),
        ("Aliens (1986).mkv", "Aliens - Die Rückkehr", 1986),
        ("Heat (1995).mkv", "Heat", 1995),
        ("Inception.1080p.WEB-DL.DDP5.1.H.264-GRP.mkv", "Inception", 2010),
        ("Interstellar.2014.IMAX.2160p.mkv", "Interstellar", 2014),
        ("The Matrix (1999).mkv", "Matrix", 1999),
        ("Matrix.Reloaded.2003.German.DL.1080p.mkv", "Matrix Reloaded", 2003),
        ("Star Wars (1977).mkv", "Star Wars: Episode IV - Eine neue Hoffnung", 1977),
        ("Krieg der Sterne (1977).mkv", "Star Wars: Episode IV - Eine neue Hoffnung", 1977),
        ("Star.Wars.Episode.I.Die.dunkle.Bedrohung.1999.German.mkv", "Star Wars: Episode I - Die dunkle Bedrohung", 1999),
        ("Wonder Woman 1984 (2020).mkv", "Wonder Woman 1984", 2020),
        ("Wonder.Woman.1984.German.1080p.mkv", "Wonder Woman 1984", 2020),
        ("(500) Days of Summer (2009).mkv", "(500) Days of Summer", 2009),
        ("Mr. & Mrs. Smith (2005).mkv", "Mr. & Mrs. Smith", 2005),
        ("Mr.and.Mrs.Smith.1941.mkv", "Mr. & Mrs. Smith", 1941),
        ("Guardians of the Galaxy Vol. 2 (2017).mkv", "Guardians of the Galaxy Vol. 2", 2017),
        ("Spider-Man.No.Way.Home.2021.German.mkv", "Spider-Man: No Way Home", 2021),
        ("Spiderman (2002).mkv", "Spider-Man", 2002),
        ("Face Off (1997).mkv", "Im Körper des Feindes", 1997),
        ("Oceans.Eleven.2001.German.mkv", "Ocean's Eleven", 2001),
        ("Metropolis.1927.mkv", "Metropolis", 1927),
        ("Good.Bye.Lenin.2003.German.mkv", "Good Bye, Lenin!", 2003),
        ("Run Lola Run (1998).mkv", "Lola rennt", 1998),
        ("Fack.ju.Goehte.2013.German.mkv", "Fack ju Göhte", 2013),
        ("Zweiohrkueken.2009.German.mkv", "Zweiohrküken", 2009),
        ("Der Schuh des Manitu (2001).avi", "Der Schuh des Manitu", 2001),
        ("Im Westen nichts Neues (2022).mkv", "Im Westen nichts Neues", 2022),
        ("Im.Westen.nichts.Neues.1930.German.mkv", "Im Westen nichts Neues", 1930),
        ("The Shawshank Redemption (1994).mkv", "Die Verurteilten", 1994),
        ("Der.Pate.1972.German.DL.1080p.mkv", "Der Pate", 1972),
        ("Der.Pate.2.1974.German.DL.1080p.mkv", "Der Pate 2", 1974),
        ("Schindlers Liste (1993).mkv", "Schindlers Liste", 1993),
        ("Up (2009).mkv", "Oben", 2009),
        ("Spirited.Away.2001.1080p.mkv", "Chihiros Reise ins Zauberland", 2001),
        ("Oldboy (2003).mkv", "Oldboy", 2003),
        ("Oldboy.2013.1080p.mkv", "Oldboy", 2013),
        ("Ghostbusters (1984).mkv", "Ghostbusters - Die Geisterjäger", 1984),
        ("Tatsächlich Liebe (2003).mkv", "Tatsächlich... Liebe", 2003),
        ("Sieben (1995).mkv", "Se7en", 1995),
        ("300.2007.German.mkv", "300", 2007),
        ("8 Mile (2002).mkv", "8 Mile", 2002),
        ("The.Dark.Knight.2008.German.DL.2160p.mkv", "The Dark Knight", 2008),
        ("Es (2017).mkv", "Es", 2017),
        ("Halloween (1978).mkv", "Halloween - Die Nacht des Grauens", 1978),
        ("Halloween.2018.German.mkv", "Halloween", 2018),
        ("Dark - S01E01 - Geheimnisse.mkv", "Dark", 2017),
        ("dark.s01e02.german.1080p.web.h264-grp.mkv", "Dark", 2017),
        ("Doctor Who (2005) - S01E01.mkv", "Doctor Who", 2005),
        ("Doctor.Who.1963.S01E01.mkv", "Doctor Who", 1963),
        ("The.100.S02E05.mkv", "The 100", 2014),
        ("1923.S01E01.mkv", "1923", 2022),
        ("Breaking Bad 1x01.avi", "Breaking Bad", 2008),
        ("Game.of.Thrones.S01E01.German.mkv", "Game of Thrones - Das Lied von Eis und Feuer", 2011),
        ("How I Met Your Mother - 3x07.avi", "How I Met Your Mother", 2005),
        ("Money.Heist.S01E01.mkv", "Haus des Geldes", 2017),
        ("Haus des Geldes Staffel 1 Folge 2.mkv", "Haus des Geldes", 2017),
        ("Der Tatortreiniger S01E01-E02.mkv", "Der Tatortreiniger", 2011),
        ("The.Simpsons.S05E10.mkv", "Die Simpsons", 1989),
        ("Star Trek - Picard - S01E01.mkv", "Star Trek: Picard", 2020),
        ("Greys.Anatomy.S03E04.mkv", "Grey's Anatomy", 2005),
        ("Law.and.Order.S02E03.mkv", "Law & Order", 1990),
        ("24.S01E01.mkv", "24", 2001),
        ("SWAT.2017.S01E01.mkv", "S.W.A.T.", 2017),
        ("Das.Boot.S01E01.mkv", "Das Boot", 2018),
        ("NCIS.S05E01.mkv", "Navy CIS", 2003),
    ]

    /// Unklar oder falsch geschrieben: dürfen gelb oder rot sein, aber nie grün.
    static let unclear: [String] = [
        "Heat.mkv", "Der König der Löwen.mkv", "Oldboy.German.1080p.mkv", "Halloween.mkv", "Im Westen nichts Neues.mkv",
        "Ghostbusters.mkv", "Mr. & Mrs. Smith.mkv", "Heat (1996).mkv", "Inceptoin (2010).mkv", "Interstelar.2014.German.mkv",
        "Der Pate 3 (1990).mkv", "Matrix 4 (2021).mkv", "Gibt es nicht (2020).mkv", "Urlaub Sommer.mkv", "Alien 5 (2030).mkv",
        "Doctor.Who.S01E01.mkv", "Battlestar.Galactica.S01E01.mkv", "Dark.Matter.S01E01.mkv", "S.W.A.T.S01E01.mkv",
        "The.Office.S01E01.mkv", "Breaking Bed S01E01.mkv", "Dark S12E01.mkv", "Dark S01E99.mkv",
        "Dark (2020) - S01E01.mkv", "Star Trek S99E01.mkv", "Dune Part Three (2026).mkv", "Es (1990).mkv",
    ]

    private static func proposal(_ file: String) async throws -> Proposal {
        try await Resolver(movies: Catalog.movies, series: Catalog.series).proposal(for: .init(
            name: file, parsed: NameParser.parse(fileName: file),
            media: MediaDetails(width: 1920, height: 1080, audio: [.init(channels: 6, language: "de")])))
    }

    @Test func eindeutigeNamen() async throws {
        #expect(Self.clear.count + Self.unclear.count >= 100)
        var misses: [String] = []
        for (file, title, year) in Self.clear {
            let result = try await Self.proposal(file)
            let isRight = result.chosen?.displayTitle == title && result.chosen?.year == year
            let isGreen = result.status == .certain || result.status == .alreadyCorrect
            if isGreen && !isRight { Issue.record("Falscher Treffer ist grün: \(file) → \(result.newName ?? "-")") }
            if !(isGreen && isRight) { misses.append("\(file) → \(result.chosen?.displayTitle ?? "-") \(result.status) \(result.notes)") }
        }
        let rate = 1 - Double(misses.count) / Double(Self.clear.count)
        #expect(rate >= 0.95, "Nur \(rate): \(misses.joined(separator: "\n"))")
        print("Trefferquote \(Self.clear.count - misses.count) von \(Self.clear.count)", misses)
    }

    @Test(arguments: unclear) func unklareNamenSindNieGruen(file: String) async throws {
        let result = try await Self.proposal(file)
        #expect(result.status == .uncertain || result.status == .none, "\(result.newName ?? "-")")
    }
}
