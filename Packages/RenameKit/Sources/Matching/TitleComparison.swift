import Foundation

/// Vergleicht Titel ohne Groß-/Kleinschreibung, Satzzeichen, Akzente und Umlautschreibweise.
public enum TitleComparison {
    static func words(_ title: String) -> [String] {
        var text = title.precomposedStringWithCanonicalMapping.lowercased()
        for (from, to) in [("ä", "ae"), ("ö", "oe"), ("ü", "ue"), ("ß", "ss"), ("æ", "ae"), ("ø", "oe"), ("&", " und "),
                           ("'", ""), ("’", ""), ("`", ""), ("´", "")] {
            text = text.replacing(from, with: to)
        }
        return text.folding(options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split { !$0.isLetter && !$0.isNumber }
            .map { $0 == "and" ? "und" : String($0) }
    }

    /// Leerzeichen zählen nicht: „S.W.A.T.“ gleicht „SWAT“ und „Spider-Man“ gleicht „Spiderman“.
    public static func isEqual(_ first: String, _ second: String) -> Bool {
        let key = words(first).joined()
        return !key.isEmpty && key == words(second).joined()
    }

    /// 0 bis 1. Verzeiht Schreibfehler und eine andere Wortreihenfolge.
    static func similarity(_ first: String, _ second: String) -> Double {
        let (a, b) = (words(first), words(second))
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        return max(ratio(a.joined(separator: " "), b.joined(separator: " ")),
                   ratio(a.sorted().joined(separator: " "), b.sorted().joined(separator: " ")))
    }

    private static func ratio(_ first: String, _ second: String) -> Double {
        let (a, b) = (Array(first.unicodeScalars), Array(second.unicodeScalars))
        var previous = Array(0...b.count)
        for i in 1...a.count {
            var current = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                current[j] = min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            previous = current
        }
        return 1 - Double(previous[b.count]) / Double(max(a.count, b.count))
    }
}
