import Foundation
import Matching
import Observation
import Parser
import Providers
import Storage

/// Verbindet die gespeicherten Schlüssel mit den Anbietern.
@MainActor @Observable
final class SearchServices {
    private(set) var resolver: Resolver
    private(set) var manual: ManualSearch
    private(set) var hasToken = false
    /// Zählt hoch, wenn sich ein Schlüssel geändert hat.
    private(set) var revision = 0
    private(set) var rememberedSeries: [SeriesMemory.Entry] = []

    @ObservationIgnored private let cache: ResponseCache?
    @ObservationIgnored private let memory: SeriesMemory?

    init() {
        cache = AppInfo.isUITest ? nil : try? ResponseCache(url: AppInfo.dataURL("cache.sqlite"))
        memory = try? SeriesMemory(url: AppInfo.dataURL("series.sqlite"))
        resolver = Resolver(movies: [], series: [])
        manual = ManualSearch(movies: [], series: [])
        reload()
    }

    func save(_ value: String, for key: KeyStore.Key) -> Bool {
        guard KeyStore.save(value, for: key) else { return false }
        reload()
        revision += 1
        return true
    }

    /// `nil`, wenn der Anbieter den Schlüssel annimmt.
    func check(_ value: String, for key: KeyStore.Key) async -> ProviderError? {
        do {
            switch key {
            case .tmdb: try await TMDB(token: value, cache: nil).checkToken()
            case .omdb: try await OMDb(key: value, cache: cache).checkKey()
            }
            return nil
        } catch {
            return error as? ProviderError ?? .unavailable(key == .tmdb ? .tmdb : .omdb)
        }
    }

    func clearCache() async -> Bool {
        guard let cache else { return false }
        do {
            try await cache.clear()
            return true
        } catch {
            return false
        }
    }

    // MARK: Gemerkte Serien

    func loadRemembered() async { rememberedSeries = await memory?.entries() ?? [] }

    func remember(_ title: TitleDetails, for name: EpisodeName) async -> Bool {
        guard let memory, (try? await memory.remember(title, for: name)) != nil else { return false }
        await loadRemembered()
        return true
    }

    func forget(_ entry: SeriesMemory.Entry) async {
        try? await memory?.forget(entry.id)
        await loadRemembered()
    }

    private func reload() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "UITestDemo") {
            resolver = Resolver(movies: [DemoProvider()], series: [DemoProvider()], memory: memory)
            manual = ManualSearch(movies: [DemoProvider()], series: [DemoProvider()])
            hasToken = true
            return
        }
        #endif
        let token = KeyStore.read(.tmdb) ?? ""
        let omdbKey = KeyStore.read(.omdb) ?? ""
        hasToken = !token.isEmpty
        // Reihenfolge aus Plan.md, Abschnitt 6
        let tmdb = TMDB(token: token, cache: cache)
        var movies: [any MovieProvider] = [tmdb]
        var series: [any SeriesProvider] = [tmdb, TVmaze(cache: cache)]
        if !omdbKey.isEmpty {
            let omdb = OMDb(key: omdbKey, cache: cache)
            movies.append(omdb)
            series.append(omdb)
        }
        resolver = Resolver(movies: movies, series: series, memory: memory)
        manual = ManualSearch(movies: movies, series: series)
    }
}

extension ProviderError {
    var germanMessage: String {
        switch self {
        case .missingKey(let provider): "Für \(provider.rawValue) ist noch kein Schlüssel eingetragen."
        case .invalidKey(let provider): "\(provider.rawValue) hat den Schlüssel abgelehnt. Prüfe ihn in den Einstellungen."
        case .offline: "Keine Internetverbindung."
        case .limitReached(let provider): "\(provider.rawValue) nimmt gerade keine weiteren Abfragen an. Versuche es später erneut."
        case .unavailable(let provider): "\(provider.rawValue) ist gerade nicht erreichbar."
        case .notFound: "Der Eintrag wurde nicht gefunden."
        }
    }
}
