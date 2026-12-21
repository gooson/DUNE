import Foundation

/// The catalog's rule identities are stable across artwork and annual editions.
struct BadgeUniverseDefinition: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let collection: String
    let series: String
    let title: String
    let threshold: Double
    let unit: String
    let criterion: String
    let window: String
    let source: String
    let evidence: String
    let artFamily: String
    let priority: String
    let legacyKey: String
    let notes: String
    let artworkName: String?
    var artworkByYear: [String: String]?
    var englishTitle: String?
    var japaneseTitle: String?
    var englishSeries: String?
    var japaneseSeries: String?
    var koreanSeries: String?
    var englishCriterion: String?
    var japaneseCriterion: String?

    var isAnnual: Bool { series.hasPrefix("annual.") }
    var lowerIsBetter: Bool { series.split(separator: ".").contains("split") }
    var isRepRecord: Bool { series.contains(".repmax.") }
    var isLegacyDefinition: Bool { series.hasPrefix("legacy.") }
    var requiresAdditionalEvidence: Bool { evidence.hasPrefix("조건부") || evidence.hasPrefix("확장") }
    var titleForDisplay: String { localized(ko: title, en: englishTitle ?? title, ja: japaneseTitle ?? englishTitle ?? title) }
    var seriesForDisplay: String { localized(ko: koreanSeries ?? title, en: englishSeries ?? englishTitle ?? series, ja: japaneseSeries ?? englishSeries ?? series) }
    var criterionForDisplay: String { localized(ko: criterion, en: englishCriterion ?? titleForDisplay, ja: japaneseCriterion ?? englishCriterion ?? titleForDisplay) }
    var collectionForDisplay: String {
        switch collection {
        case "운동 · 종목": String(localized: "Sports")
        case "운동 · 거리·구간": String(localized: "Distance & Segments")
        case "근력·세부 운동": String(localized: "Strength & Exercises")
        case "활동·운동 습관": String(localized: "Activity & Training")
        case "수면": String(localized: "Sleep")
        case "컨디션": String(localized: "Condition")
        case "레디니스": String(localized: "Readiness")
        case "웰니스": String(localized: "Wellness")
        case "생체·신체 기록": String(localized: "Health & Body Records")
        case "Life·습관": String(localized: "Life & Habits")
        case "복합·연간": String(localized: "Balance & Annual")
        default: collection
        }
    }
    var unitForDisplay: String {
        if isRepRecord { return "kg" }
        return switch unit {
        case "일": String(localized: "days")
        case "회": String(localized: "times")
        case "분": String(localized: "min")
        case "초": String(localized: "sec")
        case "주": String(localized: "weeks")
        case "점": String(localized: "points")
        case "걸음": String(localized: "steps")
        case "층": String(localized: "floors")
        case "라운드": String(localized: "rounds")
        case "종": String(localized: "types")
        case "개": String(localized: "count")
        case "레벨": String(localized: "level")
        case "개월": String(localized: "months")
        case "컬렉션": String(localized: "Collections")
        default: unit
        }
    }
    var sourceForDisplay: String {
        if source.hasPrefix("ExerciseRecord ") { return String(localized: "Completed Sets") }
        if source.hasPrefix("WorkoutSummary.flights") { return String(localized: "Stairs") }
        if source.hasPrefix("WorkoutSummary") || source.hasPrefix("ExerciseRecord") { return String(localized: "Workout Records") }
        if source.hasPrefix("CardioWorkoutDetail") { return String(localized: "Workout Detail") }
        if source.hasPrefix("Sleep") || source.hasPrefix("CalculateSleepDeficit") { return String(localized: "Sleep Records") }
        if source.hasPrefix("TrainingReadiness") || source.hasPrefix("ConditionScore") || source.hasPrefix("WellnessScore") || source.hasPrefix("CumulativeStress") || source.hasPrefix("CalculateTodayEnergy") {
            return String(localized: "DUNE Score History")
        }
        if source.hasPrefix("BodyCompositionRecord") { return String(localized: "Body Records") }
        if source.hasPrefix("IntakeLedger") { return String(localized: "Intake") }
        if source.hasPrefix("HabitDefinition") { return String(localized: "Habits") }
        if source.hasPrefix("HealthKit mindfulness") { return String(localized: "Mindfulness") }
        if source.hasPrefix("PostureMetricResult") { return String(localized: "Posture") }
        if source.hasPrefix("HealthKit") || source.hasPrefix("WellnessRecordCoverage") { return String(localized: "Apple Health") }
        return String(localized: "Based on recorded activity")
    }
    var evidenceForDisplay: String {
        if isLegacyDefinition { return String(localized: "Existing achievement") }
        if requiresAdditionalEvidence { return String(localized: "Additional record evidence required") }
        return String(localized: "Based on recorded activity")
    }
    var notesForDisplay: String { localized(ko: notes, en: "", ja: "") }

    func qualifies(_ value: Double) -> Bool {
        value.isFinite && value > 0 && (isRepRecord || (lowerIsBetter ? value <= threshold : value >= threshold))
    }

    func valueForDisplay(_ value: Double) -> String {
        if lowerIsBetter && value.isFinite && value >= 0 && value < Double(Int.max) {
            let seconds = Int(value.rounded())
            if seconds >= 3600 { return String(format: "%d:%02d:%02d", seconds / 3600, seconds / 60 % 60, seconds % 60) }
            return String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
        return [value.formatted(.number.precision(.fractionLength(0...4))), unitForDisplay].filter { !$0.isEmpty }.joined(separator: " ")
    }

    func awardID(year: Int?) -> String {
        if isAnnual, let year { return "\(id):\(year)" }
        return id
    }

    private func localized(ko: String, en: String, ja: String) -> String {
        switch Locale.current.language.languageCode?.identifier {
        case "ko": ko
        case "ja": ja
        default: en
        }
    }
}

struct BadgeUniverseEvidence: Codable, Sendable, Hashable {
    let series: String
    let date: Date
    let value: Double
    let sourceID: String
}

/// Evidence IDs stay in the private local award ledger and are never shared in posters.
struct BadgeUniverseAward: Codable, Sendable, Hashable, Identifiable {
    let id: String
    let badgeID: String
    let year: Int?
    let earnedAt: Date
    let value: Double
    let sourceID: String
    let ruleVersion: Int
    let artworkVersion: Int

    init(id: String, badgeID: String, year: Int?, earnedAt: Date, value: Double, sourceID: String,
         ruleVersion: Int = 1, artworkVersion: Int = 1) {
        self.id = id
        self.badgeID = badgeID
        self.year = year
        self.earnedAt = earnedAt
        self.value = value
        self.sourceID = sourceID
        self.ruleVersion = ruleVersion
        self.artworkVersion = artworkVersion
    }
}

struct BadgeUniverseCatalog: Sendable {
    let definitions: [BadgeUniverseDefinition]
    static let shared = load()

    private static func load(bundle: Bundle = .main) -> Self {
        guard let url = bundle.url(forResource: "BadgeUniverseCatalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let definitions = try? JSONDecoder().decode([BadgeUniverseDefinition].self, from: data),
              Set(definitions.map(\.id)).count == definitions.count,
              definitions.allSatisfy({ $0.threshold.isFinite && $0.threshold > 0 && !$0.series.isEmpty }) else {
            return Self(definitions: [])
        }
        return Self(definitions: definitions)
    }
}
