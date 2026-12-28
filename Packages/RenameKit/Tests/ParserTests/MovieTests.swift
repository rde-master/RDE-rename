import Testing

@testable import Parser

@Suite struct MovieTests {
    @Test(arguments: [
        // Pflichtfälle aus Plan.md, Abschnitt 5
        ("1917 (2019).mkv", "1917", 2019),
        ("2012 (2009).mkv", "2012", 2009),
        ("Blade Runner 2049 (2017).mkv", "Blade Runner 2049", 2017),
        ("Blade.Runner.2049.2017.German.DL.1080p.BluRay.x264-GRP.mkv", "Blade Runner 2049", 2017),
        ("Die fabelhafte Welt der Amélie (2001).mkv", "Die fabelhafte Welt der Amélie", 2001),
        ("Fluch.der.Dämonen.2011.German.1080p.mkv", "Fluch der Dämonen", 2011),
        ("Fluch.der.Daemonen.2011.German.1080p.mkv", "Fluch der Daemonen", 2011),
        ("Dune (2021) [2160p, 8ch].mkv", "Dune", 2021),
        ("Mission - Impossible (1996) [1080p, 6ch].mkv", "Mission - Impossible", 1996),
        ("Dune (2021) [1080p].mkv", "Dune", 2021),
        // Weitere
        ("1917.2019.German.DL.2160p.UHD.BluRay.x265-GRP.mkv", "1917", 2019),
        ("2001.A.Space.Odyssey.1968.1080p.mkv", "2001 A Space Odyssey", 1968),
        ("The.English.Patient.1996.German.DL.1080p.mkv", "The English Patient", 1996),
        ("Das_Boot_1981_German_1080p.mkv", "Das Boot", 1981),
        ("(500) Days of Summer (2009).mkv", "(500) Days of Summer", 2009),
        ("Mr. & Mrs. Smith (2005).mkv", "Mr. & Mrs. Smith", 2005),
        ("Guardians of the Galaxy Vol. 2 (2017).mkv", "Guardians of the Galaxy Vol. 2", 2017),
        ("Star.Wars.Episode.1.Die.dunkle.Bedrohung.1999.German.mkv", "Star Wars Episode 1 Die dunkle Bedrohung", 1999),
        ("Star Wars Episode 4 (1977).mkv", "Star Wars Episode 4", 1977),
        ("Metropolis.1927.mkv", "Metropolis", 1927),
    ])
    func titelUndJahr(file: String, title: String, year: Int) {
        guard case .movie(let movie) = NameParser.parse(fileName: file) else {
            Issue.record("Kein Film: \(file)")
            return
        }
        #expect(movie.title == title)
        #expect(movie.year == year)
    }

    @Test(arguments: [
        ("2012.German.1080p.BluRay.mkv", "2012"),
        ("Blade Runner 2049.mkv", "Blade Runner 2049"),
        ("The.English.Patient.German.DL.1080p.mkv", "The English Patient"),
        ("The German Doctor.mkv", "The German Doctor"),
        ("Heat.German.AC3.DVDRip.XviD-GRP.avi", "Heat"),
        ("Inception.1080p.WEB-DL.DDP5.1.H.264-GRP.mkv", "Inception"),
        ("Alien.mkv", "Alien"),
    ])
    func ohneJahr(file: String, title: String) {
        #expect(NameParser.parse(fileName: file) == .movie(MovieName(title: title, year: nil)))
    }

    @Test func jahrOhneKlammernIstNichtSicher() {
        #expect(NameParser.parse(fileName: "Wonder.Woman.1984.German.1080p.mkv")
            == .movie(MovieName(title: "Wonder Woman", year: 1984, yearMayBelongToTitle: true)))
        #expect(NameParser.parse(fileName: "Heat (1995).mkv")
            == .movie(MovieName(title: "Heat", year: 1995, yearMayBelongToTitle: false)))
    }

    @Test func zerlegteUmlauteWerdenZusammengefasst() {
        let decomposed = "Türkisch für Anfänger (2012).mkv".decomposedStringWithCanonicalMapping
        guard case .movie(let movie) = NameParser.parse(fileName: decomposed) else {
            Issue.record("Kein Film")
            return
        }
        #expect(Array(movie.title.unicodeScalars) == Array("Türkisch für Anfänger".precomposedStringWithCanonicalMapping.unicodeScalars))
    }

    @Test func leererTitel() {
        #expect(NameParser.parse(fileName: "[1080p].mkv") == .unknown(.emptyTitle))
    }
}
