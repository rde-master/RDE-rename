import SwiftUI
import UpdateKit

struct SettingsView: View {
    @ObservedObject var updater: Updater

    var body: some View {
        Form {
            Section("Updates") {
                Toggle("Automatisch nach Updates suchen", isOn: Binding(
                    get: { updater.checksAutomatically },
                    set: { updater.checksAutomatically = $0 }
                ))
                LabeledContent("Installiert", value: AppInfo.versionText)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
    }
}
