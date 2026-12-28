import FileOps
import Foundation
import MediaProbe
import Observation
import Parser

/// Eine Zeile im Hauptfenster.
struct MediaItem: Identifiable, Sendable {
    enum Analysis: Equatable, Sendable {
        /// Serienfolgen brauchen weder Auflösung noch Kanäle.
        case notNeeded
        case waiting
        case done(MediaDetails)
        case failed
    }

    let url: URL
    let parsed: ParsedName
    var analysis: Analysis

    var id: URL { url }
    var name: String { url.lastPathComponent }
}

@MainActor @Observable
final class MediaLibrary {
    private(set) var items: [MediaItem] = []
    private(set) var isWorking = false
    private(set) var unreadableCount = 0
    var showsImporter = false

    private var indexByURL: [URL: Int] = [:]
    private var work: Task<Void, Never>?

    /// Auf dem NAS werden höchstens drei Dateien gleichzeitig gelesen.
    private static let parallelProbes = 3

    func add(_ urls: [URL]) {
        let previous = work
        isWorking = true
        work = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await load(urls)
        }
    }

    func clear() {
        work?.cancel()
        work = nil
        items = []
        indexByURL = [:]
        unreadableCount = 0
        isWorking = false
    }

    private func load(_ urls: [URL]) async {
        let known = Set(items.map(\.url))
        let scan = Task.detached(priority: .userInitiated) { () -> ([MediaItem], Int) in
            let result = MediaScanner.scan(urls)
            let items = result.files.filter { !known.contains($0) }.map(Self.item(for:))
            return (items, result.unreadable.count)
        }
        let (newItems, unreadable) = await withTaskCancellationHandler {
            await scan.value
        } onCancel: {
            scan.cancel()
        }
        guard !Task.isCancelled else { return }
        for item in newItems {
            indexByURL[item.url] = items.count
            items.append(item)
        }
        unreadableCount += unreadable
        await probe(newItems.filter { $0.analysis == .waiting }.map(\.url))
        if !Task.isCancelled { isWorking = false }
    }

    private func probe(_ urls: [URL]) async {
        await withTaskGroup(of: (URL, MediaItem.Analysis).self) { group in
            var remaining = urls.makeIterator()
            func startNext() {
                guard !Task.isCancelled, let url = remaining.next() else { return }
                group.addTask(priority: .userInitiated) { await Self.analyze(url) }
            }
            for _ in 0..<Self.parallelProbes { startNext() }
            for await (url, analysis) in group {
                if !Task.isCancelled, let index = indexByURL[url] {
                    items[index].analysis = analysis
                }
                startNext()
            }
        }
    }

    private nonisolated static func analyze(_ url: URL) async -> (URL, MediaItem.Analysis) {
        // MediaInfo blockiert; ein eigener Thread hält die übrigen Aufgaben frei.
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let details = try? MediaProbe.read(url)
                continuation.resume(returning: (url, details.map(MediaItem.Analysis.done) ?? .failed))
            }
        }
    }

    private nonisolated static func item(for url: URL) -> MediaItem {
        let parent = url.deletingLastPathComponent()
        let folders = [parent.lastPathComponent, parent.deletingLastPathComponent().lastPathComponent]
        let parsed = NameParser.parse(fileName: url.lastPathComponent, folders: folders)
        if case .movie = parsed {
            return MediaItem(url: url, parsed: parsed, analysis: .waiting)
        }
        return MediaItem(url: url, parsed: parsed, analysis: .notNeeded)
    }
}
