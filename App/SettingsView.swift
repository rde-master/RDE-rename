import SwiftUI
import UpdateKit

struct SettingsView: View {
    @ObservedObject var updater: Updater
    let library: MediaLibrary
    private var services: SearchServices { library.services }

    @State private var cacheMessage: StatusMessage?

    var body: some View {
        Form {
            KeySection(
                key: .tmdb, title: "TMDB", field: "API-Lesezugriffstoken", services: services,
                link: ("Kostenloses Token holen", "https://www.themoviedb.org/settings/api"),
                note: "TMDB ist die Hauptquelle für Filme und Serien. Das Token liegt im macOS-Schlüsselbund.")
            KeySection(
                key: .omdb, title: "OMDb (freiwillig)", field: "API-Schlüssel", services: services,
                link: ("Kostenlosen Schlüssel holen", "https://www.omdbapi.com/apikey.aspx"),
                note: "Springt ein, wenn TMDB nichts Sicheres findet. Für Serien hilft vorher TVmaze, ganz ohne Schlüssel.")
            Section("Ablageordner") {
                Text("Mit dem Schalter „Verschieben“ im Hauptfenster kommen Dateien beim Umbenennen hierher.").foregroundStyle(.secondary)
                DestinationSetting(title: "Filme", note: "Filme landen direkt in diesem Ordner, ohne Unterordner.",
                                   folder: library.movieFolder) { library.setMovieFolder($0) }
                DestinationSetting(title: "Serien", note: "Folgen landen im Ordner ihrer Serie und Staffel. Neue Serien bestätigst du in der Vorschau.",
                                   folder: library.seriesFolder) { library.setSeriesFolder($0) }
            }
            .disabled(library.progress != nil || library.paused != nil)
            Section("Gemerkte Serien") {
                if services.rememberedSeries.isEmpty {
                    Text("Noch keine. In der manuellen Suche kannst du eine Zuordnung merken.").foregroundStyle(.secondary)
                }
                ForEach(services.rememberedSeries) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.name)
                            Text("→ \(entry.year.map { "\(entry.title) (\($0))" } ?? entry.title), \(entry.provider.rawValue)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Vergessen") { Task { await services.forget(entry) } }
                            .accessibilityLabel("\(entry.name) vergessen")
                    }
                }
            }
            Section("Zwischenspeicher") {
                HStack {
                    Text("Antworten der Anbieter werden 30 Tage aufbewahrt.")
                    Spacer()
                    Button("Leeren") {
                        Task {
                            let done = await services.clearCache()
                            cacheMessage = StatusMessage(text: done ? "Zwischenspeicher geleert." : "Der Zwischenspeicher ließ sich nicht leeren.",
                                                         isGood: done)
                        }
                    }
                }
                if let cacheMessage { cacheMessage.label }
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
        .frame(width: 540, height: 640)
        .task { await services.loadRemembered() }
    }
}

private struct StatusMessage {
    let text: String
    let isGood: Bool

    var label: some View {
        Label(text, systemImage: isGood ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
            .foregroundStyle(isGood ? .green : .red)
    }
}

private struct KeySection: View {
    let key: KeyStore.Key
    let title: String
    let field: String
    let services: SearchServices
    let link: (text: String, address: String)
    let note: String

    @State private var value = ""
    @State private var message: StatusMessage?
    @State private var isChecking = false

    var body: some View {
        Section(title) {
            SecureField(field, text: $value).onSubmit(save)
            HStack {
                Button("Sichern", action: save)
                Button("Testen") { Task { await check() } }
                    .disabled(value.isEmpty || isChecking)
                if isChecking { ProgressView().controlSize(.small) }
                Spacer()
                if let url = URL(string: link.address) { Link(link.text, destination: url) }
            }
            if let message { message.label }
            Text(note).font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { value = KeyStore.read(key) ?? "" }
        .onChange(of: value) { message = nil }
    }

    private func save() {
        value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let done = services.save(value, for: key)
        let text = done ? "Gesichert." : "Das ließ sich nicht im Schlüsselbund sichern."
        // Nach `onChange`, das die Meldung bei geändertem Text löscht.
        Task { message = StatusMessage(text: text, isGood: done) }
    }

    private func check() async {
        isChecking = true
        defer { isChecking = false }
        let checked = value
        let error = await services.check(checked, for: key)
        guard checked == value else { return }
        message = StatusMessage(text: error?.germanMessage ?? "Der Schlüssel wurde angenommen.", isGood: error == nil)
    }
}
