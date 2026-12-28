#if DEBUG
import Providers

/// Feste Beispieldaten für Oberflächentests, ohne Internet und Schlüssel.
struct DemoProvider: MovieProvider, SeriesProvider {
    let provider = ProviderID.tmdb
    private static let movies = [
        TitleDetails(provider: .tmdb, id: "1", germanTitle: "Dune", originalTitle: "Dune: Part One", year: 2021),
        TitleDetails(provider: .tmdb, id: "2", germanTitle: "Oldboy", originalTitle: "올드보이", year: 2003),
        TitleDetails(provider: .tmdb, id: "3", germanTitle: "Oldboy", originalTitle: "Oldboy", year: 2013),
    ]
    private static let shows = [
        TitleDetails(provider: .tmdb, id: "4", germanTitle: "Dark", originalTitle: "Dark", year: 2017),
        TitleDetails(provider: .tmdb, id: "5", germanTitle: "Winden", originalTitle: "Winden", year: 2020),
    ]

    private func page(_ titles: [TitleDetails], _ query: String) -> SearchPage {
        SearchPage(results: titles.filter { $0.displayTitle.lowercased().contains(query.lowercased()) }.map {
            TitleSummary(provider: .tmdb, id: $0.id, title: $0.displayTitle, originalTitle: $0.originalTitle, year: $0.year)
        }, hasMore: false)
    }

    func searchMovies(_ query: String, year: Int?, page: Int) async throws -> SearchPage {
        self.page(Self.movies.filter { year == nil || $0.year == year }, query)
    }

    func movie(id: String) async throws -> TitleDetails {
        guard let movie = Self.movies.first(where: { $0.id == id }) else { throw ProviderError.notFound }
        return movie
    }

    func searchSeries(_ query: String, year: Int?, page: Int) async throws -> SearchPage { self.page(Self.shows, query) }
    func seasons(of series: TitleDetails) async throws -> [Int] { [1, 2, 3] }
    func series(id: String) async throws -> TitleDetails {
        guard let show = Self.shows.first(where: { $0.id == id }) else { throw ProviderError.notFound }
        return show
    }
    func episodes(of series: TitleDetails, season: Int) async throws -> [EpisodeInfo] {
        ["Geheimnisse", "Lügen", "Gestern und heute", "Doppelleben", "Wahrheiten", "Sic Mundus Creatus Est",
         "Kreuzwege", "Was man sät, das wird man ernten", "Alles ist jetzt", "Alpha und Omega"]
            .enumerated().map { EpisodeInfo(number: $0 + 1, title: $1) }
    }
}
#endif
