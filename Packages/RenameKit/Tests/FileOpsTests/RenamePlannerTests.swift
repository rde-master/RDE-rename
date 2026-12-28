import Foundation
import Testing

@testable import FileOps

@Suite struct RenamePlannerTests {
    private func plan(_ requests: [RenameRequest], folders: Bool = true, choices: [String: Bool] = [:]) async -> RenamePlan {
        await RenamePlanner().plan(requests, seriesFolders: folders, folderChoices: choices)
    }

    /// Plant, benennt um, vergleicht und macht alles wieder rückgängig.
    private func check(_ box: Sandbox, _ requests: [RenameRequest], choices: [String: Bool] = [:], expected: [String],
                       sourceLocation: SourceLocation = #_sourceLocation) async throws {
        let before = try box.tree()
        let plan = await plan(requests, choices: choices)
        let renamer = Renamer(historyURL: box.historyURL)
        let report = await renamer.rename(plan.steps(for: requests.map(\.path)))
        #expect(report.failed.isEmpty && report.stop == nil, sourceLocation: sourceLocation)
        #expect(try box.names() == expected.sorted(), sourceLocation: sourceLocation)
        if let run = report.run { #expect(await renamer.undo(run: run).failed.isEmpty, sourceLocation: sourceLocation) }
        #expect(try box.tree() == before, sourceLocation: sourceLocation)
    }

    @Test func ohneOptionBleibtDerOrdner() async throws {
        let box = try Sandbox(["Staffel 1/a.mkv"])
        let plan = await plan([box.episode("Staffel 1/a.mkv", "Dark - S01E01.mkv")], folders: false)
        #expect(plan.folders.isEmpty)
        #expect(plan.files[box.path("Staffel 1/a.mkv")]?.target == box.path("Staffel 1/Dark - S01E01.mkv"))
    }

    @Test func neuerSerienordner() async throws {
        let box = try Sandbox(["a.mkv", "a.de.srt", "a.nfo", "b.mkv", "film.mkv"])
        let requests = [box.episode("a.mkv", "1.mkv"), box.episode("b.mkv", "2.mkv", season: 0),
                        RenameRequest(path: box.path("film.mkv"), newName: "Dune (2021).mkv")]
        let plan = await plan(requests)
        #expect(plan.files[box.path("a.mkv")]?.hints == [.companionsStay(2)])
        try await check(box, requests, expected: ["Dark/Season 1/1.mkv", "Dark/Specials/2.mkv", "Dune (2021).mkv", "a.de.srt", "a.nfo"])
    }

    @Test(arguments: ["Dark", "dark", "Dark (2017)"]) func vorhandenerSerienordnerWirdBenutzt(name: String) async throws {
        let inside = try Sandbox(["\(name)/a.mkv"])
        try await check(inside, [inside.episode("\(name)/a.mkv", "1.mkv")], expected: ["\(name)/Season 1/1.mkv"])
        let beside = try Sandbox(["a.mkv", "\(name)/Season 1/x.mkv"])
        try await check(beside, [beside.episode("a.mkv", "1.mkv")], expected: ["\(name)/Season 1/1.mkv", "\(name)/Season 1/x.mkv"])
    }

    @Test func gleichnamigeSerieAusAnderemJahrZaehltNicht() async throws {
        let box = try Sandbox(["Dark (1990)/a.mkv"])
        try await check(box, [box.episode("Dark (1990)/a.mkv", "1.mkv")], expected: ["Dark (1990)/Dark/Season 1/1.mkv"])
    }

    @Test(arguments: [("Staffel 1", 1, "Season 1"), ("Staffel 01", 1, "Season 1"), ("Season 01", 1, "Season 1"),
                      ("season 1", 1, "Season 1"), ("Staffel 0", 0, "Specials")])
    func staffelordnerWirdUmbenannt(old: String, season: Int, new: String) async throws {
        let box = try Sandbox(["Dark/\(old)/a.mkv", "Dark/\(old)/a.srt", "Dark/\(old)/Extras/x.jpg"])
        let request = box.episode("Dark/\(old)/a.mkv", "1.mkv", season: season)
        let plan = await plan([request])
        #expect(plan.folders.map(\.target) == [box.path("Dark/\(new)")] && plan.folders[0].isSuggested)
        #expect(plan.files[request.path]?.hints == [])
        try await check(box, [request], expected: ["Dark/\(new)/1.mkv", "Dark/\(new)/a.srt", "Dark/\(new)/Extras/x.jpg"])
    }

    @Test func passendeOrdnerBleiben() async throws {
        let box = try Sandbox(["Dark/Season 1/1.mkv", "Dark - Staffel 2/a.mkv"])
        let requests = [box.episode("Dark/Season 1/1.mkv", "1.mkv"), box.episode("Dark - Staffel 2/a.mkv", "2.mkv", season: 2)]
        let plan = await plan(requests)
        #expect(plan.folders.isEmpty && plan.files[requests[0].path]?.isUnchanged == true)
        #expect(plan.steps(for: requests.map(\.path)).count == 1)
        try await check(box, requests, expected: ["Dark/Season 1/1.mkv", "Dark - Staffel 2/2.mkv"])
    }

    @Test func richtigBenannteDateiImAltenOrdner() async throws {
        let box = try Sandbox(["Dark/Staffel 1/1.mkv"])
        let request = box.episode("Dark/Staffel 1/1.mkv", "1.mkv")
        #expect(await plan([request]).files[request.path]?.isUnchanged == true)
        try await check(box, [request], expected: ["Dark/Season 1/1.mkv"])
    }

    @Test func abgelehnterOrdnerBleibt() async throws {
        let box = try Sandbox(["Dark/Staffel 1/a.mkv", "Dark/b.mkv"])
        let requests = [box.episode("Dark/Staffel 1/a.mkv", "1.mkv"), box.episode("Dark/b.mkv", "2.mkv")]
        let choices = [box.path("Dark/Staffel 1"): false]
        #expect(await plan(requests, choices: choices).folders.count == 1)
        try await check(box, requests, choices: choices, expected: ["Dark/Staffel 1/1.mkv", "Dark/Staffel 1/2.mkv"])
    }

    @Test func unsichereZeileSchlaegtKeinenOrdnerVor() async throws {
        let box = try Sandbox(["Dark/Staffel 1/a.mkv"])
        let plan = await plan([box.episode("Dark/Staffel 1/a.mkv", "1.mkv", certain: false)])
        #expect(plan.folders.count == 1 && plan.acceptedFolders.isEmpty)
    }

    @Test func alterUndNeuerOrdnerNebeneinander() async throws {
        let box = try Sandbox(["Dark/Staffel 1/a.mkv", "Dark/Staffel 1/rest.nfo", "Dark/Season 1/x.mkv"])
        let request = box.episode("Dark/Staffel 1/a.mkv", "1.mkv")
        let plan = await plan([request])
        #expect(plan.folders.isEmpty && plan.files[request.path]?.hints == [.oldFolderStays("Staffel 1")])
        try await check(box, [request], expected: ["Dark/Season 1/1.mkv", "Dark/Season 1/x.mkv", "Dark/Staffel 1/rest.nfo"])
    }

    @Test func zweiAlteOrdnerFuerEineStaffel() async throws {
        let box = try Sandbox(["Dark/Staffel 01/a.mkv", "Dark/Staffel 1/b.mkv"])
        let requests = [box.episode("Dark/Staffel 01/a.mkv", "1.mkv"), box.episode("Dark/Staffel 1/b.mkv", "2.mkv")]
        try await check(box, requests, expected: ["Dark/Season 1/1.mkv", "Dark/Season 1/2.mkv"])
    }

    @Test func falscheStaffelWandertNebenan() async throws {
        let box = try Sandbox(["Dark/Season 1/a.mkv"])
        try await check(box, [box.episode("Dark/Season 1/a.mkv", "1.mkv", season: 2)], expected: ["Dark/Season 2/1.mkv"])
    }

    @Test func verschachtelteOrdner() async throws {
        let box = try Sandbox(["Lost/Staffel 1/a.mkv", "Lost/Staffel 1/Dark/Staffel 2/b.mkv"])
        let requests = [box.episode("Lost/Staffel 1/a.mkv", "1.mkv", series: "Lost"),
                        box.episode("Lost/Staffel 1/Dark/Staffel 2/b.mkv", "2.mkv", season: 2)]
        try await check(box, requests, expected: ["Lost/Season 1/1.mkv", "Lost/Season 1/Dark/Season 2/2.mkv"])
    }

    @Test func konflikteSindGesperrt() async throws {
        let box = try Sandbox(["a.mkv", "b.mkv", "c.mkv", "Belegt.mkv", "d.mkv"])
        let requests = [("a", "Gleich"), ("b", "GLEICH"), ("c", "belegt"), ("d", "D")].map {
            RenameRequest(path: box.path("\($0.0).mkv"), newName: "\($0.1).mkv")
        }
        let plan = await plan(requests)
        #expect(requests.map { plan.files[$0.path]?.conflict } == [.sameTarget, .sameTarget, .targetExists, nil])
        #expect(plan.steps(for: requests.map(\.path)).map(\.source) == [box.path("d.mkv")])
    }

    @Test func konfliktImKuenftigenOrdner() async throws {
        let box = try Sandbox(["Dark/Staffel 1/1.mkv", "Dark/a.mkv"])
        let request = box.episode("Dark/a.mkv", "1.mkv")
        #expect(await plan([request]).files[request.path]?.conflict == .targetExists)
    }

    /// Viele Folgen in einem Ordner dürfen die Planung nicht quadratisch verlangsamen.
    @Test func tausendDateienInEinemOrdner() async throws {
        let box = try Sandbox((1...1000).map { "Dark S01E\($0).mkv" })
        let requests = (1...1000).map { box.episode("Dark S01E\($0).mkv", "Dark - S01E\($0).mkv") }
        let start = ContinuousClock.now
        let plan = await plan(requests)
        #expect(ContinuousClock.now - start < .seconds(3))
        #expect(plan.files.count == 1000 && plan.files.values.allSatisfy { $0.conflict == nil })
    }
}
