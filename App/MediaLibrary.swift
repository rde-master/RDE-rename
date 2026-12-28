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

    let url: URL
    let parsed: ParsedName
    var media: MediaDetails?
    var state: State
    /// Der Nutzer will diese Datei umbenennen.
    var isSelected = false

    var id: URL { url }
    var name: String { url.lastPathComponent }
    var proposal: Proposal? { if case .ready(let proposal) = state { proposal } else { nil } }
    var isMovie: Bool { if case .movie = parsed { true } else { false } }
    /// Nur grüne und gelbe Zeilen lassen sich auswählen.
    var isSelectable: Bool { proposal?.status == .certain || proposal?.status == .uncertain }
    var file: Resolver.File { Resolver.File(name: name, parsed: parsed, media: media) }
}

@MainActor @Observable
final class MediaLibrary {
    private(set) var items: [MediaItem] = []
    private(set) var isWorking = false
    private(set) var unreadableCount = 0
    /// Letztes Problem mit einem Anbieter, für den Hinweis über der Liste.
    private(set) var problem: ProviderError?
    var showsImporter = false

    let services: SearchServices

    private var indexByURL: [URL: Int] = [:]
    private var work: Task<Void, Never>?

    /// Auf dem NAS werden höchstens drei Dateien gleichzeitig gelesen.
    private static let parallelProbes = 3
    private static let parallelSearches = 6

    init(services: SearchServices) {
        self.services = services
    }

    // MARK: Aktionen

    func add(_ urls: [URL]) {
        enqueue { await self.load(urls) }
    }

    /// Sucht für alle Zeilen erneut, bei denen ein Anbieter versagt hat.
    func retry() {
        enqueue {
            self.problem = nil
            let failed = self.items.filter { if case .failed = $0.state { true } else { false } }.map(\.url)
            for url in failed { self.update(url) { $0.state = .searching } }
            await self.process(failed)
        }
    }

    func clear() {
        work?.cancel()
        work = nil
        items = []
        indexByURL = [:]
        unreadableCount = 0
        problem = nil
        isWorking = false
    }

    func setSelected(_ isSelected: Bool, for id: MediaItem.ID) {
        update(id) { if $0.isSelectable { $0.isSelected = isSelected } }
    }

    func selectUncertain() {
        for index in items.indices where items[index].proposal?.status == .uncertain { items[index].isSelected = true }
    }

    func choose(_ title: TitleDetails, for id: MediaItem.ID) {
        guard let resolver = services.resolver, let index = indexByURL[id], let current = items[index].proposal else { return }
        let file = items[index].file
        Task {
            do {
                let proposal = try await resolver.proposal(for: file, choosing: title, from: current.choices)
                // Selbst gewählt heißt bestätigt, auch wenn etwa ein Platzhalter gelb bleibt.
                update(id) {
                    $0.state = .ready(proposal)
                    $0.isSelected = $0.isSelectable
                }
            } catch {
                problem = Self.providerError(error)
            }
        }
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
            indexByURL[item.url] = items.count
            items.append(item)
        }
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
            await self.update(url) {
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
        guard let resolver = services.resolver else {
            report(.missingKey(.tmdb), for: url)
            return
        }
        do {
            let proposal = try await resolver.proposal(for: item.file)
            guard !Task.isCancelled else { return }
            update(url) {
                $0.state = .ready(proposal)
                $0.isSelected = proposal.status == .certain
            }
        } catch is CancellationError {
            return
        } catch {
            report(Self.providerError(error), for: url)
        }
    }

    private func report(_ error: ProviderError, for url: URL) {
        guard !Task.isCancelled else { return }
        problem = error
        update(url) { $0.state = .failed(error) }
    }

    private func item(_ url: URL) -> MediaItem? { indexByURL[url].map { items[$0] } }

    private func update(_ url: URL, _ change: (inout MediaItem) -> Void) {
        guard !Task.isCancelled, let index = indexByURL[url] else { return }
        change(&items[index])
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
