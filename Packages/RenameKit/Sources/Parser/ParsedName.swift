/// Ergebnis der Zerlegung eines Dateinamens.
public enum ParsedName: Equatable, Sendable {
    case movie(MovieName)
    case episode(EpisodeName)
    /// Die Datei gehört in die manuelle Zuordnung.
    case unknown(UnknownReason)
}

public struct MovieName: Equatable, Sendable {
    public var title: String
    public var year: Int?
    /// Das Jahr stand ohne Klammern im Namen und könnte zum Titel gehören
    /// (`Wonder.Woman.1984.German`).
    public var yearMayBelongToTitle: Bool

    public init(title: String, year: Int?, yearMayBelongToTitle: Bool = false) {
        self.title = title
        self.year = year
        self.yearMayBelongToTitle = yearMayBelongToTitle
    }
}

public struct EpisodeName: Equatable, Sendable {
    public var series: String
    public var year: Int?
    public var season: Int
    /// Aufsteigend, bei Doppelfolgen mehrere Einträge.
    public var episodes: [Int]

    public init(series: String, year: Int? = nil, season: Int, episodes: [Int]) {
        self.series = series
        self.year = year
        self.season = season
        self.episodes = episodes
    }
}

public enum UnknownReason: Equatable, Sendable {
    /// Folge erkannt, aber die Staffel ist unbekannt.
    case missingSeason
    /// Die Datei liegt in einem Staffelordner, hat aber keine erkennbare Folgennummer.
    case missingEpisode
    /// Staffel und Folge erkannt, aber kein Serienname.
    case missingSeries
    /// Nur ein Sendedatum im Namen.
    case dateOnly
    case emptyTitle
}
