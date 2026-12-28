import Foundation

public struct RenameRequest: Equatable, Sendable {
    public struct Episode: Equatable, Sendable {
        /// Der erste Titel benennt einen neuen Serienordner, die übrigen dienen nur dem Wiedererkennen.
        public var seriesTitles: [String]
        public var year: Int?
        public var season: Int

        public init(seriesTitles: [String], year: Int?, season: Int) {
            self.seriesTitles = seriesTitles
            self.year = year
            self.season = season
        }
    }

    public var path: String
    public var newName: String
    /// `nil` bei Filmen.
    public var episode: Episode?
    /// Nur sichere Zeilen schlagen von sich aus eine Ordnerumbenennung vor.
    public var isCertain: Bool

    public init(path: String, newName: String, episode: Episode? = nil, isCertain: Bool = true) {
        self.path = path
        self.newName = newName
        self.episode = episode
        self.isCertain = isCertain
    }
}

/// Was mit jeder Datei und jedem Staffelordner geschehen soll.
public struct RenamePlan: Equatable, Sendable {
    public enum Conflict: Equatable, Sendable {
        /// Unter dem Zielnamen gibt es schon etwas.
        case targetExists
        /// Mehrere Dateien der Liste bekämen denselben Namen.
        case sameTarget
    }

    public enum Hint: Equatable, Sendable {
        /// Begleitdateien bleiben im alten Ordner zurück.
        case companionsStay(Int)
        /// `Staffel 1` und `Season 1` gibt es nebeneinander.
        case oldFolderStays(String)
    }

    public struct File: Equatable, Sendable {
        public var path: String
        public var target: String
        /// Ordner, der vorher umbenannt werden muss.
        public var needsFolder: String?
        public var conflict: Conflict?
        public var hints: [Hint] = []
        /// Name und Ordner stimmen schon, gegebenenfalls nach dem Umbenennen des Ordners.
        public var isUnchanged = false
        /// Die Datei wechselt den Ordner.
        public var changesFolder = false
    }

    public struct Folder: Equatable, Sendable, Identifiable {
        public var path: String
        public var target: String
        public var isSuggested: Bool
        public var id: String { path }
    }

    public var files: [String: File] = [:]
    /// Alle möglichen Ordnerumbenennungen, auch abgelehnte.
    public var folders: [Folder] = []
    public var acceptedFolders: Set<String> = []

    public init() {}

    /// Ordner zuerst, tief liegende vor höheren; danach die Dateien.
    public func steps(for selected: [String]) -> [RenameStep] {
        let folders = folders.filter { acceptedFolders.contains($0.path) }
            .sorted { ($0.path.count(where: { $0 == "/" }), $1.path) > ($1.path.count(where: { $0 == "/" }), $0.path) }
            .map { RenameStep(kind: .folder, source: $0.path, target: $0.target) }
        let files = selected.compactMap { files[$0] }.filter { $0.conflict == nil && !$0.isUnchanged }
            .map { RenameStep(kind: .file, source: $0.path, target: $0.target, needsFolder: $0.needsFolder) }
        return folders + files
    }
}

/// Ein Schritt eines Durchgangs, mit den Pfaden vor dem Durchgang.
public struct RenameStep: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case folder, file }

    public var kind: Kind
    public var source: String
    public var target: String
    public var needsFolder: String?

    public init(kind: Kind, source: String, target: String, needsFolder: String? = nil) {
        self.kind = kind
        self.source = source
        self.target = target
        self.needsFolder = needsFolder
    }
}
