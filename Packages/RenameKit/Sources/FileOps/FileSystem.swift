import Darwin
import Foundation

public enum FileError: Error, Equatable, Sendable {
    case exists, missing, notEmpty, differentVolume, denied, nameTooLong
    /// Das Laufwerk ist nicht mehr erreichbar.
    case connectionLost
    case other(Int32)
}

public struct FileStatus: Equatable, Sendable {
    public var isDirectory: Bool
    public var size: Int64
    /// Sekunden seit 1970.
    public var modified: Double

    public init(isDirectory: Bool, size: Int64, modified: Double) {
        self.isDirectory = isDirectory
        self.size = size
        self.modified = modified
    }
}

/// Alle Zugriffe auf Dateien beim Umbenennen. Es gibt bewusst kein Kopieren und kein Löschen von Dateien.
public protocol FileSystem: Sendable {
    /// `nil`, wenn es unter dem Pfad nichts gibt.
    func status(_ path: String) throws(FileError) -> FileStatus?
    func names(in folder: String) throws(FileError) -> [String]
    /// Überschreibt nie etwas.
    func rename(_ path: String, to target: String) throws(FileError)
    func createFolder(_ path: String) throws(FileError)
    /// Entfernt nur leere Ordner.
    func removeFolder(_ path: String) throws(FileError)
    /// Einhängepunkt des Laufwerks.
    func volume(of path: String) -> String?
    func isConnected(volume: String) -> Bool
}

public struct LocalFileSystem: FileSystem {
    public init() {}

    public func status(_ path: String) throws(FileError) -> FileStatus? {
        var info = stat()
        guard lstat(path, &info) == 0 else {
            let error = Self.error(errno)
            if error == .missing { return nil }
            throw error
        }
        return FileStatus(isDirectory: info.st_mode & S_IFMT == S_IFDIR, size: Int64(info.st_size),
                          modified: Double(info.st_mtimespec.tv_sec) + Double(info.st_mtimespec.tv_nsec) / 1_000_000_000)
    }

    public func names(in folder: String) throws(FileError) -> [String] {
        guard let directory = opendir(folder) else { throw Self.error(errno) }
        defer { closedir(directory) }
        var names: [String] = []
        while true {
            errno = 0
            guard let entry = readdir(directory) else {
                guard errno == 0 else { throw Self.error(errno) }
                return names
            }
            let name = withUnsafePointer(to: &entry.pointee.d_name) {
                $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(cString: $0) }
            }
            if name != "." && name != ".." { names.append(name) }
        }
    }

    public func rename(_ path: String, to target: String) throws(FileError) {
        if renamex_np(path, target, UInt32(RENAME_EXCL)) == 0 { return }
        let code = errno
        // Manche NAS-Freigaben kennen die Sperre gegen Überschreiben nicht. Dann prüfen wir selbst.
        guard code == ENOTSUP || code == EINVAL || code == ENOSYS else { throw Self.error(code) }
        guard try status(target) == nil else { throw .exists }
        guard Darwin.rename(path, target) == 0 else { throw Self.error(errno) }
    }

    public func createFolder(_ path: String) throws(FileError) {
        guard mkdir(path, 0o777) == 0 else { throw Self.error(errno) }
    }

    public func removeFolder(_ path: String) throws(FileError) {
        guard rmdir(path) == 0 else { throw Self.error(errno) }
    }

    public func volume(of path: String) -> String? {
        var info = statfs()
        guard statfs(path, &info) == 0 else { return nil }
        return Self.mountPoint(&info)
    }

    public func isConnected(volume: String) -> Bool {
        // Nach dem Trennen bleibt unter /Volumes manchmal ein leerer Ordner zurück.
        guard self.volume(of: volume) == volume, let directory = opendir(volume) else { return false }
        closedir(directory)
        return true
    }

    private static func mountPoint(_ info: inout statfs) -> String {
        withUnsafePointer(to: &info.f_mntonname) {
            $0.withMemoryRebound(to: CChar.self, capacity: Int(MAXPATHLEN)) { String(cString: $0) }
        }
    }

    private static func error(_ code: Int32) -> FileError {
        switch code {
        case EEXIST: .exists
        case ENOENT, ENOTDIR: .missing
        case ENOTEMPTY: .notEmpty
        case EXDEV: .differentVolume
        case EACCES, EPERM, EROFS: .denied
        case ENAMETOOLONG: .nameTooLong
        case ENOTCONN, ETIMEDOUT, EHOSTDOWN, EHOSTUNREACH, ENETDOWN, ENETUNREACH, ECONNRESET, ECONNABORTED, ESTALE,
             ENXIO, ENODEV, EPIPE: .connectionLost
        default: .other(code)
        }
    }
}

/// Pfade sind einfache Zeichenketten, damit Unicode-Schreibweisen erhalten bleiben.
enum Path {
    static func parent(_ path: String) -> String {
        guard let slash = path.lastIndex(of: "/"), slash != path.startIndex else { return "/" }
        return String(path[..<slash])
    }

    static func name(_ path: String) -> String {
        path.lastIndex(of: "/").map { String(path[path.index(after: $0)...]) } ?? path
    }

    static func join(_ folder: String, _ name: String) -> String {
        folder.hasSuffix("/") ? folder + name : folder + "/" + name
    }

    /// So vergleichen NAS-Freigaben und macOS Namen üblicherweise.
    static func fold(_ path: String) -> String {
        path.precomposedStringWithCanonicalMapping.lowercased()
    }

    /// Neuer Pfad, wenn `folder` nach `target` umbenannt wurde; sonst unverändert.
    static func relocate(_ path: String, from folder: String, to target: String) -> String {
        if path == folder { return target }
        return path.hasPrefix(folder + "/") ? target + path.dropFirst(folder.count) : path
    }
}
