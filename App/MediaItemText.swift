import FileOps
import Foundation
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

    private var isBlocked: Bool { conflict != nil || renameProblem != nil }

    var statusText: String {
        if conflict != nil { return "Konflikt" }
        if renameProblem != nil { return "Fehler" }
        return switch state {
        case .reading: "Wird gelesen"
        case .searching: "Wird gesucht"
        case .failed: "Fehler"
        case .ready(let proposal): (status ?? proposal.status).text
        }
    }

    var statusSymbol: String {
        if isBlocked { return "exclamationmark.octagon.fill" }
        return switch state {
        case .reading, .searching: "hourglass"
        case .failed: "exclamationmark.octagon.fill"
        case .ready(let proposal): (status ?? proposal.status).symbol
        }
    }

    var statusColor: Color {
        if isBlocked { return .red }
        return switch state {
        case .reading, .searching: .secondary
        case .failed: .red
        case .ready(let proposal): (status ?? proposal.status).color
        }
    }

    /// Erklärt, warum eine Zeile nicht grün ist.
    var noteText: String? {
        switch state {
        case .reading, .searching: return nil
        case .failed(let error): return error.germanMessage
        case .ready(let proposal):
            if case .unknown(let reason) = parsed { return reason.text }
            let texts = [conflict?.text, renameProblem?.text].compactMap { $0 }
                + (needsNewSeries && conflict == nil ? ["Bitte bestätigen."] : [])
                + proposal.notes.map(\.text) + (plan?.hints ?? []).map(\.text)
            return texts.isEmpty ? nil : texts.joined(separator: " ")
        }
    }

    /// Neuer Name, bei einem Ordnerwechsel mit dem Weg ab dem gemeinsamen Ordner.
    var newNameText: String? {
        guard let plan, plan.changesFolder, plan.destination == nil else { return proposal?.newName }
        let old = plan.path.split(separator: "/").dropLast()
        let new = plan.target.split(separator: "/")
        let common = zip(old, new).prefix { $0 == $1 }.count
        return new.dropFirst(common).joined(separator: "/")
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
        case .withoutTMDB: "TMDB hat nicht geantwortet, der Titel ist womöglich nicht deutsch."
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

extension RenamePlan.Conflict {
    var text: String {
        switch self {
        case .targetExists: "Diesen Namen gibt es dort schon."
        case .noDestination: "Dafür ist noch kein Ablageordner festgelegt."
        case .destinationUnavailable: "Der Ablageordner ist gerade nicht erreichbar."
        case .sameTarget: "Mehrere Dateien bekämen denselben Namen."
        }
    }
}

extension RenamePlan.Hint {
    var text: String {
        switch self {
        case .companionsStay(1): "1 Begleitdatei bleibt im alten Ordner."
        case .companionsStay(let count): "\(count) Begleitdateien bleiben im alten Ordner."
        case .oldFolderStays(let name): "Der Ordner „\(name)“ bleibt mit dem Rest bestehen."
        }
    }
}

extension RenameReport.Stop {
    var text: String {
        switch self {
        case .connectionLost: "Das Laufwerk ist nicht mehr erreichbar."
        case .cancelled: "Angehalten."
        case .historyUnavailable: "Der Verlauf lässt sich nicht speichern. Ohne ihn wird nichts umbenannt."
        }
    }
}

extension RenameProblem {
    var text: String {
        switch self {
        case .folderNotRenamed: "Der Staffelordner ließ sich nicht umbenennen."
        case .changed: "Die Datei wurde inzwischen verändert."
        case .oldFolderMissing: "Den ursprünglichen Ordner gibt es nicht mehr."
        case .file(let error):
            switch error {
            case .exists: "Der Name ist schon belegt."
            case .missing: "Die Datei ist nicht mehr da."
            case .notEmpty: "Der Ordner ist nicht leer."
            case .differentVolume: "Das Ziel liegt auf einem anderen Laufwerk."
            case .denied: "Keine Berechtigung."
            case .nameTooLong: "Der Name ist zu lang."
            case .noSpace: "Auf dem Ziellaufwerk ist nicht genug Platz."
            case .copyDiffers: "Die Kopie stimmte nicht mit dem Original überein. Das Original ist unverändert."
            case .cancelled: "Angehalten."
            case .connectionLost: "Das Laufwerk ist nicht mehr erreichbar."
            case .other(let code): "Fehler \(code): \(String(cString: strerror(code)))"
            }
        }
    }
}
