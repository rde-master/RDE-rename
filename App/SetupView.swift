import Providers
import SwiftUI

/// Kurzer Assistent für den ersten Start: was die App tut, dann das TMDB-Token.
struct SetupView: View {
    let services: SearchServices
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step { case welcome, token, done }

    @State private var step = Step.welcome
    @State private var token = ""
    @State private var problem: String?
    @State private var isChecking = false

    var body: some View {
        VStack(spacing: 16) {
            switch step {
            case .welcome: welcome
            case .token: tokenEntry
            case .done: done
            }
        }
        .padding(28)
        .frame(width: 500, height: 440)
        .controlSize(.large)
        .background { FlowingBackground(strength: 0.22) }
        .animation(reduceMotion ? nil : .smooth, value: step)
    }

    private var welcome: some View {
        page(symbol: "film.stack", title: "Willkommen bei RDE-rename") {
            VStack(alignment: .leading, spacing: 14) {
                Label("Zieh Filme, Serien oder ganze Ordner ins Fenster.", systemImage: "tray.and.arrow.down")
                Label("Prüfe die Vorschau. Umbenannt wird erst, wenn du zustimmst.", systemImage: "eye")
                Label("Jeder Durchgang lässt sich rückgängig machen.", systemImage: "arrow.uturn.backward")
            }
            Spacer()
            HStack {
                Button("Später") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.glass)
                Spacer()
                Button("Weiter") { step = .token }.keyboardShortcut(.defaultAction).buttonStyle(.glassProminent)
            }
        }
    }

    private var tokenEntry: some View {
        page(symbol: "key", title: "Kostenloses TMDB-Token") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Die Titel kommen von TMDB. Dafür brauchst du ein eigenes, kostenloses Token:")
                Text("1. Bei TMDB anmelden oder ein Konto anlegen.")
                HStack(spacing: 4) {
                    Text("2. Die")
                    Link("API-Einstellungen", destination: URL(string: "https://www.themoviedb.org/settings/api")!)
                    Text("öffnen und den Zugang beantragen.")
                }
                Text("3. Den langen „API-Lesezugriffstoken“ kopieren und hier einsetzen.")
                SecureField("API-Lesezugriffstoken", text: $token)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("setupToken")
                    .onSubmit { Task { await check() } }
                if let problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                } else {
                    Text("Das Token bleibt im Schlüsselbund dieses Macs.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer()
            HStack {
                Button("Später") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.glass)
                Spacer()
                if isChecking { ProgressView().controlSize(.small) }
                Button("Prüfen und sichern") { Task { await check() } }
                    .keyboardShortcut(.defaultAction).buttonStyle(.glassProminent)
                    .disabled(trimmed.isEmpty || isChecking)
            }
        }
    }

    private var done: some View {
        page(symbol: "checkmark.circle", title: "Fertig") {
            Text("Das Token funktioniert. Du kannst jetzt Dateien oder Ordner ins Fenster ziehen.")
            Text("In den Einstellungen kannst du zusätzlich OMDb als Ersatzquelle eintragen.")
                .foregroundStyle(.secondary)
            Spacer()
            HStack {
                Spacer()
                Button("Los geht’s") { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(.glassProminent)
            }
        }
    }

    @ViewBuilder private func page(symbol: String, title: String, @ViewBuilder content: () -> some View) -> some View {
        Group {
            if step == .welcome {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 84, height: 84)
            } else {
                Image(systemName: symbol).font(.system(size: 34, weight: .medium)).foregroundStyle(.white)
                    .symbolEffect(.bounce, options: .nonRepeating, value: step)
                    .frame(width: 72, height: 72)
                    .background(Theme.gradient, in: .rect(cornerRadius: 18))
            }
        }
        .accessibilityHidden(true)
        Text(title).font(.system(.title, design: .rounded).bold()).accessibilityAddTraits(.isHeader)
        content()
    }

    private var trimmed: String { token.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func check() async {
        guard !trimmed.isEmpty, !isChecking else { return }
        isChecking = true
        problem = nil
        let value = trimmed
        let error = await services.check(value, for: .tmdb)
        isChecking = false
        if let error {
            problem = error.germanMessage
        } else if services.save(value, for: .tmdb) {
            step = .done
        } else {
            problem = "Das Token ließ sich nicht im Schlüsselbund sichern."
        }
    }
}
