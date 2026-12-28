import Foundation

/// Sucht Videodateien in Ordnern und lässt aus, was keine Mediendatei des Nutzers ist.
public enum MediaScanner {
    public static let videoExtensions: Set<String> = [
        "mkv", "mp4", "m4v", "avi", "mov", "ts", "m2ts", "mpg", "mpeg", "wmv", "webm",
    ]
    static let sampleLimit = 100_000_000
    private static let ignoredFolders: Set<String> = [
        "@eadir", ".@__thumb", "#recycle", "@recycle", "$recycle.bin", ".trash", ".trashes",
        "network trash folder",
    ]

    public struct Result: Equatable, Sendable {
        public var files: [URL] = []
        /// Ordner, die sich nicht lesen ließen.
        public var unreadable: [URL] = []
    }

    /// Durchsucht Dateien und Ordner samt Unterordnern. Bricht ab, wenn der Task abgebrochen wird.
    public static func scan(_ urls: [URL]) -> Result {
        var result = Result()
        var seen = Set<String>()
        for url in urls {
            visit(url.standardizedFileURL, into: &result, seen: &seen)
        }
        result.files.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
        return result
    }

    private static let keys: Set<URLResourceKey> = [
        .isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .isHiddenKey, .fileSizeKey, .canonicalPathKey,
    ]

    private static func visit(_ url: URL, into result: inout Result, seen: inout Set<String>) {
        guard !Task.isCancelled else { return }
        guard let values = try? url.resourceValues(forKeys: keys) else {
            result.unreadable.append(url)
            return
        }
        let name = url.lastPathComponent
        guard values.isSymbolicLink != true, values.isHidden != true, !name.hasPrefix(".") else { return }

        if values.isDirectory == true {
            guard !ignoredFolders.contains(name.lowercased()) else { return }
            do {
                let children = try FileManager.default.contentsOfDirectory(
                    at: url, includingPropertiesForKeys: Array(keys))
                for child in children { visit(child, into: &result, seen: &seen) }
            } catch {
                result.unreadable.append(url)
            }
        } else if values.isRegularFile == true, isVideo(name: name, size: values.fileSize ?? 0),
                  seen.insert(values.canonicalPath ?? url.path).inserted {
            result.files.append(url)
        }
    }

    static func isVideo(name: String, size: Int) -> Bool {
        guard videoExtensions.contains((name as NSString).pathExtension.lowercased()) else { return false }
        return !(name.localizedCaseInsensitiveContains("sample") && size < sampleLimit)
    }
}
