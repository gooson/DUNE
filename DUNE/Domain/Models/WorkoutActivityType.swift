import Foundation

// MARK: - WorkoutActivityType

/// Domain-level workout activity type matching HKWorkoutActivityType cases.
/// HealthKit import is forbidden in Domain — the Data layer maps between this and HKWorkoutActivityType.
enum WorkoutActivityType: String, Codable, Sendable, CaseIterable {
    // Cardio
    case running
    case walking
    case cycling
    case swimming
    case hiking
    case elliptical
    case rowing
    case stairClimbing
    // Legacy persisted name for HKWorkoutActivityType.stairs (actual stairs, not a machine).
    // Keep the raw value and HealthKit mapping stable; presentation labels clarify the distinction.
    case stairStepper
    case jumpRope
    case stepTraining
    case handCycling

    // Strength
    case traditionalStrengthTraining
    case functionalStrengthTraining
    case coreTraining

    // HIIT / Cross
    case highIntensityIntervalTraining
    case mixedCardio
    case crossTraining

    // Mind & Body
    case yoga
    case pilates
    case flexibility
    case taiChi
    case mindAndBody
    case barre
    case cooldown
    case preparationAndRecovery

    // Dance
    case socialDance
    case cardioDance

    // Combat
    case boxing
    case martialArts
    case wrestling
    case kickboxing
    case fencing

    // Team Sports
    case basketball
    case soccer
    case tennis
    case badminton
    case tableTennis
    case volleyball
    case baseball
    case softball
    case americanFootball
    case rugby
    case hockey
    case lacrosse
    case cricket
    case handball
    case racquetball
    case squash
    case pickleball
    case bowling
    case golf
    case discSports
    case australianFootball
    case gymnastics

    // Water
    case paddleSports
    case surfingSports
    case waterFitness
    case waterPolo
    case waterSports
    case sailing

    // Winter
    case downhillSkiing
    case snowboarding
    case crossCountrySkiing
    case snowSports
    case skating

    // Outdoor
    case climbing
    case mountaineering
    case equestrianSports
    case fishing
    case hunting
    case archery
    case trackAndField
    case curling

    // Multi-sport
    case swimBikeRun
    case transition

    // Other
    case fitnessGaming
    case play
    case underwaterDiving
    case wheelchairRunPace
    case wheelchairWalkPace
    case other

    // MARK: - Muscle Mapping

    /// Primary muscle groups engaged by this activity type.
    /// Used to include HealthKit workouts in muscle recovery tracking.
    var primaryMuscles: [MuscleGroup] {
        switch self {
        case .running, .walking, .hiking, .stairClimbing, .stairStepper, .stepTraining:
            return [.quadriceps, .hamstrings, .glutes, .calves]
        case .cycling, .handCycling:
            return [.quadriceps, .hamstrings, .glutes]
        case .swimming:
            return [.lats, .shoulders, .core]
        case .elliptical:
            return [.quadriceps, .hamstrings, .glutes]
        case .rowing:
            return [.back, .lats, .biceps]
        case .jumpRope:
            return [.calves, .quadriceps, .shoulders]
        case .traditionalStrengthTraining, .functionalStrengthTraining:
            return [] // Too broad — actual muscles come from ExerciseRecord
        case .coreTraining:
            return [.core]
        case .highIntensityIntervalTraining, .crossTraining, .mixedCardio:
            return [.quadriceps, .core]
        case .yoga, .pilates, .barre:
            return [.core, .glutes]
        case .boxing, .kickboxing:
            return [.shoulders, .core, .biceps]
        case .martialArts, .wrestling:
            return [.core, .shoulders]
        case .climbing, .mountaineering:
            return [.forearms, .lats, .biceps]
        case .basketball, .soccer, .volleyball, .rugby, .americanFootball:
            return [.quadriceps, .hamstrings, .calves]
        case .tennis, .badminton, .tableTennis, .racquetball, .squash, .pickleball:
            return [.shoulders, .forearms, .quadriceps]
        case .downhillSkiing, .crossCountrySkiing, .snowboarding, .snowSports, .skating:
            return [.quadriceps, .glutes, .core]
        case .surfingSports, .paddleSports:
            return [.shoulders, .lats, .core]
        default:
            return []
        }
    }

    /// Secondary muscle groups engaged by this activity type.
    var secondaryMuscles: [MuscleGroup] {
        switch self {
        case .running, .walking, .hiking:
            return [.core]
        case .cycling:
            return [.calves, .core]
        case .swimming:
            return [.triceps, .chest]
        case .rowing:
            return [.core, .hamstrings, .shoulders]
        case .boxing, .kickboxing:
            return [.triceps, .forearms]
        case .climbing, .mountaineering:
            return [.shoulders, .core]
        default:
            return []
        }
    }

    // MARK: - Computed Properties

    /// Whether this activity primarily measures distance.
    var isDistanceBased: Bool {
        switch self {
        case .running, .walking, .cycling, .swimming, .hiking,
             .elliptical, .rowing, .handCycling, .crossCountrySkiing,
             .downhillSkiing, .paddleSports, .swimBikeRun:
            return true
        default:
            return false
        }
    }

    /// Whether this activity primarily measures floors/flights climbed (stair machines).
    var isStairBased: Bool {
        switch self {
        case .stairClimbing, .stairStepper:
            return true
        default:
            return false
        }
    }

    /// Whether step count is a meaningful metric for this activity.
    var isStepCountRelevant: Bool {
        switch self {
        case .walking, .running, .hiking, .stepTraining:
            return true
        default:
            return false
        }
    }

    /// High-level category for grouping and coloring.
    var category: ActivityCategory {
        switch self {
        case .running, .walking, .cycling, .hiking, .elliptical, .rowing,
             .stairClimbing, .stairStepper, .jumpRope, .stepTraining, .handCycling,
             .mixedCardio, .crossTraining, .highIntensityIntervalTraining:
            return .cardio
        case .traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining:
            return .strength
        case .yoga, .pilates, .flexibility, .taiChi, .mindAndBody, .barre,
             .cooldown, .preparationAndRecovery:
            return .mindBody
        case .socialDance, .cardioDance:
            return .dance
        case .boxing, .martialArts, .wrestling, .kickboxing, .fencing:
            return .combat
        case .basketball, .soccer, .tennis, .badminton, .tableTennis,
             .volleyball, .baseball, .softball, .americanFootball,
             .rugby, .hockey, .lacrosse, .cricket, .handball,
             .racquetball, .squash, .pickleball, .bowling, .golf,
             .discSports, .australianFootball, .gymnastics, .trackAndField, .curling:
            return .sports
        case .swimming, .paddleSports, .surfingSports, .waterFitness,
             .waterPolo, .waterSports, .sailing, .underwaterDiving:
            return .water
        case .downhillSkiing, .snowboarding, .crossCountrySkiing,
             .snowSports, .skating:
            return .winter
        case .climbing, .mountaineering, .equestrianSports, .fishing,
             .hunting, .archery:
            return .outdoor
        case .swimBikeRun, .transition:
            return .multiSport
        case .fitnessGaming, .play, .wheelchairRunPace, .wheelchairWalkPace, .other:
            return .other
        }
    }

    /// The English type name used for backward compatibility with existing `WorkoutSummary.type`.
    var typeName: String {
        switch self {
        case .running: "Running"
        case .walking: "Walking"
        case .cycling: "Cycling"
        case .swimming: "Swimming"
        case .hiking: "Hiking"
        case .yoga: "Yoga"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .highIntensityIntervalTraining: "HIIT"
        case .elliptical: "Elliptical"
        case .rowing: "Rowing"
        case .coreTraining: "Core"
        case .flexibility: "Flexibility"
        case .socialDance, .cardioDance: "Dance"
        case .pilates: "Pilates"
        case .boxing: "Boxing"
        case .martialArts: "Martial Arts"
        case .climbing: "Climbing"
        case .basketball: "Basketball"
        case .soccer: "Soccer"
        case .tennis: "Tennis"
        case .golf: "Golf"
        case .jumpRope: "Jump Rope"
        case .stairClimbing: "Stair Climbing"
        case .stairStepper: "Stair Stepper"
        case .crossTraining: "Cross Training"
        case .mixedCardio: "Mixed Cardio"
        case .kickboxing: "Kickboxing"
        case .snowboarding: "Snowboarding"
        case .downhillSkiing: "Skiing"
        case .crossCountrySkiing: "Cross-Country Skiing"
        case .surfingSports: "Surfing"
        case .paddleSports: "Paddle Sports"
        case .mountaineering: "Mountaineering"
        case .badminton: "Badminton"
        case .tableTennis: "Table Tennis"
        case .volleyball: "Volleyball"
        case .baseball: "Baseball"
        case .softball: "Softball"
        case .americanFootball: "American Football"
        case .rugby: "Rugby"
        case .hockey: "Hockey"
        case .lacrosse: "Lacrosse"
        case .cricket: "Cricket"
        case .handball: "Handball"
        case .racquetball: "Racquetball"
        case .squash: "Squash"
        case .pickleball: "Pickleball"
        case .bowling: "Bowling"
        case .discSports: "Disc Sports"
        case .australianFootball: "Australian Football"
        case .gymnastics: "Gymnastics"
        case .waterFitness: "Water Fitness"
        case .waterPolo: "Water Polo"
        case .waterSports: "Water Sports"
        case .sailing: "Sailing"
        case .snowSports: "Snow Sports"
        case .skating: "Skating"
        case .equestrianSports: "Equestrian"
        case .fishing: "Fishing"
        case .hunting: "Hunting"
        case .archery: "Archery"
        case .trackAndField: "Track & Field"
        case .curling: "Curling"
        case .fencing: "Fencing"
        case .wrestling: "Wrestling"
        case .taiChi: "Tai Chi"
        case .mindAndBody: "Mind & Body"
        case .barre: "Barre"
        case .cooldown: "Cooldown"
        case .preparationAndRecovery: "Recovery"
        case .swimBikeRun: "Triathlon"
        case .transition: "Transition"
        case .fitnessGaming: "Fitness Gaming"
        case .play: "Play"
        case .underwaterDiving: "Diving"
        case .handCycling: "Hand Cycling"
        case .wheelchairRunPace: "Wheelchair Run"
        case .wheelchairWalkPace: "Wheelchair Walk"
        case .stepTraining: "Step Training"
        case .other: "Workout"
        }
    }

    // MARK: - Cardio Resolution

    /// Resolves a cardio `WorkoutActivityType` from an exercise definition ID and name.
    /// Uses a 4-step fallback: direct rawValue -> stem extraction -> name inference -> mixedCardio fallback.
    /// Returns nil when the input type is not a cardio candidate.
    static func resolveCardioActivity(
        from id: String,
        name: String,
        inputTypeRaw: String? = nil
    ) -> WorkoutActivityType? {
        if let inputTypeRaw,
           !inputTypeRaw.isEmpty,
           !cardioInputTypes.contains(inputTypeRaw) {
            return nil
        }

        if let type = WorkoutActivityType(rawValue: id), type.category == .cardio {
            return type
        }

        let stem = id.components(separatedBy: "-").first ?? ""
        if !stem.isEmpty, let type = WorkoutActivityType(rawValue: stem), type.category == .cardio {
            return type
        }

        let normalizedID = id
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
        if let type = infer(from: normalizedID), type.category == .cardio {
            return type
        }

        if let type = infer(from: name), type.category == .cardio {
            return type
        }

        return .mixedCardio
    }

    // MARK: - Distance-Based Resolution

    /// Resolves a distance-based `WorkoutActivityType` from an exercise definition ID and name.
    /// Uses a 3-step fallback: direct rawValue -> stem extraction -> name inference.
    /// Returns nil if the resolved type is not distance-based.
    ///
    /// - Parameter inputTypeRaw:
    ///   Optional exercise input type raw value (e.g., `durationDistance`, `setsRepsWeight`).
    ///   When present, non-cardio input types are rejected early to avoid false positives
    ///   from stem matching (e.g., `walking-lunge` -> `walking`).
    static func resolveDistanceBased(
        from id: String,
        name: String,
        inputTypeRaw: String? = nil
    ) -> WorkoutActivityType? {
        guard let type = resolveCardioActivity(from: id, name: name, inputTypeRaw: inputTypeRaw),
              type.isDistanceBased else {
            return nil
        }
        return type
    }

    /// Input types that should be treated as cardio workout candidates.
    /// Current exercise library uses `durationDistance` for cardio sessions.
    private static let cardioInputTypes: Set<String> = ["duration", "durationDistance"]

    // MARK: - Name-Based Inference

    /// Infers a `WorkoutActivityType` from an exercise name string.
    /// Returns `nil` if no keyword matches, allowing the caller to apply a category-based fallback.
    ///
    /// Keywords are searched in priority order. Multi-word keywords (e.g. "jump rope")
    /// are checked before shorter ones to avoid false-positives.
    static func infer(from exerciseName: String) -> WorkoutActivityType? {
        let name = exerciseName.lowercased()

        // Keyword table — checked in order. First match wins.
        // Use longer/more specific keywords to avoid false-positives on short substrings.
        let table: [(keyword: String, type: WorkoutActivityType)] = [
            ("jump rope", .jumpRope), ("jumprope", .jumpRope),
            ("kickbox", .kickboxing),
            // Stair keywords before generic "climb" to avoid false-positive on "Stair Climber"
            ("stair stepper", .stairStepper), ("stair", .stairClimbing),
            ("step climber", .stairClimbing), ("stepclimber", .stairClimbing),
            ("stepper", .stairStepper), ("스텝밀", .stairClimbing),
            ("스텝 클라이머", .stairClimbing), ("스텝클라이머", .stairClimbing),
            ("천국의 계단", .stairClimbing), ("천국의계단", .stairClimbing),
            ("running", .running),
            ("walking", .walking),
            ("cycling", .cycling), ("bike", .cycling), ("cycle", .cycling),
            ("swimming", .swimming), ("swim", .swimming),
            ("hiking", .hiking), ("hike", .hiking),
            ("yoga", .yoga),
            ("pilates", .pilates),
            ("rowing", .rowing),
            ("elliptical", .elliptical),
            ("dance", .socialDance), ("dancing", .socialDance),
            ("core", .coreTraining),
            ("boxing", .boxing),
            ("climb", .climbing),
        ]

        return table.first { name.contains($0.keyword) }?.type
    }
}

// MARK: - ActivityCategory

/// High-level grouping for workout activity types.
/// CaseIterable: used by Presentation for chart color palette derivation.
enum ActivityCategory: String, CaseIterable, Codable, Sendable {
    case cardio
    case strength
    case mindBody
    case dance
    case combat
    case sports
    case water
    case winter
    case outdoor
    case multiSport
    case other
}

// MARK: - MilestoneDistance

/// Standard distance milestones for running/cycling achievements.
enum MilestoneDistance: String, Codable, Sendable, CaseIterable {
    case fiveK
    case tenK
    case halfMarathon
    case marathon

    /// Distance in meters.
    var meters: Double {
        switch self {
        case .fiveK: 5_000
        case .tenK: 10_000
        case .halfMarathon: 21_097
        case .marathon: 42_195
        }
    }

    /// Display label.
    var label: String {
        switch self {
        case .fiveK: String(localized: "5K")
        case .tenK: String(localized: "10K")
        case .halfMarathon: String(localized: "Half")
        case .marathon: String(localized: "Marathon")
        }
    }

    /// Detects the highest milestone achieved for a given distance in meters.
    static func detect(from distanceMeters: Double?) -> MilestoneDistance? {
        guard let distance = distanceMeters, distance > 0, distance.isFinite else { return nil }
        // Check from highest to lowest
        for milestone in [MilestoneDistance.marathon, .halfMarathon, .tenK, .fiveK] {
            if distance >= milestone.meters {
                return milestone
            }
        }
        return nil
    }
}

// MARK: - PersonalRecordType

/// Types of personal records that can be tracked.
enum PersonalRecordType: String, Codable, Sendable {
    case fastestPace       // Best avg pace for a milestone distance
    case longestDistance    // Longest total distance
    case highestCalories   // Most calories burned in a session
    case longestDuration   // Longest workout duration
    case highestElevation  // Most elevation gained

    var localizedSubtitle: String {
        switch self {
        case .fastestPace: String(localized: "Fastest Pace")
        case .longestDistance: String(localized: "Longest Distance")
        case .highestCalories: String(localized: "Highest Calories")
        case .longestDuration: String(localized: "Longest Duration")
        case .highestElevation: String(localized: "Highest Elevation")
        }
    }
}

// MARK: - Workout Milestones

/// Metric used for workout milestone progression.
enum WorkoutMilestoneMetric: String, Codable, Sendable, Hashable {
    case distanceMeters
    case stepCount
    case durationSeconds
}

/// Captures the highest milestone reached by a workout for one metric.
struct WorkoutMilestoneAchievement: Codable, Sendable, Hashable {
    let metric: WorkoutMilestoneMetric
    let tier: Int
    let threshold: Double
    let achievedValue: Double

    var key: String {
        "\(metric.rawValue)-tier-\(tier)"
    }

    var thresholdLabel: String {
        switch metric {
        case .distanceMeters:
            let kilometers = threshold / 1000.0
            if kilometers == 5 || kilometers == 10 || kilometers == 15 || kilometers == 20 {
                return "\(Int(kilometers))K"
            }
            return "\(kilometers.formatted(.number.precision(.fractionLength(1)))) \(String(localized: "km"))"
        case .stepCount:
            return "\(Int(threshold).formatted()) \(String(localized: "steps"))"
        case .durationSeconds:
            return "\(Int((threshold / 60.0).rounded()).formatted()) \(String(localized: "min"))"
        }
    }
}

extension WorkoutActivityType {
    /// Fixed milestone thresholds for every workout category.
    /// - Distance workouts: 5K / 10K / 15K / 20K
    /// - Walking: 10k / 15k / 20k steps (distance fallback)
    /// - Others: 30 / 45 / 60 / 90 minutes
    private static let milestoneThresholdsByMetric: [WorkoutMilestoneMetric: [Double]] = [
        .distanceMeters: [5_000, 10_000, 15_000, 20_000],
        .stepCount: [10_000, 15_000, 20_000],
        .durationSeconds: [1_800, 2_700, 3_600, 5_400],
    ]

    /// Decodes only canonical persisted conditions; it does not infer an achieved value.
    static func milestoneThreshold(forKey key: String) -> (metric: WorkoutMilestoneMetric, tier: Int, threshold: Double)? {
        for (metric, thresholds) in milestoneThresholdsByMetric {
            for (index, threshold) in thresholds.enumerated() where key == "\(metric.rawValue)-tier-\(index + 1)" {
                return (metric, index + 1, threshold)
            }
        }
        return nil
    }

    private var primaryMilestoneMetric: WorkoutMilestoneMetric {
        if self == .walking {
            return .stepCount
        }
        if isDistanceBased {
            return .distanceMeters
        }
        return .durationSeconds
    }

    private var milestoneMetricCandidates: [WorkoutMilestoneMetric] {
        switch primaryMilestoneMetric {
        case .stepCount:
            return [.stepCount, .distanceMeters, .durationSeconds]
        case .distanceMeters:
            return [.distanceMeters, .durationSeconds]
        case .durationSeconds:
            return [.durationSeconds, .distanceMeters]
        }
    }

    /// Returns the highest fixed milestone reached by this workout payload.
    /// Falls back across metrics when the primary metric is missing.
    func milestoneAchievement(
        distanceMeters: Double?,
        stepCount: Double?,
        durationSeconds: TimeInterval
    ) -> WorkoutMilestoneAchievement? {
        for metric in milestoneMetricCandidates {
            guard let value = metricValue(
                for: metric,
                distanceMeters: distanceMeters,
                stepCount: stepCount,
                durationSeconds: durationSeconds
            ),
                  value > 0,
                  value.isFinite,
                  let thresholds = Self.milestoneThresholdsByMetric[metric] else {
                continue
            }

            var achievedTier = 0
            var achievedThreshold = 0.0

            for (index, threshold) in thresholds.enumerated() where value >= threshold {
                achievedTier = index + 1
                achievedThreshold = threshold
            }

            if achievedTier > 0 {
                return WorkoutMilestoneAchievement(
                    metric: metric,
                    tier: achievedTier,
                    threshold: achievedThreshold,
                    achievedValue: value
                )
            }
        }
        return nil
    }

    private func metricValue(
        for metric: WorkoutMilestoneMetric,
        distanceMeters: Double?,
        stepCount: Double?,
        durationSeconds: TimeInterval
    ) -> Double? {
        switch metric {
        case .distanceMeters:
            return distanceMeters
        case .stepCount:
            return stepCount
        case .durationSeconds:
            return durationSeconds
        }
    }
}

/// Completed floors in a stair machine session, with the origin of the displayed value.
enum StairMachineFloorCount: Equatable, Sendable {
    case measured(Double)
    case estimated(Int)
    case levelEstimated(Int)
    case console(Int)

    static let stepsPerFloor = 16
    // Life Fitness PowerMill reference rates for levels 1...20, in steps per minute.
    private static let powerMillStepRates = [
        20, 28, 36, 44, 52, 60, 68, 75, 82, 89, 96, 103, 110, 117, 124, 130, 136, 142, 148, 154
    ]
    private static let powerMillStepsPerFloor = 16.25

    static func estimate(steps: Int) -> Int? {
        guard (1..<200_000).contains(steps) else { return nil }
        return steps / stepsPerFloor
    }

    static func estimate(levelChanges: [CardioMachineLevelChange], duration: TimeInterval) -> Int? {
        // Initial Watch events can land a few seconds after collection starts.
        guard duration.isFinite, duration > 0, let first = levelChanges.first,
              (0...min(duration, 5)).contains(first.elapsedSeconds) else { return nil }
        var segmentStart: TimeInterval = 0
        var totalSteps: Double = 0
        for index in levelChanges.indices {
            let change = levelChanges[index]
            let nextIndex = index + 1
            let segmentEnd = nextIndex < levelChanges.count ? levelChanges[nextIndex].elapsedSeconds : duration
            guard (1...powerMillStepRates.count).contains(change.level),
                  segmentEnd >= change.elapsedSeconds, segmentEnd <= duration else { return nil }
            totalSteps += (segmentEnd - segmentStart) * Double(powerMillStepRates[change.level - 1]) / 60
            segmentStart = segmentEnd
        }
        let floors = totalSteps / powerMillStepsPerFloor
        guard floors < Double(200_000 / stepsPerFloor) else { return nil }
        return Int(floors)
    }

    static func validMeasurement(_ value: Double?) -> Double? {
        value.flatMap { $0.isFinite && $0 >= 1 && $0 < 10_000 ? $0 : nil }
    }

    static func validEstimate(_ value: Int?) -> Int? {
        value.flatMap { (0..<(200_000 / stepsPerFloor)).contains($0) ? $0 : nil }
    }

    static func resolve(
        measured: Double?,
        estimate: Int?,
        levelEstimate: Int? = nil,
        correction: StairMachineFloorCorrection?
    ) -> Self? {
        if let correction, correction.isValid { return .console(correction.floors) }
        if let measured = validMeasurement(measured) { return .measured(measured) }
        if let levelEstimate = validEstimate(levelEstimate) { return .levelEstimated(levelEstimate) }
        return validEstimate(estimate).map(Self.estimated)
    }
}

struct StairMachineFloorCorrection: Codable, Equatable, Sendable {
    let floors: Int
    let editedAt: Date

    var isValid: Bool {
        (1...9_999).contains(floors) && editedAt.timeIntervalSinceReferenceDate.isFinite
    }

    func isNewer(than existing: Self?) -> Bool {
        guard isValid else { return false }
        guard let existing, existing.isValid else { return true }
        if editedAt == existing.editedAt { return floors > existing.floors }
        return editedAt > existing.editedAt
    }
}

/// The live builder reports cumulative steps. Subtract changes across known pauses.
struct StairMachineStepCounter: Codable, Sendable {
    private(set) var activeSteps = 0
    private var pausedSteps = 0
    private var pauseBaseline: Int?
    private var endedWhilePaused: Bool?
    private(set) var isValid = true
    private(set) var hasTrackedPause = false

    var isTrackingPause: Bool { pauseBaseline != nil }

    var estimatedFloors: Int? {
        isValid ? StairMachineFloorCount.estimate(steps: activeSteps) : nil
    }

    mutating func update(total: Int) {
        guard isValid, endedWhilePaused != true, pauseBaseline == nil,
              (0..<200_000).contains(total) else { return }
        activeSteps = max(activeSteps, total - pausedSteps)
    }

    mutating func pause(total: Int) {
        update(total: total)
        pauseBaseline = total
    }

    mutating func resume(total: Int) {
        guard let pauseBaseline else { return }
        self.pauseBaseline = nil
        hasTrackedPause = true
        guard endedWhilePaused != true else { return }
        guard total >= pauseBaseline else {
            isValid = false
            return
        }
        pausedSteps += total - pauseBaseline
    }

    mutating func invalidate() {
        isValid = false
    }

    /// Freeze the estimate before session teardown closes the active pause.
    mutating func endWhilePaused() {
        endedWhilePaused = true
    }
}
