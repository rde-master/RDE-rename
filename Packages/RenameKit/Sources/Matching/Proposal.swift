import Providers

/// Vorschlag für eine Datei, wie ihn die Vorschau zeigt.
public struct Proposal: Equatable, Sendable {
    public enum Status: Equatable, Sendable, CaseIterable {
        case alreadyCorrect, certain, uncertain, none
    }

    /// Gründe, warum ein Vorschlag nicht grün ist.
    public enum Note: Equatable, Sendable {
        case similarTitle
        case severalMatches
        case placeholderTitle
        case unreadableMedia
        case missingYear
        case episodeNotFound
        case noMatch
        case nameNotUnderstood
        /// Ein Ersatzanbieter sprang ein, weil TMDB nicht antwortete. Der Titel ist womöglich nicht deutsch.
        case withoutTMDB
    }

    public var status: Status
    public var newName: String?
    public var notes: [Note]
    public var chosen: TitleDetails?
    /// Alle Treffer zur Auswahl, einschließlich `chosen`.
    public var choices: [TitleDetails]
    /// Warum TMDB nicht antwortete, falls ein Ersatzanbieter eingesprungen ist.
    public var problem: ProviderError?

    public init(status: Status, newName: String? = nil, notes: [Note] = [], chosen: TitleDetails? = nil,
                choices: [TitleDetails] = []) {
        self.status = status
        self.newName = newName
        self.notes = notes
        self.chosen = chosen
        self.choices = choices
    }
}
