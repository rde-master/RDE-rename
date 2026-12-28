import Foundation
import Matching
import Observation
import Providers
import Storage

/// Verbindet die gespeicherten Schlüssel mit den Anbietern.
@MainActor @Observable
final class SearchServices {
    private(set) var resolver: Resolver?
    /// Zählt hoch, wenn sich ein Schlüssel geändert hat.
    private(set) var revision = 0

    @ObservationIgnored private let cache: ResponseCache?

    var hasToken: Bool { resolver != nil }

    init() {
        cache = AppInfo.isUITest ? nil : try? ResponseCache(url: Database.applicationSupport().appending(path: "cache.sqlite"))
        reload()
    }

    func saveToken(_ token: String) -> Bool {
        guard KeyStore.save(token, for: .tmdb) else { return false }
        reload()
        revision += 1
        return true
    }

    /// `nil`, wenn TMDB das Token annimmt.
    func check(_ token: String) async -> ProviderError? {
        do {
            try await TMDB(token: token, cache: nil).checkToken()
            return nil
        } catch {
            return error as? ProviderError ?? .unavailable(.tmdb)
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

    private func reload() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "UITestDemo") {
            resolver = Resolver(movies: DemoProvider(), series: DemoProvider())
            return
        }
        #endif
        guard let token = KeyStore.read(.tmdb), !token.isEmpty else {
            resolver = nil
            return
        }
        let tmdb = TMDB(token: token, cache: cache)
        resolver = Resolver(movies: tmdb, series: tmdb)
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
