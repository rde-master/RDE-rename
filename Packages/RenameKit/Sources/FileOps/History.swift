import Foundation
import Storage

/// Ein Vorgang im Verlauf.
public struct HistoryEntry: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case createFolder, folder, file }
    public enum State: String, Sendable {
        /// Angekündigt, Ausgang noch offen.
        case pending
        case done
        case failed
        /// Rückgängigmachen angekündigt, Ausgang noch offen.
        case undoing
        case undone
    }

    public var id: Int64
    public var run: Int64
    public var kind: Kind
    public var state: State
    /// Heutige Pfade; sie wandern mit, wenn ein Ordner darüber umbenannt wird.
    public var source: String
    public var target: String
    /// Pfade zum Zeitpunkt des Durchgangs, für die Anzeige.
    public var shownSource: String
    public var shownTarget: String
    public var size: Int64
    public var modified: Double
    /// Laufwerk des ursprünglichen Orts.
    public var volume: String
    /// Laufwerk des Ziels; weicht nur beim Verschieben ab.
    public var targetVolume: String
    var temporary: String?

    /// Zwischen Laufwerken wird kopiert, geprüft und dann das Original gelöscht.
    var isCopy: Bool { kind == .file && volume != targetVolume }
    /// Die Datei liegt jetzt in einem anderen Ordner.
    public var changesFolder: Bool { Path.parent(shownSource) != Path.parent(shownTarget) }
}

public struct HistoryRun: Equatable, Sendable, Identifiable {
    public var id: Int64
    public var date: Date
    public var entries: [HistoryEntry]

    public var fileCount: Int { entries.count { $0.kind == .file && ($0.state == .done || $0.state == .undone) } }
    public var folderCount: Int { entries.count { $0.kind == .folder && ($0.state == .done || $0.state == .undone) } }
    /// Neu angelegte Ordner allein zählen nicht: Sie bleiben, solange etwas darin liegt.
    public var canUndo: Bool { entries.contains { $0.kind != .createFolder && $0.state == .done } }
}

/// Speichert jeden Vorgang vor der Änderung. Gehört dem `Renamer`.
final class History {
    private let database: Database

    init(url: URL) throws {
        database = try Database(url: url)
        try database.run("PRAGMA synchronous = FULL")
        try database.run("CREATE TABLE IF NOT EXISTS runs (id INTEGER PRIMARY KEY AUTOINCREMENT, date REAL NOT NULL)")
        try database.run("""
            CREATE TABLE IF NOT EXISTS entries (
                id INTEGER PRIMARY KEY AUTOINCREMENT, run INTEGER NOT NULL REFERENCES runs(id), kind TEXT NOT NULL,
                state TEXT NOT NULL, source TEXT NOT NULL, target TEXT NOT NULL, shown_source TEXT NOT NULL,
                shown_target TEXT NOT NULL, size INTEGER NOT NULL, modified REAL NOT NULL, volume TEXT NOT NULL,
                temporary TEXT)
            """)
        // Seit Version 1.1.0; ältere Einträge blieben immer auf einem Laufwerk.
        if try !database.run("PRAGMA table_info(entries)").contains(where: { $0[1].text == "target_volume" }) {
            try database.run("ALTER TABLE entries ADD COLUMN target_volume TEXT")
        }
        try database.run("CREATE INDEX IF NOT EXISTS entries_run ON entries(run)")
        try database.run("CREATE INDEX IF NOT EXISTS entries_state ON entries(state)")
    }

    func beginRun() throws -> Int64 {
        try database.run("INSERT INTO runs (date) VALUES (?)", [.real(Date().timeIntervalSince1970)])
        return database.lastInsertedID
    }

    /// Ein Durchgang ohne jeden Vorgang soll nicht im Verlauf stehen.
    func removeIfEmpty(run: Int64) throws -> Bool {
        guard try database.run("SELECT 1 FROM entries WHERE run = ? LIMIT 1", [.integer(run)]).isEmpty else { return false }
        try database.run("DELETE FROM runs WHERE id = ?", [.integer(run)])
        return true
    }

    func announce(run: Int64, kind: HistoryEntry.Kind, source: String, target: String, shownSource: String,
                  shownTarget: String, status: FileStatus?, volume: String, targetVolume: String) throws -> HistoryEntry {
        var entry = HistoryEntry(id: 0, run: run, kind: kind, state: .pending, source: source, target: target,
                                 shownSource: shownSource, shownTarget: shownTarget, size: status?.size ?? 0,
                                 modified: status?.modified ?? 0, volume: volume, targetVolume: targetVolume)
        try database.run("""
            INSERT INTO entries (run, kind, state, source, target, shown_source, shown_target, size, modified, volume,
                                 target_volume)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """, [.integer(run), .text(kind.rawValue), .text(entry.state.rawValue), .text(source), .text(target),
                  .text(shownSource), .text(shownTarget), .integer(entry.size), .real(entry.modified), .text(volume), .text(targetVolume)])
        entry.id = database.lastInsertedID
        return entry
    }

    func set(_ state: HistoryEntry.State, for entry: HistoryEntry) throws {
        try database.run("UPDATE entries SET state = ?, temporary = NULL WHERE id = ?", [.text(state.rawValue), .integer(entry.id)])
    }

    /// Ein angehaltener Vorgang hat nichts verändert und soll nicht im Verlauf stehen.
    func remove(_ entry: HistoryEntry) throws {
        try database.run("DELETE FROM entries WHERE id = ?", [.integer(entry.id)])
    }

    func setTemporary(_ path: String, for entry: HistoryEntry) throws {
        try database.run("UPDATE entries SET temporary = ? WHERE id = ?", [.text(path), .integer(entry.id)])
    }

    /// Schließt eine Ordnerumbenennung ab und zieht die Pfade aller anderen Vorgänge nach.
    func finishFolder(_ entry: HistoryEntry, state: HistoryEntry.State) throws {
        let (from, to) = state == .done ? (entry.source, entry.target) : (entry.target, entry.source)
        try database.transaction {
            try set(state, for: entry)
            for other in try load("WHERE state IN ('done', 'pending', 'undoing') AND id <> ?", [.integer(entry.id)]) {
                let source = Path.relocate(other.source, from: from, to: to)
                let target = Path.relocate(other.target, from: from, to: to)
                guard source != other.source || target != other.target else { continue }
                try database.run("UPDATE entries SET source = ?, target = ? WHERE id = ?",
                                 [.text(source), .text(target), .integer(other.id)])
            }
        }
    }

    func entry(_ id: Int64) throws -> HistoryEntry? { try load("WHERE id = ?", [.integer(id)]).first }
    func entries(run: Int64) throws -> [HistoryEntry] { try load("WHERE run = ? ORDER BY id", [.integer(run)]) }
    func open() throws -> [HistoryEntry] { try load("WHERE state IN ('pending', 'undoing') ORDER BY id", []) }

    func runs() throws -> [HistoryRun] {
        let entries = Dictionary(grouping: try load("ORDER BY id", []), by: \.run)
        return try database.run("SELECT id, date FROM runs ORDER BY id DESC").compactMap { row in
            guard let id = row[0].integer, let date = row[1].real, let entries = entries[id],
                  entries.contains(where: { $0.kind != .createFolder }) else { return nil }
            return HistoryRun(id: id, date: Date(timeIntervalSince1970: date), entries: entries)
        }
    }

    private func load(_ condition: String, _ values: [Database.Value]) throws -> [HistoryEntry] {
        try database.run("""
            SELECT id, run, kind, state, source, target, shown_source, shown_target, size, modified, volume, temporary,
                   target_volume
            FROM entries \(condition)
            """, values).compactMap { row in
            guard let id = row[0].integer, let run = row[1].integer, let kind = row[2].text.flatMap(HistoryEntry.Kind.init),
                  let state = row[3].text.flatMap(HistoryEntry.State.init), let source = row[4].text, let target = row[5].text,
                  let shownSource = row[6].text, let shownTarget = row[7].text, let size = row[8].integer,
                  let modified = row[9].real, let volume = row[10].text else { return nil }
            return HistoryEntry(id: id, run: run, kind: kind, state: state, source: source, target: target,
                                shownSource: shownSource, shownTarget: shownTarget, size: size, modified: modified,
                                volume: volume, targetVolume: row[12].text ?? volume, temporary: row[11].text)
        }
    }
}
