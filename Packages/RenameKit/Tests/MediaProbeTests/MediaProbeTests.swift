import Foundation
import Testing

@testable import MediaProbe

@Suite struct MediaProbeTests {
    private func details(_ name: String) throws -> MediaDetails {
        let folder = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
        return try MediaProbe.read(folder.appending(path: name))
    }

    @Test func mkvNimmtDeutscheSpurOhneKommentar() throws {
        let details = try details("Mehrere Tonspuren.mkv")
        #expect(details.audio.map(\.channels) == [8, 6, 2])
        #expect(details.resolution == "1080p")
        #expect(details.channels == 6)
        #expect(abs((details.durationSeconds ?? 0) - 1) < 0.2)
    }

    @Test func mp4NimmtDeutscheSpur() throws {
        let details = try details("Mehrere Tonspuren.mp4")
        #expect(details.resolution == "720p")
        #expect(details.channels == 2)
    }

    @Test func ohneDeutscheSpurZaehltDieGroesste() throws {
        let details = try details("Ohne Deutsch ä.mkv")
        #expect(details.resolution == "2160p")
        #expect(details.channels == 6)
    }

    @Test func ohneTon() throws {
        let details = try details("Ohne Ton.mkv")
        #expect(details.resolution == "576p")
        #expect(details.channels == nil)
    }

    @Test func kaputteDateiLiefertKeineWerte() {
        let details = try? details("Kaputt.mkv")
        #expect(details?.resolution == nil)
        #expect(details?.channels == nil)
    }

    @Test(arguments: [
        (3840, 1600, 24.0, "2160p"), (2560, 1440, 24, "1440p"), (1920, 800, 24, "1080p"), (1440, 1080, 24, "1080p"),
        (1280, 534, 24, "720p"), (960, 720, 24, "720p"), (720, 576, 25, "576p"), (720, 400, 25, "576p"),
        (720, 480, 23.976, "480p"), (640, 360, 30, "480p"),
    ])
    func aufloesung(width: Int, height: Int, rate: Double, expected: String) {
        #expect(MediaDetails(width: width, height: height, frameRate: rate).resolution == expected)
    }

    @Test func kanalwahl() {
        typealias Track = MediaDetails.AudioTrack
        #expect(MediaDetails(audio: [Track(channels: 2, language: "de"), Track(channels: 6, language: "de-DE")]).channels == 6)
        #expect(MediaDetails(audio: [Track(channels: 6, language: "de", title: "Audiodeskription"),
                                     Track(channels: 2, language: "de")]).channels == 2)
        #expect(MediaDetails(audio: [Track(channels: nil, language: "de"), Track(channels: 6, language: "en")]).channels == nil)
        #expect(MediaProbe.largestNumber(in: "8 / 6") == 8)
        #expect(MediaProbe.largestNumber(in: "Object Based / 8") == 8)
        #expect(MediaProbe.largestNumber(in: "") == nil)
    }
}
