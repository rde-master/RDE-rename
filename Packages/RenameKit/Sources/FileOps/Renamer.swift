import Dispatch
import Foundation

public enum RenameProblem: Error, Equatable, Sendable {
    case file(FileError)
    /// Der Staffelordner ließ sich nicht umbenennen, deshalb bleibt auch die Datei, wie sie ist.
    case folderNotRenamed
    /// Größe oder Änderungsdatum stimmen nicht mehr, es ist also nicht mehr dieselbe Datei.
    case changed
    /// Der ursprüngliche Ordner existiert nicht mehr.
    case oldFolderMissing
}

public struct RenameReport: Equatable, Sendable {
    public enum Stop: Equatable, Sendable {
        case connectionLost, cancelled
        /// Ohne Verlauf wird nichts umbenannt.
        case historyUnavailable
    }

    public var run: Int64?
    /// Umbenannte Ordner und Dateien: alter und neuer Pfad.
    public var renamed: [RenameStep] = []
    public var failed: [Failure] = []
    /// Noch nicht erledigt, für „Fortsetzen“.
    public var remaining: [RenameStep] = []
    public var stop: Stop?

    public struct Failure: Equatable, Sendable {
        public var step: RenameStep
        public var problem: RenameProblem
    }
}

public struct UndoReport: Equatable, Sendable {
    /// Wiederhergestellte Ordner und Dateien; `source` ist der Pfad vor dem Rückgängigmachen.
    public var restored: [RenameStep] = []
    public var failed: [RenameReport.Failure] = []
    public var stop: RenameReport.Stop?
}

/// Benennt um, führt den Verlauf und macht rückgängig.
public actor Renamer {
    // Dateizugriffe auf dem NAS blockieren; ein eigener Thread hält die übrige App frei.
    private let queue = DispatchSerialQueue(label: "de.rde-master.RDE-rename.renamer", qos: .userInitiated)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let files: any FileSystem
    private let url: URL
    private var openHistory: History?
    private var shares: Set<String> = []
    private var copying: (@Sendable (Double) -> Void)?
    /// Manche Freigaben runden das Änderungsdatum auf zwei Sekunden.
    private static let dateTolerance = 2.0

    /// Bricht einen Durchgang ab; einzelne Dateien melden `RenameProblem`.
    private struct Halt: Error { let stop: RenameReport.Stop }
    private static let temporaryPrefix = ".rde-rename-"

    public init(historyURL: URL, files: any FileSystem = LocalFileSystem()) {
        url = historyURL
        self.files = files
    }

    // MARK: Umbenennen

    /// - Parameters:
    ///   - run: Durchgang, der fortgesetzt wird.
    ///   - copying: Anteil der Datei, die gerade auf ein anderes Laufwerk kopiert wird.
    public func rename(_ steps: [RenameStep], continuing run: Int64? = nil,
                       progress: @Sendable (Int) -> Void = { _ in },
                       copying: @escaping @Sendable (Double) -> Void = { _ in }) async -> RenameReport {
        self.copying = copying
        defer { self.copying = nil }
        var report = RenameReport(run: run, remaining: steps)
        do {
            try settleOpenEntries()
            let run = try run ?? saved { try $0.beginRun() }
            report.run = run
            let done = try saved { try $0.entries(run: run) }.filter { $0.state == .done && $0.kind != .createFolder }
            let finished = Set(done.map(\.shownSource))
            var folders = done.filter { $0.kind == .folder }.map { RenameStep(kind: .folder, source: $0.shownSource, target: $0.shownTarget) }
            while let step = report.remaining.first {
                if Task.isCancelled { throw Halt(stop: .cancelled) }
                do {
                    if !finished.contains(step.source) {
                        try perform(step, run: run, after: folders)
                        if step.kind == .folder { folders.append(step) }
                    }
                    report.renamed.append(step)
                } catch let problem as RenameProblem {
                    report.failed.append(.init(step: step, problem: problem))
                }
                report.remaining.removeFirst()
                progress(report.renamed.count + report.failed.count)
                // Lässt Abfragen des Verlaufs zwischendurch zu.
                await Task.yield()
            }
        } catch {
            report.stop = (error as? Halt)?.stop ?? .historyUnavailable
        }
        if let run = report.run, (try? openHistory?.removeIfEmpty(run: run)) == true { report.run = nil }
        return report
    }

    private func perform(_ step: RenameStep, run: Int64, after folders: [RenameStep]) throws {
        if let needed = step.needsFolder, !folders.contains(where: { $0.source == needed }) {
            throw RenameProblem.folderNotRenamed
        }
        // Die Ordner dieses Durchgangs heißen inzwischen anders; tiefe wurden zuerst umbenannt.
        let source = folders.reduce(step.source) { Path.relocate($0, from: $1.source, to: $1.target) }
        let target = folders.reduce(step.target) { Path.relocate($0, from: $1.source, to: $1.target) }

        let volume = volume(of: source)
        guard let status = try check(source, volume: volume),
              status.isDirectory == (step.kind == .folder) else {
            throw RenameProblem.file(.missing)
        }
        let targetVolume = try self.targetVolume(of: target) ?? volume
        // Ordner bleiben immer, wo sie sind.
        if step.kind == .folder && targetVolume != volume { throw RenameProblem.file(.differentVolume) }
        if !Self.isSamePlace(source, target), try check(target, volume: targetVolume) != nil {
            throw RenameProblem.file(.exists)
        }
        if step.kind == .file { try createFolders(for: target, run: run, volume: targetVolume) }

        let entry = try saved {
            try $0.announce(run: run, kind: step.kind == .folder ? .folder : .file, source: source, target: target,
                            shownSource: step.source, shownTarget: step.target, status: status, volume: volume,
                            targetVolume: targetVolume)
        }
        try move(entry, from: source, to: target, success: .done, failure: .failed)
    }

    private func createFolders(for target: String, run: Int64, volume: String) throws {
        var missing: [String] = []
        var folder = Path.parent(target)
        while try check(folder, volume: volume) == nil {
            missing.append(folder)
            folder = Path.parent(folder)
        }
        for folder in missing.reversed() {
            let entry = try saved {
                try $0.announce(run: run, kind: .createFolder, source: folder, target: folder, shownSource: folder,
                                shownTarget: folder, status: nil, volume: volume, targetVolume: volume)
            }
            do {
                try files.createFolder(folder)
            } catch {
                let problem = try problem(error, volume: volume)
                try saved { try $0.set(.failed, for: entry) }
                throw problem
            }
            try saved { try $0.set(.done, for: entry) }
        }
    }

    /// Bei verlorener Verbindung bleibt der Eintrag offen, weil der Ausgang unklar ist.
    private func move(_ entry: HistoryEntry, from: String, to: String, success: HistoryEntry.State,
                      failure: HistoryEntry.State) throws {
        if entry.isCopy { return try copy(entry, from: from, to: to, success: success, failure: failure) }
        var temporary: String?
        do {
            if Self.isSamePlace(from, to) {
                // Reine Änderungen der Groß-/Kleinschreibung lehnen NAS-Freigaben teils ab.
                let name = Path.join(Path.parent(from), Self.temporaryPrefix + UUID().uuidString)
                try saved { try $0.setTemporary(name, for: entry) }
                temporary = name
                try files.rename(from, to: name)
                try files.rename(name, to: to)
            } else {
                try files.rename(from, to: to)
            }
        } catch let error as FileError {
            let problem = try problem(error, volume: entry.volume)
            if let temporary, (try? files.status(temporary)) != nil {
                // Gelingt auch der Rückweg nicht, bleibt der Eintrag offen und wird später geklärt.
                do { try files.rename(temporary, to: from) } catch { throw problem }
            }
            try saved { try $0.set(failure, for: entry) }
            throw problem
        }
        try finish(entry, success)
    }

    /// Verschiebt auf ein anderes Laufwerk. Das Original bleibt, bis die Kopie geprüft und an ihrem Platz ist.
    /// Bei verlorener Verbindung bleibt der Eintrag offen, `settle` räumt später auf.
    private func copy(_ entry: HistoryEntry, from: String, to: String, success: HistoryEntry.State,
                      failure: HistoryEntry.State) throws {
        let temporary = Path.join(Path.parent(to), Self.temporaryPrefix + UUID().uuidString)
        try saved { try $0.setTemporary(temporary, for: entry) }
        var isPlaced = false
        do {
            let report = copying
            var shown = -1
            try files.copy(from, to: temporary) { share in
                let percent = Int(share * 100)
                if percent != shown {
                    shown = percent
                    report?(share)
                }
                return !Task.isCancelled
            }
            // Hat jemand das Original währenddessen verändert, gilt die Kopie nicht.
            guard let now = try files.status(from), matches(entry, now),
                  let copied = try files.status(temporary), matches(entry, copied) else { throw FileError.copyDiffers }
            try files.rename(temporary, to: to)
            isPlaced = true
            try files.removeFile(from)
        } catch let error as FileError {
            let problem = try problem(error, volume: entry.volume, entry.targetVolume)
            do {
                // Zurück auf Anfang, aber nur, wenn das Original wirklich noch da ist.
                guard let original = try files.status(from), matches(entry, original) else { throw problem }
                let leftover = isPlaced ? to : temporary
                if try files.status(leftover) != nil { try files.removeFile(leftover) }
            } catch let error as FileError {
                throw try self.problem(error, volume: entry.volume, entry.targetVolume)
            }
            if error == .cancelled {
                if failure == .failed { try saved { try $0.remove(entry) } } else { try saved { try $0.set(failure, for: entry) } }
                throw Halt(stop: .cancelled)
            }
            try saved { try $0.set(failure, for: entry) }
            throw problem
        }
        try finish(entry, success)
    }

    private func finish(_ entry: HistoryEntry, _ state: HistoryEntry.State) throws {
        try saved { entry.kind == .folder ? try $0.finishFolder(entry, state: state) : try $0.set(state, for: entry) }
    }

    // MARK: Rückgängig

    public func undo(run: Int64, progress: @Sendable (Int) -> Void = { _ in },
                     copying: @escaping @Sendable (Double) -> Void = { _ in }) async -> UndoReport {
        self.copying = copying
        defer { self.copying = nil }
        return await undo(progress: progress) { try $0.entries(run: run).filter { $0.state == .done }.reversed() }
    }

    /// Macht eine einzelne Datei rückgängig und räumt dabei leer gewordene, selbst angelegte Ordner auf.
    public func undo(entry id: Int64) async -> UndoReport {
        await undo { history in
            guard let entry = try history.entry(id), entry.state == .done else { return [] }
            let folders = try history.entries(run: entry.run).reversed().filter {
                $0.kind == .createFolder && $0.state == .done && entry.target.hasPrefix($0.target + "/")
            }
            return [entry] + folders
        }
    }

    private func undo(progress: @Sendable (Int) -> Void = { _ in }, _ select: (History) throws -> [HistoryEntry]) async -> UndoReport {
        var report = UndoReport()
        do {
            try settleOpenEntries()
            for id in try saved(select).map(\.id) {
                if Task.isCancelled { throw Halt(stop: .cancelled) }
                // Neu laden, weil ein Ordner den Pfad inzwischen verschoben haben kann.
                guard let entry = try saved({ try $0.entry(id) }), entry.state == .done else { continue }
                let step = RenameStep(kind: entry.kind == .file ? .file : .folder, source: entry.target, target: entry.source)
                do {
                    try restore(entry)
                    if entry.kind != .createFolder { report.restored.append(step) }
                } catch let problem as RenameProblem {
                    report.failed.append(.init(step: step, problem: problem))
                }
                progress(report.restored.count + report.failed.count)
                await Task.yield()
            }
        } catch {
            report.stop = (error as? Halt)?.stop ?? .historyUnavailable
        }
        return report
    }

    private func restore(_ entry: HistoryEntry) throws {
        guard files.isConnected(volume: entry.volume), files.isConnected(volume: entry.targetVolume) else {
            throw Halt(stop: .connectionLost)
        }
        let status = try check(entry.target, volume: entry.targetVolume)
        if entry.kind == .createFolder {
            try saved { try $0.set(.undoing, for: entry) }
            do {
                if status != nil { try files.removeFolder(entry.target) }
                try saved { try $0.set(.undone, for: entry) }
            } catch let error as FileError {
                let problem = try problem(error, volume: entry.volume)
                try saved { try $0.set(.done, for: entry) }
                // Liegt noch etwas darin, bleibt der Ordner stehen. Das ist kein Fehler.
                if problem != .file(.notEmpty) && problem != .file(.exists) { throw problem }
            }
            return
        }
        guard let status else { throw RenameProblem.file(.missing) }
        guard matches(entry, status) else { throw RenameProblem.changed }
        guard try check(Path.parent(entry.source), volume: entry.volume)?.isDirectory == true else {
            throw RenameProblem.oldFolderMissing
        }
        if !Self.isSamePlace(entry.source, entry.target),
           try check(entry.source, volume: entry.volume) != nil {
            throw RenameProblem.file(.exists)
        }
        try saved { try $0.set(.undoing, for: entry) }
        try move(entry, from: entry.target, to: entry.source, success: .undone, failure: .done)
    }

    // MARK: Verlauf

    /// `nil`, wenn der Verlauf nicht lesbar ist.
    public func runs() -> [HistoryRun]? { try? saved { try $0.runs() } }

    /// Klärt nach einem Absturz, wie weit unterbrochene Vorgänge gekommen sind.
    /// Liefert die Zahl der geklärten und der weiter offenen Vorgänge.
    public func recover() -> (settled: Int, open: Int) {
        guard let entries = try? saved({ try $0.open() }), !entries.isEmpty else { return (0, 0) }
        try? settleOpenEntries()
        let open = (try? saved { try $0.open() })?.count ?? entries.count
        return (entries.count - open, open)
    }

    private func settleOpenEntries() throws {
        for id in try saved({ try $0.open() }).map(\.id) {
            guard let entry = try saved({ try $0.entry(id) }) else { continue }
            // Ist das Laufwerk gerade nicht da, bleibt der Eintrag offen.
            guard files.isConnected(volume: entry.volume), files.isConnected(volume: entry.targetVolume) else { continue }
            do { try settle(entry) } catch is FileError { continue }
        }
    }

    private func settle(_ entry: HistoryEntry) throws {
        let wasUndoing = entry.state == .undoing
        if entry.isCopy { return try settleCopy(entry, wasUndoing: wasUndoing) }
        if let temporary = entry.temporary, try files.status(temporary) != nil {
            let (goal, other) = wasUndoing ? (entry.source, entry.target) : (entry.target, entry.source)
            do { try files.rename(temporary, to: goal) } catch { try files.rename(temporary, to: other) }
        }
        let isAtTarget = try isPresent(entry, at: entry.target)
        if entry.kind == .createFolder {
            try saved { try $0.set(isAtTarget ? .done : (wasUndoing ? .undone : .failed), for: entry) }
            return
        }
        let isAtSource = try isPresent(entry, at: entry.source)
        switch (isAtTarget && !isAtSource, isAtSource && !isAtTarget, wasUndoing) {
        case (true, _, false): try finish(entry, .done)
        case (_, true, true): try finish(entry, .undone)
        case (_, _, true): try saved { try $0.set(.done, for: entry) }
        default: try saved { try $0.set(.failed, for: entry) }
        }
    }

    /// Liegen Original und Kopie nebeneinander, bleibt das Original und die eigene Kopie verschwindet.
    private func settleCopy(_ entry: HistoryEntry, wasUndoing: Bool) throws {
        let (from, to) = wasUndoing ? (entry.target, entry.source) : (entry.source, entry.target)
        let isAtStart = try isPresent(entry, at: from)
        let before: HistoryEntry.State = wasUndoing ? .done : .failed
        if let temporary = entry.temporary, Path.name(temporary).hasPrefix(Self.temporaryPrefix), isAtStart,
           try files.status(temporary) != nil {
            // Die Kopie hatte ihren Platz noch nicht erreicht.
            try files.removeFile(temporary)
            return try saved { try $0.set(before, for: entry) }
        }
        let isAtGoal = try isPresent(entry, at: to)
        if isAtStart && isAtGoal { try files.removeFile(to) }
        if !isAtStart && isAtGoal {
            try finish(entry, wasUndoing ? .undone : .done)
        } else {
            try saved { try $0.set(before, for: entry) }
        }
    }

    /// Vergleicht auch die Schreibweise, die `status` auf den meisten Laufwerken ignoriert.
    private func isPresent(_ entry: HistoryEntry, at path: String) throws -> Bool {
        guard let status = try files.status(path) else { return false }
        if entry.kind == .createFolder { return status.isDirectory }
        let names = try files.names(in: Path.parent(path))
        return matches(entry, status) && names.contains(Path.name(path))
    }

    // MARK: Hilfen

    private func matches(_ entry: HistoryEntry, _ status: FileStatus) -> Bool {
        guard entry.kind == .file else { return status.isDirectory }
        return !status.isDirectory && status.size == entry.size && abs(status.modified - entry.modified) <= Self.dateTolerance
    }

    private static func isSamePlace(_ first: String, _ second: String) -> Bool {
        Path.fold(first) == Path.fold(second)
    }

    /// Merkt sich NAS-Laufwerke, damit ein verschwundenes nicht für einen normalen Ordner gehalten wird.
    private func volume(of path: String) -> String {
        let parts = path.split(separator: "/", maxSplits: 2)
        let share = parts.count > 1 && parts[0] == "Volumes" ? "/Volumes/\(parts[1])" : "/"
        if shares.contains(share) { return share }
        let volume = files.volume(of: Path.parent(path)) ?? share
        if volume == share { shares.insert(share) }
        return volume
    }

    /// Laufwerk des nächsten vorhandenen Ordners über dem Ziel. `nil`, wenn es keins gibt.
    private func targetVolume(of path: String) throws -> String? {
        let parts = path.split(separator: "/", maxSplits: 2)
        if parts.count > 1, parts[0] == "Volumes" {
            let share = "/Volumes/\(parts[1])"
            // Sonst landeten Dateien in einem leeren Ordner, den ein getrenntes Laufwerk hinterlassen hat.
            guard files.volume(of: share) == share else { throw Halt(stop: .connectionLost) }
        }
        var folder = Path.parent(path)
        while true {
            if let volume = files.volume(of: folder) { return volume }
            if folder == "/" { return nil }
            folder = Path.parent(folder)
        }
    }

    /// Unterscheidet einen Fehler bei einer Datei von einem verschwundenen Laufwerk.
    private func problem(_ error: FileError, volume: String...) throws -> RenameProblem {
        if error == .connectionLost || !volume.allSatisfy(files.isConnected) { throw Halt(stop: .connectionLost) }
        return .file(error)
    }

    private func check(_ path: String, volume: String) throws -> FileStatus? {
        do {
            let status = try files.status(path)
            // Ein getrenntes Laufwerk sieht aus, als fehlte die Datei.
            if status == nil, !files.isConnected(volume: volume) { throw Halt(stop: .connectionLost) }
            return status
        } catch let error as FileError {
            throw try problem(error, volume: volume)
        }
    }

    private func saved<T>(_ body: (History) throws -> T) throws -> T {
        do {
            let history = try openHistory ?? History(url: url)
            openHistory = history
            return try body(history)
        } catch {
            throw Halt(stop: .historyUnavailable)
        }
    }
}
