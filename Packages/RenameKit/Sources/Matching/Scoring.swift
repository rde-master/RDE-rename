/// Alle Grenzwerte der Annäherungssuche (Plan.md, Abschnitt 7).
enum Scoring {
    static let titleWeight = 70.0
    static let yearWeight = 20.0
    static let nearYearPoints = 12.0
    static let runtimeWeight = 10.0
    static let runtimeToleranceMinutes = 5.0
    static let minimumScore = 75.0
    static let maximumAlternatives = 5
    /// Für so viele Treffer werden Einzelheiten geladen.
    static let detailedCandidates = 6
    static let maximumPages = 5

    /// 0 bis 100. Fehlende Angaben zählen nicht mit.
    static func score(similarity: Double, year: Int?, candidateYear: Int?,
                      minutes: Double? = nil, candidateMinutes: Int? = nil) -> Double {
        var points = similarity * titleWeight
        var possible = titleWeight
        if let year, let candidateYear {
            possible += yearWeight
            switch abs(year - candidateYear) {
            case 0: points += yearWeight
            case 1: points += nearYearPoints
            default: break
            }
        }
        if let minutes, let candidateMinutes {
            possible += runtimeWeight
            if abs(minutes - Double(candidateMinutes)) <= runtimeToleranceMinutes { points += runtimeWeight }
        }
        return points / possible * 100
    }
}
