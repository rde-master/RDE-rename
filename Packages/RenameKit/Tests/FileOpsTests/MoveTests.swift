import Foundation
import Synchronization
import Testing

@testable import FileOps

/// Tut so, als lägen `Mac` und `NAS` auf verschiedenen Laufwerken, mit Störungen auf Bestellung.
private final class TwoVolumes: FileSystem {
    enum Fault: Equatable { case crashAfterCopy, crashAfterPlacing, removeDenied, damagedCopy, sourceChanges, cancel }
    struct Crash: Error {}

    let base: String
    private let fault: Mutex<Fault?>
    private let isDown = Mutex(false)
    private let local = LocalFileSystem()

    init(_ box: Sandbox, _ fault: Fault? = nil) {
        base = box.root
        self.fault = Mutex(fault)
    }

    private func mount(_ path: String) -> String {
        path.hasPrefix(base + "/NAS") ? base + "/NAS" : base + "/Mac"
    }
    /// Nach dem „Absturz“ antwortet nichts mehr, der Eintrag bleibt also offen wie bei einem echten.
    private func crash() -> FileError {
        isDown.withLock { $0 = true }
        return .connectionLost
    }
    private func has(_ fault: Fault) -> Bool { self.fault.withLock { $0 == fault } }

    func status(_ path: String) throws(FileError) -> FileStatus? { try local.status(path) }
    func names(in folder: String) throws(FileError) -> [String] { try local.names(in: folder) }
    func rename(_ path: String, to target: String) throws(FileError) {
        guard mount(path) == mount(target) else { throw .differentVolume }
        if has(.crashAfterCopy) { throw crash() }
        try local.rename(path, to: target)
    }
    func copy(_ path: String, to target: String, progress: (Double) -> Bool) throws(FileError) {
        if has(.cancel) {
            FileManager.default.createFile(atPath: target, contents: Data("halb".utf8))
            throw .cancelled
        }
        try local.copy(path, to: target, progress: progress)
        if has(.damagedCopy) { throw .copyDiffers }
        if has(.sourceChanges) { FileManager.default.createFile(atPath: path, contents: Data("neuer Inhalt".utf8)) }
    }
    func removeFile(_ path: String) throws(FileError) {
        if has(.crashAfterPlacing) { throw crash() }
        // Nur das Original ist schreibgeschützt, die eigene Kopie darf weg.
        if has(.removeDenied) {
            fault.withLock { $0 = nil }
            throw .denied
        }
        try local.removeFile(path)
    }
    func createFolder(_ path: String) throws(FileError) { try local.createFolder(path) }
    func removeFolder(_ path: String) throws(FileError) { try local.removeFolder(path) }
    func volume(of path: String) -> String? {
        FileManager.default.fileExists(atPath: path) ? mount(path) : nil
    }
    func isConnected(volume: String) -> Bool { !isDown.withLock { $0 } }
}

@Suite struct MoveTests {
    private let files = ["Mac/a.mkv", "Mac/b.mkv", "NAS/Filme/"]

    private func steps(_ box: Sandbox) -> [RenameStep] {
        [box.move("Mac/a.mkv", "NAS/Filme/A.mkv"), box.move("Mac/b.mkv", "NAS/Serien/Dark/Season 1/B.mkv")]
    }

    @Test func hinUndZurueckIstExakt() async throws {
        let box = try Sandbox(files)
        let before = try box.tree()
        let renamer = Renamer(historyURL: box.historyURL, files: TwoVolumes(box))
        let report = await renamer.rename(steps(box))
        #expect(report.failed.isEmpty && report.stop == nil)
        #expect(try box.names() == ["NAS/Filme/A.mkv", "NAS/Serien/Dark/Season 1/B.mkv"])
        let undo = await renamer.undo(run: try #require(report.run))
        #expect(undo.failed.isEmpty)
        #expect(try box.tree() == before)
    }

    @Test func ueberschreibtNie() async throws {
        let box = try Sandbox(files + ["NAS/Filme/A.mkv"])
        let before = try box.tree()
        let report = await Renamer(historyURL: box.historyURL, files: TwoVolumes(box)).rename([steps(box)[0]])
        #expect(report.failed.map(\.problem) == [.file(.exists)])
        #expect(try box.tree() == before)
    }

    /// Bei jedem Fehler bleibt das Original und die halbe oder falsche Kopie verschwindet.
    @Test(arguments: ["beschädigt", "gesperrt"]) func fehlerLassenAllesBeimAlten(kind: String) async throws {
        let box = try Sandbox(files)
        let before = try box.tree()
        let fault: TwoVolumes.Fault = kind == "beschädigt" ? .damagedCopy : .removeDenied
        let report = await Renamer(historyURL: box.historyURL, files: TwoVolumes(box, fault)).rename([steps(box)[0]])
        #expect(report.failed.map(\.problem) == [.file(kind == "beschädigt" ? .copyDiffers : .denied)])
        #expect(try box.tree() == before)
    }

    @Test func originalAendertSichWaehrenddessen() async throws {
        let box = try Sandbox(files)
        let report = await Renamer(historyURL: box.historyURL, files: TwoVolumes(box, .sourceChanges)).rename([steps(box)[0]])
        #expect(report.failed.count == 1 && report.renamed.isEmpty)
        #expect(try String(contentsOfFile: box.path("Mac/a.mkv"), encoding: .utf8) == "neuer Inhalt")
    }

    @Test(arguments: [true, false]) func absturzWirdBeimStartGeklaert(isPlaced: Bool) async throws {
        let box = try Sandbox(files)
        let before = try box.tree()
        let broken = TwoVolumes(box, isPlaced ? .crashAfterPlacing : .crashAfterCopy)
        let report = await Renamer(historyURL: box.historyURL, files: broken).rename([steps(box)[0]])
        #expect(report.stop == .connectionLost)
        // Original und Kopie liegen jetzt nebeneinander.
        #expect(try box.names().count == 3)
        let fresh = Renamer(historyURL: box.historyURL, files: TwoVolumes(box))
        let recovered = await fresh.recover()
        #expect(recovered.settled == 1 && recovered.open == 0)
        #expect(try box.tree() == before)
        let again = await fresh.rename(report.remaining, continuing: report.run)
        #expect(again.failed.isEmpty)
        #expect(try box.names() == ["Mac/b.mkv", "NAS/Filme/A.mkv"])
    }

    @Test(arguments: [true, false]) func absturzBeimZuruecknehmen(isPlaced: Bool) async throws {
        let box = try Sandbox(files)
        let before = try box.tree()
        let run = try #require(await Renamer(historyURL: box.historyURL, files: TwoVolumes(box)).rename([steps(box)[0]]).run)
        let moved = try box.tree()
        let broken = TwoVolumes(box, isPlaced ? .crashAfterPlacing : .crashAfterCopy)
        #expect(await Renamer(historyURL: box.historyURL, files: broken).undo(run: run).stop == .connectionLost)
        let fresh = Renamer(historyURL: box.historyURL, files: TwoVolumes(box))
        _ = await fresh.recover()
        #expect(try box.tree() == moved)
        #expect(await fresh.undo(run: run).failed.isEmpty)
        #expect(try box.tree() == before)
    }

    @Test func anhaltenMittenInDerDatei() async throws {
        let box = try Sandbox(files)
        let before = try box.tree()
        let report = await Renamer(historyURL: box.historyURL, files: TwoVolumes(box, .cancel)).rename([steps(box)[0]])
        #expect(report.stop == .cancelled && report.remaining.count == 1 && report.run == nil)
        #expect(try box.tree() == before)
    }

    @Test func meldetFortschrittImmerAufsteigend() async throws {
        let box = try Sandbox(files)
        let shares = Mutex<[Double]>([])
        _ = await Renamer(historyURL: box.historyURL, files: TwoVolumes(box)).rename([steps(box)[0]], copying: { share in
            shares.withLock { $0.append(share) }
        })
        let seen = shares.withLock { $0 }
        #expect(seen.last == 1 && seen == seen.sorted())
    }

    /// Der Verlauf aus Version 1.0.0 kennt die Spalte für das Ziellaufwerk noch nicht.
    @Test func alterVerlaufBleibtLesbar() async throws {
        let box = try Sandbox(["Mac/a.mkv"])
        let run = try #require(await Renamer(historyURL: box.historyURL).rename([box.move("Mac/a.mkv", "Mac/A1.mkv")]).run)
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/sqlite3")
        process.arguments = [box.historyURL.path, "ALTER TABLE entries DROP COLUMN target_volume"]
        try process.run()
        process.waitUntilExit()
        try #require(process.terminationStatus == 0)
        let renamer = Renamer(historyURL: box.historyURL)
        #expect(await renamer.undo(run: run).failed.isEmpty)
        #expect(try box.names() == ["Mac/a.mkv"])
    }
}

@Suite struct DestinationTests {
    private func plan(_ box: Sandbox, _ requests: [RenameRequest], movies: String? = "Filme", series: String? = "Serien") async -> RenamePlan {
        await RenamePlanner().plan(requests, seriesFolders: true,
                                   destinations: Destinations(movies: movies.map(box.path), series: series.map(box.path)))
    }

    @Test func filmKommtOhneUnterordnerInDieAblage() async throws {
        let box = try Sandbox(["Neu/Dune/dune.mkv", "Neu/Dune/dune.srt", "Filme/"])
        let plan = await plan(box, [RenameRequest(path: box.path("Neu/Dune/dune.mkv"), newName: "Dune (2021).mkv")])
        let file = try #require(plan.files.values.first)
        #expect(file.target == box.path("Filme/Dune (2021).mkv") && file.conflict == nil)
        #expect(file.destination == .init(kind: .movies, folders: ["Filme"]))
        #expect(file.hints.contains(.companionsStay(1)))
    }

    @Test(arguments: [
        ("Serien/Dark/Season 1/", 1, "Dark/Season 1", RenamePlan.Destination.Kind.knownSeason),
        ("Serien/Dark/Staffel 1/", 1, "Dark/Staffel 1", .knownSeason),
        ("Serien/Dark/Dark - Staffel 1/", 1, "Dark/Dark - Staffel 1", .knownSeason),
        ("Serien/dark (2017)/Season 1/", 2, "dark (2017)/Season 2", .newSeason),
        ("Serien/Dark/Specials/", 0, "Dark/Specials", .knownSeason),
        ("Serien/Dark Matter/Season 1/", 1, "Dark/Season 1", .newSeries),
        ("Serien/Dark (1999)/Season 1/", 1, "Dark/Season 1", .newSeries),
    ])
    func serieFindetIhrenOrdner(existing: String, season: Int, folder: String, kind: RenamePlan.Destination.Kind) async throws {
        let box = try Sandbox(["Neu/x.mkv", existing])
        let requests = [box.episode("Neu/x.mkv", "Dark - S01E01.mkv", season: season)]
        let plan = await plan(box, requests)
        let file = try #require(plan.files.values.first)
        #expect(file.target == box.path("Serien/\(folder)/Dark - S01E01.mkv"))
        #expect(file.destination?.kind == kind && plan.folders.isEmpty)
        let report = await Renamer(historyURL: box.historyURL).rename(plan.steps(for: requests.map(\.path)))
        #expect(report.failed.isEmpty)
        #expect(try box.names() == ["Serien/\(folder)/Dark - S01E01.mkv"])
    }

    @Test func passendesJahrGehtVor() async throws {
        let box = try Sandbox(["x.mkv", "Serien/Dark/Season 1/", "Serien/Dark (2017)/Season 1/"])
        let plan = await plan(box, [box.episode("x.mkv", "neu.mkv")])
        #expect(plan.files.values.first?.target == box.path("Serien/Dark (2017)/Season 1/neu.mkv"))
    }

    @Test func sperrtOhneZielUndBeiBelegtemNamen() async throws {
        let box = try Sandbox(["a.mkv", "b.mkv", "c.mkv", "Filme/Da.mkv"])
        let requests = [RenameRequest(path: box.path("a.mkv"), newName: "da.mkv"), box.episode("b.mkv", "b neu.mkv")]
        let without = await plan(box, requests, series: nil)
        #expect(without.files[box.path("a.mkv")]?.conflict == .targetExists)
        #expect(without.files[box.path("b.mkv")]?.conflict == .noDestination)
        let gone = await plan(box, requests, series: "Getrennt")
        #expect(gone.files[box.path("b.mkv")]?.conflict == .destinationUnavailable)
        #expect(gone.steps(for: requests.map(\.path)).isEmpty)
        let double = await plan(box, ["b.mkv", "c.mkv"].map { RenameRequest(path: box.path($0), newName: "Eins.mkv") })
        #expect(double.files.values.allSatisfy { $0.conflict == .sameTarget })
    }

    @Test func schonAmRichtigenOrt() async throws {
        let box = try Sandbox(["Filme/Dune (2021).mkv", "Serien/Dark/Season 1/Dark - S01E01.mkv"])
        let plan = await plan(box, [RenameRequest(path: box.path("Filme/Dune (2021).mkv"), newName: "Dune (2021).mkv"),
                                    box.episode("Serien/Dark/Season 1/Dark - S01E01.mkv", "Dark - S01E01.mkv")])
        #expect(plan.files.values.allSatisfy { $0.isUnchanged && $0.conflict == nil })
    }
}
