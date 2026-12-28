#if DEBUG
import AppKit

/// Misst mit vielen Dateien, wie lange die Oberfläche höchstens steht: einlesen, blättern, umbenennen, rückgängig machen.
/// Läuft nur, wenn der Oberflächentest `-UITestStress <Ergebnisdatei>` übergibt.
@MainActor
enum StressTest {
    static func startIfRequested(_ library: MediaLibrary) {
        guard AppInfo.isUITest, let path = UserDefaults.standard.string(forKey: "UITestStress") else { return }
        Task { await run(library, resultPath: path) }
    }

    private static func run(_ library: MediaLibrary, resultPath: String) async {
        var lines: [String] = []
        let clock = ContinuousClock()

        func measure(_ title: String, _ start: () -> Void, until isDone: @escaping () -> Bool) async {
            let began = clock.now
            var last = began
            var longest = Duration.zero
            var ticks = 0
            start()
            repeat {
                scroll(tick: ticks)
                ticks += 1
                // Kommt dieser Aufruf spät zurück, war der Hauptthread so lange beschäftigt.
                await withCheckedContinuation { done in
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(10)) { done.resume() }
                }
                longest = max(longest, clock.now - last)
                last = clock.now
            } while !isDone() && clock.now - began < .seconds(25)
            lines.append("\(title): Dauer \(ms(clock.now - began)) ms, längste Pause \(ms(longest)) ms, fertig \(isDone())")
        }

        await measure("Einlesen", {}, until: { !library.items.isEmpty && library.canRename })
        lines.append("Dateien: \(library.items.count), ausgewählt: \(library.selectedFiles.count)")
        await measure("Umbenennen", { library.rename() }, until: { library.lastUndoable != nil && library.isPlanned && library.progress == nil })
        if let run = library.lastUndoable {
            await measure("Rückgängig", { library.undo(run: run) }, until: {
                library.progress == nil && library.lastUndoable == nil && library.canRename
            })
        }
        try? lines.joined(separator: "\n").write(toFile: resultPath, atomically: true, encoding: .utf8)
    }

    /// Springt durch die Tabelle, damit laufend neue Zeilen entstehen.
    private static func scroll(tick: Int) {
        guard tick % 5 == 0, let table = NSApp.windows.lazy.compactMap({ find(in: $0.contentView) }).first,
              table.numberOfRows > 0 else { return }
        table.scrollRowToVisible((tick / 5 * 37) % table.numberOfRows)
    }

    private static func find(in view: NSView?) -> NSTableView? {
        guard let view else { return nil }
        if let table = view as? NSTableView { return table }
        return view.subviews.lazy.compactMap { find(in: $0) }.first
    }

    private static func ms(_ duration: Duration) -> Int { Int(duration / .milliseconds(1)) }
}
#endif
