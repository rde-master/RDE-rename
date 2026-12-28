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
        try database.run("CREATE TABLE IF NOT EXISTS uses (provider TEXT NOT NULL, day INTEGER NOT NULL, count INTEGER NOT NULL, PRIMARY KEY (provider, day))")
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

    /// Zählt eine Abfrage und liefert die Zahl des Tages. Übersteht Neustart und Leeren des Caches.
    func countUse(_ provider: ProviderID, day: Int) -> Int? {
        try? database.run("""
            INSERT INTO uses VALUES (?, ?, 1) ON CONFLICT (provider, day) DO UPDATE SET count = count + 1 RETURNING count
            """, [.text(provider.rawValue), .integer(Int64(day))]).first?.first?.integer.map(Int.init)
    }

    public func clear() throws {
        try database.run("DELETE FROM responses")
        try database.run("VACUUM")
    }
}

/// Begrenzt die Abfragen je Tag.
actor DailyQuota {
    private let provider: ProviderID
    private let limit: Int
    private let store: ResponseCache?
    private let now: @Sendable () -> Date
    private var day = 0
    private var count = 0

    init(_ provider: ProviderID, limit: Int, store: ResponseCache?, now: @escaping @Sendable () -> Date = { .now }) {
        self.provider = provider
        self.limit = limit
        self.store = store
        self.now = now
    }

    func use() async throws {
        let today = Int(now().timeIntervalSince1970 / 86400)
        if today != day { (day, count) = (today, 0) }
        count += 1
        let stored = await store?.countUse(provider, day: today) ?? 0
        guard max(count, stored) <= limit else { throw ProviderError.limitReached(provider) }
    }
}
