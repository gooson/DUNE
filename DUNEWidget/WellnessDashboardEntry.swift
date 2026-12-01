import WidgetKit

struct WellnessDashboardEntry: TimelineEntry {
    let date: Date

    let conditionScore: Int?
    let conditionStatusRaw: String?
    let conditionMessage: String?

    let readinessScore: Int?
    let readinessStatusRaw: String?
    let readinessMessage: String?

    let wellnessScore: Int?
    let wellnessStatusRaw: String?
    let wellnessMessage: String?

    /// When the scores were last computed by the main app.
    let scoreUpdatedAt: Date?
    var scoreData: WidgetScoreData? = nil

    var hasAnyScore: Bool {
        conditionScore != nil || readinessScore != nil || wellnessScore != nil
    }

    var focusKind: WidgetSurfaceMetric? {
        if let scoreData {
            return scoreData.focusMetric(at: date)
        }
        return metrics.filter(\.hasScore).min { ($0.score ?? 0) < ($1.score ?? 0) }?.kind
    }

    func metricDate(_ kind: WidgetSurfaceMetric) -> Date? {
        if let scoreData { return scoreData.metric(kind).date }
        return metrics.first { $0.kind == kind && $0.hasScore } == nil ? nil : scoreUpdatedAt
    }

    var isFocusCurrent: Bool {
        guard let focusKind, let recordedAt = metricDate(focusKind) else { return false }
        return Calendar.autoupdatingCurrent.isDate(recordedAt, inSameDayAs: date)
    }

    /// Status raw value for the lowest score (used in Small widget).
    var worstStatusRaw: String? {
        [(conditionScore, conditionStatusRaw),
         (readinessScore, readinessStatusRaw),
         (wellnessScore, wellnessStatusRaw)]
            .compactMap { score, raw in score.map { ($0, raw) } }
            .min { $0.0 < $1.0 }?.1
    }

    static let placeholder = WellnessDashboardEntry(
        date: .now,
        conditionScore: 78,
        conditionStatusRaw: "good",
        conditionMessage: "Solid recovery — HRV looks stable",
        readinessScore: 72,
        readinessStatusRaw: "moderate",
        readinessMessage: "Normal training is fine",
        wellnessScore: 65,
        wellnessStatusRaw: "good",
        wellnessMessage: "Good condition. Normal training is fine.",
        scoreUpdatedAt: .now
    )

    static let partialPreview = WellnessDashboardEntry(
        date: .now,
        conditionScore: 78, conditionStatusRaw: "good", conditionMessage: nil,
        readinessScore: 72, readinessStatusRaw: "moderate", readinessMessage: nil,
        wellnessScore: nil, wellnessStatusRaw: nil, wellnessMessage: nil,
        scoreUpdatedAt: .now
    )

    static let emptyPreview = WellnessDashboardEntry(
        date: .now,
        conditionScore: nil, conditionStatusRaw: nil, conditionMessage: nil,
        readinessScore: nil, readinessStatusRaw: nil, readinessMessage: nil,
        wellnessScore: nil, wellnessStatusRaw: nil, wellnessMessage: nil,
        scoreUpdatedAt: nil
    )
}
