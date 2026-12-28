import Foundation

/// Zerlegt Dateinamen in Film oder Serienfolge. Rät nicht: Was unklar ist, wird `.unknown`.
public enum NameParser {
    /// Größter Abstand bei `S01E01-02`, damit `S01E01-24.Stunden` keine Folgenreihe wird.
    private static let maximumBareRange = 4

    /// - Parameters:
    ///   - fileName: Dateiname mit Endung.
    ///   - folders: Namen der umgebenden Ordner, der innerste zuerst.
    public static func parse(fileName: String, folders: [String] = []) -> ParsedName {
        let stem = (fileName.precomposedStringWithCanonicalMapping as NSString).deletingPathExtension
        let folder = folders.first.flatMap(SeasonFolder.init(name:))

        if let match = seasonAndEpisode(in: stem) {
            return episode(seriesText: match.prefix, season: match.season, episodes: match.episodes,
                           folders: folders)
        }
        if containsDate(stem) { return .unknown(.dateOnly) }

        if let folder {
            guard let match = episodeOnly(in: stem, allowsLeadingNumber: true) else {
                return .unknown(.missingEpisode)
            }
            return episode(seriesText: match.prefix, season: folder.season, episodes: match.episodes,
                           folders: folders)
        }

        let movie = movieName(from: stem)
        // „Star Wars Episode 4 (1977)“ ist ein Film, „Dark Folge 3“ eine Folge ohne Staffel.
        if movie?.year == nil, episodeOnly(in: stem, allowsLeadingNumber: false) != nil {
            return .unknown(.missingSeason)
        }
        return movie.map(ParsedName.movie) ?? .unknown(.emptyTitle)
    }

    // MARK: Serien

    private struct EpisodeMatch {
        var prefix: String
        var season = 0
        var episodes: [Int]
    }

    // S01E01, S01.E01, S01E01E02, S01E01-E02, S01E01-02
    private static let standard = Pattern(
        #"(?<![\p{L}\p{N}])S(\d{1,4})[ ._-]*E(\d{1,3})(?!\d)((?:[ ._-]*E\d{1,3}(?!\d))*)(?:-(\d{1,3})(?![\p{L}\p{N}]))?"#)
    // 1x01, 1x01x02, 1x01-1x02, 1x01-02
    private static let cross = Pattern(
        #"(?<![\p{L}\p{N}])(\d{1,2})x(\d{2,3})(?!\d)((?:-?(?:\d{1,2})?x\d{2,3}(?!\d))*)(?:-(\d{2,3})(?![\p{L}\p{N}]))?"#)
    // Staffel 1 Folge 1, Season 1 Episode 1
    private static let words = Pattern(
        #"(?<![\p{L}\p{N}])(?:Staffel|Season)[ ._-]*(\d{1,4})[ ._,-]*(?:Folge|Episode)[ ._-]*(\d{1,3})(?!\d)()(?:-(\d{1,3})(?![\p{L}\p{N}]))?"#)
    // Folge 3, Episode 3, E03, E03E04
    private static let episodeWord = Pattern(
        #"(?<![\p{L}\p{N}])(?:Folge|Episode|Ep|E)[ ._-]*(\d{1,3})(?!\d)((?:-?E\d{1,3}(?!\d))*)(?:-(\d{1,3})(?![\p{L}\p{N}]))?(?!\p{L})"#)
    // Höchstens zwei Stellen: „101“ könnte Folge 101 oder Staffel 1 Folge 1 sein.
    private static let leadingNumber = Pattern(#"^(\d{1,2})(?![\p{L}\p{N}])"#)

    private static func seasonAndEpisode(in stem: String) -> EpisodeMatch? {
        for pattern in [standard, cross, words] {
            guard let match = pattern.firstMatch(in: stem), let season = match.int(1), let first = match.int(2)
            else { continue }
            return EpisodeMatch(prefix: String(stem[..<match.range.lowerBound]), season: season,
                                episodes: episodes(first, furtherEpisodes(match.groups[3]), bare: match.int(4)))
        }
        return nil
    }

    private static func episodeOnly(in stem: String, allowsLeadingNumber: Bool) -> EpisodeMatch? {
        if let match = episodeWord.firstMatch(in: stem), let first = match.int(1) {
            return EpisodeMatch(prefix: String(stem[..<match.range.lowerBound]),
                                episodes: episodes(first, furtherEpisodes(match.groups[2]), bare: match.int(3)))
        }
        if allowsLeadingNumber, let first = leadingNumber.firstMatch(in: stem)?.int(1) {
            return EpisodeMatch(prefix: "", episodes: [first])
        }
        return nil
    }

    /// „E02E03“ → 2, 3 und „-1x02“ → 2
    private static func furtherEpisodes(_ text: String?) -> [Int] {
        (text ?? "").matches(of: /[EeXx](\d+)/).compactMap { Int($0.1) }
    }

    private static func episodes(_ first: Int, _ more: [Int], bare: Int?) -> [Int] {
        var numbers = [first] + more
        if let bare, let last = numbers.last, bare > last, bare - last <= maximumBareRange {
            numbers.append(bare)
        }
        // „E01-E03“ meint alle Folgen dazwischen.
        if numbers.count == 2, numbers[1] > numbers[0], numbers[1] - numbers[0] <= maximumBareRange {
            return Array(numbers[0]...numbers[1])
        }
        return Array(Set(numbers)).sorted()
    }

    private static func episode(seriesText: String, season: Int, episodes: [Int], folders: [String]) -> ParsedName {
        var series = seriesName(from: seriesText)
        if series == nil {
            series = seriesFromFolders(folders)
        }
        guard let series else { return .unknown(.missingSeries) }
        return .episode(EpisodeName(series: series.title, year: series.year, season: season, episodes: episodes))
    }

    private static func seriesFromFolders(_ folders: [String]) -> (title: String, year: Int?)? {
        guard let first = folders.first else { return nil }
        if let season = SeasonFolder(name: first) {
            return seriesName(from: season.seriesText) ?? folders.dropFirst().first.flatMap(seriesName(from:))
        }
        return seriesName(from: first)
    }

    private static func seriesName(from text: String) -> (title: String, year: Int?)? {
        let clean = tidy(removeBracketTags(text))
        guard clean.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        if let match = clean.wholeMatch(of: /(.*\S)\s*\((\d{4})\)/), let year = Int(match.2), isYear(year) {
            return (tidy(String(match.1)), year)
        }
        if let match = clean.wholeMatch(of: /(.*\S) (\d{4})/), let year = Int(match.2), isYear(year) {
            return (tidy(String(match.1)), year)
        }
        return (clean, nil)
    }

    private static let isoDate = Pattern(
        #"(?<!\d)(?:19|20)\d{2}[ ._-](?:0[1-9]|1[0-2])[ ._-](?:0[1-9]|[12]\d|3[01])(?!\d)"#)
    private static let germanDate = Pattern(
        #"(?<!\d)(?:0[1-9]|[12]\d|3[01])[._-](?:0[1-9]|1[0-2])[._-](?:19|20)\d{2}(?!\d)"#)

    private static func containsDate(_ stem: String) -> Bool {
        isoDate.firstMatch(in: stem) != nil || germanDate.firstMatch(in: stem) != nil
    }

    // MARK: Filme

    private static func movieName(from stem: String) -> MovieName? {
        let text = removeBracketTags(stem)

        // Jahr in Klammern ist eindeutig; das letzte zählt.
        let bracketed = text.matches(of: /\((\d{4})\)/).last { match in
            Int(match.1).map(isYear) == true && !tidy(String(text[..<match.range.lowerBound])).isEmpty
        }
        if let bracketed {
            return MovieName(title: tidy(String(text[..<bracketed.range.lowerBound])), year: Int(bracketed.1))
        }

        let tokens = text.split(whereSeparator: { $0 == "." || $0 == "_" || $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return nil }
        // Ab dem ersten eindeutigen Zusatz beginnt der technische Teil. Das erste Wort ist immer Titel.
        let cut = tokens.indices.dropFirst().first { ReleaseTags.isTechnical(tokens[$0]) }
        var titleTokens = Array(tokens[..<(cut ?? tokens.endIndex)])
        var year: Int?

        if let index = titleTokens.indices.dropFirst().last(where: { yearToken(titleTokens[$0]) != nil }) {
            year = yearToken(titleTokens[index])
            titleTokens = Array(titleTokens[..<index])
        }
        if cut != nil {
            while titleTokens.count > 1, let last = titleTokens.last, ReleaseTags.isLanguageOrEdition(last) {
                titleTokens.removeLast()
            }
        }
        let title = tidy(titleTokens.joined(separator: " "))
        guard !title.isEmpty else { return nil }
        return MovieName(title: title, year: year, yearMayBelongToTitle: year != nil)
    }

    private static func yearToken(_ token: String) -> Int? {
        guard token.count == 4, let year = Int(token), isYear(year) else { return nil }
        return year
    }

    private static func isYear(_ value: Int) -> Bool {
        value >= 1888 && value <= Calendar(identifier: .gregorian).component(.year, from: .now) + 2
    }

    // MARK: Text

    private static func removeBracketTags(_ text: String) -> String {
        text.replacing(/\[[^\]]*\]|\{[^}]*\}/, with: " ")
    }

    private static let innerDot = Pattern(#"(?<=[\p{L}\p{N}])\.(?=[\p{L}\p{N}]{2,})"#)

    private static func tidy(_ text: String) -> String {
        // Punkte sind nur Trennzeichen, wenn der Name keine Leerzeichen benutzt oder kein Leerzeichen folgt.
        var result = text.replacing("_", with: " ")
        let trimmed = result.trimmingCharacters(in: .whitespaces)
        if trimmed.contains(" ") {
            result = innerDot.replacing(in: result, with: " ")
        } else {
            result = result.replacing(".", with: " ")
        }
        result = result.replacing(/\s+/, with: " ")
        return result.trimmingCharacters(in: CharacterSet(charactersIn: " -–_.,"))
    }
}

/// Ein Staffelordner wie `Staffel 1`, `Season 01`, `S01`, `Dark - Staffel 2` oder `Specials`.
public struct SeasonFolder: Equatable, Sendable {
    public let season: Int
    /// Text vor der Staffelangabe, oft leer.
    public let seriesText: String

    public init?(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed.wholeMatch(of: /(?i)Specials?/) != nil {
            season = 0
            seriesText = ""
            return
        }
        guard let match = trimmed.wholeMatch(of: /(?i)(|.*[ ._\-])(?:Staffel|Season|S)[ ._\-]*(\d{1,4})/),
              let number = Int(match.2)
        else { return nil }
        season = number
        seriesText = String(match.1)
    }
}
