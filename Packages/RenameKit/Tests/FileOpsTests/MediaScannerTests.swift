import Foundation
import Testing

@testable import FileOps

@Suite final class MediaScannerTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "rde-scan-\(UUID().uuidString)")

    init() throws {
        for path in [
            "Film.mkv", "Film.srt", "Bild.jpg", ".versteckt.mkv", "Sample.mkv", "Serie/Staffel 1/S01E01.MP4",
            "Serie/@eaDir/S01E01.mkv", "Serie/.@__thumb/a.mkv", "#recycle/weg.mkv", "$RECYCLE.BIN/weg.mkv",
        ] {
            let url = root.appending(path: path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("x".utf8).write(to: url)
        }
        try FileManager.default.createSymbolicLink(at: root.appending(path: "Link.mkv"),
                                                   withDestinationURL: root.appending(path: "Film.mkv"))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    @Test func findetNurEchteVideos() {
        let result = MediaScanner.scan([root])
        #expect(result.files.map(\.lastPathComponent) == ["Film.mkv", "S01E01.MP4"])
        #expect(result.unreadable.isEmpty)
    }

    @Test func doppeltAusgewaehltZaehltEinmal() {
        #expect(MediaScanner.scan([root, root.appending(path: "Film.mkv")]).files.count == 2)
    }

    @Test func meldetFehlendeDateien() {
        #expect(MediaScanner.scan([root.appending(path: "fehlt.mkv")]).unreadable.count == 1)
    }

    @Test func grosseDateiMitSampleImNamenBleibt() {
        #expect(!MediaScanner.isVideo(name: "film-sample.mkv", size: 5_000_000))
        #expect(MediaScanner.isVideo(name: "The Sample (2020).mkv", size: 4_000_000_000))
    }
}
