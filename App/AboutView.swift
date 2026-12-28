import SwiftUI

struct AboutView: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 128, height: 128)
                .accessibilityHidden(true)
            Text("RDE-rename").font(.system(.title, design: .rounded).bold())
            Text(AppInfo.versionText)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .accessibilityIdentifier("versionText")
            Text("Benennt Film- und Seriendateien einheitlich um.")
            Button("Versionsverlauf") { openWindow(id: WindowID.changelog) }.buttonStyle(.glass)
            Divider()
            Link(destination: URL(string: "https://www.themoviedb.org")!) {
                Image("TMDB").resizable().scaledToFit().frame(height: 14).accessibilityLabel("TMDB")
            }
            Text("This product uses the TMDB API but is not endorsed or certified by TMDB.")
                .font(.caption)
                .foregroundStyle(.secondary)
            VStack(spacing: 4) {
                Link("Seriendaten auch von TVmaze (CC BY-SA)", destination: URL(string: "https://www.tvmaze.com")!)
                Link("Filmdaten auch von OMDb (CC BY-NC 4.0)", destination: URL(string: "https://www.omdbapi.com")!)
            }
            .font(.callout)
            Divider()
            VStack(spacing: 4) {
                Link("Quelltext auf GitHub (MIT-Lizenz)",
                     destination: URL(string: "https://github.com/rde-master/RDE-rename")!)
                Link("Updates mit Sparkle (MIT-Lizenz)",
                     destination: URL(string: "https://sparkle-project.org")!)
                Link("This product uses MediaInfo library, Copyright (c) 2002-2025 MediaArea.net SARL.",
                     destination: URL(string: "https://mediaarea.net/en/MediaInfo")!)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.callout)
        }
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(width: 360)
        .background { FlowingBackground(strength: 0.2).ignoresSafeArea() }
    }
}
