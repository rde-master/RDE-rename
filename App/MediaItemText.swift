import Matching
import Parser
import Providers
import SwiftUI

/// Deutsche Beschreibungen für die Tabelle.
extension MediaItem {
    var kindText: String {
        switch parsed {
        case .movie: "Film"
        case .episode: "Serie"
        case .unknown: "Unklar"
        }
    }

    var statusText: String {
        switch state {
        case .reading: "Wird gelesen"
        case .searching: "Wird gesucht"
        case .failed: "Fehler"
        case .ready(let proposal): proposal.status.text
        }
    }

    var statusSymbol: String {
        switch state {
        case .reading, .searching: "hourglass"
        case .failed: "exclamationmark.octagon.fill"
        case .ready(let proposal): proposal.status.symbol
        }
    }

    var statusColor: Color {
        switch state {
        case .reading, .searching: .secondary
        case .failed: .red
        case .ready(let proposal): proposal.status.color
        }
    }

    /// Erklärt, warum eine Zeile nicht grün ist.
    var noteText: String? {
        switch state {
        case .reading, .searching: return nil
        case .failed(let error): return error.germanMessage
        case .ready(let proposal):
            if case .unknown(let reason) = parsed { return reason.text }
            return proposal.notes.isEmpty ? nil : proposal.notes.map(\.text).joined(separator: " ")
        }
    }
}

extension Proposal.Status {
    var text: String {
        switch self {
        case .alreadyCorrect: "Schon korrekt"
        case .certain: "Sicher"
        case .uncertain: "Unsicher"
        case .none: "Kein Treffer"
        }
    }

    var symbol: String {
        switch self {
        case .alreadyCorrect: "equal.circle"
        case .certain: "checkmark.circle.fill"
        case .uncertain: "questionmark.circle.fill"
        case .none: "xmark.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .alreadyCorrect: .secondary
        case .certain: .green
        case .uncertain: .yellow
        case .none: .red
        }
    }
}

extension Proposal.Note {
    var text: String {
        switch self {
        case .similarTitle: "Der Titel ist nur ähnlich."
        case .severalMatches: "Mehrere Titel heißen so."
        case .placeholderTitle: "Der Folgenname ist noch nicht bekannt."
        case .unreadableMedia: "Auflösung oder Tonkanäle waren nicht lesbar."
        case .missingYear: "Das Erscheinungsjahr fehlt."
        case .episodeNotFound: "Diese Folge gibt es bei der Serie nicht."
        case .noMatch: "Nichts Passendes gefunden."
        case .nameNotUnderstood: "Der Dateiname ist nicht verständlich."
        }
    }
}

extension UnknownReason {
    var text: String {
        switch self {
        case .missingSeason: "Die Staffel fehlt im Namen."
        case .missingEpisode: "Die Folgennummer fehlt im Namen."
        case .missingSeries: "Der Serienname fehlt."
        case .dateOnly: "Der Name enthält nur ein Datum."
        case .emptyTitle: "Kein Titel erkennbar."
        }
    }
}

extension TitleDetails {
    var menuText: String {
        let name = year.map { "\(displayTitle) (\($0))" } ?? displayTitle
        return originalTitle == displayTitle ? name : "\(name) – \(originalTitle)"
    }
}
