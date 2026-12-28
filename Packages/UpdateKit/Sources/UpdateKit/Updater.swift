import Combine
import Sparkle

/// Kapselt Sparkle, damit die App selbst nichts über die Bibliothek wissen muss.
@MainActor
public final class Updater: ObservableObject {
    @Published public private(set) var canCheckForUpdates = false

    private let controller: SPUStandardUpdaterController

    /// - Parameter start: `false` verhindert jede Netzabfrage, z. B. in Tests.
    public init(start: Bool) {
        controller = SPUStandardUpdaterController(
            startingUpdater: start, updaterDelegate: nil, userDriverDelegate: nil)
        controller.updater.publisher(for: \.canCheckForUpdates)
            .assign(to: &$canCheckForUpdates)
    }

    public var checksAutomatically: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set {
            objectWillChange.send()
            controller.updater.automaticallyChecksForUpdates = newValue
        }
    }

    public func checkForUpdates() {
        controller.updater.checkForUpdates()
    }
}
