import Foundation
import Synchronization

@testable import FileOps

/// Eigener Ordner mit erzeugten Dateien. Berührt nie echte Medien.
final class Sandbox {
    let root: String
    let historyURL: URL
    private let base: URL

    init(_ paths: [String] = []) throws {
        base = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appending(path: "rde-rename-\(UUID().uuidString)")
        let folder = base.appending(path: "NAS")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        root = folder.path
        historyURL = base.appending(path: "verlauf.sqlite")
        for path in paths { try add(path) }
    }

    deinit { try? FileManager.default.removeItem(at: base) }

    func path(_ relative: String) -> String { root + "/" + relative }

    /// Ein Schrägstrich am Ende erzeugt einen Ordner. Der Inhalt ist der ursprüngliche Pfad.
    func add(_ relative: String, content: String? = nil) throws {
        let url = URL(filePath: path(relative))
        if relative.hasSuffix("/") {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return
        }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data((content ?? relative).utf8).write(to: url)
    }

    /// Alle Pfade mit Inhalt und Änderungsdatum; Ordner enden auf `/`.
    func tree() throws -> [String: String] {
        var result: [String: String] = [:]
        for name in try FileManager.default.subpathsOfDirectory(atPath: root) {
            let attributes = try FileManager.default.attributesOfItem(atPath: path(name))
            if attributes[.type] as? FileAttributeType == .typeDirectory {
                result[name + "/"] = ""
            } else {
                let date = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                result[name] = try String(contentsOfFile: path(name), encoding: .utf8) + "@\(date)"
            }
        }
        return result
    }

    func names() throws -> [String] { try tree().keys.filter { !$0.hasSuffix("/") }.sorted() }

    func move(_ from: String, _ to: String) -> RenameStep { RenameStep(kind: .file, source: path(from), target: path(to)) }
    func episode(_ file: String, _ newName: String, season: Int = 1, series: String = "Dark", certain: Bool = true) -> RenameRequest {
        RenameRequest(path: path(file), newName: newName,
                      episode: .init(seriesTitles: [series], year: 2017, season: season), isCertain: certain)
    }
}

/// Echte Dateien, aber mit Fehlern auf Bestellung.
final class FaultyFileSystem: FileSystem {
    enum Fault { case refuse(FileError), loseBefore, loseAfter }

    private struct State {
        var connected = true
        var faults: [Int: Fault] = [:]
        var renames = 0
    }

    private let state = Mutex(State())
    private let local = LocalFileSystem()

    /// Die Nummer zählt die Aufrufe von `rename` ab 1.
    init(_ faults: [Int: Fault] = [:]) { state.withLock { $0.faults = faults } }

    func setConnected(_ connected: Bool) { state.withLock { $0.connected = connected } }
    private var isUp: Bool { state.withLock { $0.connected } }

    func status(_ path: String) throws(FileError) -> FileStatus? { isUp ? try local.status(path) : nil }
    func names(in folder: String) throws(FileError) -> [String] {
        guard isUp else { throw .missing }
        return try local.names(in: folder)
    }
    func rename(_ path: String, to target: String) throws(FileError) {
        guard isUp else { throw .missing }
        let fault = state.withLock { state -> Fault? in
            state.renames += 1
            return state.faults[state.renames]
        }
        switch fault {
        case .refuse(let error): throw error
        case .loseBefore:
            setConnected(false)
            throw .other(5)
        case .loseAfter:
            try local.rename(path, to: target)
            setConnected(false)
            throw .connectionLost
        case nil: try local.rename(path, to: target)
        }
    }
    func copy(_ path: String, to target: String, progress: (Double) -> Bool) throws(FileError) {
        guard isUp else { throw .missing }
        try local.copy(path, to: target, progress: progress)
    }
    func removeFile(_ path: String) throws(FileError) {
        guard isUp else { throw .missing }
        try local.removeFile(path)
    }
    func createFolder(_ path: String) throws(FileError) {
        guard isUp else { throw .missing }
        try local.createFolder(path)
    }
    func removeFolder(_ path: String) throws(FileError) {
        guard isUp else { throw .missing }
        try local.removeFolder(path)
    }
    func volume(of path: String) -> String? { isUp ? local.volume(of: path) : nil }
    func isConnected(volume: String) -> Bool { isUp && local.isConnected(volume: volume) }
}
