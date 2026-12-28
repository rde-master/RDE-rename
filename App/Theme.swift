import Matching
import SwiftUI

/// Farben und Bausteine, die in allen Fenstern gleich aussehen.
enum Theme {
    static let violet = Color(red: 0.42, green: 0.27, blue: 1)
    static let pink = Color(red: 0.93, green: 0.25, blue: 0.62)
    static let gradient = LinearGradient(colors: [violet, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let cardRadius: CGFloat = 14
}

/// Langsam fließender Farbverlauf. Steht still, wenn Bewegung reduziert werden soll oder das Fenster im Hintergrund ist.
struct FlowingBackground: View {
    var strength = 0.35
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activity

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || activity == .inactive)) { context in
            let time = context.date.timeIntervalSinceReferenceDate / 5
            let x = Float(sin(time) * 0.18), y = Float(cos(time * 0.8) * 0.18)
            MeshGradient(width: 3, height: 3, points: [
                [0, 0], [0.5 + x, 0], [1, 0],
                [0, 0.5 - y], [0.5 - x, 0.5 + y], [1, 0.5 + x],
                [0, 1], [0.5 - y, 1], [1, 1],
            ], colors: [
                Theme.violet, .indigo, .blue,
                .purple, Theme.pink, Theme.violet,
                .indigo, Theme.violet, Theme.pink,
            ])
        }
        .opacity(strength)
        .accessibilityHidden(true)
    }
}

/// Kleines Schild für Typ, Auflösung oder Folge.
struct Badge: View {
    let text: String
    var symbol: String?

    var body: some View {
        HStack(spacing: 3) {
            if let symbol { Image(systemName: symbol).imageScale(.small).accessibilityHidden(true) }
            Text(text)
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(.quaternary.opacity(0.6), in: .capsule)
        .fixedSize()
    }
}

/// Poster eines Titels. Ohne Bild erscheint ein Farbverlauf, der zum Titel gehört und immer gleich bleibt.
struct PosterView: View {
    let url: URL?
    let title: String?
    let isMovie: Bool
    var width: CGFloat = 38

    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().scaledToFill().transition(.opacity)
            } else {
                placeholder
            }
        }
        .frame(width: width, height: width * 1.5)
        .clipShape(.rect(cornerRadius: width / 6))
        .overlay { RoundedRectangle(cornerRadius: width / 6).strokeBorder(.white.opacity(0.18), lineWidth: 0.5) }
        .shadow(color: .black.opacity(title == nil ? 0 : 0.22), radius: 3, y: 2)
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else { return image = nil }
            if let known = PosterStore.shared.known(url) { return image = known }
            image = nil
            let loaded = await PosterStore.shared.load(url)
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.25)) { image = loaded }
        }
    }

    private var placeholder: some View {
        ZStack {
            if let title {
                LinearGradient(colors: Self.colors(for: title), startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: isMovie ? "film" : "tv").font(.system(size: width * 0.42)).foregroundStyle(.white.opacity(0.9))
            } else {
                Rectangle().fill(.quaternary)
                Image(systemName: isMovie ? "film" : "tv").font(.system(size: width * 0.42)).foregroundStyle(.tertiary)
            }
        }
    }

    private static func colors(for title: String) -> [Color] {
        // `hashValue` wäre bei jedem Start anders.
        let hue = (Double(title.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }) * 0.618_034).truncatingRemainder(dividingBy: 1)
        return [Color(hue: hue, saturation: 0.6, brightness: 0.85),
                Color(hue: (hue + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.8, brightness: 0.5)]
    }
}

/// Hält Poster im Speicher; auf der Platte übernimmt das der Cache von `URLSession`.
@MainActor
final class PosterStore {
    static let shared = PosterStore()
    private let images = NSCache<NSURL, NSImage>()
    private var loading: [URL: Task<NSImage?, Never>] = [:]

    private init() { images.countLimit = 400 }

    func known(_ url: URL) -> NSImage? { images.object(forKey: url as NSURL) }

    func load(_ url: URL) async -> NSImage? {
        if let known = known(url) { return known }
        if let running = loading[url] { return await running.value }
        let task = Task<NSImage?, Never> {
            var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad)
            request.timeoutInterval = 15
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return NSImage(data: data)
        }
        loading[url] = task
        let image = await task.value
        loading[url] = nil
        if let image { images.setObject(image, forKey: url as NSURL) }
        return image
    }
}
