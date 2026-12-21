import Foundation

/// A single personal record entry for a specific workout activity type.
struct PersonalRecord: Codable, Sendable, Equatable {
    let type: PersonalRecordType
    let value: Double
    let date: Date
    let workoutID: String

    // Optional HealthKit context for richer PR display.
    let heartRateAvg: Double?
    let heartRateMax: Double?
    let heartRateMin: Double?
    let stepCount: Double?
    let weatherTemperature: Double?
    let weatherCondition: Int?
    let weatherHumidity: Double?
    let isIndoor: Bool?

    init(
        type: PersonalRecordType,
        value: Double,
        date: Date,
        workoutID: String,
        heartRateAvg: Double? = nil,
        heartRateMax: Double? = nil,
        heartRateMin: Double? = nil,
        stepCount: Double? = nil,
        weatherTemperature: Double? = nil,
        weatherCondition: Int? = nil,
        weatherHumidity: Double? = nil,
        isIndoor: Bool? = nil
    ) {
        self.type = type
        self.value = value
        self.date = date
        self.workoutID = workoutID
        self.heartRateAvg = heartRateAvg
        self.heartRateMax = heartRateMax
        self.heartRateMin = heartRateMin
        self.stepCount = stepCount
        self.weatherTemperature = weatherTemperature
        self.weatherCondition = weatherCondition
        self.weatherHumidity = weatherHumidity
        self.isIndoor = isIndoor
    }

    /// Only enrich the same winner. During a live query the stored nonnil reading has precedence;
    /// archive merges require competing nonnil values to be explicitly reconciled.
    func supplementingContext(from other: Self, preserveExistingOnConflict: Bool = false) -> Self? {
        guard type == other.type, value == other.value, date == other.date, workoutID == other.workoutID else { return nil }
        var conflict = false
        func union<T: Equatable>(_ current: T?, _ incoming: T?) -> T? {
            if let current, let incoming, current != incoming { conflict = true }
            return current ?? incoming
        }
        let result = Self(type: type, value: value, date: date, workoutID: workoutID,
                          heartRateAvg: union(heartRateAvg, other.heartRateAvg),
                          heartRateMax: union(heartRateMax, other.heartRateMax),
                          heartRateMin: union(heartRateMin, other.heartRateMin),
                          stepCount: union(stepCount, other.stepCount),
                          weatherTemperature: union(weatherTemperature, other.weatherTemperature),
                          weatherCondition: union(weatherCondition, other.weatherCondition),
                          weatherHumidity: union(weatherHumidity, other.weatherHumidity),
                          isIndoor: union(isIndoor, other.isIndoor))
        return conflict && !preserveExistingOnConflict ? nil : result
    }

}

/// Training Load data point for a single day.
struct TrainingLoad: Identifiable, Sendable {
    let id: Date
    let date: Date
    let load: Double
    let source: LoadSource

    enum LoadSource: String, Codable, Sendable {
        case effort      // Apple Workout Effort Score
        case rpe         // User-entered RPE
        case trimp       // HR-based TRIMP calculation
    }
}

// MARK: - Workout Rewards

/// Reward event type emitted when a workout triggers an achievement.
enum WorkoutRewardEventKind: String, Codable, Sendable, Hashable {
    case milestone
    case personalRecord
    case badgeUnlocked
    case levelUp

    /// Higher value means higher notification priority.
    var priority: Int {
        switch self {
        case .milestone: 1
        case .personalRecord: 2
        case .badgeUnlocked: 3
        case .levelUp: 4
        }
    }
}

/// Single achievement record stored for reward history and notification selection.
struct WorkoutRewardEvent: Identifiable, Codable, Sendable, Hashable {
    static let personalRecordPointsPerType = 60
    let id: String
    let workoutID: String
    let activityTypeRawValue: String
    let date: Date
    let kind: WorkoutRewardEventKind
    let title: String
    let detail: String
    let pointsAwarded: Int
    let levelAfterEvent: Int?

    /// A historical PR event encodes the exact workout and types credited by that event.
    var creditedRecordTypes: Set<PersonalRecordType> {
        let prefix = "pr-" + workoutID + "-"
        guard kind == .personalRecord, id.hasPrefix(prefix) else { return [] }
        let names = id.dropFirst(prefix.count).split(separator: "-", omittingEmptySubsequences: false)
        let types = Set(names.compactMap { PersonalRecordType(rawValue: String($0)) })
        guard !types.isEmpty, types.count == names.count,
              pointsAwarded == Self.personalRecordPointsPerType * types.count else { return [] }
        return types
    }
}

/// Aggregated reward status used by Activity PR and history screens.
struct WorkoutRewardSummary: Codable, Sendable, Hashable {
    let level: Int
    let totalPoints: Int
    let badgeCount: Int

    static let empty = WorkoutRewardSummary(level: 1, totalPoints: 0, badgeCount: 0)
}

/// Snapshot of a badge when it was unlocked, independent of later personal records.
struct WorkoutBadgeAward: Codable, Sendable, Hashable {
    enum Kind: Codable, Sendable, Hashable {
        case personalRecord(PersonalRecordType, value: Double?)
        case milestone(WorkoutMilestoneAchievement)
    }

    let activityType: WorkoutActivityType
    let kind: Kind

    var hasValidDisplayValue: Bool {
        switch kind {
        case .personalRecord(_, let value):
            guard let value else { return true }
            return value.isFinite && value > 0 && value < Double(Int.max)
        case .milestone(let milestone):
            return milestone.tier > 0
                && milestone.threshold.isFinite
                && milestone.threshold > 0
                && milestone.threshold < Double(Int.max)
                && milestone.achievedValue.isFinite
                && milestone.achievedValue >= milestone.threshold
        }
    }
}

/// Durable first-unlock evidence. A missing award means the original measured value is unknown.
struct WorkoutBadgeReceipt: Codable, Sendable, Hashable {
    let award: WorkoutBadgeAward?
    let earnedAt: Date
    let workoutID: String?
    /// True for a qualifying date replayed from historical records rather than an original award event.
    let reconstructed: Bool?

    init(award: WorkoutBadgeAward?, earnedAt: Date, workoutID: String?, reconstructed: Bool? = nil) {
        self.award = award
        self.earnedAt = earnedAt
        self.workoutID = workoutID
        self.reconstructed = reconstructed
    }

    /// Original award evidence takes precedence; additional history can refine reconstructed dates.
    func supplementing(_ other: Self) -> Self? {
        if reconstructed == true, other.reconstructed != true { return other }
        if reconstructed != true, other.reconstructed == true { return self }
        if reconstructed == true, other.reconstructed == true {
            if earnedAt != other.earnedAt { return earnedAt < other.earnedAt ? self : other }
            if workoutID != nil, other.workoutID != nil, workoutID != other.workoutID {
                return (workoutID ?? "") < (other.workoutID ?? "") ? self : other
            }
            if award != nil, other.award != nil, award != other.award { return self }
        }
        guard earnedAt == other.earnedAt,
              workoutID == nil || other.workoutID == nil || workoutID == other.workoutID,
              award == nil || other.award == nil || award == other.award else { return nil }
        return Self(award: award ?? other.award, earnedAt: earnedAt,
                    workoutID: workoutID ?? other.workoutID, reconstructed: reconstructed)
    }

    func isValid(for key: String) -> Bool {
        guard earnedAt.timeIntervalSinceReferenceDate.isFinite,
              workoutID.map({ !$0.isEmpty }) ?? true else { return false }
        guard let award else { return true }
        guard award.hasValidDisplayValue, workoutID != nil else { return false }
        switch award.kind {
        case .personalRecord(let type, _):
            return key == "pr-\(award.activityType.rawValue)-\(type.rawValue)"
        case .milestone(let milestone):
            guard let condition = WorkoutActivityType.milestoneThreshold(forKey: milestone.key) else { return false }
            return key == "milestone-\(award.activityType.rawValue)-\(milestone.key)"
                && condition.threshold == milestone.threshold
        }
    }
}

/// Collection identity is the persisted unlock key, including unrecognized legacy keys.
struct WorkoutBadgeStairMetrics: Sendable, Hashable {
    var duration: Double?
    var calories: Double?
    var steps: Double?
    var floors: StairMachineFloorCount?
    var averageLevel: Double?
    var maximumLevel: Int?
}

struct WorkoutBadgeStairWorkout: Sendable, Hashable {
    let date: Date
    let workoutID: String
    let metrics: WorkoutBadgeStairMetrics
}

/// Available measurements for one winning workout; absent measurements are never inferred.
struct WorkoutBadgeWorkoutContext: Sendable, Hashable {
    let duration: Double?
    let distance: Double?
    let calories: Double?
    let averagePace: Double?
    let averageHeartRate: Double?
    let elevationAscended: Double?
    let stepCount: Double?

    init(duration: Double? = nil, distance: Double? = nil, calories: Double? = nil,
         averagePace: Double? = nil, averageHeartRate: Double? = nil,
         elevationAscended: Double? = nil, stepCount: Double? = nil) {
        func positive(_ value: Double?) -> Double? {
            value.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        }
        self.duration = positive(duration)
        self.distance = positive(distance)
        self.calories = positive(calories)
        self.averagePace = positive(averagePace)
        self.averageHeartRate = positive(averageHeartRate)
        self.elevationAscended = elevationAscended.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        self.stepCount = positive(stepCount)
    }

    init(workout: WorkoutSummary) {
        self.init(duration: workout.duration, distance: workout.distance, calories: workout.calories,
                  averagePace: workout.averagePace, averageHeartRate: workout.heartRateAvg,
                  elevationAscended: workout.elevationAscended, stepCount: workout.stepCount)
    }

    init(record: PersonalRecord) {
        self.init(duration: record.type == .longestDuration ? record.value : nil,
                  distance: record.type == .longestDistance ? record.value : nil,
                  calories: record.type == .highestCalories ? record.value : nil,
                  averagePace: record.type == .fastestPace ? record.value : nil,
                  averageHeartRate: record.heartRateAvg,
                  elevationAscended: record.type == .highestElevation ? record.value : nil,
                  stepCount: record.stepCount)
    }

    /// Callers must establish identical workout identity before supplementing missing readings.
    func supplementing(_ other: Self?) -> Self {
        Self(duration: duration ?? other?.duration, distance: distance ?? other?.distance,
             calories: calories ?? other?.calories, averagePace: averagePace ?? other?.averagePace,
             averageHeartRate: averageHeartRate ?? other?.averageHeartRate,
             elevationAscended: elevationAscended ?? other?.elevationAscended,
             stepCount: stepCount ?? other?.stepCount)
    }
}

/// Current best available evidence, kept separate from the immutable first-unlock receipt.
struct WorkoutBadgeCurrentRecord: Sendable, Hashable {
    let value: Double
    let date: Date
    let workoutID: String
    var stairs: WorkoutBadgeStairMetrics? = nil
    var workoutContext: WorkoutBadgeWorkoutContext? = nil

    func preferred(to other: Self?, lowerIsBetter: Bool = false) -> Self {
        guard let other else { return self }
        if value != other.value {
            return (lowerIsBetter ? value < other.value : value > other.value) ? self : other
        }
        var selected: Self
        if workoutID == other.workoutID, stairs == nil {
            selected = other
        } else if workoutID == other.workoutID, other.stairs == nil {
            selected = self
        } else {
            selected = date < other.date ? self : other
        }
        if workoutID == other.workoutID, date == other.date {
            let supplement = selected == self ? other : self
            selected.workoutContext = selected.workoutContext?.supplementing(supplement.workoutContext)
                ?? supplement.workoutContext
        }
        return selected
    }
}

struct WorkoutCollectionBadge: Identifiable, Sendable, Hashable {
    let id: String
    let award: WorkoutBadgeAward?
    let definition: WorkoutBadgeDefinition?
    let earnedAt: Date?
    let isUnlocked: Bool
    let workoutID: String?
    var isReconstructed = false
    var currentRecord: WorkoutBadgeCurrentRecord? = nil
    var goalProgress: WorkoutBadgeGoalProgress? = nil
    var latestStairWorkout: WorkoutBadgeStairWorkout? = nil
}

/// Result of evaluating a workout against reward rules.
struct WorkoutRewardOutcome: Sendable {
    let events: [WorkoutRewardEvent]
    let representativeEvent: WorkoutRewardEvent?
    let unlockedBadges: [WorkoutBadgeAward]
    let summary: WorkoutRewardSummary
    var celebration: CelebrationSnapshot? = nil
}

// MARK: - Badge Evaluation Stats

/// Aggregated statistics used to evaluate badge unlock conditions.
struct BadgeEvaluationStats: Sendable, Equatable {
    let totalPRCount: Int
    let distinctPRKindCount: Int
    let totalVolumeKg: Double
    let bestStreakDays: Int
    let totalWorkoutCount: Int
    let daysSinceFirstWorkout: Int
    let bestImprovementPercent: Double
    /// Fastest pace in seconds per km (0 = no data).
    let bestPacePerKm: Double

    static let empty = BadgeEvaluationStats(
        totalPRCount: 0, distinctPRKindCount: 0, totalVolumeKg: 0,
        bestStreakDays: 0, totalWorkoutCount: 0, daysSinceFirstWorkout: 0,
        bestImprovementPercent: 0, bestPacePerKm: 0
    )

    /// Two sources may cover overlapping workout dates. Take the best observed cumulative measure,
    /// never add totals from the two sources.
    func mergingKnownEvidence(_ other: Self) -> Self {
        let paces = [bestPacePerKm, other.bestPacePerKm].filter { $0.isFinite && $0 > 0 }
        return Self(totalPRCount: max(totalPRCount, other.totalPRCount),
            distinctPRKindCount: max(distinctPRKindCount, other.distinctPRKindCount),
            totalVolumeKg: max(totalVolumeKg, other.totalVolumeKg),
            bestStreakDays: max(bestStreakDays, other.bestStreakDays),
            totalWorkoutCount: max(totalWorkoutCount, other.totalWorkoutCount),
            daysSinceFirstWorkout: max(daysSinceFirstWorkout, other.daysSinceFirstWorkout),
            bestImprovementPercent: max(bestImprovementPercent, other.bestImprovementPercent),
            bestPacePerKm: paces.min() ?? 0)
    }
}

struct WorkoutBadgeGoalProgress: Sendable, Hashable {
    enum Unit: Sendable, Hashable {
        case records, categories, kilograms, days, workoutDays, percent, pace
    }

    let value: Double
    let target: Double
    let unit: Unit

    var isQualifying: Bool {
        unit == .pace ? value > 0 && value <= target : value >= target
    }
}

// MARK: - Level Tier System

/// Named tier within the reward level progression.
struct RewardLevelTier: Sendable, Hashable {
    let level: Int
    let name: String
    let minPoints: Int

    private static let tiers: [(name: String, minLevel: Int, minPoints: Int)] = [
        ("Beginner", 1, 0),
        ("Dedicated", 5, 800),
        ("Ironclad", 10, 1_800),
        ("Titan", 15, 2_800),
        ("Legend", 20, 3_800),
        ("Immortal", 25, 4_800)
    ]

    static func tier(for level: Int) -> RewardLevelTier {
        let matched = tiers.last { level >= $0.minLevel } ?? tiers[0]
        return RewardLevelTier(level: level, name: matched.name, minPoints: matched.minPoints)
    }

    static func nextTier(for level: Int) -> RewardLevelTier? {
        guard let next = tiers.first(where: { $0.minLevel > level }) else { return nil }
        return RewardLevelTier(level: next.minLevel, name: next.name, minPoints: next.minPoints)
    }

    /// Returns progress toward next level: (currentPoints, pointsForNextLevel, fraction 0..1).
    static func levelProgress(totalPoints: Int, currentLevel: Int) -> (current: Int, needed: Int, fraction: Double) {
        let pointsPerLevel = 200
        let currentLevelStart = max(0, (currentLevel - 1) * pointsPerLevel)
        let nextLevelStart = currentLevel * pointsPerLevel
        let progressInLevel = totalPoints - currentLevelStart
        let needed = nextLevelStart - currentLevelStart
        let fraction = needed > 0 ? min(1.0, Double(progressInLevel) / Double(needed)) : 1.0
        return (current: progressInLevel, needed: needed, fraction: fraction)
    }

    static let allTierMilestones: [(level: Int, name: String)] = tiers.map { ($0.minLevel, $0.name) }
}

// MARK: - Badge Definitions

/// Category for grouping workout badges.
enum WorkoutBadgeCategory: String, Sendable, Hashable, CaseIterable {
    case prRecord
    case volume
    case streak
    case milestone
    case improvement
}

/// Definition of a workout badge with unlock status.
struct WorkoutBadgeDefinition: Identifiable, Sendable, Hashable {
    let id: String
    let category: WorkoutBadgeCategory
    let name: String
    let description: String
    let iconName: String
    let isUnlocked: Bool
    let unlockedDate: Date?

    static func allDefinitions(unlockedKeys: Set<String>, eventDates: [String: Date] = [:]) -> [WorkoutBadgeDefinition] {
        let defs: [(id: String, cat: WorkoutBadgeCategory, name: String, desc: String, icon: String)] = [
            // PR badges
            ("badge-first-pr", .prRecord, String(localized: "First PR"), String(localized: "Achieve your first personal record"), "trophy.fill"),
            ("badge-10-prs", .prRecord, String(localized: "PR Collector"), String(localized: "Achieve 10 personal records"), "trophy.circle.fill"),
            ("badge-50-prs", .prRecord, String(localized: "PR Master"), String(localized: "Achieve 50 personal records"), "medal.star.fill"),
            ("badge-all-kinds", .prRecord, String(localized: "All-Rounder"), String(localized: "Set a PR in every category"), "star.circle.fill"),
            // Volume badges
            ("badge-1k-volume", .volume, String(localized: "1K Club"), String(localized: "Lift 1,000 kg total volume"), "scalemass.fill"),
            ("badge-10k-volume", .volume, String(localized: "10K Club"), String(localized: "Lift 10,000 kg total volume"), "dumbbell.fill"),
            ("badge-100k-volume", .volume, String(localized: "Iron Century"), String(localized: "Lift 100,000 kg total volume"), "figure.strengthtraining.traditional"),
            // Streak badges
            ("badge-7-streak", .streak, String(localized: "Week Warrior"), String(localized: "7-day workout streak"), "flame.fill"),
            ("badge-30-streak", .streak, String(localized: "Monthly Master"), String(localized: "30-day workout streak"), "flame.circle.fill"),
            ("badge-100-streak", .streak, String(localized: "Century Streak"), String(localized: "100-day workout streak"), "bolt.heart.fill"),
            // Milestone badges
            ("badge-first-workout", .milestone, String(localized: "First Step"), String(localized: "Complete your first workout"), "figure.walk"),
            ("badge-100-workouts", .milestone, String(localized: "Centurion"), String(localized: "Complete 100 workouts"), "figure.run"),
            ("badge-365-days", .milestone, String(localized: "Year Strong"), String(localized: "1 year of training"), "calendar.badge.checkmark"),
            // Improvement badges
            ("badge-10pct-improve", .improvement, String(localized: "Progress"), String(localized: "\(10.formatted(.percent)) improvement on any lift"), "arrow.up.right"),
            ("badge-double-lift", .improvement, String(localized: "Double Up"), String(localized: "Double your weight on any lift"), "arrow.up.circle.fill"),
            ("badge-sub5-pace", .improvement, String(localized: "Speed Demon"), String(localized: "Sub 5-min/km pace"), "hare.fill"),
        ]

        return defs.map { def in
            WorkoutBadgeDefinition(
                id: def.id,
                category: def.cat,
                name: def.name,
                description: def.desc,
                iconName: def.icon,
                isUnlocked: unlockedKeys.contains(def.id),
                unlockedDate: eventDates[def.id]
            )
        }
    }

    /// Evaluates which badge IDs should be unlocked based on cumulative stats.
    /// Returns only newly unlockable IDs (not already in `currentUnlocked`).
    private static func goalProgress(_ stats: BadgeEvaluationStats) -> [(id: String, progress: WorkoutBadgeGoalProgress)] {
        let prs = Double(stats.totalPRCount)
        let streak = Double(stats.bestStreakDays)
        let workouts = Double(stats.totalWorkoutCount)
        return [
            ("badge-first-pr", .init(value: prs, target: 1, unit: .records)),
            ("badge-10-prs", .init(value: prs, target: 10, unit: .records)),
            ("badge-50-prs", .init(value: prs, target: 50, unit: .records)),
            ("badge-all-kinds", .init(value: Double(stats.distinctPRKindCount), target: 5, unit: .categories)),
            ("badge-1k-volume", .init(value: stats.totalVolumeKg, target: 1_000, unit: .kilograms)),
            ("badge-10k-volume", .init(value: stats.totalVolumeKg, target: 10_000, unit: .kilograms)),
            ("badge-100k-volume", .init(value: stats.totalVolumeKg, target: 100_000, unit: .kilograms)),
            ("badge-7-streak", .init(value: streak, target: 7, unit: .days)),
            ("badge-30-streak", .init(value: streak, target: 30, unit: .days)),
            ("badge-100-streak", .init(value: streak, target: 100, unit: .days)),
            ("badge-first-workout", .init(value: workouts, target: 1, unit: .workoutDays)),
            ("badge-100-workouts", .init(value: workouts, target: 100, unit: .workoutDays)),
            ("badge-365-days", .init(value: Double(stats.daysSinceFirstWorkout), target: 365, unit: .days)),
            ("badge-10pct-improve", .init(value: stats.bestImprovementPercent, target: 10, unit: .percent)),
            ("badge-double-lift", .init(value: stats.bestImprovementPercent, target: 100, unit: .percent)),
            ("badge-sub5-pace", .init(value: stats.bestPacePerKm, target: 300, unit: .pace)),
        ]
    }

    static func progressByID(stats: BadgeEvaluationStats) -> [String: WorkoutBadgeGoalProgress] {
        Dictionary(uniqueKeysWithValues: goalProgress(stats).map { ($0.id, $0.progress) })
    }

    static func evaluateUnlocks(
        stats: BadgeEvaluationStats,
        currentUnlocked: Set<String>
    ) -> [String] {
        goalProgress(stats).compactMap { rule in
            guard !currentUnlocked.contains(rule.id), rule.progress.isQualifying else { return nil }
            return rule.id
        }
    }
}

// MARK: - Fun Comparisons

/// Dynamic comparison of workout metrics to real-world objects.
struct FunComparison: Identifiable, Sendable, Hashable {
    let id: String
    let metric: String
    let value: Double
    let comparison: String
    let iconName: String

    private static let volumeComparisons: [(threshold: Double, text: String, icon: String)] = [
        (400, "a grand piano", "pianokeys"),
        (1_500, "a small car", "car.fill"),
        (6_000, "an elephant", "pawprint.fill"),
        (50_000, "a city bus", "bus.fill"),
        (100_000, "a blue whale", "water.waves"),
    ]

    private static let distanceComparisons: [(threshold: Double, text: String, icon: String)] = [
        (5_000, "across Central Park", "leaf.fill"),
        (42_195, "a full marathon", "figure.run"),
        (100_000, "Seoul to Suwon", "map.fill"),
        (325_000, "Seoul to Busan", "airplane"),
    ]

    private static let calorieComparisons: [(threshold: Double, text: String, icon: String)] = [
        (500, "a slice of pizza", "fork.knife"),
        (2_000, "a full day's meals", "takeoutbag.and.cup.and.straw.fill"),
        (10_000, "5 days of meals", "cart.fill"),
    ]

    static func generate(totalVolume: Double, totalDistance: Double, totalCalories: Double) -> [FunComparison] {
        var results: [FunComparison] = []

        if totalVolume > 0, let match = volumeComparisons.last(where: { totalVolume >= $0.threshold }) {
            let multiplier = Int(totalVolume / match.threshold)
            let text = multiplier > 1
                ? String(localized: "\(multiplier)x \(match.text)")
                : String(localized: "≈ \(match.text)")
            results.append(FunComparison(
                id: "volume-compare",
                metric: String(localized: "Total Volume"),
                value: totalVolume,
                comparison: text,
                iconName: match.icon
            ))
        }

        if totalDistance > 0, let match = distanceComparisons.last(where: { totalDistance >= $0.threshold }) {
            let multiplier = Int(totalDistance / match.threshold)
            let text = multiplier > 1
                ? String(localized: "\(multiplier)x \(match.text)")
                : String(localized: "≈ \(match.text)")
            results.append(FunComparison(
                id: "distance-compare",
                metric: String(localized: "Total Distance"),
                value: totalDistance,
                comparison: text,
                iconName: match.icon
            ))
        }

        if totalCalories > 0, let match = calorieComparisons.last(where: { totalCalories >= $0.threshold }) {
            let multiplier = Int(totalCalories / match.threshold)
            let text = multiplier > 1
                ? String(localized: "\(multiplier)x \(match.text)")
                : String(localized: "≈ \(match.text)")
            results.append(FunComparison(
                id: "calories-compare",
                metric: String(localized: "Total Calories"),
                value: totalCalories,
                comparison: text,
                iconName: match.icon
            ))
        }

        return results
    }
}
