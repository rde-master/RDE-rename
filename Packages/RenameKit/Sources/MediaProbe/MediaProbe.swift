import Foundation
import MediaInfo

public enum MediaProbeError: Error, Equatable {
    case cannotOpen
}

/// Liest Bild- und Tondaten mit MediaInfoLib.
public enum MediaProbe {
    /// Blockiert, bis die Datei gelesen ist; nicht auf dem Hauptthread aufrufen.
    public static func read(_ url: URL) throws -> MediaDetails {
        guard let handle = MediaInfo_New() else { throw MediaProbeError.cannotOpen }
        defer { MediaInfo_Delete(handle) }
        // Kein Internet, auch wenn eine Datei auf Adressen verweist.
        _ = wide("File_IsNetworkAllowed") { name in wide("0") { MediaInfo_Option(handle, name, $0) } }
        guard wide(url.path, { MediaInfo_Open(handle, $0) }) == 1 else { throw MediaProbeError.cannotOpen }
        defer { MediaInfo_Close(handle) }

        func get(_ kind: MediaInfo_stream_C, _ index: Int, _ field: String) -> String {
            wide(field) { name in
                MediaInfo_Get(handle, kind, index, name, MediaInfo_Info_Text, MediaInfo_Info_Name)
                    .map(string(from:)) ?? ""
            }
        }
        let audioCount = Int(MediaInfo_Count_Get(handle, MediaInfo_Stream_Audio, -1))
        let milliseconds = Double(get(MediaInfo_Stream_General, 0, "Duration"))
        return MediaDetails(
            width: Int(get(MediaInfo_Stream_Video, 0, "Width")),
            height: Int(get(MediaInfo_Stream_Video, 0, "Height")),
            frameRate: Double(get(MediaInfo_Stream_Video, 0, "FrameRate")),
            durationSeconds: milliseconds.map { $0 / 1000 },
            audio: (0..<audioCount).map { index in
                MediaDetails.AudioTrack(
                    channels: largestNumber(in: get(MediaInfo_Stream_Audio, index, "Channel(s)")
                        + " / " + get(MediaInfo_Stream_Audio, index, "Channel(s)_Original")),
                    language: get(MediaInfo_Stream_Audio, index, "Language"),
                    title: get(MediaInfo_Stream_Audio, index, "Title"),
                    service: get(MediaInfo_Stream_Audio, index, "ServiceKind/String")
                        + " " + get(MediaInfo_Stream_Audio, index, "ServiceKind"))
            })
    }

    /// „8 / 6“ → 8
    static func largestNumber(in text: String) -> Int? {
        text.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.filter { $0 > 0 }.max()
    }

    private static func wide<R>(_ text: String, _ body: (UnsafePointer<wchar_t>) -> R) -> R {
        let characters = text.unicodeScalars.map { wchar_t(bitPattern: $0.value) } + [0]
        return characters.withUnsafeBufferPointer { body($0.baseAddress!) }
    }

    private static func string(from pointer: UnsafePointer<wchar_t>) -> String {
        var scalars = String.UnicodeScalarView()
        var current = pointer
        while current.pointee != 0 {
            if let scalar = Unicode.Scalar(UInt32(bitPattern: current.pointee)) { scalars.append(scalar) }
            current += 1
        }
        return String(scalars)
    }
}
