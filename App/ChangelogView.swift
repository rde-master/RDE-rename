import Changelog
import SwiftUI

struct ChangelogView: View {
    private let releases = AppInfo.changelog.releases

    var body: some View {
        Group {
            if releases.isEmpty {
                ContentUnavailableView("Noch keine Einträge", systemImage: "clock")
            } else {
                List(releases) { release in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Version \(release.version)").font(.system(.title3, design: .rounded).bold())
                            Spacer()
                            if let date = release.date {
                                Text(date).foregroundStyle(.secondary)
                            }
                        }
                        ForEach(release.sections) { section in
                            Text(section.title).font(.subheadline.bold())
                            ForEach(Array(section.entries.enumerated()), id: \.offset) { _, entry in
                                Text("• \(entry)")
                            }
                        }
                    }
                    .padding(.vertical, 6)
                    .textSelection(.enabled)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { FlowingBackground(strength: 0.1).ignoresSafeArea() }
        .frame(minWidth: 400, minHeight: 300)
        .accessibilityIdentifier("changelogView")
    }
}
