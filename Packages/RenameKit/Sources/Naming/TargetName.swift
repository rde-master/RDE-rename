import Foundation

/// Bildet Zielnamen nach dem festen Schema aus Plan.md, Abschnitt 8.
public enum TargetName {
    static let maximumBytes = 255

    /// `Dune (2021) [2160p, 8ch].mkv`. Unlesbare Werte entfallen.
    public static func movie(title: String, year: Int, resolution: String?, channels: Int?,
                             fileExtension: String) -> String {
        let tags = [resolution, channels.map { "\($0)ch" }].compactMap { $0 }.joined(separator: ", ")
        let suffix = " (\(year))" + (tags.isEmpty ? "" : " [\(tags)]") + ending(fileExtension)
        return shortened(FileNameRules.clean(title), toFit: suffix) + suffix
    }

    /// `Dark - S01E01-E02 - Geheimnisse & Lügen.mkv`
    public static func episode(series: String, season: Int, episodes: [Int], titles: [String],
                               fileExtension: String) -> String {
        let numbers = episodes.sorted().map(twoDigits)
        var code = "S\(twoDigits(season))E\(numbers.first ?? "00")"
        if numbers.count > 1, let last = numbers.last { code += "-E\(last)" }
        let end = ending(fileExtension)
        var name = FileNameRules.clean(series)
        // Reicht der Platz nicht, wird zuerst der Folgenname gekürzt, dann der Serienname.
        name = shortened(name, toFit: " - \(code)" + end)
        let head = "\(name) - \(code)"
        let title = shortened(FileNameRules.trimEnd(FileNameRules.clean(joined(titles))), toFit: "\(head) - " + end)
        return (title.isEmpty ? head : "\(head) - \(title)").precomposedStringWithCanonicalMapping + end
    }

    public static func seriesFolder(_ series: String) -> String {
        shortened(FileNameRules.trimEnd(FileNameRules.clean(series)), toFit: "")
    }

    /// Staffel 0 enthält Bonusfolgen.
    public static func seasonFolder(_ season: Int) -> String {
        season == 0 ? "Specials" : "Season \(season)"
    }

    /// Verbindet Folgennamen mit ` & `. Unterscheiden sie sich nur durch „Teil 1/2“, bleibt einer übrig.
    static func joined(_ titles: [String]) -> String {
        let titles = titles.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard titles.count > 1 else { return titles.first ?? "" }
        let bases = titles.map(withoutPart)
        if let base = bases.first, !base.isEmpty,
           bases.allSatisfy({ $0.compare(base, options: .caseInsensitive) == .orderedSame }) {
            return base
        }
        return titles.joined(separator: " & ")
    }

    private static func withoutPart(_ title: String) -> String {
        let part = /(?i)[\s,:\-–]*(?:\((?:(?:Teil|Part)\s*)?(?:\d+|[IVX]+)\)|\b(?:Teil|Part)\s*(?:\d+|[IVX]+))\s*$/
        return title.replacing(part, with: "")
    }

    private static func ending(_ fileExtension: String) -> String {
        fileExtension.isEmpty ? "" : ".\(fileExtension)"
    }

    private static func twoDigits(_ number: Int) -> String {
        number < 10 ? "0\(number)" : "\(number)"
    }

    private static func shortened(_ text: String, toFit rest: String) -> String {
        var text = text
        let limit = maximumBytes - rest.precomposedStringWithCanonicalMapping.utf8.count
        guard text.utf8.count > limit else { return text }
        while text.utf8.count > limit, !text.isEmpty { text.removeLast() }
        return FileNameRules.trimEnd(text)
    }
}

/// Ersetzt Zeichen, die auf NAS-Freigaben oder Windows nicht erlaubt sind.
enum FileNameRules {
    static func clean(_ text: String) -> String {
        var result = text.precomposedStringWithCanonicalMapping
            .replacing(/\s*:\s+/, with: " - ")
            .replacing(":", with: "-")
            .replacing("/", with: "-")
            .replacing("\\", with: "-")
        result.unicodeScalars.removeAll {
            "?*\"<>|".unicodeScalars.contains($0) || ($0.properties.generalCategory == .control && !$0.properties.isWhitespace)
        }
        result = result.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        // Ein Punkt am Anfang würde die Datei verstecken.
        return String(result.drop { $0 == "." || $0 == " " })
    }

    static func trimEnd(_ text: String) -> String {
        var text = text
        while let last = text.last, last == "." || last == " " { text.removeLast() }
        return text
    }
}
