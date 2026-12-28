/// Rohwerte einer Datei, wie MediaInfo sie liefert.
public struct MediaDetails: Equatable, Sendable {
    public struct AudioTrack: Equatable, Sendable {
        /// Größter gemeldeter Wert, `nil` wenn unlesbar.
        public var channels: Int?
        public var language: String
        public var title: String
        /// MediaInfo-Feld `ServiceKind`, z. B. „Visually Impaired“ oder „Commentary“.
        public var service: String

        public init(channels: Int?, language: String = "", title: String = "", service: String = "") {
            self.channels = channels
            self.language = language
            self.title = title
            self.service = service
        }

        var isGerman: Bool {
            let code = language.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first
            return ["de", "deu", "ger", "german", "deutsch"].contains(code.map(String.init) ?? "")
        }

        var isCommentaryOrDescription: Bool {
            let text = (title + " " + service).lowercased()
            return ["commentary", "kommentar", "audiodeskription", "audio description", "descriptive",
                    "visually impaired", "hörfilm"].contains { text.contains($0) }
        }
    }

    public var width: Int?
    public var height: Int?
    public var frameRate: Double?
    public var durationSeconds: Double?
    public var audio: [AudioTrack]

    public init(width: Int? = nil, height: Int? = nil, frameRate: Double? = nil,
                durationSeconds: Double? = nil, audio: [AudioTrack] = []) {
        self.width = width
        self.height = height
        self.frameRate = frameRate
        self.durationSeconds = durationSeconds
        self.audio = audio
    }

    /// Auflösung nach der Tabelle in Plan.md, Abschnitt 8. Breite oder Höhe genügt.
    public var resolution: String? {
        guard let width, let height, width > 0, height > 0 else { return nil }
        if width >= 3200 || height >= 1800 { return "2160p" }
        if width >= 2400 || height >= 1300 { return "1440p" }
        if width >= 1800 || height >= 1000 { return "1080p" }
        if width >= 1200 || height >= 700 { return "720p" }
        if height >= 520 || frameRate.map({ abs($0 - 25) < 0.01 }) == true { return "576p" }
        return "480p"
    }

    /// Kanalzahl der deutschen Spur, sonst der Spur mit den meisten Kanälen.
    public var channels: Int? {
        let candidates = audio.filter { !$0.isCommentaryOrDescription }
        let german = candidates.filter(\.isGerman)
        return (german.isEmpty ? candidates : german).compactMap(\.channels).max()
    }
}
