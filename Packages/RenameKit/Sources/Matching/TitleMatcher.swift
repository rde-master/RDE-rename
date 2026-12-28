import Foundation
import Providers

/// Ergebnis der Suche nach einem Film oder einer Serie.
struct TitleMatch: Equatable, Sendable {
    /// Genau ein Titel passt exakt (Stufe 1).
    var isCertain: Bool
    /// Mehrere Titel passen exakt. Ein anderer Anbieter kann das nicht entscheiden.
    var isAmbiguous = false
    /// Bester Treffer zuerst, danach höchstens fünf Alternativen.
    var candidates: [TitleDetails]
}

/// Stufe 1 und 2 der Zuordnung, für Filme und Serien gleich.
struct TitleMatcher: Sendable {
    /// Eine Lesart des Dateinamens.
    struct Reading: Sendable {
        var title: String
        var year: Int?
    }

    var search: @Sendable (_ query: String, _ year: Int?, _ page: Int) async throws -> SearchPage
    var details: @Sendable (_ id: String) async throws -> TitleDetails

    func match(_ readings: [Reading], minutes: Double?) async throws -> TitleMatch? {
        var found: [String: (summary: TitleSummary, score: Double)] = [:]
        var exact = Set<String>()
        for reading in readings {
            for summary in try await summaries(for: reading) {
                let similarity = max(TitleComparison.similarity(reading.title, summary.title),
                                     TitleComparison.similarity(reading.title, summary.originalTitle))
                let score = Scoring.score(similarity: similarity, year: reading.year, candidateYear: summary.year)
                if score > found[summary.id]?.score ?? -1 { found[summary.id] = (summary, score) }
                if isExact([summary.title, summary.originalTitle], summary.year, reading) { exact.insert(summary.id) }
            }
        }
        guard !found.isEmpty else { return nil }

        if exact.count == 1, let id = exact.first {
            let others = ranked(found).filter { $0 != id }.prefix(Scoring.maximumAlternatives)
            return TitleMatch(isCertain: true, candidates: try await load([id] + others))
        }

        // Alternative Titel stehen nur in den Einzelheiten.
        let order = ranked(found).sorted { exact.contains($0) && !exact.contains($1) }
        let loaded = try await load(Array(order.prefix(Scoring.detailedCandidates)))
        var isAmbiguous = exact.count > 1
        if exact.isEmpty {
            let matching = loaded.filter { candidate in
                readings.contains { isExact(allTitles(candidate), candidate.year, $0) }
            }
            isAmbiguous = matching.count > 1
            if matching.count == 1, let match = matching.first {
                return TitleMatch(isCertain: true, candidates: [match] + loaded.filter { $0.id != match.id })
            }
        }
        let scored = loaded.map { candidate in
            (candidate, readings.map { reading in
                Scoring.score(similarity: allTitles(candidate).map { TitleComparison.similarity(reading.title, $0) }.max() ?? 0,
                              year: reading.year, candidateYear: candidate.year,
                              minutes: minutes, candidateMinutes: candidate.runtimeMinutes)
            }.max() ?? 0)
        }.enumerated().sorted { ($0.element.1, $1.offset) > ($1.element.1, $0.offset) }.map(\.element)
        guard let best = scored.first, best.1 >= Scoring.minimumScore else { return nil }
        return TitleMatch(isCertain: false, isAmbiguous: isAmbiguous, candidates: scored.map(\.0))
    }

    private func isExact(_ titles: [String], _ year: Int?, _ reading: Reading) -> Bool {
        (reading.year == nil || reading.year == year) && titles.contains { TitleComparison.isEqual($0, reading.title) }
    }

    private func allTitles(_ details: TitleDetails) -> [String] {
        [details.displayTitle, details.originalTitle] + details.alternativeTitles
    }

    private func ranked(_ found: [String: (summary: TitleSummary, score: Double)]) -> [String] {
        found.values.sorted {
            ($0.score, $0.summary.popularity, $1.summary.id) > ($1.score, $1.summary.popularity, $0.summary.id)
        }.map(\.summary.id)
    }

    private func load(_ ids: [String]) async throws -> [TitleDetails] {
        var loaded: [TitleDetails] = []
        for id in ids {
            do {
                loaded.append(try await details(id))
            } catch ProviderError.notFound {
                continue
            }
        }
        return loaded
    }

    private func summaries(for reading: Reading) async throws -> [TitleSummary] {
        let query = Self.query(reading.title)
        guard !query.isEmpty else { return [] }
        if reading.year != nil {
            let withYear = try await pages(query, reading)
            if withYear.contains(where: { isExact([$0.title, $0.originalTitle], $0.year, reading) }) { return withYear }
            // Vielleicht stimmt das Jahr nicht ganz.
            return withYear + (try await pages(query, Reading(title: reading.title, year: nil)))
        }
        return try await pages(query, reading)
    }

    /// Lädt weitere Seiten, solange dort noch gleichnamige Titel stehen. Sonst sähe ein
    /// häufiger Name wie „Heat“ eindeutig aus.
    private func pages(_ query: String, _ reading: Reading) async throws -> [TitleSummary] {
        var all: [TitleSummary] = []
        for page in 1...Scoring.maximumPages {
            let result = try await search(query, reading.year, page)
            all += result.results
            let hasExact = result.results.contains { isExact([$0.title, $0.originalTitle], $0.year, reading) }
            guard result.hasMore, hasExact else { break }
        }
        return all
    }

    /// „Mission - Impossible“ aus dem Zielformat findet sonst nichts.
    static func query(_ title: String) -> String {
        title.replacing(/\s+[-–]\s+/, with: " ").trimmingCharacters(in: .whitespaces)
    }
}
