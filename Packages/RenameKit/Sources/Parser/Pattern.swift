import Foundation

/// Dünne Hülle um `NSRegularExpression`; Swifts eigene Regex kennt kein Lookbehind.
struct Pattern: Sendable {
    struct Match {
        let range: Range<String.Index>
        let groups: [String?]

        func int(_ group: Int) -> Int? { groups[group].flatMap { Int($0) } }
    }

    private let expression: NSRegularExpression

    /// Groß- und Kleinschreibung spielt keine Rolle.
    init(_ pattern: String) {
        // Nur feste Muster aus diesem Modul; ein Fehler fällt in jedem Test sofort auf.
        expression = try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }

    func firstMatch(in text: String) -> Match? {
        guard let result = expression.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(result.range, in: text)
        else { return nil }
        let groups = (0..<result.numberOfRanges).map { index in
            Range(result.range(at: index), in: text).map { String(text[$0]) }
        }
        return Match(range: range, groups: groups)
    }

    func replacing(in text: String, with template: String) -> String {
        expression.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
