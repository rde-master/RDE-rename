import Foundation

@testable import Matching
@testable import Providers

/// Nachgebauter Anbieter mit eigenen Nummern. Sucht wie TMDB über Wortteile in
/// deutschem Titel, Originaltitel und alternativen Titeln.
struct Catalog: MovieProvider, SeriesProvider, IMDbFinder {
    static let pageSize = 20
    let provider: ProviderID
    let entries: [TitleDetails]
    /// Antwortet auf alles mit diesem Fehler.
    var problem: ProviderError?
    var seasons: [String: [EpisodeInfo]] = [:]

    init(_ lines: String, provider: ProviderID = .tmdb) {
        self.provider = provider
        // Deutscher Titel | Originaltitel | Jahr | Minuten | alternative Titel mit ; | IMDb-Nummer
        entries = lines.split(separator: "\n").enumerated().map { index, line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            return TitleDetails(provider: provider, id: "\(index + 1)", germanTitle: parts[0].isEmpty ? nil : parts[0],
                                originalTitle: parts[1].isEmpty ? parts[0] : parts[1],
                                alternativeTitles: parts.count > 4 ? parts[4].split(separator: ";").map(String.init) : [],
                                year: Int(parts[2]), runtimeMinutes: parts.count > 3 ? Int(parts[3]) : nil,
                                imdbID: parts.count > 5 ? parts[5] : nil)
        }
    }

    private func search(_ query: String, year: Int?, page: Int) throws -> SearchPage {
        if let problem { throw problem }
        let wanted = TitleComparison.words(query)
        let hits = entries.compactMap { entry -> (TitleDetails, Double)? in
            guard year == nil || entry.year == year else { return nil }
            let titles = [entry.displayTitle, entry.originalTitle] + entry.alternativeTitles
            let words = Set(titles.flatMap(TitleComparison.words))
            // Verzeiht einzelne Tippfehler, verlangt aber die Hälfte der Wörter.
            let matching = wanted.filter { word in
                words.contains { $0.hasPrefix(word) || (word.count > 3 && TitleComparison.similarity($0, word) >= 0.7) }
            }
            guard matching.count * 2 >= wanted.count, !matching.isEmpty else { return nil }
            return (entry, titles.map { TitleComparison.similarity($0, query) }.max() ?? 0)
        }.sorted { ($0.1, $1.0.id) > ($1.1, $0.0.id) }.map(\.0)
        let start = min((page - 1) * Self.pageSize, hits.count)
        let slice = hits[start..<min(start + Self.pageSize, hits.count)]
        return SearchPage(results: slice.map {
            TitleSummary(provider: provider, id: $0.id, title: $0.displayTitle, originalTitle: $0.originalTitle, year: $0.year)
        }, hasMore: start + Self.pageSize < hits.count)
    }

    private func entry(_ id: String) throws -> TitleDetails {
        if let problem { throw problem }
        guard let entry = entries.first(where: { $0.id == id }) else { throw ProviderError.notFound }
        return entry
    }

    func searchMovies(_ query: String, year: Int?, page: Int) async throws -> SearchPage { try search(query, year: year, page: page) }
    func movie(id: String) async throws -> TitleDetails { try entry(id) }
    func searchSeries(_ query: String, year: Int?, page: Int) async throws -> SearchPage { try search(query, year: year, page: page) }
    func find(imdbID: String) async throws -> IMDbMatch {
        if let problem { throw problem }
        guard let entry = entries.first(where: { $0.imdbID == imdbID }) else { return IMDbMatch() }
        // Serien stehen im Katalog ohne Laufzeit.
        return entry.runtimeMinutes ?? 0 > 0 ? IMDbMatch(movieID: entry.id) : IMDbMatch(seriesID: entry.id)
    }
    func seasons(of series: TitleDetails) async throws -> [Int] { [0, 1, 2] }
    func series(id: String) async throws -> TitleDetails { try entry(id) }
    func episodes(of series: TitleDetails, season: Int) async throws -> [EpisodeInfo] {
        if let problem { throw problem }
        if let known = seasons["\(series.displayTitle) \(season)"] { return known }
        return season <= 9 ? (1...24).map { EpisodeInfo(number: $0, title: "Titel \($0)") } : []
    }

    static let movies = Catalog("""
        Dune|Dune: Part One|2021|155
        Der Wüstenplanet|Dune|1984|137|Dune - Der Wüstenplanet
        Dune: Part Two||2024|167|Dune 2
        Blade Runner||1982|117
        Blade Runner 2049||2017|164
        1917||2019|119
        2012||2009|158
        2012: Doomsday||2008|85
        2001: Odyssee im Weltraum|2001: A Space Odyssey|1968|149
        Mission: Impossible||1996|110
        Mission: Impossible II||2000|123|Mission: Impossible 2
        Die fabelhafte Welt der Amélie|Le Fabuleux Destin d'Amélie Poulain|2001|122
        Türkisch für Anfänger||2012|109
        Das Boot||1981|149
        Der englische Patient|The English Patient|1996|162
        Der Herr der Ringe: Die Gefährten|The Lord of the Rings: The Fellowship of the Ring|2001|179
        Der Herr der Ringe: Die zwei Türme|The Lord of the Rings: The Two Towers|2002|179
        Der Herr der Ringe: Die Rückkehr des Königs|The Lord of the Rings: The Return of the King|2003|201
        Harry Potter und der Stein der Weisen|Harry Potter and the Philosopher's Stone|2001|152|Harry Potter and the Sorcerer's Stone
        Harry Potter und die Kammer des Schreckens|Harry Potter and the Chamber of Secrets|2002|161
        Stirb langsam|Die Hard|1988|132
        Stirb langsam 2|Die Hard 2|1990|124
        Der König der Löwen|The Lion King|1994|88
        Der König der Löwen|The Lion King|2019|118
        Alien - Das unheimliche Wesen aus einer fremden Welt|Alien|1979|117
        Aliens - Die Rückkehr|Aliens|1986|137
        Heat||1995|170
        Heat - Nick, der Killer|Heat|1986|101
        Inception||2010|148
        Interstellar||2014|169
        Matrix|The Matrix|1999|136
        Matrix Reloaded|The Matrix Reloaded|2003|138
        Star Wars: Episode IV - Eine neue Hoffnung|Star Wars|1977|121|Krieg der Sterne
        Star Wars: Episode I - Die dunkle Bedrohung|Star Wars: Episode I - The Phantom Menace|1999|136
        Wonder Woman||2017|141
        Wonder Woman 1984||2020|151
        (500) Days of Summer||2009|95
        Mr. & Mrs. Smith||2005|120
        Mr. & Mrs. Smith||1941|95
        Guardians of the Galaxy Vol. 2||2017|136
        Spider-Man: No Way Home||2021|148
        Spider-Man||2002|121
        Im Körper des Feindes|Face/Off|1997|139
        Ocean's Eleven||2001|117
        Frankie und seine Spießgesellen|Ocean's 11|1960|127
        Metropolis||1927|153
        Der Untergang||2004|155
        Good Bye, Lenin!||2003|121
        Lola rennt||1998|81|Run Lola Run
        Das Leben der Anderen||2006|137
        Fack ju Göhte||2013|119
        Keinohrhasen||2007|115
        Zweiohrküken||2009|124
        Der Schuh des Manitu||2001|87
        (T)Raumschiff Surprise - Periode 1||2004|87
        Im Westen nichts Neues||2022|148
        Im Westen nichts Neues|All Quiet on the Western Front|1930|133
        Die Verurteilten|The Shawshank Redemption|1994|142
        Der Pate|The Godfather|1972|175
        Der Pate 2|The Godfather Part II|1974|202
        Pulp Fiction||1994|154
        Fight Club||1999|139
        Schindlers Liste|Schindler's List|1993|195
        Findet Nemo|Finding Nemo|2003|100
        Oben|Up|2009|96
        Alles steht Kopf|Inside Out|2015|95
        Ziemlich beste Freunde|Intouchables|2011|113
        Chihiros Reise ins Zauberland|千と千尋の神隠し|2001|125|Spirited Away
        Parasite|기생충|2019|133
        Oldboy|올드보이|2003|120
        Oldboy||2013|104
        Ghostbusters - Die Geisterjäger|Ghostbusters|1984|107
        Ghostbusters||2016|117
        Tatsächlich... Liebe|Love Actually|2003|135
        Fluch der Karibik|Pirates of the Caribbean: The Curse of the Black Pearl|2003|143
        Se7en|Se7en|1995|127|Sieben
        8 Mile||2002|110
        300||2007|117
        The Dark Knight||2008|152
        The Dark Knight Rises||2012|165
        Joker||2019|122
        Es|It|2017|135
        Es Kapitel 2|It Chapter Two|2019|169
        Halloween||2018|106
        Halloween - Die Nacht des Grauens|Halloween|1978|91
        Halloween||2007|109
        """)

    static let series = Catalog("""
        Dark||2017
        Dark Matter||2015
        Dark Matter - Der Zeitenläufer|Dark Matter|2024
        Doctor Who||2005
        Doctor Who||1963
        Battlestar Galactica||2004
        Kampfstern Galactica|Battlestar Galactica|1978
        The 100||2014
        1923||2022
        1883||2021
        Breaking Bad||2008
        Better Call Saul||2015
        Game of Thrones - Das Lied von Eis und Feuer|Game of Thrones|2011
        House of the Dragon||2022
        How I Met Your Mother||2005
        How I Met Your Father||2022
        The Big Bang Theory||2007
        Haus des Geldes|La casa de papel|2017|0|Money Heist
        Tatort||1970
        Babylon Berlin||2017
        Der Tatortreiniger||2011
        Stranger Things||2016
        S.W.A.T.||2017
        S.W.A.T.||1975
        Die Simpsons|The Simpsons|1989
        Star Trek: Picard||2020
        Raumschiff Enterprise|Star Trek|1966
        Grey's Anatomy||2005|0|Grey's Anatomy - Die jungen Ärzte
        Law & Order||1990
        24||2001
        Sherlock||2010
        The Office||2005
        The Office||2001
        Das Boot||2018
        Navy CIS|NCIS|2003
        """)
}
