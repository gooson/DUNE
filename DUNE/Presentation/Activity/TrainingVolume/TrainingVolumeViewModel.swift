import Foundation
import Observation
import OSLog

/// ViewModel for the comprehensive training volume analysis screen.
@Observable
@MainActor
final class TrainingVolumeViewModel {
    var selectedPeriod: VolumePeriod = .week {
        didSet { triggerReload() }
    }
    var comparison: PeriodComparison?
    var chartDailyBreakdown: [DailyVolumePoint] = []
    private(set) var isWorkoutHistoryComplete = false
    var trainingLoadData: [TrainingLoadDataPoint] = []
    private(set) var isTrainingLoadHistoryComplete = false
    var rpeTrendData: [RPETrendDataPoint] = []
    var isLoading = false
    var errorMessage: String?

    let weeklyGoal: Int = 5

    private let workoutService: WorkoutQuerying
    private let stepsService: StepsQuerying
    private let hrvService: HRVQuerying
    private let effortScoreService: EffortScoreService
    private var loadRequestID = 0
    init(
        workoutService: WorkoutQuerying? = nil,
        stepsService: StepsQuerying? = nil,
        hrvService: HRVQuerying? = nil,
        healthKitManager: HealthKitManager = .shared
    ) {
        self.workoutService = workoutService ?? WorkoutQueryService(manager: healthKitManager)
        self.stepsService = stepsService ?? StepsQueryService(manager: healthKitManager)
        self.hrvService = hrvService ?? HRVQueryService(manager: healthKitManager)
        self.effortScoreService = EffortScoreService(manager: healthKitManager)
    }

    // MARK: - Loading

    func loadData(manualRecords: [ExerciseRecord], referenceDate: Date = Date()) async {
        guard !isLoading else { return }
        let requestID = beginLoadRequest()
        isLoading = true
        errorMessage = nil
        defer { finishLoadRequest(requestID) }

        // Let the detail screen commit its first frame before the heavier
        // training-volume aggregation work starts on the main actor.
        await Task.yield()
        guard !Task.isCancelled else { return }

        let snapshots = manualRecords.map { record in
            ManualExerciseSnapshot(
                date: record.date,
                exerciseType: record.exerciseType,
                categoryRawValue: ActivityCategory.strength.rawValue,
                equipmentRawValue: record.resolvedEquipmentRaw,
                duration: record.duration,
                calories: record.estimatedCalories ?? record.calories ?? 0,
                totalVolume: record.totalVolume,
                healthKitWorkoutID: record.healthKitWorkoutID
            )
        }
        let manualLoadSnapshots = manualRecords.map(makeExerciseSnapshot)

        let period = selectedPeriod
        let fetchDays = period.days * 2 // Current + previous period
        guard let bounds = TrainingVolumeAnalysisService.CalendarBounds.inclusiveDays(
            period: period, referenceDate: referenceDate
        ) else { return }
        let historyEnd = referenceDate
        let historyStart = bounds.previousStart
        let historySnapshots = snapshots.filter { $0.date >= historyStart && $0.date <= historyEnd }

        async let workoutsTask = safeWorkoutsFetch(start: historyStart, end: historyEnd)
        async let trainingLoadTask = safeTrainingLoadFetch(
            historyDays: fetchDays,
            manualLoadSnapshots: manualLoadSnapshots
        )

        let (workoutResult, loadResult) = await (workoutsTask, trainingLoadTask)
        let workouts = workoutResult.workouts

        guard isCurrentLoadRequest(requestID) else { return }

        let result = TrainingVolumeAnalysisService.analyze(
            workouts: workouts,
            manualRecords: snapshots,
            period: period, bounds: bounds
        )

        guard isCurrentLoadRequest(requestID) else { return }
        comparison = result
        isWorkoutHistoryComplete = !workoutResult.didFail
        chartDailyBreakdown = TrainingVolumeAnalysisService.buildHistoryDailyBreakdown(
            workouts: workouts,
            manualRecords: historySnapshots,
            start: historyStart,
            end: historyEnd, calendar: bounds.calendar
        )
        trainingLoadData = loadResult.data
        isTrainingLoadHistoryComplete = !loadResult.didFail
        rpeTrendData = Self.buildRPETrendData(from: manualRecords, historyDays: fetchDays)
    }

    // MARK: - Private

    private func triggerReload() {
        invalidateLoadRequests()
        comparison = nil
        chartDailyBreakdown = []
        isWorkoutHistoryComplete = false
        trainingLoadData = []
        isTrainingLoadHistoryComplete = false
        rpeTrendData = []
        isLoading = false
        // View will call loadData() via .task(id:)
    }

    private func beginLoadRequest() -> Int {
        loadRequestID += 1
        return loadRequestID
    }

    private func invalidateLoadRequests() {
        loadRequestID += 1
    }

    private func isCurrentLoadRequest(_ requestID: Int) -> Bool {
        requestID == loadRequestID && !Task.isCancelled
    }

    private func finishLoadRequest(_ requestID: Int) {
        if requestID == loadRequestID {
            isLoading = false
        }
    }

    private func safeWorkoutsFetch(start: Date, end: Date) async -> (workouts: [WorkoutSummary], didFail: Bool) {
        do {
            return (try await workoutService.fetchWorkouts(start: start, end: end), false)
        } catch {
            AppLogger.ui.error("Volume workouts fetch failed: \(error.localizedDescription)")
            return ([], true)
        }
    }

    private func safeTrainingLoadFetch(
        historyDays: Int,
        manualLoadSnapshots: [ExerciseRecordSnapshot]
    ) async -> (data: [TrainingLoadDataPoint], didFail: Bool) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        guard historyDays > 0,
              let start = calendar.date(byAdding: .day, value: -(historyDays - 1), to: today) else {
            return ([], true)
        }

        let workouts: [WorkoutSummary]
        do {
            workouts = try await workoutService.fetchWorkouts(start: start, end: Date())
        } catch {
            AppLogger.ui.error("Training load workout fetch failed: \(error.localizedDescription)")
            return (buildManualTrainingLoadHistory(
                historyDays: historyDays,
                manualLoadSnapshots: manualLoadSnapshots
            ), true)
        }

        let restingHR: Double?
        do {
            restingHR = try await hrvService.fetchLatestRestingHeartRate(withinDays: 30)?.value
        } catch {
            AppLogger.ui.error("Training load RHR fetch failed: \(error.localizedDescription)")
            restingHR = nil
        }

        if workouts.isEmpty {
            return (buildManualTrainingLoadHistory(
                historyDays: historyDays,
                manualLoadSnapshots: manualLoadSnapshots
            ), false)
        }

        return (buildWorkoutTrainingLoadHistory(
            historyDays: historyDays,
            workouts: workouts,
            restingHR: restingHR
        ), false)
    }

    private func buildWorkoutTrainingLoadHistory(
        historyDays: Int,
        workouts: [WorkoutSummary],
        restingHR: Double?
    ) -> [TrainingLoadDataPoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let maxHR: Double = 190

        var dailyWorkouts: [Date: [WorkoutSummary]] = [:]
        for workout in workouts {
            let dayStart = calendar.startOfDay(for: workout.date)
            dailyWorkouts[dayStart, default: []].append(workout)
        }

        var result: [TrainingLoadDataPoint] = []
        for dayOffset in (0..<historyDays).reversed() {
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

            result.append(TrainingLoadDataPoint(date: dayStart, load: dailyLoad, source: bestSource, isObserved: bestSource != nil))
        }

        return result
    }

    private func buildManualTrainingLoadHistory(
        historyDays: Int,
        manualLoadSnapshots: [ExerciseRecordSnapshot]
    ) -> [TrainingLoadDataPoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let fatigueService = FatigueCalculationService()

        var dailyLoads: [Date: Double] = [:]
        for snapshot in manualLoadSnapshots {
            let load = fatigueService.sessionLoad(from: snapshot)
            guard load.isFinite, !load.isNaN, load > 0 else { continue }
            let dayStart = calendar.startOfDay(for: snapshot.date)
            dailyLoads[dayStart, default: 0] += load
        }

        var result: [TrainingLoadDataPoint] = []
        for dayOffset in (0..<historyDays).reversed() {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }
            let dayStart = calendar.startOfDay(for: date)
            let load = dailyLoads[dayStart] ?? 0
            result.append(
                TrainingLoadDataPoint(
                    date: dayStart,
                    load: load,
                    source: load > 0 ? .rpe : nil
                )
            )
        }

        return result
    }

    // MARK: - RPE Trend

    static func buildRPETrendData(
        from records: [ExerciseRecord],
        historyDays: Int
    ) -> [RPETrendDataPoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        var dailyRPE: [Date: (sum: Double, count: Int)] = [:]
        for record in records {
            guard let rpe = record.rpe, rpe >= 1, rpe <= 10 else { continue }
            let dayStart = calendar.startOfDay(for: record.date)
            let existing = dailyRPE[dayStart, default: (sum: 0, count: 0)]
            dailyRPE[dayStart] = (sum: existing.sum + Double(rpe), count: existing.count + 1)
        }

        var result: [RPETrendDataPoint] = []
        for dayOffset in (0..<historyDays).reversed() {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }
            let dayStart = calendar.startOfDay(for: date)
            if let bucket = dailyRPE[dayStart] {
                let avg = bucket.sum / Double(bucket.count)
                result.append(RPETrendDataPoint(date: dayStart, averageRPE: avg, sessionCount: bucket.count))
            }
        }

        return result
    }

    private func makeExerciseSnapshot(from record: ExerciseRecord) -> ExerciseRecordSnapshot {
        let completedSets = record.completedSets
        let totalWeight = completedSets.trainingVolume()
        let totalReps = Swift.min(completedSets.compactMap(\.reps).reduce(0, +), 10_000)
        let durationMinutes = record.duration > 0 ? Swift.min(record.duration / 60.0, 480) : nil

        return ExerciseRecordSnapshot(
            date: record.date,
            exerciseDefinitionID: record.exerciseDefinitionID,
            exerciseName: record.exerciseType,
            primaryMuscles: record.primaryMuscles,
            secondaryMuscles: record.secondaryMuscles,
            completedSetCount: completedSets.count,
            totalWeight: totalWeight,
            totalReps: totalReps > 0 ? totalReps : nil,
            durationMinutes: durationMinutes,
            distanceKm: nil
        )
    }
}

// MARK: - RPE Trend Data Point

struct RPETrendDataPoint: Identifiable, Sendable, Equatable {
    var id: Date { date }
    let date: Date
    let averageRPE: Double
    let sessionCount: Int
}
