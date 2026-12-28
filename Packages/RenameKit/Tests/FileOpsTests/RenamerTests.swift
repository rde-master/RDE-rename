import Foundation
import Testing

@testable import FileOps

@Suite struct RenamerTests {
    @Test func umbenennenUndZurueckIstExakt() async throws {
        let box = try Sandbox(["a.mkv", "b.mkv", "b.srt", "Sub/c.mkv"])
        let before = try box.tree()
        let renamer = Renamer(historyURL: box.historyURL)
        let report = await renamer.rename([box.move("a.mkv", "Älter.mkv"), box.move("b.mkv", "B.mkv"),
                                           box.move("Sub/c.mkv", "Sub/Neu/Season 1/d.mkv")])
        #expect(report.stop == nil && report.failed.isEmpty && report.renamed.count == 3 && report.remaining.isEmpty)
        #expect(try box.names() == ["B.mkv", "Sub/Neu/Season 1/d.mkv", "b.srt", "Älter.mkv"])

        let run = try #require(await renamer.runs()?.first)
        #expect(run.fileCount == 3 && run.canUndo)
        let undo = await renamer.undo(run: run.id)
        #expect(undo.failed.isEmpty && undo.stop == nil && undo.restored.count == 3)
        #expect(try box.tree() == before)
        #expect(await renamer.runs()?.first?.canUndo == false)
    }

    @Test func ueberschreibtNie() async throws {
        let box = try Sandbox(["a.mkv", "b.mkv", "c.mkv"])
        let before = try box.tree()
        let renamer = Renamer(historyURL: box.historyURL)
        let report = await renamer.rename([box.move("a.mkv", "b.mkv"), box.move("a.mkv", "C.mkv"), box.move("fehlt.mkv", "x.mkv")])
        #expect(report.failed.map(\.problem) == [.file(.exists), .file(.exists), .file(.missing)])
        #expect(report.run == nil && report.stop == nil)
        #expect(try box.tree() == before)
        #expect(await renamer.runs() == [])
        #expect(throws: FileError.exists) { try LocalFileSystem().rename(box.path("a.mkv"), to: box.path("b.mkv")) }
        #expect(try box.tree() == before)
    }

    @Test func fehlerBeiEinerDateiStopptNichtDieUebrigen() async throws {
        let box = try Sandbox(["a.mkv", "b.mkv"])
        let renamer = Renamer(historyURL: box.historyURL, files: FaultyFileSystem([1: .refuse(.denied)]))
        let report = await renamer.rename([box.move("a.mkv", "1.mkv"), box.move("b.mkv", "2.mkv")])
        #expect(report.failed.map(\.problem) == [.file(.denied)] && report.renamed.count == 1)
        #expect(try box.names() == ["2.mkv", "a.mkv"])
    }

    @Test func schreibweiseScheitertOhneSpuren() async throws {
        let box = try Sandbox(["dark.mkv"])
        // Der zweite Schritt vom Zwischennamen zum Ziel scheitert.
        let renamer = Renamer(historyURL: box.historyURL, files: FaultyFileSystem([2: .refuse(.denied)]))
        let report = await renamer.rename([box.move("dark.mkv", "Dark.mkv")])
        #expect(report.failed.count == 1)
        #expect(try box.names() == ["dark.mkv"])
    }

    @Test(arguments: [true, false]) func verbindungWegUndFortsetzen(afterRename: Bool) async throws {
        let box = try Sandbox(["a.mkv", "b.mkv", "c.mkv"])
        let before = try box.tree()
        let files = FaultyFileSystem([2: afterRename ? .loseAfter : .loseBefore])
        let renamer = Renamer(historyURL: box.historyURL, files: files)
        let steps = [box.move("a.mkv", "1.mkv"), box.move("b.mkv", "2.mkv"), box.move("c.mkv", "3.mkv")]
        let first = await renamer.rename(steps)
        #expect(first.stop == .connectionLost && first.renamed == [steps[0]] && first.remaining == Array(steps[1...]))
        #expect(first.failed.isEmpty)

        let again = await renamer.rename(first.remaining, continuing: first.run)
        #expect(again.stop == .connectionLost && again.remaining == first.remaining && again.failed.isEmpty)

        files.setConnected(true)
        let last = await renamer.rename(again.remaining, continuing: again.run)
        #expect(last.stop == nil && last.failed.isEmpty && last.renamed.count == 2)
        #expect(try box.names() == ["1.mkv", "2.mkv", "3.mkv"])
        let runs = try #require(await renamer.runs())
        #expect(runs.count == 1 && runs[0].fileCount == 3)
        _ = await renamer.undo(run: runs[0].id)
        #expect(try box.tree() == before)
    }

    /// `rename`-Aufrufe bei reiner Schreibweise: 1 zum Zwischennamen, 2 zum Ziel.
    @Test(arguments: [1, 2]) func absturzMittenImUmbenennen(call: Int) async throws {
        let box = try Sandbox(["dark.mkv"])
        let first = Renamer(historyURL: box.historyURL, files: FaultyFileSystem([call: .loseAfter]))
        _ = await first.rename([box.move("dark.mkv", "Dark.mkv")])
        // Neuer Start der App
        let second = Renamer(historyURL: box.historyURL)
        let result = await second.recover()
        #expect(result.settled == 1 && result.open == 0)
        #expect(try box.names() == ["Dark.mkv"])
        let run = try #require(await second.runs()?.first)
        #expect(run.entries.map(\.state) == [.done])
        _ = await second.undo(run: run.id)
        #expect(try box.names() == ["dark.mkv"])
    }

    @Test func absturzBeimRueckgaengigmachen() async throws {
        let box = try Sandbox(["a.mkv"])
        let first = Renamer(historyURL: box.historyURL, files: FaultyFileSystem([2: .loseAfter]))
        let report = await first.rename([box.move("a.mkv", "b.mkv")])
        #expect(await first.undo(run: try #require(report.run)).stop == .connectionLost)
        let second = Renamer(historyURL: box.historyURL)
        #expect(await second.recover().settled == 1)
        #expect(await second.runs()?.first?.entries.map(\.state) == [.undone])
        #expect(try box.names() == ["a.mkv"])
    }

    @Test func offenerVorgangBleibtOffenOhneLaufwerk() async throws {
        let box = try Sandbox(["a.mkv"])
        let files = FaultyFileSystem([1: .loseAfter])
        let renamer = Renamer(historyURL: box.historyURL, files: files)
        _ = await renamer.rename([box.move("a.mkv", "b.mkv")])
        #expect(await renamer.recover().open == 1)
        files.setConnected(true)
        #expect(await renamer.recover().settled == 1)
    }

    @Test func rueckgaengigPrueftDatei() async throws {
        let box = try Sandbox(["a.mkv", "b.mkv", "c.mkv", "d.mkv"])
        let renamer = Renamer(historyURL: box.historyURL)
        let report = await renamer.rename(["a", "b", "c", "d"].map { box.move("\($0).mkv", "\($0)1.mkv") })
        try box.add("a1.mkv", content: "ganz anderer Inhalt")
        try box.add("b.mkv", content: "inzwischen belegt")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)], ofItemAtPath: box.path("c1.mkv"))
        let undo = await renamer.undo(run: try #require(report.run))
        #expect(undo.restored.count == 1)
        #expect(undo.failed.map(\.problem) == [.changed, .file(.exists), .changed])
        #expect(try box.names() == ["a1.mkv", "b.mkv", "b1.mkv", "c1.mkv", "d.mkv"])
        #expect(try String(contentsOfFile: box.path("b.mkv"), encoding: .utf8) == "inzwischen belegt")
    }

    @Test func einzelneDateiZurueck() async throws {
        let box = try Sandbox(["a.mkv", "b.mkv"])
        let before = try box.tree()
        let renamer = Renamer(historyURL: box.historyURL)
        _ = await renamer.rename([box.move("a.mkv", "Dark/Season 1/a.mkv"), box.move("b.mkv", "Dark/Season 1/b.mkv")])
        let entries = try #require(await renamer.runs()?.first?.entries.filter { $0.kind == .file })
        #expect(await renamer.undo(entry: entries[0].id).failed.isEmpty)
        #expect(try box.names() == ["Dark/Season 1/b.mkv", "a.mkv"])
        #expect(await renamer.undo(entry: entries[1].id).failed.isEmpty)
        #expect(try box.tree() == before)
    }

    @Test func angelegterOrdnerBleibtWennNichtLeer() async throws {
        let box = try Sandbox(["a.mkv"])
        let renamer = Renamer(historyURL: box.historyURL)
        let report = await renamer.rename([box.move("a.mkv", "Dark/Season 1/a.mkv")])
        try box.add("Dark/Season 1/fremd.nfo")
        let undo = await renamer.undo(run: try #require(report.run))
        #expect(undo.failed.isEmpty)
        #expect(try box.names() == ["Dark/Season 1/fremd.nfo", "a.mkv"])
        #expect(await renamer.runs()?.first?.canUndo == false)
    }

    @Test func spaetereOrdnerumbenennungStoertRueckgaengigNicht() async throws {
        let box = try Sandbox(["Dark/Staffel 1/a.mkv"])
        let before = try box.tree()
        let renamer = Renamer(historyURL: box.historyURL)
        let first = await renamer.rename([box.move("Dark/Staffel 1/a.mkv", "Dark/Staffel 1/b.mkv")])
        let folder = RenameStep(kind: .folder, source: box.path("Dark/Staffel 1"), target: box.path("Dark/Season 1"))
        let second = await renamer.rename([folder])
        #expect(await renamer.undo(run: try #require(first.run)).failed.isEmpty)
        #expect(try box.names() == ["Dark/Season 1/a.mkv"])
        #expect(await renamer.undo(run: try #require(second.run)).failed.isEmpty)
        #expect(try box.tree() == before)
    }

    @Test func gescheiterterOrdnerSperrtSeineDateien() async throws {
        let box = try Sandbox(["Dark/Staffel 1/a.mkv"])
        let before = try box.tree()
        let renamer = Renamer(historyURL: box.historyURL, files: FaultyFileSystem([1: .refuse(.denied)]))
        let folder = box.path("Dark/Staffel 1")
        let report = await renamer.rename([
            RenameStep(kind: .folder, source: folder, target: box.path("Dark/Season 1")),
            RenameStep(kind: .file, source: folder + "/a.mkv", target: box.path("Dark/Season 1/b.mkv"), needsFolder: folder),
        ])
        #expect(report.failed.map(\.problem) == [.file(.denied), .folderNotRenamed])
        #expect(try box.tree() == before)
    }

    @Test func ohneVerlaufWirdNichtsUmbenannt() async throws {
        let box = try Sandbox(["a.mkv"])
        let renamer = Renamer(historyURL: URL(filePath: "/gibt/es/nicht/verlauf.sqlite"))
        let report = await renamer.rename([box.move("a.mkv", "b.mkv")])
        #expect(report.stop == .historyUnavailable && report.remaining.count == 1)
        #expect(try box.names() == ["a.mkv"])
    }

    @Test func tausendDateienSindSchnell() async throws {
        let box = try Sandbox((1...1000).map { "\($0).mkv" })
        let before = try box.tree()
        let renamer = Renamer(historyURL: box.historyURL)
        let start = ContinuousClock.now
        let report = await renamer.rename((1...1000).map { box.move("\($0).mkv", "Dark/Season 1/neu \($0).mkv") })
        #expect(report.renamed.count == 1000)
        #expect(await renamer.undo(run: try #require(report.run)).restored.count == 1000)
        print("1000 Dateien hin und zurück:", ContinuousClock.now - start)
        #expect(try box.tree() == before)
    }
}
