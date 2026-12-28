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
}
