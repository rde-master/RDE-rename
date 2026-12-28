import Foundation
import Testing

@testable import FileOps

/// Trennt mitten im Durchgang ein echtes Laufwerk, hier ein kleines Abbild statt eines NAS.
@Suite struct DiskImageTests {
    private let base = FileManager.default.temporaryDirectory.appending(path: "rde-abbild-\(UUID().uuidString)")
    private let name = "RDE\(UUID().uuidString.prefix(8))"
    private var volume: String { "/Volumes/\(name)" }
    private var image: String { base.appending(path: "nas.dmg").path }

    @discardableResult
    private func hdiutil(_ arguments: String...) throws -> Int32 {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/hdiutil")
        process.arguments = arguments + ["-quiet"]
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus
    }

    /// Trennt das Laufwerk vor dem zweiten Umbenennen.
    private struct Unplugging: FileSystem {
        let local = LocalFileSystem()
        let trigger: String
        let unplug: @Sendable () -> Void

        func status(_ path: String) throws(FileError) -> FileStatus? { try local.status(path) }
        func names(in folder: String) throws(FileError) -> [String] { try local.names(in: folder) }
        func rename(_ path: String, to target: String) throws(FileError) {
            if path.hasSuffix(trigger) { unplug() }
            try local.rename(path, to: target)
        }
        func copy(_ path: String, to target: String, progress: (Double) -> Bool) throws(FileError) {
            try local.copy(path, to: target) { share in
                if path.hasSuffix(trigger) && share > 0.2 { unplug() }
                return progress(share)
            }
        }
        func removeFile(_ path: String) throws(FileError) { try local.removeFile(path) }
        func createFolder(_ path: String) throws(FileError) { try local.createFolder(path) }
        func removeFolder(_ path: String) throws(FileError) { try local.removeFolder(path) }
        func volume(of path: String) -> String? { local.volume(of: path) }
        func isConnected(volume: String) -> Bool { local.isConnected(volume: volume) }
    }

    // Auf dem ersten Dateisystem sind „a“ und „A“ verschieden, auf dem zweiten gleich.
    @Test(arguments: ["Case-sensitive APFS", "ExFAT"]) func laufwerkVerschwindet(format: String) async throws {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer {
            _ = try? hdiutil("detach", volume, "-force")
            try? FileManager.default.removeItem(at: base)
        }
        try #require(try hdiutil("create", image, "-size", "8m", "-fs", format, "-volname", name) == 0)
        try #require(try hdiutil("attach", image, "-nobrowse") == 0)
        let volume = volume
        for file in ["a.mkv", "b.mkv", "ä.mkv"] { try Data(file.utf8).write(to: URL(filePath: "\(volume)/\(file)")) }

        let steps = [("a.mkv", "A.mkv"), ("b.mkv", "Dark/Season 1/ü.mkv"), ("ä.mkv", "ö.mkv")].map {
            RenameStep(kind: .file, source: "\(volume)/\($0.0)", target: "\(volume)/\($0.1)")
        }
        let files = Unplugging(trigger: "/b.mkv") { [self] in _ = try? hdiutil("detach", volume, "-force") }
        let renamer = Renamer(historyURL: base.appending(path: "verlauf.sqlite"), files: files)
        let first = await renamer.rename(steps)
        #expect(first.stop == .connectionLost && first.failed.isEmpty)
        #expect(first.renamed.count == 1 && first.remaining.count == 2)
        let still = await renamer.rename(first.remaining, continuing: first.run)
        #expect(still.stop == .connectionLost && still.failed.isEmpty)

        try #require(try hdiutil("attach", image, "-nobrowse") == 0)
        // Ein neuer Umbenenner trennt nicht noch einmal und kennt nur den Verlauf.
        let fresh = Renamer(historyURL: base.appending(path: "verlauf.sqlite"))
        let last = await fresh.rename(still.remaining, continuing: still.run)
        #expect(last.stop == nil && last.failed.isEmpty)
        #expect(FileManager.default.fileExists(atPath: "\(volume)/Dark/Season 1/ü.mkv"))
        let undo = await fresh.undo(run: try #require(last.run))
        #expect(undo.failed.isEmpty && undo.stop == nil)
        let names = try LocalFileSystem().names(in: volume).filter { !$0.hasPrefix(".") }
        #expect(names.sorted() == ["a.mkv", "b.mkv", "ä.mkv"])
    }

    /// Verschiebt vom Mac auf ein anderes Laufwerk, das mitten im Kopieren verschwindet, und wieder zurück.
    @Test(arguments: ["APFS", "ExFAT"]) func verschiebenAufAnderesLaufwerk(format: String) async throws {
        let source = base.appending(path: "Mac")
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        defer {
            _ = try? hdiutil("detach", volume, "-force")
            try? FileManager.default.removeItem(at: base)
        }
        try #require(try hdiutil("create", image, "-size", "120m", "-fs", format, "-volname", name) == 0)
        try #require(try hdiutil("attach", image, "-nobrowse") == 0)
        let volume = volume
        var contents: [String: Data] = [:]
        for (file, megabytes) in [("a.mkv", 1), ("b.mkv", 40), ("ü.mkv", 0)] {
            // Jeder Block sieht anders aus, damit auch vertauschte Blöcke auffielen.
            let data = (0..<megabytes * 4).reduce(into: Data("RDE".utf8)) { $0.append(Data(repeating: UInt8(truncatingIfNeeded: $1), count: 262_144)) }
            contents[file] = data
            try data.write(to: source.appending(path: file))
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_600_000_000)],
                                                  ofItemAtPath: source.appending(path: file).path)
        }
        let steps = [("a.mkv", "A1.mkv"), ("b.mkv", "Dark/Season 1/B1.mkv"), ("ü.mkv", "Ü1.mkv")].map {
            RenameStep(kind: .file, source: source.appending(path: $0.0).path, target: "\(volume)/\($0.1)")
        }
        let files = Unplugging(trigger: "/b.mkv") { [self] in _ = try? hdiutil("detach", volume, "-force") }
        let history = base.appending(path: "verlauf.sqlite")
        let first = await Renamer(historyURL: history, files: files).rename(steps)
        #expect(first.stop == .connectionLost && first.failed.isEmpty && first.renamed.count == 1)
        // Das Original der unterbrochenen Datei ist unversehrt, ohne Laufwerk entsteht nichts unter /Volumes.
        #expect(try Data(contentsOf: source.appending(path: "b.mkv")) == contents["b.mkv"])
        let still = await Renamer(historyURL: history).rename(first.remaining, continuing: first.run)
        #expect(still.stop == .connectionLost && still.renamed.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: volume))

        try #require(try hdiutil("attach", image, "-nobrowse") == 0)
        let fresh = Renamer(historyURL: history)
        let last = await fresh.rename(still.remaining, continuing: still.run)
        #expect(last.stop == nil && last.failed.isEmpty)
        #expect(try LocalFileSystem().names(in: source.path).isEmpty)
        #expect(try Data(contentsOf: URL(filePath: "\(volume)/Dark/Season 1/B1.mkv")) == contents["b.mkv"])
        let left = try LocalFileSystem().names(in: "\(volume)/Dark/Season 1") + LocalFileSystem().names(in: volume)
        #expect(!left.contains { $0.hasPrefix(".rde-rename-") })

        let undo = await fresh.undo(run: try #require(last.run))
        #expect(undo.failed.isEmpty && undo.stop == nil && undo.restored.count == 3)
        for (file, data) in contents {
            #expect(try Data(contentsOf: source.appending(path: file)) == data)
            let date = try LocalFileSystem().status(source.appending(path: file).path)?.modified ?? 0
            #expect(abs(date - 1_600_000_000) <= 2)
        }
        #expect(try LocalFileSystem().names(in: volume).filter { !$0.hasPrefix(".") }.isEmpty)
    }

    @Test func vollesLaufwerk() async throws {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer {
            _ = try? hdiutil("detach", volume, "-force")
            try? FileManager.default.removeItem(at: base)
        }
        try #require(try hdiutil("create", image, "-size", "8m", "-fs", "ExFAT", "-volname", name) == 0)
        try #require(try hdiutil("attach", image, "-nobrowse") == 0)
        let big = base.appending(path: "gross.mkv")
        try Data(count: 12 * 1_048_576).write(to: big)
        let step = RenameStep(kind: .file, source: big.path, target: "\(volume)/gross.mkv")
        let report = await Renamer(historyURL: base.appending(path: "verlauf.sqlite")).rename([step])
        #expect(report.failed.map(\.problem) == [.file(.noSpace)] && report.stop == nil)
        #expect(FileManager.default.fileExists(atPath: big.path))
        #expect(try LocalFileSystem().names(in: volume).filter { !$0.hasPrefix(".") || $0.hasPrefix(".rde") }.isEmpty)
    }
}
