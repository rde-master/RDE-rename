import Foundation

/// Der Versionsverlauf aus `CHANGELOG.md`.
public struct Changelog: Equatable, Sendable {
    public struct Section: Equatable, Sendable, Identifiable {
        public let title: String
        public let entries: [String]
        public var id: String { title }
    }

    public struct Release: Equatable, Sendable, Identifiable {
        public let version: String
        public let date: String?
        public let sections: [Section]
        public var id: String { version }
    }

    public let releases: [Release]

    /// Liest das Format, das `scripts/release-notes.mjs` schreibt:
    /// `## 0.2.0 (28.12.2026)`, `### Neu`, `- Eintrag`.
    public init(markdown: String) {
        var releases: [Release] = []
        var version: String?
        var date: String?
        var sections: [Section] = []
        var title: String?
        var entries: [String] = []

        func closeSection() {
            if let title, !entries.isEmpty {
                sections.append(Section(title: title, entries: entries))
            }
            title = nil
            entries = []
        }
        func closeRelease() {
            closeSection()
            if let version {
                releases.append(Release(version: version, date: date, sections: sections))
            }
            version = nil
            date = nil
            sections = []
        }

        for rawLine in markdown.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("### ") {
                closeSection()
                title = String(line.dropFirst(4))
            } else if line.hasPrefix("## ") {
                closeRelease()
                let heading = line.dropFirst(3)
                if let open = heading.firstIndex(of: "("), heading.hasSuffix(")") {
                    version = heading[..<open].trimmingCharacters(in: .whitespaces)
                    date = String(heading[heading.index(after: open)...].dropLast())
                } else {
                    version = String(heading)
                }
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                entries.append(String(line.dropFirst(2)))
            }
        }
        closeRelease()
        self.releases = releases
    }
}

/// Entscheidet, ob sich der Versionsverlauf nach einem Update einmal von selbst öffnet.
public enum UpdateNotice {
    /// Beim allerersten Start (`lastSeen == nil`) gibt es kein Update zu zeigen.
    public static func shouldShow(current: String, lastSeen: String?) -> Bool {
        guard let lastSeen else { return false }
        return lastSeen != current
    }
}

/// Prüft, ob die App dort liegt, wo Sparkle sie ersetzen kann.
public enum InstallLocation {
    public static func isApplicationsFolder(bundlePath: String, home: String) -> Bool {
        bundlePath.hasPrefix("/Applications/") || bundlePath.hasPrefix(home + "/Applications/")
    }
}
