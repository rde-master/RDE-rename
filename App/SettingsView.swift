import SwiftUI
import UpdateKit

struct SettingsView: View {
    @ObservedObject var updater: Updater
    let services: SearchServices

    @State private var token = ""
    @State private var tokenMessage: Message?
    @State private var isChecking = false
    @State private var cacheMessage: Message?

    private struct Message {
        let text: String
        let isGood: Bool
    }

    var body: some View {
        Form {
            Section("TMDB") {
                SecureField("API-Lesezugriffstoken", text: $token)
                    .onSubmit(save)
                HStack {
                    Button("Sichern", action: save)
                    Button("Testen") { Task { await check() } }
                        .disabled(token.isEmpty || isChecking)
                    if isChecking { ProgressView().controlSize(.small) }
                    Spacer()
                    Link("Kostenloses Token holen", destination: URL(string: "https://www.themoviedb.org/settings/api")!)
                }
                if let tokenMessage { label(tokenMessage) }
                Text("TMDB ist die Hauptquelle für Filme und Serien. Das Token liegt im macOS-Schlüsselbund.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Zwischenspeicher") {
                HStack {
                    Text("Antworten der Anbieter werden 30 Tage aufbewahrt.")
                    Spacer()
                    Button("Leeren") {
                        Task {
                            let done = await services.clearCache()
                            cacheMessage = Message(text: done ? "Zwischenspeicher geleert." : "Der Zwischenspeicher ließ sich nicht leeren.",
                                                   isGood: done)
                        }
                    }
                }
                if let cacheMessage { label(cacheMessage) }
            }
            Section("Updates") {
                Toggle("Automatisch nach Updates suchen", isOn: Binding(
                    get: { updater.checksAutomatically },
                    set: { updater.checksAutomatically = $0 }
                ))
                LabeledContent("Installiert", value: AppInfo.versionText)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { token = KeyStore.read(.tmdb) ?? "" }
        .onChange(of: token) { tokenMessage = nil }
    }

    private func label(_ message: Message) -> some View {
        Label(message.text, systemImage: message.isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .foregroundStyle(message.isGood ? .green : .red)
    }

    private func save() {
        token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let done = services.saveToken(token)
        tokenMessage = Message(text: done ? "Gesichert." : "Das Token ließ sich nicht im Schlüsselbund sichern.", isGood: done)
    }

    private func check() async {
        isChecking = true
        defer { isChecking = false }
        let checked = token
        let error = await services.check(checked)
        guard checked == token else { return }
        tokenMessage = Message(text: error?.germanMessage ?? "TMDB hat das Token angenommen.", isGood: error == nil)
    }
}
