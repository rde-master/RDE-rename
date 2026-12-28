/// Typische Zusätze in Dateinamen.
enum ReleaseTags {
    /// Kommt praktisch nie in einem Titel vor und beendet ihn deshalb.
    static func isTechnical(_ token: String) -> Bool {
        let lower = token.lowercased().filter { $0 != "(" && $0 != ")" }
        if technical.contains(lower) { return true }
        // „x264-GRP“: der Teil vor der Release-Gruppe entscheidet.
        if let head = lower.split(separator: "-").first, technical.contains(String(head)) { return true }
        return lower.wholeMatch(of: /(?:\d{3,4}[pi]|[xh]26[45]|\d{3,4}x\d{3,4}|(?:ddp?|dts|aac|eac3|ac3)\d.*)(?:-.*)?/) != nil
    }

    /// Kann auch Teil eines Titels sein („Der englische Patient“, „The English Patient“)
    /// und wird deshalb nur am Titelende vor einem eindeutigen Zusatz entfernt.
    static func isLanguageOrEdition(_ token: String) -> Bool {
        languageOrEdition.contains(token.lowercased())
    }

    private static let technical: Set<String> = [
        "bluray", "blu-ray", "bdrip", "brrip", "bdremux", "uhdbd", "dvdrip", "dvd", "dvd5", "dvd9", "dvdscr",
        "hddvd", "hddvdrip", "web-dl", "webdl", "webrip", "web-rip", "webhd", "hdtv", "hdtvrip", "dvbrip", "satrip",
        "tvrip", "vhsrip", "hdrip", "remux", "xvid", "divx", "avc", "hevc", "av1", "vc1", "mpeg2", "h264", "h265",
        "ac3", "ac3d", "eac3", "ac3ld", "dts", "dtsd", "dts-hd", "dtshd", "truehd", "atmos", "aac", "flac",
        "hdr10", "hdr10plus", "dolbyvision", "10bit", "8bit", "4k", "uhd", "dubbed",
    ]

    private static let languageOrEdition: Set<String> = [
        "german", "deutsch", "ger", "deu", "english", "englisch", "eng", "french", "multi", "dual", "dl", "ml",
        "subbed", "synced", "uncut", "unrated", "extended", "remastered", "proper", "repack", "internal", "complete",
        "hdr", "dv", "web", "imax", "ws", "fs", "dc",
    ]
}
