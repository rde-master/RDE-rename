import MediaProbe
import Parser

/// Deutsche Beschreibungen für die Tabelle.
extension MediaItem {
    var kindText: String {
        switch parsed {
        case .movie: "Film"
        case .episode: "Serie"
        case .unknown: "Unklar"
        }
    }

    var recognizedText: String {
        switch parsed {
        case .movie(let movie):
            return movie.year.map { "\(movie.title) (\($0))" } ?? movie.title
        case .episode(let episode):
            let title = episode.year.map { "\(episode.series) (\($0))" } ?? episode.series
            let numbers = episode.episodes.map(Self.twoDigits)
            let range = numbers.count > 1 ? "E\(numbers[0])-E\(numbers[numbers.count - 1])" : "E\(numbers[0])"
            return "\(title) – S\(Self.twoDigits(episode.season))\(range)"
        case .unknown(let reason):
            return switch reason {
            case .missingSeason: "Staffel fehlt"
            case .missingEpisode: "Folgennummer fehlt"
            case .missingSeries: "Serienname fehlt"
            case .dateOnly: "Nur ein Datum im Namen"
            case .emptyTitle: "Kein Titel erkennbar"
            }
        }
    }

    var analysisText: String {
        switch analysis {
        case .notNeeded: ""
        case .waiting: "Wird gelesen …"
        case .failed: "Nicht lesbar"
        case .done(let details):
            [details.resolution ?? "Auflösung unbekannt", details.channels.map { "\($0)ch" } ?? "Ton unbekannt"]
                .joined(separator: ", ")
        }
    }

    private static func twoDigits(_ number: Int) -> String {
        number < 10 ? "0\(number)" : "\(number)"
    }
}
