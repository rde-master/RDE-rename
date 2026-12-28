import Dispatch
import Matching
import Naming
import Parser

/// Bestimmt Zielpfade, Konflikte und Hinweise. Liest nur, ändert nichts.
public actor RenamePlanner {
    private let queue = DispatchSerialQueue(label: "de.rde-master.RDE-rename.planner", qos: .userInitiated)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let files: any FileSystem
    /// Ordnerinhalte bleiben gemerkt, damit eine geänderte Auswahl das NAS nicht erneut belastet.
    private var listings: [String: Listing] = [:]

    private struct Listing {
        var names: [String]
        var folded: Set<String>
        /// Dateien, die keine Videos sind, in Vergleichsform.
        var others: [String]
    }

    private struct SeriesPlace: Hashable {
        var folder: String
        var titles: [String]
        var year: Int?
    }

    // Bei vielen Dateien derselben Serie stellt sich dieselbe Frage immer wieder.
    private var folderStates: [String: Bool] = [:]
    private var seasonParents: [SeriesPlace: String?] = [:]
    private var seasonNames: [String: [(season: Int, name: String)]] = [:]

    private struct Place {
        var folder: String
        /// Ordner, der heute an dieser Stelle steht; `nil`, wenn er erst angelegt wird.
        var current: String?
        var needsFolder: String?
        var hints: [RenamePlan.Hint] = []
    }

    public init(files: any FileSystem = LocalFileSystem()) {
        self.files = files
    }

    /// Nach jeder Änderung auf der Platte aufrufen.
    public func forget() {
        listings = [:]
        folderStates = [:]
        seasonParents = [:]
        seasonNames = [:]
    }

    /// - Parameter folderChoices: Entscheidungen des Nutzers je Staffelordner; ohne Eintrag gilt der Vorschlag.
    public func plan(_ requests: [RenameRequest], seriesFolders: Bool, folderChoices: [String: Bool] = [:]) -> RenamePlan {
        var plan = RenamePlan()
        if seriesFolders {
            for request in requests { suggestFolder(for: request, in: &plan) }
            for folder in plan.folders where folderChoices[folder.path] ?? folder.isSuggested {
                plan.acceptedFolders.insert(folder.path)
            }
        }
        var targets: [String: [String]] = [:]
        for request in requests {
            let file = self.file(request, seriesFolders: seriesFolders, plan: plan)
            plan.files[request.path] = file
            if !file.isUnchanged { targets[Path.fold(file.target), default: []].append(request.path) }
        }
        for paths in targets.values where paths.count > 1 {
            for path in paths { plan.files[path]?.conflict = .sameTarget }
        }
        plan.folders.sort { $0.path < $1.path }
        return plan
    }

    // MARK: Datei

    private func file(_ request: RenameRequest, seriesFolders: Bool, plan: RenamePlan) -> RenamePlan.File {
        let folder = Path.parent(request.path)
        let name = Path.name(request.path)
        var place = Place(folder: folder, current: folder)
        if seriesFolders, let episode = request.episode { place = self.place(episode, from: folder, plan: plan) }

        var file = RenamePlan.File(path: request.path, target: Path.join(place.folder, request.newName),
                                   needsFolder: place.needsFolder, hints: place.hints)
        let staysInFolder = place.current == folder
        file.changesFolder = !staysInFolder
        file.isUnchanged = staysInFolder && name == request.newName
        guard !file.isUnchanged else { return file }

        if let current = place.current {
            let new = Path.fold(request.newName)
            let isOwnName = staysInFolder && new == Path.fold(name)
            if !isOwnName, listing(current).folded.contains(new) { file.conflict = .targetExists }
            // Unterscheiden sich zwei vorhandene Namen nur in der Schreibweise, ist das Ziel ebenfalls belegt.
            if isOwnName, name != request.newName, listing(current).names.contains(request.newName) { file.conflict = .targetExists }
        }
        if !staysInFolder {
            let count = companions(of: name, in: folder)
            if count > 0 { file.hints.append(.companionsStay(count)) }
        }
        return file
    }

    /// Zählt Dateien mit demselben Namensanfang, etwa `Folge.de.srt` zu `Folge.mkv`.
    private func companions(of name: String, in folder: String) -> Int {
        let stem = Path.fold(name.lastIndex(of: ".").map { String(name[..<$0]) } ?? name) + "."
        let own = Path.fold(name)
        return listing(folder).others.count { $0.hasPrefix(stem) && $0 != own }
    }

    // MARK: Ordner

    /// Ordner, in dem die Staffelordner der Serie liegen, falls es ihn schon gibt.
    private func seasonParent(_ episode: RenameRequest.Episode, from folder: String) -> String? {
        let key = SeriesPlace(folder: folder, titles: episode.seriesTitles, year: episode.year)
        if let known = seasonParents[key] { return known }
        let parent = findSeasonParent(episode, from: folder)
        seasonParents[key] = .some(parent)
        return parent
    }

    private func findSeasonParent(_ episode: RenameRequest.Episode, from folder: String) -> String? {
        if SeasonFolder(name: Path.name(folder))?.seriesText.isEmpty == true { return Path.parent(folder) }
        if isSeries(Path.name(folder), episode) { return folder }
        return listing(folder).names.sorted().first { isSeries($0, episode) && isFolder(Path.join(folder, $0)) }
            .map { Path.join(folder, $0) }
    }

    /// Ein Ordner wie `Dark - Staffel 2` passt schon und behält seinen Namen, weil er sonst die Serie verlöre.
    private func isNamedSeasonFolder(_ folder: String, _ episode: RenameRequest.Episode) -> Bool {
        guard let season = SeasonFolder(name: Path.name(folder)), !season.seriesText.isEmpty else { return false }
        return season.season == episode.season && isSeries(season.seriesText, episode)
    }

    private func place(_ episode: RenameRequest.Episode, from folder: String, plan: RenamePlan) -> Place {
        if isNamedSeasonFolder(folder, episode) { return Place(folder: folder, current: folder) }
        let canonical = TargetName.seasonFolder(episode.season)
        guard let parent = seasonParent(episode, from: folder) else {
            let series = Path.join(folder, TargetName.seriesFolder(episode.seriesTitles.first ?? ""))
            return Place(folder: Path.join(series, canonical))
        }
        let isInSeason = Path.parent(folder) == parent && SeasonFolder(name: Path.name(folder))?.season == episode.season
        let target = Path.join(parent, canonical)
        let existing = seasonFolders(episode.season, in: parent)

        if existing.contains(canonical) {
            let hints: [RenamePlan.Hint] = isInSeason && folder != target ? [.oldFolderStays(Path.name(folder))] : []
            return Place(folder: target, current: target, hints: hints)
        }
        guard let old = existing.first.map({ Path.join(parent, $0) }) else { return Place(folder: target) }
        guard plan.acceptedFolders.contains(old) else {
            let stays = isInSeason ? folder : old
            return Place(folder: stays, current: stays)
        }
        let hints: [RenamePlan.Hint] = isInSeason && folder != old ? [.oldFolderStays(Path.name(folder))] : []
        return Place(folder: target, current: old, needsFolder: old, hints: hints)
    }

    private func suggestFolder(for request: RenameRequest, in plan: inout RenamePlan) {
        let folder = Path.parent(request.path)
        guard let episode = request.episode, !isNamedSeasonFolder(folder, episode),
              let parent = seasonParent(episode, from: folder) else { return }
        let existing = seasonFolders(episode.season, in: parent)
        let canonical = TargetName.seasonFolder(episode.season)
        guard !existing.contains(canonical), let old = existing.first else { return }
        let path = Path.join(parent, old)
        if let index = plan.folders.firstIndex(where: { $0.path == path }) {
            plan.folders[index].isSuggested = plan.folders[index].isSuggested || request.isCertain
        } else {
            plan.folders.append(.init(path: path, target: Path.join(parent, canonical), isSuggested: request.isCertain))
        }
    }

    private func seasonFolders(_ season: Int, in parent: String) -> [String] {
        if seasonNames[parent] == nil {
            seasonNames[parent] = listing(parent).names.sorted().compactMap {
                guard let folder = SeasonFolder(name: $0), folder.seriesText.isEmpty else { return nil }
                return (folder.season, $0)
            }
        }
        return (seasonNames[parent] ?? []).filter { $0.season == season && isFolder(Path.join(parent, $0.name)) }.map(\.name)
    }

    private func isSeries(_ name: String, _ episode: RenameRequest.Episode) -> Bool {
        if let first = episode.seriesTitles.first, Path.fold(name) == Path.fold(TargetName.seriesFolder(first)) { return true }
        if episode.seriesTitles.contains(where: { TitleComparison.isEqual($0, name) }) { return true }
        guard let match = name.wholeMatch(of: /(.+?)\s*\((\d{4})\)/), let year = Int(match.2) else { return false }
        return (episode.year == nil || episode.year == year)
            && episode.seriesTitles.contains { TitleComparison.isEqual($0, String(match.1)) }
    }

    private func isFolder(_ path: String) -> Bool {
        if let known = folderStates[path] { return known }
        let isDirectory = (try? files.status(path))??.isDirectory == true
        folderStates[path] = isDirectory
        return isDirectory
    }

    private func listing(_ folder: String) -> Listing {
        if let known = listings[folder] { return known }
        // Ist der Ordner nicht lesbar, prüft das Umbenennen später trotzdem jeden Zielnamen.
        let names = (try? files.names(in: folder)) ?? []
        let folded = names.map(Path.fold)
        let listing = Listing(names: names, folded: Set(folded), others: folded.filter { name in
            let ending = name.lastIndex(of: ".").map { String(name[name.index(after: $0)...]) } ?? ""
            return !MediaScanner.videoExtensions.contains(ending)
        })
        listings[folder] = listing
        return listing
    }
}
