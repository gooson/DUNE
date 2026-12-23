import Foundation

/// Stable artwork identity and the engraved metric or goal threshold from the approved medal library.
struct WorkoutMedalArtwork: Equatable, Sendable {
    let image: String
    let plaque: String

    static let fallback = Self(image: "WorkoutBadges/WorkoutBadgeGoalAllRounder", plaque: "DUNE")

    static func goal(_ id: String) -> Self? {
        switch id {
        case "badge-first-pr": .init(image: "WorkoutBadges/WorkoutBadgeGoalFirstPR", plaque: "I")
        case "badge-10-prs": .init(image: "WorkoutBadges/WorkoutBadgeGoalPRCollector", plaque: "X")
        case "badge-50-prs": .init(image: "WorkoutBadges/WorkoutBadgeGoalPRMaster", plaque: "L")
        case "badge-all-kinds": .init(image: "WorkoutBadges/WorkoutBadgeGoalAllRounder", plaque: "ALL")
        case "badge-1k-volume": .init(image: "WorkoutBadges/WorkoutBadgeGoalVolume1K", plaque: "1K")
        case "badge-10k-volume": .init(image: "WorkoutBadges/WorkoutBadgeGoalVolume10K", plaque: "10K")
        case "badge-100k-volume": .init(image: "WorkoutBadges/WorkoutBadgeGoalVolume100K", plaque: "100K")
        case "badge-7-streak": .init(image: "WorkoutBadges/WorkoutBadgeGoalStreak7", plaque: "7 D")
        case "badge-30-streak": .init(image: "WorkoutBadges/WorkoutBadgeGoalStreak30", plaque: "30 D")
        case "badge-100-streak": .init(image: "WorkoutBadges/WorkoutBadgeGoalStreak100", plaque: "100 D")
        case "badge-first-workout": .init(image: "WorkoutBadges/WorkoutBadgeGoalFirstWorkout", plaque: "I")
        case "badge-100-workouts": .init(image: "WorkoutBadges/WorkoutBadgeGoalWorkouts100", plaque: "C")
        case "badge-365-days": .init(image: "WorkoutBadges/WorkoutBadgeGoalDays365", plaque: "365 D")
        case "badge-10pct-improve": .init(image: "WorkoutBadges/WorkoutBadgeGoalProgress", plaque: "+10%")
        case "badge-double-lift": .init(image: "WorkoutBadges/WorkoutBadgeGoalDoubleUp", plaque: "×2")
        case "badge-sub5-pace": .init(image: "WorkoutBadges/WorkoutBadgeGoalSpeedDemon", plaque: "5 MIN")
        default: nil
        }
    }

    static func sport(_ activity: WorkoutActivityType) -> String {
        let family: String = switch activity {
        case .stairClimbing: "Stairs"
        case .stairStepper, .stepTraining: "OutdoorStairs"
        case .walking, .wheelchairWalkPace, .bowling, .golf, .fishing, .archery: "Walking"
        case .running, .wheelchairRunPace, .elliptical, .jumpRope, .highIntensityIntervalTraining,
             .mixedCardio, .crossTraining, .socialDance, .cardioDance, .basketball, .soccer,
             .tennis, .badminton, .tableTennis, .volleyball, .baseball, .softball, .americanFootball,
             .rugby, .hockey, .lacrosse, .cricket, .handball, .racquetball, .squash, .pickleball,
             .discSports, .australianFootball, .trackAndField, .skating, .fitnessGaming, .play: "Running"
        case .hiking, .climbing, .mountaineering, .equestrianSports, .hunting, .downhillSkiing,
             .snowboarding, .crossCountrySkiing, .snowSports, .curling: "Hiking"
        case .cycling, .handCycling, .swimBikeRun: "Cycling"
        case .swimming, .rowing, .paddleSports, .surfingSports, .waterFitness, .waterPolo,
             .waterSports, .sailing, .underwaterDiving: "Swimming"
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .boxing,
             .martialArts, .wrestling, .kickboxing, .fencing, .gymnastics, .other: "Strength"
        case .yoga, .pilates, .flexibility, .taiChi, .mindAndBody, .barre, .cooldown,
             .preparationAndRecovery, .transition: "Yoga"
        }
        return "WorkoutBadges/WorkoutBadgeSport" + family
    }

    static func award(_ award: WorkoutBadgeAward) -> Self {
        let plaque: String = switch award.kind {
        case .personalRecord(let type, _): recordPlaque(type)
        case .milestone(let milestone): milestonePlaque(milestone.metric, threshold: milestone.threshold)
        }
        return .init(image: sport(award.activityType), plaque: plaque)
    }

    static func collection(_ badge: WorkoutCollectionBadge) -> Self {
        if let goal = goal(badge.id) { return goal }
        if let award = badge.award { return .award(award) }
        // Locked and legacy milestones may only have their original persisted key.
        for activity in WorkoutActivityType.allCases {
            let milestonePrefix = "milestone-\(activity.rawValue)-"
            if badge.id.hasPrefix(milestonePrefix),
               let condition = WorkoutActivityType.milestoneThreshold(forKey: String(badge.id.dropFirst(milestonePrefix.count))) {
                return .init(image: sport(activity), plaque: milestonePlaque(condition.metric, threshold: condition.threshold))
            }
            let recordPrefix = "pr-\(activity.rawValue)-"
            if badge.id.hasPrefix(recordPrefix),
               let type = PersonalRecordType(rawValue: String(badge.id.dropFirst(recordPrefix.count))) {
                return .init(image: sport(activity), plaque: recordPlaque(type))
            }
        }
        return .fallback
    }

    private static func recordPlaque(_ type: PersonalRecordType) -> String {
        switch type {
        case .fastestPace: "PACE"
        case .longestDistance: "DIST"
        case .highestCalories: "KCAL"
        case .longestDuration: "TIME"
        case .highestElevation: "ELEV"
        }
    }

    private static func milestonePlaque(_ metric: WorkoutMilestoneMetric, threshold: Double) -> String {
        guard threshold.isFinite, threshold > 0, threshold < Double(Int.max) else { return "GOAL" }
        switch metric {
        case .distanceMeters: return "\((threshold / 1_000).formatted(.number.precision(.fractionLength(0...1)))) KM"
        case .durationSeconds: return "\(Int(threshold / 60)) MIN"
        case .stepCount: return "\((threshold / 1_000).formatted(.number.precision(.fractionLength(0...1))))K"
        }
    }
}

