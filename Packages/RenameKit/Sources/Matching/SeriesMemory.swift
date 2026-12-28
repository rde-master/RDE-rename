import Foundation
import Parser
import Providers
import Storage

/// Merkt sich, welche Serie der Nutzer einem Seriennamen zugeordnet hat.
public actor SeriesMemory {
    public struct Entry: Equatable, Sendable, Identifiable {
        /// Vergleichsform des Namens aus dem Dateinamen.
        public let id: String
        public let name: String
        public let provider: ProviderID
        public let titleID: String
        public let title: String
        public let year: Int?
    }

    private let database: Database

    public init(url: URL) throws {
        database = try Database(url: url)
        try database.run("""
            CREATE TABLE IF NOT EXISTS series (
                key TEXT PRIMARY KEY, name TEXT NOT NULL, provider TEXT NOT NULL, title_id TEXT NOT NULL,
                title TEXT NOT NULL, year INTEGER)
            """)
    }

    /// Gleich für alle Dateien derselben Serie; das Jahr trennt gleichnamige Serien.
    public static func key(_ name: EpisodeName) -> String {
        TitleComparison.words(name.series).joined() + (name.year.map { " \($0)" } ?? "")
    }

    public func entry(for name: EpisodeName) -> Entry? {
        (try? load("WHERE key = ?", [.text(Self.key(name))]))?.first
    }

    public func entries() -> [Entry] { (try? load("ORDER BY name", [])) ?? [] }

    public func remember(_ title: TitleDetails, for name: EpisodeName) throws {
        let key = Self.key(name)
        guard !key.isEmpty else { return }
        let shown = name.series + (name.year.map { " (\($0))" } ?? "")
        try database.run("INSERT OR REPLACE INTO series VALUES (?, ?, ?, ?, ?, ?)",
                         [.text(key), .text(shown), .text(title.provider.rawValue), .text(title.id),
                          .text(title.displayTitle), title.year.map { .integer(Int64($0)) } ?? .null])
    }

    public func forget(_ id: Entry.ID) throws {
        try database.run("DELETE FROM series WHERE key = ?", [.text(id)])
    }

    private func load(_ condition: String, _ values: [Database.Value]) throws -> [Entry] {
        try database.run("SELECT key, name, provider, title_id, title, year FROM series \(condition)", values).compactMap { row in
            guard let key = row[0].text, let name = row[1].text, let provider = row[2].text.flatMap(ProviderID.init),
                  let titleID = row[3].text, let title = row[4].text else { return nil }
            return Entry(id: key, name: name, provider: provider, titleID: titleID, title: title, year: row[5].integer.map(Int.init))
        }
    }
}
