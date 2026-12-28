import FileOps
import Foundation
import Matching
import MediaProbe
import Observation
import Parser
import Providers

/// Eine Zeile im Hauptfenster.
struct MediaItem: Identifiable, Sendable {
    enum State: Equatable, Sendable {
        case reading
        case searching
        case ready(Proposal)
        case failed(ProviderError)
    }

    var url: URL
    /// Aus dem Dateinamen gelesen oder in der manuellen Suche festgelegt.
    var parsed: ParsedName
    var media: MediaDetails?
    var state: State
    /// Entscheidung des Nutzers; ohne sie sind nur sichere Zeilen ausgewählt.
    var choice: Bool?
    /// Zielpfad, Konflikte und Hinweise, sobald geplant.
    var plan: RenamePlan.File?
    /// Warum das letzte Umbenennen scheiterte.
    var renameProblem: RenameProblem?

    var id: URL { url }
    var name: String { url.lastPathComponent }
    var proposal: Proposal? { if case .ready(let proposal) = state { proposal } else { nil } }
    var conflict: RenamePlan.Conflict? { plan?.conflict }
    var episodeName: EpisodeName? { if case .episode(let name) = parsed { name } else { nil } }

    /// Berücksichtigt auch den Ordner: Ein richtiger Name am falschen Ort ist noch nicht korrekt.
    var status: Proposal.Status? {
        guard let status = proposal?.status else { return nil }
        // Eine Serie, die es in der Ablage noch nicht gibt, soll der Nutzer bestätigen.
        if needsNewSeries && (status == .alreadyCorrect || status == .certain) { return .uncertain }
        return status == .alreadyCorrect && plan?.isUnchanged == false ? .certain : status
    }

    var needsNewSeries: Bool { plan?.destination?.kind == .newSeries }

    /// Nur grüne und gelbe Zeilen ohne Konflikt lassen sich auswählen.
    var isSelectable: Bool { (status == .certain || status == .uncertain) && conflict == nil && plan != nil }
    var isSelected: Bool {
        isSelectable && (choice ?? (status == .certain)) && (!needsNewSeries || confirmedFolders == plan?.destination?.folders)
    }

    /// Neue Serienordner, die der Nutzer bestätigt hat. Ein früher gesetzter Haken oder ein
    /// selbst gewählter Treffer reicht nicht, weil er den Ordner dabei nicht gesehen hat.
    private var confirmedFolders: [String]?

    mutating func select(_ isSelected: Bool) {
        choice = isSelected
        confirmedFolders = isSelected && needsNewSeries ? plan?.destination?.folders : nil
    }

    var request: RenameRequest? {
        guard let proposal, let newName = proposal.newName, let chosen = proposal.chosen else { return nil }
        var episode: RenameRequest.Episode?
        if case .episode(let name) = parsed {
            episode = .init(seriesTitles: [chosen.displayTitle, chosen.originalTitle] + chosen.alternativeTitles,
                            year: chosen.year, season: name.season)
        }
        return RenameRequest(path: url.path, newName: newName, episode: episode, isCertain: proposal.status != .uncertain)
    }
    var file: Resolver.File { Resolver.File(name: name, parsed: parsed, media: media) }
}

@MainActor @Observable
final class MediaLibrary {
    private(set) var items: [MediaItem] {
        get {
            _ = revision
            return storage
        }
        _modify {
            defer { revision += 1 }
            yield &storage
        }
    }
    private(set) var isWorking = false
    private(set) var unreadableCount = 0
    /// Letztes Problem mit einem Anbieter, für den Hinweis über der Liste.
    private(set) var problem: ProviderError?
    var showsImporter = false
    var asksForUndo = false
    var showsSetup = false
    /// Markierte Zeile, für ⌘F.
    var highlighted: String?
    /// Datei, für die das Suchfenster offen ist.
    var manualItem: MediaItem?

    /// Vorgeschlagene Ordnerumbenennungen als eigene Zeilen.
    private(set) var plan = RenamePlan()
    private(set) var usesSeriesFolders = UserDefaults.standard.bool(forKey: "seriesFolders")
    /// Verschiebt beim Umbenennen in die Ablageordner aus den Einstellungen.
    private(set) var movesFiles = UserDefaults.standard.bool(forKey: "movesFiles")
    private(set) var movieFolder = UserDefaults.standard.string(forKey: "movieFolder")
    private(set) var seriesFolder = UserDefaults.standard.string(forKey: "seriesFolder")
    /// Fortschritt des laufenden Umbenennens oder Rückgängigmachens.
    private(set) var progress: Progress?
    /// Unterbrochener Durchgang zum Fortsetzen.
    private(set) var paused: Paused?
    private(set) var notice: Notice?
    private(set) var history: [HistoryRun] = []

    struct Progress {
        var title: String
        var done = 0
        var total: Int
        /// Anteil der Datei, die gerade auf ein anderes Laufwerk kopiert wird.
        var share = 0.0

        var value: Double { min(Double(done) + share, Double(total)) }
        var text: String {
            let count = "\(title): \(done) von \(total)"
            return share > 0 && share < 1 ? "\(count), nächste \(Int(share * 100)) %" : count
        }
    }

    struct Paused {
        var run: Int64?
        var steps: [RenameStep]
        var stop: RenameReport.Stop
        var done: Int
    }

    struct Notice {
        var text: String
        var isGood: Bool
    }

    let services: SearchServices

    /// Beim Einlesen ändern sich Tausende Zeilen kurz hintereinander. Die Oberfläche erfährt davon gesammelt über `revision`.
    @ObservationIgnored private var storage: [MediaItem] = []
    private var revision = 0
    @ObservationIgnored private var publishing: Task<Void, Never>?
    private static let publishInterval = Duration.milliseconds(250)

    @ObservationIgnored private var indexByURL: [URL: Int] = [:]
    private var work: Task<Void, Never>?
    private var planning: Task<Void, Never>?
    private var renaming: Task<Void, Never>?
    private var folderChoices: [String: Bool] = [:]
    /// Die Vorschau entspricht dem letzten Stand der Liste.
    private(set) var isPlanned = true
    @ObservationIgnored private var planIsPending = false
    @ObservationIgnored private var isPlanning = false
    @ObservationIgnored private var needsPlanAgain = false
    private let planner = RenamePlanner()
    private let renamer = Renamer(historyURL: AppInfo.dataURL("history.sqlite"))

    /// Auf dem NAS werden höchstens drei Dateien gleichzeitig gelesen.
    private static let parallelProbes = 3
    private static let parallelSearches = 6

    init(services: SearchServices) {
        self.services = services
    }

    // MARK: Aktionen

    func add(_ urls: [URL]) {
        guard progress == nil else { return }
        notice = nil
        let planner = planner
        Task { await planner.forget() }
        enqueue { await self.load(urls) }
    }

    /// Sucht für alle Zeilen erneut, bei denen ein Anbieter versagt hat oder nur ein Ersatz einsprang.
    func retry() {
        enqueue {
            self.problem = nil
            let failed = self.items.filter {
                if case .failed = $0.state { true } else { $0.proposal?.problem != nil && $0.choice == nil }
            }.map(\.url)
            for url in failed { self.update(url) { $0.state = .searching } }
            await self.process(failed)
        }
    }

    func clear() {
        guard progress == nil else { return }
        work?.cancel()
        work = nil
        planning?.cancel()
        plan = RenamePlan()
        folderChoices = [:]
        isPlanned = true
        planIsPending = false
        isPlanning = false
        needsPlanAgain = false
        paused = nil
        notice = nil
        highlighted = nil
        manualItem = nil
        items = []
        indexByURL = [:]
        unreadableCount = 0
        problem = nil
        isWorking = false
    }

    func setSelected(_ isSelected: Bool, for id: MediaItem.ID) {
        update(id) { $0.select(isSelected) }
    }

    func setSelected(_ isSelected: Bool, folder: RenamePlan.Folder) {
        folderChoices[folder.path] = isSelected
        schedulePlan(delay: .zero)
    }

    func setSeriesFolders(_ isOn: Bool) {
        usesSeriesFolders = isOn
        store(isOn, "seriesFolders")
        schedulePlan(delay: .zero)
    }

    func setMovesFiles(_ isOn: Bool) {
        movesFiles = isOn
        store(isOn, "movesFiles")
        refresh()
    }

    func setMovieFolder(_ path: String?) {
        movieFolder = path
        store(path, "movieFolder")
        refresh()
    }

    func setSeriesFolder(_ path: String?) {
        seriesFolder = path
        store(path, "seriesFolder")
        refresh()
    }

    /// Oberflächentests ändern nie die Einstellungen des Nutzers.
    private func store(_ value: Any?, _ key: String) {
        guard !AppInfo.isUITest else { return }
        UserDefaults.standard.set(value, forKey: key)
    }

    func selectUncertain() {
        for index in items.indices where items[index].status == .uncertain { items[index].select(true) }
    }

    func choose(_ title: TitleDetails, for id: MediaItem.ID) {
        guard progress == nil, let index = indexByURL[id], let current = items[index].proposal else { return }
        let file = items[index].file
        let resolver = services.resolver
        Task {
            do {
                let proposal = try await resolver.proposal(for: file, choosing: title, from: current.choices)
                // Selbst gewählt heißt bestätigt, auch wenn etwa ein Platzhalter gelb bleibt.
                update(id) {
                    $0.state = .ready(proposal)
                    $0.choice = true
                }
                schedulePlan()
            } catch {
                problem = Self.providerError(error)
            }
        }
    }

    // MARK: Manuelle Suche

    func openManualSearch(for path: String?) {
        guard progress == nil, let path, let item = items.first(where: { $0.url.path == path }) else { return }
        manualItem = item
    }

    /// Alle Dateien mit demselben Seriennamen, einschließlich der übergebenen.
    func sameSeries(as item: MediaItem) -> [MediaItem] {
        guard let key = item.episodeName.map(SeriesMemory.key), !key.isEmpty else { return [item] }
        return items.filter { $0.episodeName.map(SeriesMemory.key) == key }
    }

    /// Weist einen selbst gewählten Titel zu. Liefert eine Meldung, wenn das scheitert.
    func assign(_ title: TitleDetails, as target: ParsedName, toWholeSeries: Bool, for id: MediaItem.ID) async -> String? {
        guard progress == nil, let original = item(id) else { return "Die Datei steht nicht mehr in der Liste." }
        let others = toWholeSeries ? sameSeries(as: original).filter { $0.id != id } : []
        var changed = original
        changed.parsed = target
        if case .movie = target, changed.media == nil { changed.media = await Self.probe(changed.url) }
        do {
            // Nur Titel derselben Art taugen später als Alternative.
            let choices = (original.episodeName == nil) == (changed.episodeName == nil) ? original.proposal?.choices ?? [] : []
            let proposal = try await services.resolver.proposal(for: changed.file, choosing: title,
                                                                from: [title] + choices.filter { $0 != title }.prefix(5))
            var proposals = [(id, changed, proposal)]
            for other in others {
                proposals.append((other.id, other, try await services.resolver.proposal(for: other.file, choosing: title, from: [title])))
            }
            for (id, item, proposal) in proposals {
                update(id) {
                    $0.parsed = item.parsed
                    $0.media = item.media
                    $0.state = .ready(proposal)
                    $0.choice = true
                }
            }
        } catch {
            return Self.providerError(error).germanMessage
        }
        schedulePlan()
        if toWholeSeries, let name = original.episodeName, !(await services.remember(title, for: name)) {
            notice = Notice(text: "Die Zuordnung gilt jetzt, ließ sich aber nicht für später merken.", isGood: false)
        }
        return nil
    }

    // MARK: Übersicht

    /// Anzahl je Filter, in einem Durchgang gezählt.
    var counts: [PreviewFilter: Int] {
        var counts: [PreviewFilter: Int] = [:]
        for item in items {
            for filter in PreviewFilter.allCases where filter.includes(item) { counts[filter, default: 0] += 1 }
        }
        return counts
    }

    struct DestinationCounts {
        var movies = 0, episodes = 0, newSeries = 0
        var movieFolderMissing = false, seriesFolderMissing = false
    }

    /// Wie viele Dateien in welche Ablage kommen, einschließlich noch nicht ausgewählter.
    var destinationCounts: DestinationCounts {
        var counts = DestinationCounts()
        for item in items {
            guard let plan = item.plan else { continue }
            let isMovie = item.episodeName == nil
            if plan.conflict == .destinationUnavailable {
                if isMovie { counts.movieFolderMissing = true } else { counts.seriesFolderMissing = true }
            }
            guard plan.conflict == nil, !plan.isUnchanged, let destination = plan.destination else { continue }
            if isMovie { counts.movies += 1 } else { counts.episodes += 1 }
            if destination.kind == .newSeries { counts.newSeries += 1 }
        }
        return counts
    }

    /// Anteil der fertig gesuchten Dateien, solange noch eingelesen wird.
    var readShare: Double? {
        guard isWorking, !items.isEmpty else { return nil }
        return Double(items.count { $0.state != .reading && $0.state != .searching }) / Double(items.count)
    }

    var unreadableText: String {
        unreadableCount == 1 ? "1 Ordner oder Datei war nicht lesbar." : "\(unreadableCount) Ordner oder Dateien waren nicht lesbar."
    }

    // MARK: Planen

    var selectedFiles: [MediaItem] { items.filter(\.isSelected) }
    var canRename: Bool {
        isPlanned && !isWorking && progress == nil && paused == nil && (!plan.acceptedFolders.isEmpty || items.contains(where: \.isSelected))
    }

    /// Fasst viele Änderungen kurz hintereinander zu einer Planung zusammen. `delay` null heißt: der Nutzer wartet darauf.
    private func schedulePlan(delay: Duration = .milliseconds(200)) {
        if isPlanned { isPlanned = false }
        // Eine laufende Planung darf fertig werden, sonst käme beim Einlesen nie eine zum Zug.
        if planIsPending && delay > .zero {
            needsPlanAgain = needsPlanAgain || isPlanning
            return
        }
        planIsPending = true
        isPlanning = false
        needsPlanAgain = false
        planning?.cancel()
        planning = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            isPlanning = true
            let result = await planner.plan(storage.compactMap(\.request), seriesFolders: usesSeriesFolders, folderChoices: folderChoices,
                                            destinations: movesFiles ? Destinations(movies: movieFolder, series: seriesFolder) : nil)
            guard !Task.isCancelled else { return }
            isPlanning = false
            planIsPending = false
            plan = result
            for index in storage.indices {
                storage[index].plan = storage[index].request.flatMap { result.files[$0.path] }
            }
            revision += 1
            if needsPlanAgain { schedulePlan(delay: delay) } else { isPlanned = true }
        }
    }

    // MARK: Umbenennen

    func rename() {
        guard canRename else { return }
        run(plan.steps(for: selectedFiles.map(\.url.path)), continuing: nil, alreadyDone: 0)
    }

    func resume() {
        guard let paused, progress == nil else { return }
        run(paused.steps, continuing: paused.run, alreadyDone: paused.done)
    }

    /// Der Rest bleibt einfach unverändert in der Liste.
    func discardPaused() {
        paused = nil
        refresh()
    }

    func stop() { renaming?.cancel() }

    func dismissNotice() { notice = nil }

    private func run(_ steps: [RenameStep], continuing run: Int64?, alreadyDone: Int) {
        notice = nil
        paused = nil
        for index in items.indices { items[index].renameProblem = nil }
        let moves = movesFiles
        progress = Progress(title: moves ? "Wird verschoben" : "Wird umbenannt", done: alreadyDone, total: alreadyDone + steps.count)
        renaming = Task {
            // Große Dateien brauchen auf dem Weg zum NAS Minuten; der Mac soll dabei nicht einschlafen.
            let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Dateien verschieben")
            defer { ProcessInfo.processInfo.endActivity(activity) }
            let report = await renamer.rename(steps, continuing: run, progress: { count in
                Task { @MainActor in
                    self.progress?.done = alreadyDone + count
                    self.progress?.share = 0
                }
            }, copying: { share in
                Task { @MainActor in self.progress?.share = share }
            })
            apply(report)
            let done = alreadyDone + report.renamed.count + report.failed.count
            if let stop = report.stop {
                paused = Paused(run: report.run, steps: report.remaining, stop: stop, done: done)
            } else {
                notice = Notice(text: Self.summary(report, moved: moves), isGood: report.failed.isEmpty)
            }
            progress = nil
            refresh()
            await loadHistory()
        }
    }

    private func apply(_ report: RenameReport) {
        // Auch nach „Anhalten“ müssen erledigte Dateien ihren neuen Pfad bekommen.
        let positions = Dictionary(items.enumerated().map { ($1.url.path, $0) }, uniquingKeysWith: { first, _ in first })
        func update(_ path: String, _ change: (inout MediaItem) -> Void) {
            if let index = positions[path] { change(&items[index]) }
        }
        let folders = report.renamed.filter { $0.kind == .folder }
        for step in report.renamed where step.kind == .file {
            update(step.source) { item in
                item.url = URL(filePath: step.target)
                item.choice = nil
                if var proposal = item.proposal {
                    proposal.status = .alreadyCorrect
                    proposal.notes = []
                    item.state = .ready(proposal)
                }
            }
        }
        for failure in report.failed where failure.step.kind == .file {
            update(failure.step.source) { $0.renameProblem = failure.problem }
        }
        // Danach, weil die Schritte noch die Pfade vor dem Durchgang nennen.
        for folder in folders { relocate(from: folder.source, to: folder.target) }
        rebuildIndex()
    }

    private func relocate(from: String, to: String) {
        for index in items.indices where items[index].url.path.hasPrefix(from + "/") {
            items[index].url = URL(filePath: to + items[index].url.path.dropFirst(from.count))
        }
    }

    private func rebuildIndex() {
        indexByURL = Dictionary(items.enumerated().map { ($1.url, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// Liest die Ordner neu ein, etwa weil ein Laufwerk dazukam.
    func refresh() {
        // Der bisherige Plan gilt ab sofort nicht mehr.
        isPlanned = false
        Task {
            await planner.forget()
            schedulePlan(delay: .zero)
        }
    }

    private static func summary(_ report: RenameReport, moved: Bool) -> String {
        let files = report.renamed.count { $0.kind == .file }
        let folders = report.renamed.count { $0.kind == .folder }
        let done = report.renamed.isEmpty ? "Nichts umbenannt." : "\(countText(files: files, folders: folders)) \(moved ? "umbenannt und verschoben" : "umbenannt")."
        return report.failed.isEmpty ? done : "\(done) \(report.failed.count) fehlgeschlagen, siehe Liste."
    }

    nonisolated static func countText(files: Int, folders: Int) -> String {
        let fileText = files == 1 ? "1 Datei" : "\(files) Dateien"
        if folders == 0 { return fileText }
        return files == 0 ? "\(folders) Ordner" : "\(fileText) und \(folders) Ordner"
    }

    // MARK: Verlauf

    /// Klärt beim Start, was ein Absturz offen gelassen hat.
    func recover() async {
        let result = await renamer.recover()
        if result.open > 0 {
            notice = Notice(text: "Ein unterbrochener Vorgang ist noch ungeklärt. Verbinde das Laufwerk und starte die App neu.", isGood: false)
        } else if result.settled > 0 {
            notice = Notice(text: "Beim letzten Mal wurde das Umbenennen unterbrochen. Der Verlauf ist jetzt wieder auf dem richtigen Stand.", isGood: true)
        }
        await loadHistory()
    }

    func loadHistory() async { history = await renamer.runs() ?? [] }

    var lastUndoable: HistoryRun? { history.first(where: \.canUndo) }
    var canUndo: Bool { progress == nil && paused == nil && !isWorking }

    func undo(run: HistoryRun) {
        undo(total: run.entries.count { $0.state == .done && $0.kind != .createFolder }) { renamer, progress in
            await renamer.undo(run: run.id, progress: progress, copying: { share in
                Task { @MainActor in self.progress?.share = share }
            })
        }
    }

    func undo(entry: HistoryEntry) {
        undo(total: 1) { renamer, _ in await renamer.undo(entry: entry.id) }
    }

    private func undo(total: Int, _ action: @escaping @Sendable (Renamer, @escaping @Sendable (Int) -> Void) async -> UndoReport) {
        guard canUndo else { return }
        notice = nil
        progress = Progress(title: "Wird rückgängig gemacht", total: total)
        renaming = Task {
            let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Dateien zurückverschieben")
            defer { ProcessInfo.processInfo.endActivity(activity) }
            let report = await action(renamer) { count in
                Task { @MainActor in
                    self.progress?.done = count
                    self.progress?.share = 0
                }
            }
            notice = Self.notice(for: report)
            progress = nil
            reload(report.restored)
            await loadHistory()
        }
    }

    /// Wiederhergestellte Dateien, die in der Liste stehen, werden neu eingelesen.
    private func reload(_ steps: [RenameStep]) {
        var restored: [URL] = []
        var removed = Set<String>()
        // Auf einmal entfernen, einzeln wäre es bei tausend Dateien spürbar langsam.
        func removeFiles() {
            guard !removed.isEmpty else { return }
            items.removeAll { removed.contains($0.url.path) }
            removed = []
        }
        var listed = Set(items.map(\.url.path))
        for step in steps {
            if step.kind == .folder {
                removeFiles()
                relocate(from: step.source, to: step.target)
                listed = Set(items.map(\.url.path))
                restored = restored.map {
                    $0.path.hasPrefix(step.source + "/") ? URL(filePath: step.target + $0.path.dropFirst(step.source.count)) : $0
                }
            } else if listed.contains(step.source) {
                removed.insert(step.source)
                restored.append(URL(filePath: step.target))
            }
        }
        removeFiles()
        rebuildIndex()
        refresh()
        guard !restored.isEmpty else { return }
        enqueue { await self.load(restored) }
    }

    private static func notice(for report: UndoReport) -> Notice {
        let files = report.restored.count { $0.kind == .file }
        let folders = report.restored.count { $0.kind == .folder }
        var text = report.restored.isEmpty ? "Nichts wiederhergestellt." : "\(countText(files: files, folders: folders)) wiederhergestellt."
        if let stop = report.stop { text += " " + stop.text }
        for failure in report.failed.prefix(3) {
            text += " „\((failure.step.source as NSString).lastPathComponent)“: \(failure.problem.text)"
        }
        if report.failed.count > 3 { text += " Und \(report.failed.count - 3) weitere." }
        return Notice(text: text, isGood: report.failed.isEmpty && report.stop == nil)
    }

    // MARK: Ablauf

    private func enqueue(_ job: @escaping @MainActor () async -> Void) {
        let previous = work
        isWorking = true
        work = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await job()
            if !Task.isCancelled { isWorking = false }
        }
    }

    private func load(_ urls: [URL]) async {
        let known = Set(items.map(\.url))
        let scan = Task.detached(priority: .userInitiated) { () -> ([MediaItem], Int) in
            let result = MediaScanner.scan(urls)
            return (result.files.filter { !known.contains($0) }.map(Self.item(for:)), result.unreadable.count)
        }
        let (newItems, unreadable) = await withTaskCancellationHandler {
            await scan.value
        } onCancel: {
            scan.cancel()
        }
        guard !Task.isCancelled else { return }
        for item in newItems {
            indexByURL[item.url] = storage.count
            storage.append(item)
        }
        revision += 1
        unreadableCount += unreadable
        await process(newItems.map(\.url))
    }

    /// Liest Filme mit MediaInfo und sucht währenddessen schon nach allem, was bereit ist.
    private func process(_ urls: [URL]) async {
        let (ready, continuation) = AsyncStream.makeStream(of: URL.self)
        let waiting = urls.filter { item($0)?.state == .reading }
        for url in urls where item(url)?.state == .searching { continuation.yield(url) }

        async let probing: Void = Self.forEach(waiting, parallel: Self.parallelProbes) { url in
            let media = await Self.probe(url)
            await self.collect(url) {
                $0.media = media
                $0.state = .searching
            }
            continuation.yield(url)
        }
        async let searching: Void = Self.forEach(ready, parallel: Self.parallelSearches) { url in
            await self.search(url)
        }
        await probing
        continuation.finish()
        await searching
    }

    private func search(_ url: URL) async {
        guard let item = item(url) else { return }
        do {
            let proposal = try await services.resolver.proposal(for: item.file)
            guard !Task.isCancelled else { return }
            if let problem = proposal.problem, self.problem != problem { self.problem = problem }
            collect(url) { $0.state = .ready(proposal) }
            schedulePlan(delay: .seconds(1))
        } catch is CancellationError {
            return
        } catch {
            report(Self.providerError(error), for: url)
        }
    }

    private func report(_ error: ProviderError, for url: URL) {
        guard !Task.isCancelled else { return }
        if problem != error { problem = error }
        collect(url) { $0.state = .failed(error) }
    }

    private func item(_ url: URL) -> MediaItem? { indexByURL[url].map { storage[$0] } }

    private func update(_ url: URL, _ change: (inout MediaItem) -> Void) {
        guard !Task.isCancelled, let index = indexByURL[url] else { return }
        change(&items[index])
    }

    /// Wie `update`, zeigt die Änderung aber erst mit der nächsten Sammelaktualisierung.
    private func collect(_ url: URL, _ change: (inout MediaItem) -> Void) {
        guard !Task.isCancelled, let index = indexByURL[url] else { return }
        change(&storage[index])
        guard publishing == nil else { return }
        publishing = Task {
            try? await Task.sleep(for: Self.publishInterval)
            publishing = nil
            revision += 1
        }
    }

    private nonisolated static func providerError(_ error: any Error) -> ProviderError {
        error as? ProviderError ?? .unavailable(.tmdb)
    }

    private nonisolated static func forEach<Items: AsyncSequence & Sendable>(
        _ urls: Items, parallel: Int, _ body: @escaping @Sendable (URL) async -> Void
    ) async where Items.Element == URL {
        await withTaskGroup(of: Void.self) { group in
            var running = 0
            var iterator = urls.makeAsyncIterator()
            while !Task.isCancelled, let url = try? await iterator.next() {
                if running >= parallel {
                    await group.next()
                    running -= 1
                }
                group.addTask { await body(url) }
                running += 1
            }
        }
    }

    private nonisolated static func forEach(
        _ urls: [URL], parallel: Int, _ body: @escaping @Sendable (URL) async -> Void
    ) async {
        await forEach(AsyncStream { continuation in
            for url in urls { continuation.yield(url) }
            continuation.finish()
        }, parallel: parallel, body)
    }

    private nonisolated static func probe(_ url: URL) async -> MediaDetails? {
        // MediaInfo blockiert; ein eigener Thread hält die übrigen Aufgaben frei.
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: try? MediaProbe.read(url))
            }
        }
    }

    private nonisolated static func item(for url: URL) -> MediaItem {
        let parent = url.deletingLastPathComponent()
        let folders = [parent.lastPathComponent, parent.deletingLastPathComponent().lastPathComponent]
        let parsed = NameParser.parse(fileName: url.lastPathComponent, folders: folders)
        return switch parsed {
        case .movie: MediaItem(url: url, parsed: parsed, state: .reading)
        case .episode: MediaItem(url: url, parsed: parsed, state: .searching)
        case .unknown: MediaItem(url: url, parsed: parsed, state: .ready(Proposal(status: .none, notes: [.nameNotUnderstood])))
        }
    }
}
