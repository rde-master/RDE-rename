import Foundation
import Storage

/// Merkt sich Antworten der Anbieter 30 Tage lang. Ein defekter Cache stört nie die Suche.
public actor ResponseCache {
    static let lifetime: TimeInterval = 30 * 24 * 60 * 60

    private let database: Database
    private let now: @Sendable () -> Date

    public init(url: URL, now: @escaping @Sendable () -> Date = { .now }) throws {
        self.now = now
        database = try Database(url: url)
        try database.run("CREATE TABLE IF NOT EXISTS responses (key TEXT PRIMARY KEY, body BLOB NOT NULL, stored REAL NOT NULL)")
        try database.run("DELETE FROM responses WHERE stored < ?",
                         [.real(now().timeIntervalSince1970 - Self.lifetime)])
    }

    func data(for key: String) -> Data? {
        let oldest = now().timeIntervalSince1970 - Self.lifetime
        return try? database.run("SELECT body FROM responses WHERE key = ? AND stored >= ?", [.text(key), .real(oldest)])
            .first?.first?.blob
    }

    func store(_ data: Data, for key: String) {
        _ = try? database.run("INSERT OR REPLACE INTO responses VALUES (?, ?, ?)",
                              [.text(key), .blob(data), .real(now().timeIntervalSince1970)])
    }

    public func clear() throws {
        try database.run("DELETE FROM responses")
        try database.run("VACUUM")
    }
}
