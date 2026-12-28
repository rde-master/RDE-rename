import Foundation
import Testing

@testable import Storage

@Suite struct DatabaseTests {
    @Test func speichertAlleTypenUndUebersteheNeustart() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "rde-db-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let values: [Database.Value] = [.integer(7), .real(1.5), .text("Lügen"), .blob(Data([0, 1, 2])), .null, .blob(Data())]
        do {
            let database = try Database(url: url)
            try database.run("CREATE TABLE t (a, b, c, d, e, f)")
            try database.run("INSERT INTO t VALUES (?, ?, ?, ?, ?, ?)", values)
        }
        #expect(try Database(url: url).run("SELECT * FROM t") == [values])
    }

    @Test func transaktionWirdZurueckgerollt() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "rde-db-\(UUID().uuidString).sqlite")
        defer { try? FileManager.default.removeItem(at: url) }
        let database = try Database(url: url)
        try database.run("CREATE TABLE t (a)")
        #expect(throws: DatabaseError.self) {
            try database.transaction {
                try database.run("INSERT INTO t VALUES (1)")
                try database.run("UNGÜLTIG")
            }
        }
        #expect(try database.run("SELECT * FROM t").isEmpty)
    }
}
