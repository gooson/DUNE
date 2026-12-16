import Foundation
import Observation
import OSLog

/// ViewModel for the redesigned Activity tab.
/// Loads weekly summary data for exercise, steps, and calories in parallel.
@Observable
@MainActor
final class ActivityViewModel {
    private enum Scheduling {
        static let suggestionDebounceNanoseconds: UInt64 = 180_000_000
        static let reportDebounceNanoseconds: UInt64 = 500_000_000
        static let suggestionYieldInterval = 80
        static let cardioSeedYieldInterval = 120
    }

    var weeklyExerciseMinutes: [ChartDataPoint] = []
    var weeklySteps: [ChartDataPoint] = []
    var todayExercise: HealthMetric?
    var todaySteps: HealthMetric?
    var trainingLoadData: [TrainingLoadDataPoint] = []
    private(set) var dailyWorkoutLoad: DailyWorkoutLoadService.Snapshot?
    var isLoading = false
    var errorMessage: String?
    private(set) var isMirroredReadOnlyMode = false
    var workoutSuggestion: WorkoutSuggestion?
    var fatigueStates: [MuscleFatigueState] = []
    private(set) var muscleMapEvidence = MuscleMapEvidence(records: [], availability: .unavailable, recoveryCalculatedAt: nil)
    private(set) var recommendationContext: WorkoutRecommendationContext

    // New data for redesigned Activity tab
    var trainingReadiness: TrainingReadiness?
    private(set) var readinessFatigueStates: [MuscleFatigueState] = []
    private(set) var readinessRecordProgress: CalculateTrainingReadinessUseCase.RecordProgress?
    private(set) var readinessHistory: [WeeklyHeroTrendPoint] = []
    private(set) var readinessSleepAvailable = false
    private(set) var readinessRecoveryAvailable = false

    // 14-day raw data for Training Readiness detail view
    var hrvDailyAverages: [DailySample] = []
    var rhrDailyData: [DailySample] = []
    var sleepDailyData: [SleepDailySample] = []
    var personalRecords: [ActivityPersonalRecord] = []
    var personalRecordNotice: String?
    var workoutRewardSummary: WorkoutRewardSummary = .empty
    var workoutRewardHistory: [WorkoutRewardEvent] = []
    var unlockedBadgeKeys: Set<String> = []
    var workoutStreak: WorkoutStreak?
    var exerciseFrequencies: [ExerciseFrequency] = []
    var exerciseMix = ExerciseMixSummary.empty()
    var weeklyStats: [ActivityStat] = []
    var templateRecommendations: [WorkoutTemplateRecommendation] = []
    var injuryRiskAssessment: InjuryRiskAssessment?
    var weeklyReport: WorkoutReport?

    /// Weekly training goal in active days.
    let weeklyGoal: Int = 5

    // MARK: - Recent Workouts (cached metrics)

    var recentWorkouts: [WorkoutSummary] = [] {
        didSet { invalidateWorkoutCache() }
    }

    /// Last workout day's total calories from recent workouts.
    private(set) var lastWorkoutCalories: Double = 0

    /// Last workout day's total exercise minutes from recent workouts.
    private(set) var lastWorkoutMinutes: Double = 0

    /// Number of active days (at least 1 workout) in the last 7 days.
    private(set) var activeDays: Int = 0

    private func invalidateWorkoutCache() {
        let calendar = Calendar.current
        let lastDate = recentWorkouts
            .map { calendar.startOfDay(for: $0.date) }
            .max()

        if let lastDate {
            let lastDayWorkouts = recentWorkouts
                .filter { calendar.startOfDay(for: $0.date) == lastDate }
            lastWorkoutCalories = lastDayWorkouts.compactMap(\.calories).reduce(0, +)
            lastWorkoutMinutes = lastDayWorkouts.reduce(0) { $0 + $1.duration / 60.0 }
        } else {
            lastWorkoutCalories = 0
            lastWorkoutMinutes = 0
        }

        activeDays = Set(recentWorkouts.map { calendar.startOfDay(for: $0.date) }).count
    }

    private let healthKitManager: HealthKitManager
    private let workoutService: WorkoutQuerying
    private let stepsService: StepsQuerying
    private let hrvService: HRVQuerying
    private let sleepService: SleepQuerying
    private let effortScoreService: EffortScoreService
    private let recommendationService: WorkoutRecommending
    private let recoveryModifierService: RecoveryModifying
    private let library: ExerciseLibraryQuerying
    private let readinessUseCase: TrainingReadinessCalculating
    private let sharedHealthDataService: SharedHealthDataService?
    private let personalRecordStore: PersonalRecordStore
    private let recommendationSettingsStore: WorkoutRecommendationSettingsStore
    private let templateRecommendationService: any WorkoutTemplateRecommending
    private let injuryRiskUseCase: InjuryRiskCalculating
    private let workoutReportUseCase: WorkoutReportGenerating
    private let scoreRefreshService: ScoreRefreshService?

    /// Hourly sparkline data for the readiness hero card.
    /// Stored (not computed read-through to ScoreRefreshService) to avoid cross-observable
    /// observation chain that causes NavigationStack layout feedback loops.
    private(set) var readinessSparkline: HourlySparklineData = .empty

    /// Cached recovery modifiers from the most recent fetch.
    private var sleepModifier: Double = 1.0
    private var readinessModifier: Double = 1.0
    private var loadRequestID = 0
    private var didAttemptCardioSeed = false
    private var cardioSeedTask: Task<Void, Never>?

    /// Cached manual records for manual-cardio fallback PR calculations.
    private var manualRecordsCache: [ExerciseRecord] = []
    private var healthKitOnlySnapshots: [ExerciseRecordSnapshot] = []
    private var exerciseMixWorkouts: [WorkoutSummary] = []
    private var exerciseMixSourceDidFail = false
    private var dailyLoadWorkoutSource: ExerciseMixWorkoutResult?
    private var dailyLoadRecovery: DailyWorkoutLoadService.Recovery?
    private var weeklyReportRequestID = 0
    @ObservationIgnored
    private var localizedExerciseNameLookup: [String: String] = [:]

    init(
        workoutService: WorkoutQuerying? = nil,
        stepsService: StepsQuerying? = nil,
        hrvService: HRVQuerying? = nil,
        sleepService: SleepQuerying? = nil,
        healthKitManager: HealthKitManager = .shared,
        recommendationService: WorkoutRecommending? = nil,
        recoveryModifierService: RecoveryModifying = RecoveryModifierService(),
        library: ExerciseLibraryQuerying? = nil,
        readinessUseCase: TrainingReadinessCalculating = CalculateTrainingReadinessUseCase(),
        sharedHealthDataService: SharedHealthDataService? = nil,
        personalRecordStore: PersonalRecordStore = .shared,
        recommendationSettingsStore: WorkoutRecommendationSettingsStore = .shared,
        templateRecommendationService: any WorkoutTemplateRecommending = WorkoutTemplateRecommendationService(),
        injuryRiskUseCase: InjuryRiskCalculating = CalculateInjuryRiskUseCase(),
        workoutReportUseCase: WorkoutReportGenerating? = nil,
        scoreRefreshService: ScoreRefreshService? = nil
    ) {
        self.healthKitManager = healthKitManager
        self.workoutService = workoutService ?? WorkoutQueryService(manager: healthKitManager)
        self.stepsService = stepsService ?? StepsQueryService(manager: healthKitManager)
        self.hrvService = hrvService ?? HRVQueryService(manager: healthKitManager)
        self.sleepService = sleepService ?? SleepQueryService(manager: healthKitManager)
        self.effortScoreService = EffortScoreService(manager: healthKitManager)
        self.recommendationService = recommendationService ?? WorkoutRecommendationService()
        self.recoveryModifierService = recoveryModifierService
        self.library = library ?? ExerciseLibraryService.shared
        self.readinessUseCase = readinessUseCase
        self.sharedHealthDataService = sharedHealthDataService
        self.personalRecordStore = personalRecordStore
        self.recommendationSettingsStore = recommendationSettingsStore
        self.templateRecommendationService = templateRecommendationService
        self.injuryRiskUseCase = injuryRiskUseCase
        self.workoutReportUseCase = workoutReportUseCase ?? GenerateWorkoutReportUseCase(formatter: FoundationModelReportFormatter())
        self.scoreRefreshService = scoreRefreshService
        self.recommendationContext = recommendationSettingsStore.context
        self.localizedExerciseNameLookup = buildLocalizedExerciseNameLookup()
    }

    // MARK: - Workout Suggestion

    /// Cached SwiftData snapshots for merging with HealthKit data.
    private var exerciseRecordSnapshots: [ExerciseRecordSnapshot] = []

    /// Combined SwiftData + HealthKit-only exercise snapshots.
    private var allExerciseSnapshots: [ExerciseRecordSnapshot] {
        exerciseRecordSnapshots + healthKitOnlySnapshots
    }

    var recommendationAvailableEquipment: [Equipment] {
        Equipment.allCases.filter { isEquipmentAvailable($0) }
    }

    func setRecommendationContext(_ context: WorkoutRecommendationContext) {
        guard recommendationContext != context else { return }
        recommendationContext = context
        recommendationSettingsStore.context = context
        recomputeFatigueAndSuggestion()
    }

    func isEquipmentAvailable(_ equipment: Equipment) -> Bool {
        recommendationSettingsStore
            .availableEquipment(for: recommendationContext)
            .contains(equipment)
    }

    func setEquipmentAvailability(_ equipment: Equipment, isAvailable: Bool) {
        recommendationSettingsStore.setEquipmentAvailable(
            isAvailable,
            equipment: equipment,
            for: recommendationContext
        )
        recomputeFatigueAndSuggestion()
    }

    func isExerciseExcludedFromRecommendation(_ exerciseID: String) -> Bool {
        recommendationSettingsStore.isExerciseExcluded(exerciseID)
    }

    func setExerciseExcludedFromRecommendation(_ excluded: Bool, exerciseID: String) {
        recommendationSettingsStore.setExerciseExcluded(excluded, exerciseID: exerciseID)
        recomputeFatigueAndSuggestion()
    }

    private var recommendationConstraints: WorkoutRecommendationConstraints {
        WorkoutRecommendationConstraints(
            excludedExerciseIDs: recommendationSettingsStore.excludedExerciseIDs,
            allowedEquipment: recommendationSettingsStore.availableEquipment(for: recommendationContext)
        )
    }

    /// Immediate update path (no debounce) for explicit callers/tests.
    func updateSuggestion(records: [ExerciseRecord]) {
        manualRecordsCache = records
        exerciseRecordSnapshots = records.map { buildExerciseRecordSnapshot(from: $0) }
        recomputeFatigueAndSuggestion()
        rebuildMuscleMapEvidence()
        recomputeDerivedStats()
    }

    /// Coalesced update path for SwiftData sync bursts.
    /// Debounces rapid record churn and yields during large loops to keep UI responsive.
    func refreshSuggestionFromRecords(
        _ records: [ExerciseRecord],
        debounceNanoseconds: UInt64 = Scheduling.suggestionDebounceNanoseconds
    ) async {
        if debounceNanoseconds > 0 {
            do {
                try await Task.sleep(nanoseconds: debounceNanoseconds)
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }

        guard !Task.isCancelled else { return }

        var snapshots: [ExerciseRecordSnapshot] = []
        snapshots.reserveCapacity(records.count)

        for (index, record) in records.enumerated() {
            snapshots.append(buildExerciseRecordSnapshot(from: record))

            if index > 0, index.isMultiple(of: Scheduling.suggestionYieldInterval) {
                await Task.yield()
                guard !Task.isCancelled else { return }
            }
        }

        manualRecordsCache = records
        exerciseRecordSnapshots = snapshots
        recomputeFatigueAndSuggestion()
        rebuildMuscleMapEvidence()
        recomputeDerivedStats()
    }

    private func buildExerciseRecordSnapshot(from record: ExerciseRecord) -> ExerciseRecordSnapshot {
        var primary = record.primaryMuscles
        var secondary = record.secondaryMuscles

        // Backfill muscles from library for V1-migrated records with empty muscle data
        let definition: ExerciseDefinition?
        if primary.isEmpty, let defID = record.exerciseDefinitionID,
           let def = library.exercise(byID: defID) {
            primary = def.primaryMuscles
            secondary = def.secondaryMuscles
            definition = def
        } else {
            definition = record.exerciseDefinitionID.flatMap { library.exercise(byID: $0) }
        }

        let completedSets = record.completedSets
        let totalWeight = completedSets.trainingVolume()
        let totalReps = Swift.min(completedSets.compactMap(\.reps).reduce(0, +), 10_000)
        let durationSec = resolveManualDurationSeconds(for: record, completedSets: completedSets)
        let durationMin = durationSec.flatMap { $0 > 0 ? Swift.min($0 / 60.0, 480) : nil }
        let distKm = resolveManualDistanceMeters(for: record, completedSets: completedSets).flatMap { $0 > 0 ? Swift.min($0 / 1000.0, 500) : nil }

        return ExerciseRecordSnapshot(
            date: record.date,
            sourceID: "record-\(record.id.uuidString)",
            exerciseDefinitionID: record.exerciseDefinitionID,
            exerciseName: definition?.localizedName ?? definition?.name ?? localizedExerciseName(record.exerciseType),
            primaryMuscles: primary,
            secondaryMuscles: secondary,
            completedSetCount: completedSets.count,
            totalWeight: totalWeight,
            totalReps: totalReps > 0 ? totalReps : nil,
            durationMinutes: durationMin,
            distanceKm: distKm
        )
    }

    /// Recompute fatigue states and suggestion from both SwiftData records and HealthKit workouts.
    private func recomputeFatigueAndSuggestion() {
        // Build set of HK workout IDs that already have ExerciseRecords (to avoid double-counting)
        let linkedHKIDs = Set(manualRecordsCache.compactMap(\.healthKitWorkoutID))

        // Build name→definition lookup for orphaned workout recovery (O(E) once, not O(W×E))
        var libraryByName: [String: ExerciseDefinition] = [:]
        for def in library.allExercises() where !def.primaryMuscles.isEmpty {
            libraryByName[def.name.lowercased()] = def
            libraryByName[def.localizedName.lowercased()] = def
        }

        // Merge SwiftData exercise snapshots with HealthKit workout snapshots
        var healthKitSnapshots: [ExerciseRecordSnapshot] = []

        for workout in recentWorkouts {
            let durationMin = workout.duration > 0 ? Swift.min(workout.duration / 60.0, 480) : nil
            let distKm = workout.distance.flatMap { $0 > 0 ? Swift.min($0 / 1000.0, 500) : nil }

            if !workout.isFromThisApp {
                // Third-party workouts: use activityType muscles (existing behavior)
                guard !workout.activityType.primaryMuscles.isEmpty else { continue }
                healthKitSnapshots.append(ExerciseRecordSnapshot(
                    date: workout.date,
                    sourceID: workout.id,
                    exerciseName: workout.activityType.rawValue.capitalized,
                    primaryMuscles: workout.activityType.primaryMuscles,
                    secondaryMuscles: workout.activityType.secondaryMuscles,
                    completedSetCount: 0,
                    durationMinutes: durationMin,
                    distanceKm: distKm
                ))
            } else if !linkedHKIDs.contains(workout.id)
                        && !hasMatchingRecord(for: workout) {
                // Orphaned app-created workout (ExerciseRecord lost due to store recovery).
                // Recover muscle data via O(1) name lookup.
                let exerciseName = workout.type
                guard !exerciseName.isEmpty else { continue }
                if let definition = libraryByName[exerciseName.lowercased()] {
                    healthKitSnapshots.append(ExerciseRecordSnapshot(
                        date: workout.date,
                        sourceID: workout.id,
                        exerciseDefinitionID: definition.id,
                        exerciseName: definition.localizedName,
                        primaryMuscles: definition.primaryMuscles,
                        secondaryMuscles: definition.secondaryMuscles,
                        completedSetCount: 0,
                        durationMinutes: durationMin,
                        distanceKm: distKm
                    ))
                } else if !workout.activityType.primaryMuscles.isEmpty {
                    // Fallback to activityType muscles if library lookup fails
                    healthKitSnapshots.append(ExerciseRecordSnapshot(
                        date: workout.date,
                        sourceID: workout.id,
                        exerciseName: exerciseName,
                        primaryMuscles: workout.activityType.primaryMuscles,
                        secondaryMuscles: workout.activityType.secondaryMuscles,
                        completedSetCount: 0,
                        durationMinutes: durationMin,
                        distanceKm: distKm
                    ))
                }
            }
            // else: app-created workout WITH linked ExerciseRecord → already in exerciseRecordSnapshots
        }

        healthKitOnlySnapshots = healthKitSnapshots

        let allSnapshots = exerciseRecordSnapshots + healthKitSnapshots
        fatigueStates = recommendationService.computeFatigueStates(
            from: allSnapshots,
            sleepModifier: sleepModifier,
            readinessModifier: readinessModifier
        )
        workoutSuggestion = recommendationService.recommend(
            from: allSnapshots,
            library: library,
            constraints: recommendationConstraints
        )
    }

    private func rebuildMuscleMapEvidence() {
        let tombstones = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let calendar = Calendar.current
        let now = Date()
        let start = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: now)) ?? now
        let visibleLocals = manualRecordsCache.filter {
            $0.date >= start && $0.date <= now &&
                !tombstones.contains("record-\($0.id.uuidString)") &&
                !($0.healthKitWorkoutID.map(tombstones.contains) ?? false)
        }
        let localIDs = Set(visibleLocals.map(\.id))
        let linkedHKIDs = Set(visibleLocals.compactMap(\.healthKitWorkoutID))

        // The two HealthKit queries can overlap. Preserve the copy with original sets.
        var workoutsByID: [String: WorkoutSummary] = [:]
        for workout in exerciseMixWorkouts + recentWorkouts {
            guard !workout.id.isEmpty, workout.date >= start, workout.date <= now,
                  !tombstones.contains(workout.id),
                  !(workout.strengthArchive.map { tombstones.contains("record-\($0.recordID.uuidString)") } ?? false)
            else { continue }
            if let existing = workoutsByID[workout.id],
               existing.strengthArchive != nil || workout.strengthArchive == nil { continue }
            workoutsByID[workout.id] = workout
        }
        let archivedByRecordID = Dictionary(workoutsByID.values.compactMap { workout in
            workout.strengthArchive.map { ($0.recordID, workout) }
        }, uniquingKeysWith: { first, _ in first })
        var libraryByName: [String: ExerciseDefinition] = [:]
        for definition in library.allExercises() {
            libraryByName[definition.name.lowercased()] = definition
            libraryByName[definition.localizedName.lowercased()] = definition
        }
        func originalSets(_ archive: WorkoutStrengthArchive) -> [MuscleMapEvidence.Set] {
            archive.sets.map { entry in
                MuscleMapEvidence.Set(id: entry.id.uuidString, number: entry.number,
                                      type: SetType(rawValue: entry.type) ?? .working, isCompleted: true,
                                      weightKg: entry.weight, reps: entry.reps)
            }
        }
        var records = visibleLocals.map { record -> MuscleMapEvidence.Record in
            let definition = record.exerciseDefinitionID.flatMap { library.exercise(byID: $0) }
            let localSets = (record.sets ?? []).sorted { $0.setNumber < $1.setNumber }.map { set in
                MuscleMapEvidence.Set(id: set.id.uuidString, number: set.setNumber, type: set.setType,
                                      isCompleted: set.isCompleted, weightKg: set.weight, reps: set.reps)
            }
            let archived = !record.hasSetData ? archivedByRecordID[record.id]?.strengthArchive : nil
            let sets = archived.map(originalSets) ?? localSets
            return MuscleMapEvidence.Record(
                sourceID: "record-\(record.id.uuidString)", date: record.date,
                exerciseName: definition?.localizedName ?? localizedExerciseName(record.exerciseType),
                primaryMuscles: record.primaryMuscles.isEmpty ? (definition?.primaryMuscles ?? []) : record.primaryMuscles,
                secondaryMuscles: record.primaryMuscles.isEmpty ? (definition?.secondaryMuscles ?? []) : record.secondaryMuscles,
                sets: sets, origin: archived == nil ? .local : .healthKit, hasOriginalSets: !sets.isEmpty,
                durationMinutes: record.duration > 0 ? record.duration / 60 : nil,
                storedVolumeKg: archived == nil ? record.completedSets.trainingVolume() : nil,
                isBodyweightExercise: (record.equipment ?? definition?.equipment) == .bodyweight,
                activityType: WorkoutActivityType(rawValue: record.exerciseType)
                    ?? definition?.resolvedActivityType ?? WorkoutActivityType.infer(from: record.exerciseType))
        }
        var seenArchivedRecordIDs = Set<UUID>()
        for workout in workoutsByID.values.sorted(by: { $0.id < $1.id }) {
            if let archive = workout.strengthArchive,
               !seenArchivedRecordIDs.insert(archive.recordID).inserted { continue }
            let archivedRecordIsVisible = workout.strengthArchive.map { localIDs.contains($0.recordID) } ?? false
            if archivedRecordIsVisible { continue }
            if linkedHKIDs.contains(workout.id), workout.strengthArchive == nil { continue }
            if workout.isFromThisApp && workout.strengthArchive == nil && visibleLocals.contains(where: {
                $0.healthKitWorkoutID == nil &&
                    $0.exerciseType.caseInsensitiveCompare(workout.type) == .orderedSame &&
                    abs($0.date.timeIntervalSince(workout.date)) < 120
            }) { continue }
            let definition = workout.strengthArchive?.exerciseDefinitionID.flatMap { library.exercise(byID: $0) }
                ?? libraryByName[workout.type.lowercased()]
            let sets = workout.strengthArchive.map(originalSets) ?? []
            records.append(MuscleMapEvidence.Record(
                sourceID: workout.id, date: workout.date,
                exerciseName: definition?.localizedName ?? workout.type,
                primaryMuscles: definition?.primaryMuscles ?? workout.activityType.primaryMuscles,
                secondaryMuscles: definition?.secondaryMuscles ?? workout.activityType.secondaryMuscles,
                sets: sets, origin: .healthKit, hasOriginalSets: !sets.isEmpty,
                durationMinutes: workout.duration > 0 ? workout.duration / 60 : nil,
                isBodyweightExercise: definition?.equipment == .bodyweight,
                activityType: workout.activityType))
        }
        let visibility = dailyLoadWorkoutSource?.visibility
        let availability: MuscleMapEvidence.Availability = exerciseMixSourceDidFail && recentWorkouts.isEmpty
            ? .unavailable : visibility == .observed ? .available : .partial
        muscleMapEvidence = MuscleMapEvidence(
            records: records, availability: availability,
            recoveryCalculatedAt: fatigueStates.first?.compoundScore?.calculatedAt,
            authorizedCoverageStart: dailyLoadWorkoutSource?.evidenceCoverageStart,
            coverageQueriedAt: dailyLoadWorkoutSource?.reference)
    }

    /// Whether an ExerciseRecord matches this HKWorkout by date proximity (±2 min) and exercise type.
    /// Covers Watch workouts (no healthKitWorkoutID) and race conditions where the ID is not yet written.
    private func hasMatchingRecord(for workout: WorkoutSummary) -> Bool {
        manualRecordsCache.contains { record in
            record.exerciseType.caseInsensitiveCompare(workout.type) == .orderedSame
                && abs(record.date.timeIntervalSince(workout.date)) < 120
        }
    }

    /// Partitions all exercise snapshots (SwiftData + HealthKit) into current and previous week.
    private func partitionSnapshotsByWeek() -> (current: [ExerciseRecordSnapshot], previous: [ExerciseRecordSnapshot], weekAgo: Date, twoWeeksAgo: Date) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let allSnapshots = allExerciseSnapshots
        let current = allSnapshots.filter { $0.date >= weekAgo }
        let previous = allSnapshots.filter { $0.date >= twoWeeksAgo && $0.date < weekAgo }
        return (current, previous, weekAgo, twoWeeksAgo)
    }

    /// Recomputes injury risk assessment from available data.
    /// Active injuries are passed from the View's @Query since the ViewModel doesn't access SwiftData.
    func recomputeInjuryRisk(activeInjuries: [InjuryInfo] = []) {
        if ProcessInfo.processInfo.arguments.contains("--ui-design-map-activity-routes") {
            injuryRiskAssessment = InjuryRiskAssessment(
                score: 42,
                factors: [
                    .init(type: .muscleFatigue, contribution: 24,
                          detail: "Recent strength training load"),
                    .init(type: .sleepDeficit, contribution: 18,
                          detail: "Recent sleep duration")
                ]
            )
            return
        }
        guard !allExerciseSnapshots.isEmpty || !recentWorkouts.isEmpty else {
            injuryRiskAssessment = nil
            return
        }

        let consecutiveDays = workoutStreak?.currentStreak ?? 0
        let partition = partitionSnapshotsByWeek()

        let currentWeekVolume = partition.current
            .compactMap(\.totalWeight)
            .filter(\.isFinite)
            .reduce(0, +)
        let previousWeekVolume = partition.previous
            .compactMap(\.totalWeight)
            .filter(\.isFinite)
            .reduce(0, +)

        // Sleep deficit: compare recent sleep to 8h target
        let recentSleep = sleepDailyData.prefix(7)
        let sleepDeficit: Double
        if recentSleep.isEmpty {
            sleepDeficit = 0
        } else {
            let avgMinutes = recentSleep.map(\.minutes).reduce(0, +) / Double(recentSleep.count)
            sleepDeficit = max(0, 480 - avgMinutes) // 8h target = 480 min
        }

        let conditionScore = trainingReadiness?.score

        let input = CalculateInjuryRiskUseCase.Input(
            fatigueStates: fatigueStates,
            consecutiveTrainingDays: consecutiveDays,
            currentWeekVolume: currentWeekVolume,
            previousWeekVolume: previousWeekVolume,
            sleepDeficitMinutes: sleepDeficit,
            activeInjuries: activeInjuries,
            conditionScore: conditionScore
        )
        injuryRiskAssessment = injuryRiskUseCase.execute(input: input)
    }

    /// Generates a weekly workout report from current exercise data.
    /// - Parameter debounceNanoseconds: Delay before starting Foundation Models inference.
    ///   Coalesces rapid SwiftData sync triggers to prevent ANE cancel/restart storms.
    ///   Pass `0` in tests for immediate execution.
    func generateWeeklyReport(
        debounceNanoseconds: UInt64 = Scheduling.reportDebounceNanoseconds
    ) async {
        weeklyReportRequestID += 1
        let requestID = weeklyReportRequestID

        if debounceNanoseconds > 0 {
            do {
                try await Task.sleep(nanoseconds: debounceNanoseconds)
            } catch {
                return
            }
        }
        guard !Task.isCancelled, requestID == weeklyReportRequestID else { return }

        if ProcessInfo.processInfo.arguments.contains("--ui-design-map-activity-routes") {
            weeklyReport = WorkoutReport(
                period: .weekly,
                startDate: Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now,
                endDate: .now,
                stats: .init(totalSessions: 3, totalVolume: 2_400, totalDuration: 5_400,
                             activeDays: 3, averageIntensity: 0.72, volumeChangePercent: 0.12),
                muscleBreakdown: [
                    .init(muscleGroup: .chest, volume: 1_100, sessions: 2),
                    .init(muscleGroup: .quadriceps, volume: 1_300, sessions: 1)
                ],
                highlights: [.init(type: .consistency, description: "Three active days this week")],
                formattedSummary: "Three sessions across strength training this week."
            )
            return
        }

        let allSnapshots = allExerciseSnapshots
        guard !allSnapshots.isEmpty else {
            weeklyReport = nil
            return
        }

        let partition = partitionSnapshotsByWeek()
        let thisWeekRecords = partition.current
        let lastWeekRecords = partition.previous

        guard !thisWeekRecords.isEmpty else {
            weeklyReport = nil
            return
        }

        let previousVolume = lastWeekRecords.isEmpty
            ? nil
            : lastWeekRecords.compactMap(\.totalWeight).filter(\.isFinite).reduce(0, +)
        let streak = workoutStreak?.currentStreak ?? 0

        let input = GenerateWorkoutReportUseCase.Input(
            records: thisWeekRecords,
            period: .weekly,
            startDate: partition.weekAgo,
            endDate: Date(),
            previousPeriodVolume: previousVolume,
            workoutStreak: streak,
            newPersonalRecords: 0,
            newExerciseNames: []
        )

        let report = await workoutReportUseCase.execute(input: input)
        guard !Task.isCancelled, requestID == weeklyReportRequestID else { return }
        weeklyReport = report
    }

    func recomputeDerivedStats() {
        recomputePersonalRecordsOnly()

        // Workout Streak
        let streakEntries = exerciseRecordSnapshots.map { snapshot in
            WorkoutStreakService.WorkoutDay(
                date: snapshot.date,
                durationMinutes: snapshot.durationMinutes ?? 0
            )
        }
        // Also include HealthKit workouts
        let hkStreakEntries = recentWorkouts.map { workout in
            WorkoutStreakService.WorkoutDay(
                date: workout.date,
                durationMinutes: workout.duration / 60.0
            )
        }
        workoutStreak = WorkoutStreakService.calculate(from: streakEntries + hkStreakEntries)

        rebuildExerciseMix()
        rebuildDailyWorkoutLoad()

        // Weekly Stats
        rebuildWeeklyStats()
    }

    private func rebuildExerciseMix() {
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -27, to: today) ?? today
        let manualEntries = manualRecordsCache
            .filter { start <= $0.date && $0.date <= now }
            .map { record -> ExerciseMixEntry in
            let definition = record.exerciseDefinitionID.flatMap { library.exercise(byID: $0) }
            let activity = WorkoutActivityType.infer(from: record.exerciseType)
            let completedSets = record.completedSets
            let kind: ExerciseMixKind
            switch definition?.category {
            case .strength, .bodyweight: kind = .strength
            case .cardio, .hiit: kind = .cardio
            case .flexibility: kind = .other
            case nil:
                if activity?.category == .cardio || activity?.isDistanceBased == true {
                    kind = .cardio
                } else if activity?.category == .strength
                            || (!completedSets.isEmpty && !record.primaryMuscles.isEmpty) {
                    kind = .strength
                } else {
                    kind = .other
                }
            }
            let duration = resolveManualDurationSeconds(for: record, completedSets: completedSets).map { $0 / 60 }
            let distance = resolveManualDistanceMeters(for: record, completedSets: completedSets).map { $0 / 1000 }
            return ExerciseMixEntry(
                id: "manual-\(record.id)", linkedWorkoutID: record.healthKitWorkoutID,
                isHealthKit: false, date: record.date,
                name: definition?.localizedName ?? localizedExerciseName(record.exerciseType),
                kind: kind,
                primaryMuscles: record.primaryMuscles.isEmpty ? (definition?.primaryMuscles ?? []) : record.primaryMuscles,
                completedSets: completedSets.count,
                durationMinutes: duration, distanceKm: distance,
                dedupName: record.exerciseType
            )
        }
        let healthEntries = exerciseMixWorkouts.map { workout -> ExerciseMixEntry in
            let kind: ExerciseMixKind = workout.activityType.category == .strength ? .strength
                : (workout.activityType.category == .cardio || workout.activityType.isDistanceBased) ? .cardio : .other
            return ExerciseMixEntry(
                id: workout.id, linkedWorkoutID: workout.isFromThisApp ? workout.id : nil,
                isHealthKit: true, date: workout.date,
                name: localizedExerciseName(workout.type), kind: kind,
                primaryMuscles: [], completedSets: 0,
                durationMinutes: workout.duration > 0 && workout.duration.isFinite ? workout.duration / 60 : nil,
                distanceKm: workout.distance.flatMap { $0 > 0 && $0.isFinite ? $0 / 1000 : nil },
                dedupName: workout.type
            )
        }
        var summary = ExerciseMixService.analyze(manualEntries + healthEntries, asOf: now, calendar: calendar)
        summary.isHealthKitSourceUnavailable = exerciseMixSourceDidFail
        exerciseMix = summary
        exerciseFrequencies = exerciseMix.frequencies
    }

    /// Computes strength/manual+HealthKit merged personal records and notice text.
    private func recomputePersonalRecordsOnly() {
        // Strength PRs: extract max weight + 1RM + rep-max + volume per exercise
        let prEntries = exerciseRecordSnapshots.compactMap { snapshot -> StrengthPRService.WorkoutEntry? in
            guard let name = snapshot.exerciseName, !name.isEmpty,
                  let weight = snapshot.totalWeight, weight > 0,
                  snapshot.completedSetCount > 0 else { return nil }
            return StrengthPRService.WorkoutEntry(
                exerciseName: name,
                date: snapshot.date,
                bestWeight: weight / Double(snapshot.completedSetCount),
                sets: snapshot.completedSetSnapshots
            )
        }
        let strengthRecords = StrengthPRService.extractPRs(from: prEntries)
        let manualCardioEntries = buildManualCardioEntries()
        let cardioRecordsByActivity = personalRecordStore.allRecords()
        personalRecords = ActivityPersonalRecordService.merge(
            strengthRecords: strengthRecords,
            cardioRecordsByActivity: cardioRecordsByActivity,
            manualCardioEntries: manualCardioEntries
        )

        let hasCardio = personalRecords.contains { !$0.kind.isStrengthKind }
        if hasCardio {
            personalRecordNotice = nil
        } else if recentWorkouts.isEmpty {
            personalRecordNotice = String(localized: "Enable HealthKit permissions to see cardio PRs.")
        } else {
            personalRecordNotice = String(localized: "Cardio PRs will appear automatically as you build your workout history.")
        }

        workoutRewardSummary = personalRecordStore.rewardSummary()
        workoutRewardHistory = personalRecordStore.rewardHistory(limit: 40)

        // Evaluate badges against cumulative stats
        let badgeStats = computeBadgeStats()
        unlockedBadgeKeys = personalRecordStore.evaluateBadges(stats: badgeStats)
    }

    private func computeBadgeStats() -> BadgeEvaluationStats {
        let snapshots = allExerciseSnapshots
        guard !snapshots.isEmpty else { return .empty }

        // Single pass over PRs for kinds, improvement, pace
        let allPRs = personalRecords
        var distinctKinds = Set<ActivityPersonalRecord.Kind>()
        var bestImprovement = 0.0
        var bestPace = 0.0
        for pr in allPRs {
            distinctKinds.insert(pr.kind)
            if pr.kind == .fastestPace, pr.value > 0 {
                bestPace = bestPace == 0 ? pr.value : min(bestPace, pr.value)
            }
            if let prev = pr.previousValue, prev > 0, !pr.kind.isLowerBetter {
                let improvement = ((pr.value - prev) / prev) * 100
                bestImprovement = max(bestImprovement, improvement)
            }
        }

        // PR count from reward history events (not display rows)
        let totalPRCount = workoutRewardHistory.filter { $0.kind == .personalRecord }.count

        // Cumulative volume from actual exercise snapshots (not PR peaks)
        let totalVolume = snapshots.compactMap(\.totalWeight).reduce(0.0, +)

        // Streak
        let bestStreak = workoutStreak?.bestStreak ?? 0

        // Single pass over snapshots for workout days + first date
        let cal = Calendar.current
        var uniqueDays = Set<Date>()
        var firstDate = Date.distantFuture
        for snapshot in snapshots {
            uniqueDays.insert(cal.startOfDay(for: snapshot.date))
            if snapshot.date < firstDate { firstDate = snapshot.date }
        }
        let totalWorkouts = uniqueDays.count
        let daysSinceFirst = max(0, cal.dateComponents([.day], from: firstDate, to: Date()).day ?? 0)

        return BadgeEvaluationStats(
            totalPRCount: totalPRCount,
            distinctPRKindCount: distinctKinds.count,
            totalVolumeKg: totalVolume,
            bestStreakDays: bestStreak,
            totalWorkoutCount: totalWorkouts,
            daysSinceFirstWorkout: daysSinceFirst,
            bestImprovementPercent: bestImprovement,
            bestPacePerKm: bestPace
        )
    }

    private func rebuildWeeklyStats() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: today) ?? today
        let allSnapshots = allExerciseSnapshots
        let thisWeek = allSnapshots.filter { $0.date >= weekAgo }
        let prevWeekStart = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let prevWeek = allSnapshots.filter { $0.date >= prevWeekStart && $0.date < weekAgo }

        // Volume: this week's weight×reps only
        let totalVolume = thisWeek.compactMap(\.totalWeight).reduce(0, +)
        let prevVolume = prevWeek.compactMap(\.totalWeight).reduce(0, +)
        let rawVolumeChange = prevVolume > 0 ? ((totalVolume - prevVolume) / prevVolume * 100) : nil
        let volumeChange = rawVolumeChange.flatMap { $0.isFinite ? $0 : nil }

        // Duration
        let totalDuration = thisWeek.compactMap(\.durationMinutes).reduce(0, +)
        let prevDuration = prevWeek.compactMap(\.durationMinutes).reduce(0, +)
        let rawDurationChange = prevDuration > 0 ? ((totalDuration - prevDuration) / prevDuration * 100) : nil
        let durationChange = rawDurationChange.flatMap { $0.isFinite ? $0 : nil }

        // Calories from HealthKit workouts this week
        let hkThisWeek = recentWorkouts.filter { $0.date >= weekAgo }
        let totalCal = hkThisWeek.compactMap(\.calories).reduce(0, +)

        // Active days
        let activeDaySet = Set(
            (thisWeek.map { calendar.startOfDay(for: $0.date) })
            + (hkThisWeek.map { calendar.startOfDay(for: $0.date) })
        )

        weeklyStats = [
            .volume(
                value: totalVolume >= 0.01 ? totalVolume.formattedWithSeparator() : "—",
                change: volumeChange.map { "\($0.formattedWithSeparator(alwaysShowSign: true))%" },
                isPositive: volumeChange.map { $0 >= 0 }
            ),
            .calories(
                value: totalCal > 0 ? totalCal.formattedWithSeparator() : "—"
            ),
            .duration(
                value: totalDuration > 0 ? min(totalDuration, 28_800).formattedWithSeparator() : "—",
                change: durationChange.map { "\($0.formattedWithSeparator(alwaysShowSign: true))%" },
                isPositive: durationChange.map { $0 >= 0 }
            ),
            .activeDays(
                value: activeDaySet.count.formattedWithSeparator
            ),
        ]
    }

    func loadActivityData(records: [ExerciseRecord] = [], canReadHealth: Bool = true) async {
        let sourceReadStartedAt = Date()
        let sourceCalendar = Calendar.current
        let requestID = beginLoadRequest()
        isLoading = true
        errorMessage = nil

        // Seed exerciseRecordSnapshots immediately so rebuildWeeklyStats has data
        // before the debounced refreshSuggestionFromRecords completes.
        if exerciseRecordSnapshots.isEmpty, !records.isEmpty {
            manualRecordsCache = records
            exerciseRecordSnapshots = records.map { buildExerciseRecordSnapshot(from: $0) }
        }

        // Only the active request may clear loading; stale cancelled requests must not
        // hide a newer in-flight refresh.
        defer { finishLoadRequest(requestID) }

        let supportsHealthKit = healthKitManager.isAvailable
        let canFetchSharedSnapshot = canReadHealth || !supportsHealthKit
        #if DEBUG
        // Keep seeded readiness and recorded-volume fixtures independent of device HealthKit data.
        let usesReadinessProgressFixture = ProcessInfo.processInfo.arguments.contains("--ui-readiness-record-progress")
        let canQueryHealthKit = supportsHealthKit && canReadHealth
            && UITestSeedScenario.current() != .fatigueRegression && !usesReadinessProgressFixture
        #else
        let canQueryHealthKit = supportsHealthKit && canReadHealth
        #endif
        isMirroredReadOnlyMode = !supportsHealthKit
        async let sharedSnapshotTask: SharedHealthSnapshot? = canFetchSharedSnapshot
            ? sharedHealthDataService?.fetchSnapshot()
            : nil

        // Independent queries start immediately while the shared snapshot resolves.
        async let exerciseTask = safeExerciseFetch(canQueryHealthKit: canQueryHealthKit)
        async let stepsTask = safeStepsFetch(canQueryHealthKit: canQueryHealthKit)
        async let workoutsTask = safeWorkoutsFetch(canQueryHealthKit: canQueryHealthKit)
        async let mixWorkoutsTask = safeExerciseMixWorkoutsFetch(
            canQueryHealthKit: canQueryHealthKit, reference: sourceReadStartedAt, calendar: sourceCalendar
        )
        let sharedSnapshot = await sharedSnapshotTask
        async let sleepTask = safeSleepFetch(snapshot: sharedSnapshot, canQueryHealthKit: canQueryHealthKit)
        async let readinessTask = safeReadinessFetch(snapshot: sharedSnapshot, canQueryHealthKit: canQueryHealthKit)
        async let sleepDailyTask = safeSleepDailyFetch(snapshot: sharedSnapshot, canQueryHealthKit: canQueryHealthKit)
        let mixWorkoutsResult = await mixWorkoutsTask
        let mixStart = sourceCalendar.date(
            byAdding: .day, value: -27, to: sourceCalendar.startOfDay(for: sourceReadStartedAt)
        ).map { sourceCalendar.startOfDay(for: $0) } ?? sourceReadStartedAt
        let mixWorkouts = mixWorkoutsResult.workouts.filter { $0.date >= mixStart }
        async let trainingLoadTask = safeTrainingLoadFetch(
            snapshot: sharedSnapshot,
            workouts: mixWorkouts,
            workoutFetchFailed: mixWorkoutsResult.didFail,
            canQueryHealthKit: canQueryHealthKit
        )

        let (exerciseResult, stepsResult, workoutsResult, loadResult, sleepOutcome, readinessResult, sleepDailyResult) = await (
            exerciseTask, stepsTask, workoutsTask, trainingLoadTask, sleepTask, readinessTask, sleepDailyTask
        )

        guard isCurrentLoadRequest(requestID) else { return }
        let sleepResult = sleepOutcome.summary

        weeklyExerciseMinutes = exerciseResult.weeklyData
        todayExercise = exerciseResult.todayMetric
        weeklySteps = stepsResult.weeklyData
        todaySteps = stepsResult.todayMetric
        recentWorkouts = workoutsResult
        exerciseMixWorkouts = mixWorkouts
        dailyLoadWorkoutSource = mixWorkoutsResult
        exerciseMixSourceDidFail = mixWorkoutsResult.didFail
        #if DEBUG
        let scenario = UITestSeedScenario.current()
        let mockedRecommendations = TestDataSeeder.mockTemplateRecommendations(
            for: scenario,
            referenceDate: Date()
        )
        if !mockedRecommendations.isEmpty {
            templateRecommendations = mockedRecommendations
        } else {
            templateRecommendations = templateRecommendationService.recommendTemplates(
                from: workoutsResult,
                config: .default,
                referenceDate: Date()
            )
        }
        #else
        templateRecommendations = templateRecommendationService.recommendTemplates(
            from: workoutsResult,
            config: .default,
            referenceDate: Date()
        )
        #endif
        refreshCardioPersonalRecords(with: workoutsResult)
        triggerCardioPersonalRecordSeedIfNeeded()
        trainingLoadData = loadResult

        // Compute recovery modifiers from sleep + HRV/RHR data
        sleepModifier = recoveryModifierService.calculateSleepModifier(
            totalSleepMinutes: sleepResult?.totalSleepMinutes,
            deepSleepRatio: sleepResult?.deepSleepRatio,
            remSleepRatio: sleepResult?.remSleepRatio
        )
        readinessModifier = recoveryModifierService.calculateReadinessModifier(
            hrvZScore: readinessResult.hrvZScore,
            rhrDelta: readinessResult.rhrDelta
        )

        // Report partial failures (Correction #25)
        if canQueryHealthKit {
            let failedCount = [
                exerciseResult.weeklyData.isEmpty && exerciseResult.todayMetric == nil,
                stepsResult.weeklyData.isEmpty && stepsResult.todayMetric == nil,
                workoutsResult.isEmpty,
                loadResult.isEmpty
            ].filter(\.self).count
            if failedCount > 0, failedCount < 4 {
                errorMessage = String(localized: "Some data could not be loaded (\(failedCount)/4 sources)")
            } else if failedCount == 4 {
                errorMessage = String(localized: "Unable to load data. Please check HealthKit permissions.")
            }
        }

        // Recompute fatigue with newly fetched HealthKit workouts + recovery modifiers
        recomputeFatigueAndSuggestion()
        rebuildMuscleMapEvidence()

        // Store 14-day raw data for Training Readiness detail
        hrvDailyAverages = computeHRVDailyAverages(from: readinessResult.hrvSamples)
        rhrDailyData = readinessResult.rhrCollection.map { DailySample(date: $0.date, value: $0.average) }
        sleepDailyData = sleepDailyResult

        // Compute Training Readiness Score
        let readinessSleep = sleepOutcome.readinessSummary
        let baselineDates = readinessResult.rhrCollection.map(\.date)
        let rhrPeriod = baselineDates.min().flatMap { start in baselineDates.max().map { start...$0 } }
        let readinessInput = CalculateTrainingReadinessUseCase.Input(
            hrvSamples: readinessResult.hrvSamples,
            restingHeartRate: readinessResult.restingHeartRate,
            rhrBaseline: readinessResult.rhrBaseline,
            sleep: readinessSleep,
            fatigueStates: fatigueStates,
            restingHeartRateHasSampleTime: readinessResult.restingHeartRateHasSampleTime,
            restingHeartRateBaselinePeriod: rhrPeriod
        )
        let readinessEvaluation = readinessUseCase.evaluate(input: readinessInput)
        let hasConclusiveReadiness = readinessResult.isConclusive && sleepOutcome.isConclusive
        readinessFatigueStates = readinessEvaluation.readiness == nil ? [] : fatigueStates
        trainingReadiness = readinessEvaluation.readiness
        readinessRecordProgress = hasConclusiveReadiness ? readinessEvaluation.progress : nil
        readinessSleepAvailable = readinessEvaluation.progress.hasRecentSleep
        readinessRecoveryAvailable = readinessEvaluation.progress.hasWorkout
        if trainingReadiness != nil || hasConclusiveReadiness {
            WidgetDataWriter.writeReadinessScore(trainingReadiness, sourceReadStartedAt: sourceReadStartedAt)
        }
        dailyLoadRecovery = nil
        if let readiness = trainingReadiness, let readinessSleep,
           readiness.measurementDates != nil, !readiness.isCalibrating, readinessEvaluation.progress.hasRecentSleep {
            dailyLoadRecovery = .init(
                score: readiness.score, evaluatedAt: readiness.evaluationDate,
                sleepMinutes: readinessSleep.totalSleepMinutes, sleepDate: readinessSleep.date
            )
        }

        // Persist hourly score snapshot for sparkline tracking
        if let service = scoreRefreshService, let readiness = trainingReadiness {
            await service.recordSnapshot(
                conditionScore: nil,
                wellnessScore: nil,
                readinessScore: readiness.score
            )
            await service.loadTodaySparklines()
        } else if hasConclusiveReadiness, let service = scoreRefreshService {
            await service.invalidateCurrentReadinessSnapshot()
        }
        readinessSparkline = scoreRefreshService?.readinessSparkline ?? .empty
        // Fetch recorded scores, rather than reconstructing an approximate past readiness.
        // Eight rolling days cover the full seven calendar days across DST boundaries.
        let snapshots = await scoreRefreshService?.fetchRollingSnapshots(hoursBack: 8 * 24) ?? []
        guard isCurrentLoadRequest(requestID) else { return }
        readinessHistory = WeeklyHeroTrendPoint.readinessHistory(
            samples: snapshots.sorted { $0.createdAt < $1.createdAt }.compactMap { snapshot in
                snapshot.readinessScore.map { DailySample(date: snapshot.date, value: $0) }
            },
            current: trainingReadiness
        )

        // Compute derived stats (PRs, streak, frequency, weekly stats)
        recomputeDerivedStats()
    }

    private func beginLoadRequest() -> Int {
        loadRequestID += 1
        return loadRequestID
    }

    private func isCurrentLoadRequest(_ requestID: Int) -> Bool {
        requestID == loadRequestID && !Task.isCancelled
    }

    private func finishLoadRequest(_ requestID: Int) {
        if requestID == loadRequestID {
            isLoading = false
        }
    }

    // MARK: - Personal Record Helpers

    /// Updates cardio PR cache from fresh HealthKit workouts.
    func refreshCardioPersonalRecords(with workouts: [WorkoutSummary]) {
        for workout in workouts.sorted(by: { $0.date < $1.date }) {
            let newPRTypes: [PersonalRecordType]
            if isCardioCandidate(workout) {
                newPRTypes = personalRecordStore.updateIfNewRecords(workout)
            } else {
                newPRTypes = []
            }
            _ = personalRecordStore.evaluateReward(for: workout, newPRTypes: newPRTypes)
        }
    }

    private func isCardioCandidate(_ workout: WorkoutSummary) -> Bool {
        workout.activityType.isDistanceBased || workout.activityType.category == .cardio
    }

    /// Triggers one-time best-effort seed for users with old HealthKit history but empty PR store.
    /// Seed runs in background so initial Activity load is not blocked.
    private func triggerCardioPersonalRecordSeedIfNeeded() {
        guard !didAttemptCardioSeed else { return }
        guard cardioSeedTask == nil else { return }
        guard !hasCardioRecordsInStore else {
            didAttemptCardioSeed = true
            return
        }

        didAttemptCardioSeed = true
        cardioSeedTask = Task(priority: .utility) { [weak self] in
            guard let self else { return }
            defer { self.cardioSeedTask = nil }

            do {
                let history = try await self.workoutService.fetchWorkouts(days: 3650)
                guard !Task.isCancelled else { return }
                let sortedHistory = history.sorted(by: { $0.date < $1.date })

                for (index, workout) in sortedHistory.enumerated() {
                    let newPRTypes: [PersonalRecordType]
                    if self.isCardioCandidate(workout) {
                        newPRTypes = self.personalRecordStore.updateIfNewRecords(workout)
                    } else {
                        newPRTypes = []
                    }
                    _ = self.personalRecordStore.evaluateReward(for: workout, newPRTypes: newPRTypes)

                    if index > 0, index.isMultiple(of: Scheduling.cardioSeedYieldInterval) {
                        await Task.yield()
                        guard !Task.isCancelled else { return }
                    }
                }

                guard !Task.isCancelled else { return }
                self.recomputePersonalRecordsOnly()
            } catch {
                AppLogger.ui.error("Cardio PR seed failed: \(error.localizedDescription)")
            }
        }
    }

    private var hasCardioRecordsInStore: Bool {
        personalRecordStore
            .allRecords()
            .contains { activityType, _ in
                activityType.isDistanceBased || activityType.category == .cardio
            }
    }

    private func buildManualCardioEntries() -> [ActivityPersonalRecordService.ManualCardioEntry] {
        manualRecordsCache.compactMap { record -> ActivityPersonalRecordService.ManualCardioEntry? in
            let definition = record.exerciseDefinitionID.flatMap { library.exercise(byID: $0) }
            let activityType = definition?.resolvedActivityType
                ?? WorkoutActivityType.infer(from: record.exerciseType)
                ?? .other

            let distanceMeters = resolveManualDistanceMeters(for: record)
            let duration = resolveManualDurationSeconds(for: record)
            let calories = record.bestCalories.flatMap {
                ($0 > 0 && $0.isFinite && $0 < 10_000) ? $0 : nil
            }

            let isCardio = activityType.isDistanceBased || activityType.category == .cardio || distanceMeters != nil
            guard isCardio else { return nil }
            guard distanceMeters != nil || duration != nil || calories != nil else { return nil }

            return ActivityPersonalRecordService.ManualCardioEntry(
                title: definition?.localizedName ?? definition?.name ?? localizedExerciseName(record.exerciseType),
                date: record.date,
                duration: duration ?? 0,
                distanceMeters: distanceMeters,
                calories: calories
            )
        }
    }

    private func localizedExerciseName(_ rawName: String) -> String {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return rawName }
        let key = normalizeExerciseNameLookupKey(trimmed)
        if let localizedName = localizedExerciseNameLookup[key], !localizedName.isEmpty {
            return localizedName
        }
        return WorkoutActivityType.localizedDisplayName(forStoredTitle: trimmed) ?? trimmed
    }

    private func buildLocalizedExerciseNameLookup() -> [String: String] {
        var lookup: [String: String] = [:]
        let exercises = library.allExercises()

        for exercise in exercises {
            let localizedName = exercise.localizedName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !localizedName.isEmpty else { continue }

            var candidates = [exercise.name, exercise.localizedName]
            if let aliases = exercise.aliases {
                candidates.append(contentsOf: aliases)
            }

            for candidate in candidates {
                let key = normalizeExerciseNameLookupKey(candidate)
                guard !key.isEmpty else { continue }
                lookup[key] = localizedName
            }
        }

        return lookup
    }

    private func normalizeExerciseNameLookupKey(_ name: String) -> String {
        name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .widthInsensitive], locale: .current)
            .lowercased()
    }

    private func resolveManualDurationSeconds(
        for record: ExerciseRecord,
        completedSets: [WorkoutSet]? = nil
    ) -> TimeInterval? {
        if record.duration > 0, record.duration.isFinite, record.duration < 86_400 {
            return record.duration
        }
        let setDuration = (completedSets ?? record.completedSets).compactMap(\.duration).reduce(0, +)
        guard setDuration > 0, setDuration.isFinite, setDuration < 86_400 else { return nil }
        return setDuration
    }

    /// Manual set distances are entered in km. Record distance may be legacy data.
    private func resolveManualDistanceMeters(
        for record: ExerciseRecord,
        completedSets: [WorkoutSet]? = nil
    ) -> Double? {
        let setDistanceKm = (completedSets ?? record.completedSets).compactMap(\.distance).reduce(0, +)
        if setDistanceKm > 0, setDistanceKm.isFinite {
            let meters = setDistanceKm * 1000.0
            if meters > 0, meters < 500_000 { return meters }
        }

        guard let distance = record.distance, distance > 0, distance.isFinite else { return nil }
        // Legacy data can be either meters or km. Treat small values as km.
        let meters = distance <= 500 ? distance * 1000.0 : distance
        guard meters > 0, meters < 500_000 else { return nil }
        return meters
    }

    // MARK: - Exercise Fetch

    private struct ExerciseResult {
        let weeklyData: [ChartDataPoint]
        let todayMetric: HealthMetric?
    }

    private func safeExerciseFetch(canQueryHealthKit: Bool) async -> ExerciseResult {
        guard canQueryHealthKit else {
            return ExerciseResult(weeklyData: [], todayMetric: nil)
        }
        do {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            guard let weekStart = calendar.date(byAdding: .day, value: -6, to: today) else {
                return ExerciseResult(weeklyData: [], todayMetric: nil)
            }

            let workouts = try await workoutService.fetchWorkouts(
                start: weekStart, end: Date()
            )

            // Group by day
            var dailyMinutes: [Date: Double] = [:]
            for workout in workouts {
                let dayStart = calendar.startOfDay(for: workout.date)
                dailyMinutes[dayStart, default: 0] += workout.duration / 60.0
            }

            // Build 7-day chart data (fill gaps with 0)
            var weeklyData: [ChartDataPoint] = []
            for dayOffset in (0..<7).reversed() {
                guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date()) else { continue }
                let dayStart = calendar.startOfDay(for: date)
                weeklyData.append(ChartDataPoint(date: dayStart, value: dailyMinutes[dayStart] ?? 0))
            }

            // Today metric
            let todayMinutes = dailyMinutes[today] ?? 0
            let todayMetric = HealthMetric(
                id: "activity-exercise",
                name: "Exercise",
                value: todayMinutes,
                unit: "min",
                change: nil,
                date: Date(),
                category: .exercise
            )

            return ExerciseResult(weeklyData: weeklyData, todayMetric: todayMetric)
        } catch {
            AppLogger.ui.error("Activity exercise fetch failed: \(error.localizedDescription)")
            return ExerciseResult(weeklyData: [], todayMetric: nil)
        }
    }

    // MARK: - Steps Fetch (uses StatisticsCollection for efficiency)

    private struct StepsResult {
        let weeklyData: [ChartDataPoint]
        let todayMetric: HealthMetric?
    }

    private func safeStepsFetch(canQueryHealthKit: Bool) async -> StepsResult {
        guard canQueryHealthKit else {
            return StepsResult(weeklyData: [], todayMetric: nil)
        }
        do {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            guard let weekStart = calendar.date(byAdding: .day, value: -6, to: today) else {
                return StepsResult(weeklyData: [], todayMetric: nil)
            }

            let collection = try await stepsService.fetchStepsCollection(
                start: weekStart, end: Date(), interval: DateComponents(day: 1)
            )

            // Build lookup from collection results
            var dailySteps: [Date: Double] = [:]
            for entry in collection {
                let dayStart = calendar.startOfDay(for: entry.date)
                dailySteps[dayStart] = entry.sum
            }

            // Build 7-day chart data (fill gaps with 0)
            var weeklyData: [ChartDataPoint] = []
            for dayOffset in (0..<7).reversed() {
                guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: Date()) else { continue }
                let dayStart = calendar.startOfDay(for: date)
                weeklyData.append(ChartDataPoint(date: dayStart, value: dailySteps[dayStart] ?? 0))
            }

            // Today metric
            let todaySteps = dailySteps[today] ?? 0
            let todayMetric = HealthMetric(
                id: "activity-steps",
                name: "Steps",
                value: todaySteps,
                unit: "",
                change: nil,
                date: Date(),
                category: .steps
            )

            return StepsResult(weeklyData: weeklyData, todayMetric: todayMetric)
        } catch {
            AppLogger.ui.error("Activity steps fetch failed: \(error.localizedDescription)")
            return StepsResult(weeklyData: [], todayMetric: nil)
        }
    }

    // MARK: - Recent Workouts

    private func safeWorkoutsFetch(canQueryHealthKit: Bool) async -> [WorkoutSummary] {
        #if DEBUG
        let scenario = UITestSeedScenario.current()
        let mockedWorkouts = TestDataSeeder.mockRecentWorkouts(
            for: scenario,
            referenceDate: Date()
        )
        if !mockedWorkouts.isEmpty {
            return mockedWorkouts
        }
        #endif

        guard canQueryHealthKit || ProcessInfo.processInfo.isiOSAppOnMac else { return [] }
        do {
            return try await workoutService.fetchWorkouts(days: 7)
        } catch {
            AppLogger.ui.error("Activity workouts fetch failed: \(error.localizedDescription)")
            return []
        }
    }

    private struct ExerciseMixWorkoutResult: Sendable {
        let workouts: [WorkoutSummary]
        let visibility: DailyWorkoutLoadService.Visibility
        let reference: Date
        let timeZone: TimeZone
        let evidenceCoverageStart: Date?

        init(workouts: [WorkoutSummary], visibility: DailyWorkoutLoadService.Visibility,
             reference: Date, calendar: Calendar, evidenceCoverageStart: Date? = nil) {
            self.workouts = workouts
            self.visibility = visibility
            self.reference = reference
            self.timeZone = calendar.timeZone
            self.evidenceCoverageStart = evidenceCoverageStart
        }

        var didFail: Bool { visibility == .failed }
    }

    private func safeExerciseMixWorkoutsFetch(
        canQueryHealthKit: Bool, reference: Date, calendar: Calendar
    ) async -> ExerciseMixWorkoutResult {
        guard canQueryHealthKit || ProcessInfo.processInfo.isiOSAppOnMac else {
            return .init(workouts: [], visibility: .unavailable, reference: reference, calendar: calendar)
        }
        let start = DailyWorkoutLoadService.historyStart(reference: reference, calendar: calendar)
        do {
            let workouts = try await workoutService.fetchActivityWorkouts(start: start, end: reference)
            guard canQueryHealthKit else { return .init(workouts: workouts, visibility: .unavailable, reference: reference, calendar: calendar) }
            let today = calendar.startOfDay(for: reference)
            let queryShowsPriorExternalRecords = workouts.contains { !$0.isFromThisApp && $0.date < today }
            let limitedStart: Date?
            let coverageStart: Date?
            do {
                limitedStart = try await healthKitManager.currentLimitedWorkoutReadStartDate()
                // A successful empty authorization lookup does not identify full access.
                // An external sample provides a conservative lower bound for observed coverage.
                coverageStart = limitedStart ?? workouts.lazy.filter { !$0.isFromThisApp }.map(\.date).min()
            } catch {
                limitedStart = nil
                coverageStart = nil
                AppLogger.ui.error("Workout read coverage lookup failed")
            }
            let observed: Bool
            if queryShowsPriorExternalRecords {
                observed = true
            } else if let limitedStart {
                observed = limitedStart <= today
            } else {
                observed = workouts.contains { !$0.isFromThisApp }
            }
            return .init(workouts: workouts, visibility: observed ? .observed : .unconfirmed,
                         reference: reference, calendar: calendar, evidenceCoverageStart: coverageStart)
        } catch {
            AppLogger.ui.error("Exercise mix workout fetch failed: \(error.localizedDescription)")
            return .init(workouts: [], visibility: .failed, reference: reference, calendar: calendar)
        }
    }

    private func rebuildDailyWorkoutLoad() {
        #if DEBUG
        if let fixture = TestDataSeeder.dailyWorkoutLoadFixture() {
            dailyWorkoutLoad = fixture
            return
        }
        #endif
        guard let source = dailyLoadWorkoutSource else { return }
        let reference = Date()
        let calendar = Calendar.current
        let sourceIsCurrent = calendar.timeZone == source.timeZone
            && calendar.isDate(source.reference, inSameDayAs: reference)
        let start = DailyWorkoutLoadService.historyStart(reference: reference, calendar: calendar)
        let records = manualRecordsCache.filter { start <= $0.date && $0.date <= reference }
        let workouts = dailyLoadInputs(
            records: records, healthWorkouts: sourceIsCurrent ? source.workouts : [],
            tombstones: DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        )
        dailyWorkoutLoad = DailyWorkoutLoadService.estimate(
            workouts: workouts, visibility: sourceIsCurrent ? source.visibility : .unconfirmed,
            recovery: dailyLoadRecovery, reference: reference, calendar: calendar
        )
    }

    func dailyLoadInputs(
        records: [ExerciseRecord], healthWorkouts: [WorkoutSummary], tombstones: Set<String>
    ) -> [DailyWorkoutLoadService.Workout] {
        let health = Dictionary(healthWorkouts.lazy.filter {
            !tombstones.contains($0.id) && !$0.id.isEmpty
                && !($0.strengthArchive.map { tombstones.contains("record-\($0.recordID.uuidString)") } ?? false)
        }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let locals = records.filter {
            $0.hasMeaningfulContent && !tombstones.contains("record-\($0.id.uuidString)")
                && !($0.healthKitWorkoutID.map(tombstones.contains) ?? false)
        }
        let archived = Dictionary(health.values.sorted { $0.id < $1.id }.compactMap { summary in
            summary.strengthArchive.map { ($0.recordID, summary.id) }
        }, uniquingKeysWith: { first, _ in first })
        var matched: [String: [ExerciseRecord]] = [:]
        var standalone: [ExerciseRecord] = []
        for record in locals {
            let exact = record.healthKitWorkoutID.flatMap { health[$0]?.id } ?? archived[record.id]
            let legacy: String?
            if exact == nil, record.healthKitWorkoutID?.isEmpty != false {
                // Limit the no-ID fallback to the nearest plausible DUNE mirror.
                legacy = health.values.lazy.filter {
                    $0.isFromThisApp && abs($0.date.timeIntervalSince(record.date)) < 120
                        && [$0].filteringAppDuplicates(against: [record]).isEmpty
                }.min {
                    let first = abs($0.date.timeIntervalSince(record.date))
                    let second = abs($1.date.timeIntervalSince(record.date))
                    return first == second ? $0.id < $1.id : first < second
                }?.id
            } else {
                legacy = nil
            }
            if let id = exact ?? legacy {
                matched[id, default: []].append(record)
            } else {
                standalone.append(record)
            }
        }
        let imported = health.values.map { workout in
            let localRecords = matched[workout.id] ?? []
            return DailyWorkoutLoadService.Workout(
                id: workout.id,
                name: localizedExerciseName(workout.type),
                startedAt: workout.date,
                duration: (workout.duration > 0 && workout.duration <= 86_400)
                    ? workout.duration : localRecords.compactMap { resolveManualDurationSeconds(for: $0) }.max(),
                zoneSeconds: workout.heartRateZoneSeconds,
                averageHeartRate: workout.heartRateAvg,
                effort: validDailyLoadEffort(workout.effortScore)
                    ?? validDailyLoadEffort(workout.dailyLoadEffortScore)
                    ?? localRecords.compactMap { record in validDailyLoadEffort(record.rpe.map(Double.init)) }.max(),
                endedAt: workout.endedAt,
                originName: workout.workoutSourceName ?? (workout.isFromThisApp ? "DUNE" : nil)
            )
        }
        // A missing HealthKit copy may have several DUNE rows linked to one workout.
        let unmirrored = Dictionary(grouping: standalone) { record in
            if let link = record.healthKitWorkoutID, !link.isEmpty { return link }
            return "record-\(record.id.uuidString)"
        }.compactMap { id, records -> DailyWorkoutLoadService.Workout? in
            guard let first = records.min(by: { $0.date < $1.date }) else { return nil }
            return DailyWorkoutLoadService.Workout(
                id: id, name: localizedExerciseName(first.exerciseType), startedAt: first.date,
                duration: records.compactMap { resolveManualDurationSeconds(for: $0) }.max(),
                effort: records.compactMap { record in validDailyLoadEffort(record.rpe.map(Double.init)) }.max(),
                originName: "DUNE"
            )
        }
        return imported + unmirrored
    }

    private func validDailyLoadEffort(_ effort: Double?) -> Double? {
        effort.flatMap { (1...10).contains($0) ? $0 : nil }
    }

    // MARK: - Training Load (28-day)

    private func safeTrainingLoadFetch(
        snapshot: SharedHealthSnapshot?,
        workouts: [WorkoutSummary],
        workoutFetchFailed: Bool,
        canQueryHealthKit: Bool
    ) async -> [TrainingLoadDataPoint] {
        guard canQueryHealthKit, !workoutFetchFailed else { return [] }
        do {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: Date())
            let restingHR: Double?
            if let snapshot {
                if let effectiveRHR = snapshot.effectiveRHR?.value {
                    restingHR = effectiveRHR
                } else {
                    // Keep the original 30-day fallback behavior for training load.
                    restingHR = try await hrvService.fetchLatestRestingHeartRate(withinDays: 30)?.value
                }
            } else {
                restingHR = try await hrvService.fetchLatestRestingHeartRate(withinDays: 30)?.value
            }
            // Estimate max HR from 220-age formula; fallback to 190
            let maxHR: Double = 190

            // Group workouts by day
            var dailyWorkouts: [Date: [WorkoutSummary]] = [:]
            for workout in workouts {
                let dayStart = calendar.startOfDay(for: workout.date)
                dailyWorkouts[dayStart, default: []].append(workout)
            }

            // Build 28-day data
            var result: [TrainingLoadDataPoint] = []
            for dayOffset in (0..<28).reversed() {
                guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }
                let dayStart = calendar.startOfDay(for: date)
                let dayWorkouts = dailyWorkouts[dayStart] ?? []

                if dayWorkouts.isEmpty {
                    result.append(TrainingLoadDataPoint(date: dayStart, load: 0, source: nil))
                    continue
                }

                var dailyLoad = 0.0
                var bestSource: TrainingLoad.LoadSource?
                for workout in dayWorkouts {
                    let durationMinutes = workout.duration / 60.0
                    guard durationMinutes > 0, durationMinutes.isFinite else { continue }

                    if let source = TrainingLoadService.calculateLoad(
                        effortScore: workout.effortScore,
                        rpe: nil,
                        durationMinutes: durationMinutes,
                        heartRateAvg: workout.heartRateAvg,
                        restingHR: restingHR,
                        maxHR: maxHR
                    ) {
                        let load = TrainingLoadService.computeLoadValue(
                            source: source,
                            effortScore: workout.effortScore,
                            rpe: nil,
                            durationMinutes: durationMinutes,
                            heartRateAvg: workout.heartRateAvg,
                            restingHR: restingHR,
                            maxHR: maxHR
                        )
                        guard load.isFinite, !load.isNaN else { continue }
                        dailyLoad += load
                        bestSource = bestSource ?? source
                    }
                }

                result.append(TrainingLoadDataPoint(date: dayStart, load: dailyLoad, source: bestSource))
            }

            return result
        } catch {
            AppLogger.ui.error("Training load fetch failed: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - Sleep Fetch (for recovery modifier)

    private struct SleepFetchOutcome {
        let summary: SleepSummary?
        var recentSummary: SleepSummary? = nil
        let isConclusive: Bool

        var readinessSummary: SleepSummary? { summary ?? recentSummary }
    }

    private func safeSleepFetch(
        snapshot: SharedHealthSnapshot?,
        canQueryHealthKit: Bool
    ) async -> SleepFetchOutcome {
        if let snapshot {
            let today = snapshot.sleepSummaryForRecovery
            return SleepFetchOutcome(
                summary: today,
                recentSummary: snapshot.latestSleepStages.flatMap { SleepSummary(stages: $0.stages, date: $0.date) },
                isConclusive: !snapshot.failedSources.contains(.todaySleepStages)
                    && (today != nil || !snapshot.failedSources.contains(.latestSleepStages))
            )
        }
        guard canQueryHealthKit else { return SleepFetchOutcome(summary: nil, isConclusive: false) }
        do {
            let now = Date()
            let recent = try await sleepService.fetchLatestSleepStages(
                withinDays: CalculateTrainingReadinessUseCase.maximumMeasurementAgeDays
            )
            let sleep = recent.flatMap { SleepSummary(stages: $0.stages, date: $0.date) }
            if let sleep, Calendar.current.isDate(sleep.date, inSameDayAs: now) {
                return SleepFetchOutcome(summary: sleep, isConclusive: true)
            }
            return SleepFetchOutcome(
                summary: nil,
                recentSummary: sleep,
                isConclusive: true
            )
        } catch {
            AppLogger.ui.error("Sleep fetch failed: \(error.localizedDescription)")
            return SleepFetchOutcome(summary: nil, isConclusive: false)
        }
    }

    // MARK: - Sleep Daily Fetch (14-day)

    private func safeSleepDailyFetch(
        snapshot: SharedHealthSnapshot?,
        canQueryHealthKit: Bool
    ) async -> [SleepDailySample] {
        if let snapshot {
            return snapshot.sleepDailyDurations
                .sorted { $0.date < $1.date }
                .suffix(14)
                .map {
                    SleepDailySample(
                        date: $0.date,
                        minutes: Swift.max(0, Swift.min($0.totalMinutes, 1440))
                    )
                }
        }
        guard canQueryHealthKit else { return [] }
        do {
            let twoWeeksAgo = Calendar.current.date(byAdding: .day, value: -14, to: Date()) ?? Date()
            let results = try await sleepService.fetchDailySleepDurations(start: twoWeeksAgo, end: Date())
            return results.map { SleepDailySample(date: $0.date, minutes: Swift.max(0, Swift.min($0.totalMinutes, 1440))) }
        } catch {
            AppLogger.ui.error("Sleep daily fetch failed: \(error.localizedDescription)")
            return []
        }
    }

    // MARK: - HRV Daily Averages

    private nonisolated func computeHRVDailyAverages(from samples: [HRVSample]) -> [DailySample] {
        let calendar = Calendar.current
        var dailyValues: [Date: [Double]] = [:]
        for sample in samples where sample.value > 0 && sample.value <= 500 && sample.value.isFinite {
            let day = calendar.startOfDay(for: sample.date)
            dailyValues[day, default: []].append(sample.value)
        }
        return dailyValues.map { DailySample(date: $0.key, value: $0.value.reduce(0, +) / Double($0.value.count)) }
            .sorted { $0.date < $1.date }
    }

    // MARK: - Readiness Fetch (HRV z-score + RHR delta)

    private struct ReadinessResult {
        let hrvZScore: Double?
        let rhrDelta: Double?
        let hrvSamples: [HRVSample]
        let restingHeartRate: (value: Double, date: Date)?
        let rhrBaseline: [Double]
        let rhrCollection: [(date: Date, average: Double)]
        let isConclusive: Bool
        var restingHeartRateHasSampleTime = false
    }

    private func safeReadinessFetch(
        snapshot: SharedHealthSnapshot?,
        canQueryHealthKit: Bool
    ) async -> ReadinessResult {
        if let snapshot {
            let hrvSamples = snapshot.hrvSamples14Day
            let todayRHR = snapshot.todayRHR
            let yesterdayRHR = snapshot.yesterdayRHR

            let hrvZScore = computeHRVZScore(from: hrvSamples)

            let rhrDelta: Double?
            if let todayRHR, let yesterdayRHR,
               todayRHR > 0, todayRHR.isFinite, yesterdayRHR > 0, yesterdayRHR.isFinite {
                rhrDelta = todayRHR - yesterdayRHR
            } else {
                rhrDelta = nil
            }

            let validRHRCollection = snapshot.rhrCollection14Day
                .filter { $0.average > 0 && $0.average.isFinite && $0.average >= 20 && $0.average <= 300 }

            let rhrBaseline = validRHRCollection.map(\.average)
            let restingHeartRate = snapshot.effectiveRHR.map { (value: $0.value, date: $0.date) }
            let isConclusive = snapshot.failedSources.isDisjoint(with: [.hrvSamples, .todayRHR, .rhrCollection])
                && (todayRHR != nil || !snapshot.failedSources.contains(.latestRHR))

            return ReadinessResult(
                hrvZScore: hrvZScore,
                rhrDelta: rhrDelta,
                hrvSamples: hrvSamples,
                restingHeartRate: restingHeartRate,
                rhrBaseline: rhrBaseline,
                rhrCollection: validRHRCollection,
                isConclusive: isConclusive,
                restingHeartRateHasSampleTime: snapshot.effectiveRHR?.isHistorical == true
            )
        }

        guard canQueryHealthKit else {
            return ReadinessResult(
                hrvZScore: nil, rhrDelta: nil, hrvSamples: [], restingHeartRate: nil,
                rhrBaseline: [], rhrCollection: [], isConclusive: false
            )
        }

        do {
            let calendar = Calendar.current
            let now = Date()
            let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
            let twoWeeksAgo = calendar.date(byAdding: .day, value: -14, to: now) ?? now

            // Fetch 14 days of HRV + today RHR + yesterday RHR + RHR collection in parallel
            async let hrvTask = hrvService.fetchHRVSamples(days: 14)
            async let todayRHRTask = fetchReadinessRHR { try await hrvService.fetchRestingHeartRate(for: now) }
            async let yesterdayRHRTask = fetchReadinessRHR { try await hrvService.fetchRestingHeartRate(for: yesterday) }
            async let rhrCollectionTask = hrvService.fetchRHRCollection(
                start: twoWeeksAgo, end: now, interval: DateComponents(day: 1)
            )

            let (hrvSamples, today, prior, rhrCollection) = try await (
                hrvTask, todayRHRTask, yesterdayRHRTask, rhrCollectionTask
            )
            let restingHeartRate: (value: Double, date: Date)?
            let isConclusive: Bool
            if let todayRHR = today.value {
                restingHeartRate = (value: todayRHR, date: now)
                isConclusive = true
            } else {
                let recent = await fetchReadinessRHR {
                    try await hrvService.fetchLatestRestingHeartRate(
                        withinCalendarDays: CalculateTrainingReadinessUseCase.maximumMeasurementAgeDays
                    )
                }
                restingHeartRate = recent.value
                isConclusive = !today.didFail && !recent.didFail
            }

            // Compute HRV z-score from daily averages (ln-domain)
            let hrvZScore = computeHRVZScore(from: hrvSamples)

            // RHR delta: today - yesterday (positive = elevated = worse)
            let rhrDelta: Double?
            if let today = today.value, let yesterday = prior.value,
               today > 0, today.isFinite, yesterday > 0, yesterday.isFinite {
                rhrDelta = today - yesterday
            } else {
                rhrDelta = nil
            }

            // RHR baseline: daily averages for training readiness
            let rhrBaseline = rhrCollection
                .map(\.average)
                .filter { $0 > 0 && $0.isFinite && $0 >= 20 && $0 <= 300 }

            let validRHRCollection = rhrCollection
                .filter { $0.average > 0 && $0.average.isFinite && $0.average >= 20 && $0.average <= 300 }
                .map { (date: $0.date, average: $0.average) }

            return ReadinessResult(
                hrvZScore: hrvZScore,
                rhrDelta: rhrDelta,
                hrvSamples: hrvSamples,
                restingHeartRate: restingHeartRate,
                rhrBaseline: rhrBaseline,
                rhrCollection: validRHRCollection,
                isConclusive: isConclusive,
                restingHeartRateHasSampleTime: today.value == nil && restingHeartRate != nil
            )
        } catch {
            AppLogger.ui.error("Readiness fetch failed: \(error.localizedDescription)")
            return ReadinessResult(
                hrvZScore: nil, rhrDelta: nil, hrvSamples: [], restingHeartRate: nil,
                rhrBaseline: [], rhrCollection: [], isConclusive: false
            )
        }
    }

    private func fetchReadinessRHR<Value: Sendable>(
        _ fetch: () async throws -> Value?
    ) async -> (value: Value?, didFail: Bool) {
        do {
            return (try await fetch(), false)
        } catch {
            AppLogger.ui.error("Readiness RHR fetch failed: \(error.localizedDescription)")
            return (nil, true)
        }
    }

    /// Computes HRV z-score in ln-domain from recent samples.
    private nonisolated func computeHRVZScore(from samples: [HRVSample]) -> Double? {
        let calendar = Calendar.current

        // Group by day and compute daily averages
        var dailyValues: [Date: [Double]] = [:]
        for sample in samples where sample.value > 0 && sample.value <= 500 && sample.value.isFinite {
            let day = calendar.startOfDay(for: sample.date)
            dailyValues[day, default: []].append(sample.value)
        }

        let dailyAverages = dailyValues.map { (date: $0.key, value: $0.value.reduce(0, +) / Double($0.value.count)) }
            .sorted { $0.date > $1.date }

        guard dailyAverages.count >= 7, let todayAverage = dailyAverages.first, todayAverage.value > 0 else {
            return nil
        }

        // ln-domain statistics
        let lnValues = dailyAverages.compactMap { $0.value > 0 ? log($0.value) : nil }
        guard lnValues.count >= 7 else { return nil }

        let mean = lnValues.reduce(0, +) / Double(lnValues.count)
        let variance = lnValues.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(lnValues.count)
        guard variance.isFinite, !variance.isNaN else { return nil }

        let stdDev = sqrt(variance)
        let normalRange = Swift.max(stdDev, 0.05)

        let todayLn = log(todayAverage.value)
        let zScore = (todayLn - mean) / normalRange
        guard zScore.isFinite, !zScore.isNaN else { return nil }

        return zScore
    }
}
