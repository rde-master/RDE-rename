import Darwin
import Foundation

public enum FileError: Error, Equatable, Sendable {
    case exists, missing, notEmpty, differentVolume, denied, nameTooLong, noSpace
    /// Die Kopie stimmt nicht mit dem Original überein.
    case copyDiffers
    /// Der Nutzer hat während des Kopierens angehalten.
    case cancelled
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

/// Alle Zugriffe auf Dateien beim Umbenennen und Verschieben.
public protocol FileSystem: Sendable {
    /// `nil`, wenn es unter dem Pfad nichts gibt.
    func status(_ path: String) throws(FileError) -> FileStatus?
    func names(in folder: String) throws(FileError) -> [String]
    /// Überschreibt nie etwas.
    func rename(_ path: String, to target: String) throws(FileError)
    /// Kopiert auf ein anderes Laufwerk, liest beide Dateien danach neu und vergleicht sie Byte für Byte.
    /// Überschreibt nie etwas. Scheitert es, kann unter `target` eine unvollständige Kopie liegen.
    /// - Parameter progress: Anteil von 0 bis 1; `false` bricht ab.
    func copy(_ path: String, to target: String, progress: (Double) -> Bool) throws(FileError)
    /// Nur für geprüfte Originale und eigene Kopien.
    func removeFile(_ path: String) throws(FileError)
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

    public func copy(_ path: String, to target: String, progress: (Double) -> Bool) throws(FileError) {
        let source = Darwin.open(path, O_RDONLY)
        guard source >= 0 else { throw Self.error(errno) }
        defer { close(source) }
        var info = stat()
        guard fstat(source, &info) == 0 else { throw Self.error(errno) }
        guard info.st_mode & S_IFMT == S_IFREG else { throw .denied }
        let size = Int64(info.st_size)
        var space = statfs()
        if statfs(Path.parent(target), &space) == 0, Int64(clamping: space.f_bavail) * Int64(space.f_bsize) < size { throw .noSpace }
        _ = fcntl(source, F_NOCACHE, 1)

        try Self.write(source, to: target, size: size, progress: progress)
        // Rechte und Zusatzangaben kennt nicht jedes Laufwerk; entscheidend sind Inhalt und Änderungsdatum.
        _ = copyfile(path, target, nil, copyfile_flags_t(COPYFILE_XATTR))
        var times = [info.st_atimespec, info.st_mtimespec]
        guard utimensat(AT_FDCWD, target, &times, 0) == 0 else { throw Self.error(errno) }
        try Self.compare(source, with: target, size: size, progress: progress)
    }

    private static let chunk = 8 * 1024 * 1024

    private static func write(_ source: Int32, to target: String, size: Int64, progress: (Double) -> Bool) throws(FileError) {
        let file = Darwin.open(target, O_WRONLY | O_CREAT | O_EXCL, 0o666)
        guard file >= 0 else { throw error(errno) }
        var isOpen = true
        defer { if isOpen { close(file) } }
        _ = fcntl(file, F_NOCACHE, 1)
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: chunk, alignment: 16384)
        defer { buffer.deallocate() }
        var done: Int64 = 0
        while true {
            guard progress(share(done, of: size) / 2) else { throw .cancelled }
            let count = try fill(buffer, from: source)
            if count == 0 { break }
            var written = 0
            while written < count {
                let step = Darwin.write(file, buffer + written, count - written)
                if step < 0 && errno == EINTR { continue }
                guard step > 0 else { throw error(step < 0 ? errno : EIO) }
                written += step
            }
            done += Int64(count)
        }
        guard done == size else { throw .copyDiffers }
        // Erst wenn die Daten wirklich auf dem Laufwerk liegen, darf das Original später weg.
        if fcntl(file, F_FULLFSYNC) != 0, fsync(file) != 0 { throw error(errno) }
        isOpen = false
        guard close(file) == 0 else { throw error(errno) }
    }

    private static func compare(_ source: Int32, with target: String, size: Int64, progress: (Double) -> Bool) throws(FileError) {
        let copy = Darwin.open(target, O_RDONLY)
        guard copy >= 0 else { throw error(errno) }
        defer { close(copy) }
        // Am Zwischenspeicher vorbei, sonst prüfte die App nur ihren eigenen Arbeitsspeicher.
        _ = fcntl(copy, F_NOCACHE, 1)
        guard lseek(source, 0, SEEK_SET) == 0 else { throw error(errno) }
        let first = UnsafeMutableRawPointer.allocate(byteCount: chunk, alignment: 16384)
        let second = UnsafeMutableRawPointer.allocate(byteCount: chunk, alignment: 16384)
        defer {
            first.deallocate()
            second.deallocate()
        }
        var done: Int64 = 0
        while true {
            guard progress(0.5 + share(done, of: size) / 2) else { throw .cancelled }
            let count = try fill(first, from: source)
            guard try fill(second, from: copy) == count, memcmp(first, second, count) == 0 else { throw .copyDiffers }
            if count == 0 { break }
            done += Int64(count)
        }
        guard done == size else { throw .copyDiffers }
    }

    /// Liest, bis der Puffer voll oder die Datei zu Ende ist.
    private static func fill(_ buffer: UnsafeMutableRawPointer, from file: Int32) throws(FileError) -> Int {
        var count = 0
        while count < chunk {
            let step = read(file, buffer + count, chunk - count)
            if step < 0 && errno == EINTR { continue }
            guard step >= 0 else { throw error(errno) }
            if step == 0 { break }
            count += step
        }
        return count
    }

    private static func share(_ done: Int64, of size: Int64) -> Double { size > 0 ? min(Double(done) / Double(size), 1) : 1 }

    public func removeFile(_ path: String) throws(FileError) {
        guard unlink(path) == 0 else { throw Self.error(errno) }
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
        case ENOSPC, EDQUOT: .noSpace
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
