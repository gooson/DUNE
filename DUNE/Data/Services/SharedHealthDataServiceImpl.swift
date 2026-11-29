import Foundation

actor SharedHealthDataServiceImpl: SharedHealthDataService {
    private struct FetchResult<Value: Sendable>: Sendable {
        let value: Value
        let failed: Bool
    }

    private let hrvService: HRVQuerying
    private let sleepService: SleepQuerying
    private let stepsService: StepsQuerying
    private let workoutService: WorkoutQuerying
    private let bodyService: BodyCompositionQuerying
    private let conditionScoreUseCase: ConditionScoreCalculating
    private let cacheTTL: TimeInterval
    private let nowProvider: @Sendable () -> Date

    private var cachedSnapshot: SharedHealthSnapshot?
    private var cacheExpiresAt: Date?
    private var inFlightTask: Task<SharedHealthSnapshot, Never>?
    private var cacheGeneration = 0

    init(
        healthKitManager: HealthKitManager = .shared,
        hrvService: HRVQuerying? = nil,
        sleepService: SleepQuerying? = nil,
        stepsService: StepsQuerying? = nil,
        workoutService: WorkoutQuerying? = nil,
        bodyService: BodyCompositionQuerying? = nil,
        conditionScoreUseCase: ConditionScoreCalculating = CalculateConditionScoreUseCase(),
        cacheTTL: TimeInterval = 300,
        nowProvider: @escaping @Sendable () -> Date = Date.init
    ) {
        self.hrvService = hrvService ?? HRVQueryService(manager: healthKitManager)
        self.sleepService = sleepService ?? SleepQueryService(manager: healthKitManager)
        self.stepsService = stepsService ?? StepsQueryService(manager: healthKitManager)
        self.workoutService = workoutService ?? WorkoutQueryService(manager: healthKitManager)
        self.bodyService = bodyService ?? BodyCompositionQueryService(manager: healthKitManager)
        self.conditionScoreUseCase = conditionScoreUseCase
        self.cacheTTL = cacheTTL
        self.nowProvider = nowProvider
    }

    func fetchSnapshot() async -> SharedHealthSnapshot {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.sharedHealthSnapshot
        }
        let now = nowProvider()

        if let cachedSnapshot,
           let cacheExpiresAt,
           now < cacheExpiresAt {
            return cachedSnapshot
        }

        if let inFlightTask {
            return await inFlightTask.value
        }

        let generation = cacheGeneration
        let task = Task { [self] in
            await buildSnapshot(referenceDate: now)
        }
        inFlightTask = task

        let snapshot = await task.value
        if generation == cacheGeneration {
            cachedSnapshot = snapshot
            cacheExpiresAt = nowProvider().addingTimeInterval(cacheTTL)
            inFlightTask = nil
        }

        return snapshot
    }

    func invalidateCache() async {
        cacheGeneration += 1
        cachedSnapshot = nil
        cacheExpiresAt = nil
        inFlightTask = nil
    }

    private func buildSnapshot(referenceDate: Date) async -> SharedHealthSnapshot {
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: referenceDate) ?? referenceDate
        let rhrCollectionStart = calendar.date(byAdding: .day, value: -60, to: referenceDate) ?? referenceDate

        let sleepDailyStart = calendar.date(byAdding: .day, value: -14, to: referenceDate) ?? referenceDate
        let sleepDailyEnd = calendar.date(byAdding: .day, value: 1, to: referenceDate) ?? referenceDate

        async let hrvSamplesTask = fetch(
            source: .hrvSamples,
            defaultValue: [HRVSample]()
        ) {
            try await hrvService.fetchHRVSamples(days: 60)
        }

        async let todayRHRTask = fetch(
            source: .todayRHR,
            defaultValue: Optional<Double>.none
        ) {
            try await hrvService.fetchRestingHeartRate(for: referenceDate)
        }

        async let yesterdayRHRTask = fetch(
            source: .yesterdayRHR,
            defaultValue: Optional<Double>.none
        ) {
            try await hrvService.fetchRestingHeartRate(for: yesterday)
        }

        async let latestRHRTask = fetch(
            source: .latestRHR,
            defaultValue: Optional<(value: Double, date: Date)>.none
        ) {
            try await hrvService.fetchLatestRestingHeartRate(withinCalendarDays: 7)
        }

        async let rhrCollectionTask = fetch(
            source: .rhrCollection,
            defaultValue: [(date: Date, min: Double, max: Double, average: Double)]()
        ) {
            try await hrvService.fetchRHRCollection(
                start: rhrCollectionStart,
                end: referenceDate,
                interval: DateComponents(day: 1)
            )
        }

        async let todaySleepStagesTask = fetch(
            source: .todaySleepStages,
            defaultValue: [SleepStage]()
        ) {
            try await sleepService.fetchSleepStages(for: referenceDate)
        }

        async let yesterdaySleepStagesTask = fetch(
            source: .yesterdaySleepStages,
            defaultValue: [SleepStage]()
        ) {
            try await sleepService.fetchSleepStages(for: yesterday)
        }

        async let latestSleepStagesTask = fetch(
            source: .latestSleepStages,
            defaultValue: Optional<(stages: [SleepStage], date: Date)>.none
        ) {
            try await sleepService.fetchLatestSleepStages(withinDays: 7)
        }

        async let sleepDailyDurationsTask = fetch(
            source: .sleepDailyDurations,
            defaultValue: [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])]()
        ) {
            try await sleepService.fetchDailySleepDurations(start: sleepDailyStart, end: sleepDailyEnd)
        }

        async let todayStepsTask = fetch(
            source: .todaySteps,
            defaultValue: Optional<Double>.none
        ) {
            try await stepsService.fetchSteps(for: referenceDate)
        }

        async let todayExerciseTask = fetch(
            source: .todayExercise,
            defaultValue: (today: Optional<Double>.none, recent: Optional<(minutes: Double, date: Date)>.none)
        ) {
            let workouts = try await workoutService.fetchWorkouts(days: 7)
            let todayWorkouts = workouts.filter { calendar.isDate($0.date, inSameDayAs: referenceDate) }
            let todayMinutes = todayWorkouts.reduce(0.0) { $0 + $1.duration / 60.0 }
            let todayResult: Double? = todayMinutes > 0 ? todayMinutes : nil

            // Find most recent exercise if not today
            var recentResult: (minutes: Double, date: Date)?
            if todayResult == nil, let latest = workouts.first {
                recentResult = (minutes: latest.duration / 60.0, date: latest.date)
            }
            return (today: todayResult, recent: recentResult)
        }

        async let latestWeightTask = fetch(
            source: .latestWeight,
            defaultValue: Optional<(value: Double, date: Date)>.none
        ) {
            // Check today first, then historical (fetchLatestWeight excludes today)
            let todaySamples = try await bodyService.fetchWeight(
                start: calendar.startOfDay(for: referenceDate),
                end: calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: referenceDate)) ?? referenceDate
            )
            if let latest = todaySamples.first, latest.value > 0, latest.value < 500 {
                return (value: latest.value, date: latest.date)
            }
            return try await bodyService.fetchLatestWeight(withinDays: 30)
        }

        async let latestBMITask = fetch(
            source: .latestBMI,
            defaultValue: Optional<(value: Double, date: Date)>.none
        ) {
            // Check today first, then historical (fetchLatestBMI excludes today)
            if let todayBMI = try await bodyService.fetchBMI(for: referenceDate),
               todayBMI > 0, todayBMI < 100 {
                return (value: todayBMI, date: referenceDate)
            }
            return try await bodyService.fetchLatestBMI(withinDays: 30)
        }

        let hrvSamplesResult = await hrvSamplesTask
        let todayRHRResult = await todayRHRTask
        let yesterdayRHRResult = await yesterdayRHRTask
        let latestRHRResult = await latestRHRTask
        let rhrCollectionResult = await rhrCollectionTask
        let todaySleepStagesResult = await todaySleepStagesTask
        let yesterdaySleepStagesResult = await yesterdaySleepStagesTask
        let latestSleepStagesResult = await latestSleepStagesTask
        let sleepDailyDurationsResult = await sleepDailyDurationsTask
        let todayStepsResult = await todayStepsTask
        let todayExerciseResult = await todayExerciseTask
        let latestWeightResult = await latestWeightTask
        let latestBMIResult = await latestBMITask

        let conditionResult = computeCondition(
            hrvSamples: hrvSamplesResult.value,
            todayRHR: todayRHRResult.value,
            yesterdayRHR: yesterdayRHRResult.value,
            latestRHR: latestRHRResult.value,
            rhrCollection: rhrCollectionResult.value,
            referenceDate: referenceDate
        )

        // Cache baselines for background notification evaluation
        cacheNotificationBaselines(
            hrvSamples: hrvSamplesResult.value,
            rhrCollection: rhrCollectionResult.value,
            sleepDailyDurations: sleepDailyDurationsResult.value,
            referenceDate: referenceDate
        )

        var failedSources: Set<SharedHealthSnapshot.Source> = []
        let failureInputs: [(SharedHealthSnapshot.Source, Bool)] = [
            (.hrvSamples, hrvSamplesResult.failed),
            (.todayRHR, todayRHRResult.failed),
            (.yesterdayRHR, yesterdayRHRResult.failed),
            (.latestRHR, latestRHRResult.failed),
            (.rhrCollection, rhrCollectionResult.failed),
            (.todaySleepStages, todaySleepStagesResult.failed),
            (.yesterdaySleepStages, yesterdaySleepStagesResult.failed),
            (.latestSleepStages, latestSleepStagesResult.failed),
            (.sleepDailyDurations, sleepDailyDurationsResult.failed),
            (.todaySteps, todayStepsResult.failed),
            (.todayExercise, todayExerciseResult.failed),
            (.latestWeight, latestWeightResult.failed),
            (.latestBMI, latestBMIResult.failed)
        ]
        for (source, failed) in failureInputs where failed {
            failedSources.insert(source)
        }

        let exerciseToday = todayExerciseResult.value.today
        let exerciseRecent = todayExerciseResult.value.recent

        AppLogger.data.info("""
            [SharedHealthDataService] Snapshot built — \
            steps: \(todayStepsResult.value.map { String(format: "%.0f", $0) } ?? "nil", privacy: .public), \
            exerciseToday: \(exerciseToday.map { String(format: "%.1fmin", $0) } ?? "nil", privacy: .public), \
            exerciseRecent: \(exerciseRecent.map { String(format: "%.1fmin", $0.minutes) } ?? "nil", privacy: .public), \
            weight: \(latestWeightResult.value.map { String(format: "%.1fkg", $0.value) } ?? "nil", privacy: .public), \
            bmi: \(latestBMIResult.value.map { String(format: "%.1f", $0.value) } ?? "nil", privacy: .public), \
            sleepDays: \(sleepDailyDurationsResult.value.count, privacy: .public), \
            failed: \(failedSources.map(\.rawValue).sorted(), privacy: .public)
            """)

        return SharedHealthSnapshot(
            hrvSamples: hrvSamplesResult.value,
            todayRHR: todayRHRResult.value,
            yesterdayRHR: yesterdayRHRResult.value,
            latestRHR: latestRHRResult.value.map {
                SharedHealthSnapshot.RHRSample(value: $0.value, date: $0.date)
            },
            rhrCollection: rhrCollectionResult.value,
            todaySleepStages: todaySleepStagesResult.value,
            yesterdaySleepStages: yesterdaySleepStagesResult.value,
            latestSleepStages: latestSleepStagesResult.value.map {
                SharedHealthSnapshot.SleepStagesSample(stages: $0.stages, date: $0.date)
            },
            sleepDailyDurations: sleepDailyDurationsResult.value.map {
                SharedHealthSnapshot.SleepDailyDuration(
                    date: $0.date,
                    totalMinutes: $0.totalMinutes,
                    stageBreakdown: $0.stageBreakdown
                )
            },
            todaySteps: todayStepsResult.value,
            todayExerciseMinutes: exerciseToday,
            recentExercise: exerciseRecent.map {
                SharedHealthSnapshot.ExerciseSample(minutes: $0.minutes, date: $0.date, isHistorical: true)
            },
            latestWeight: latestWeightResult.value.map {
                SharedHealthSnapshot.WeightSample(value: $0.value, date: $0.date)
            },
            latestBMI: latestBMIResult.value.map {
                SharedHealthSnapshot.BMISample(value: $0.value, date: $0.date)
            },
            conditionScore: conditionResult.score,
            baselineStatus: conditionResult.baselineStatus,
            recentConditionScores: conditionResult.recentScores,
            failedSources: failedSources,
            fetchedAt: referenceDate
        )
    }

    private func fetch<Value: Sendable>(
        source: SharedHealthSnapshot.Source,
        defaultValue: Value,
        operation: () async throws -> Value
    ) async -> FetchResult<Value> {
        do {
            return FetchResult(value: try await operation(), failed: false)
        } catch {
            AppLogger.ui.error("SharedHealthDataService \(source.rawValue) fetch failed: \(error.localizedDescription)")
            return FetchResult(value: defaultValue, failed: true)
        }
    }

    private func computeCondition(
        hrvSamples: [HRVSample],
        todayRHR: Double?,
        yesterdayRHR: Double?,
        latestRHR: (value: Double, date: Date)?,
        rhrCollection: [(date: Date, min: Double, max: Double, average: Double)],
        referenceDate: Date
    ) -> (score: ConditionScore?, baselineStatus: BaselineStatus?, recentScores: [ConditionScore]) {
        let calendar = Calendar.current
        let startOfRef = calendar.startOfDay(for: referenceDate)
        let conditionWindowStart = calendar.date(
            byAdding: .day,
            value: -CalculateConditionScoreUseCase.conditionWindowDays,
            to: startOfRef
        ) ?? startOfRef
        let conditionSamples = hrvSamples.filter { $0.date >= conditionWindowStart }

        // Only use actual today's RHR for condition change comparison.
        // Historical RHR fallback would compare non-adjacent days (Correction #24)
        // Effective RHR for display: today's if available, otherwise latest within 7 days
        let effectiveRHR: Double?
        let effectiveRHRDate: Date?
        if let todayRHR {
            effectiveRHR = todayRHR
            effectiveRHRDate = referenceDate
        } else if let latestRHR {
            effectiveRHR = latestRHR.value
            effectiveRHRDate = latestRHR.date
        } else {
            effectiveRHR = nil
            effectiveRHRDate = nil
        }

        let output = conditionScoreUseCase.execute(
            input: .init(
                hrvSamples: conditionSamples,
                rhrDailyAverages: makeRHRDailyAverages(from: rhrCollection),
                todayRHR: todayRHR,
                yesterdayRHR: yesterdayRHR,
                displayRHR: effectiveRHR,
                displayRHRDate: effectiveRHRDate
            )
        )

        let recentScores = buildRecentScores(
            from: hrvSamples,
            rhrCollection: rhrCollection,
            referenceDate: referenceDate
        )

        return (score: output.score, baselineStatus: output.baselineStatus, recentScores: recentScores)
    }

    // MARK: - Notification Baseline Caching

    /// Caches 7-day daily averages for HRV and RHR so the background evaluator
    /// can compare new values without running expensive queries.
    private func cacheNotificationBaselines(
        hrvSamples: [HRVSample],
        rhrCollection: [(date: Date, min: Double, max: Double, average: Double)],
        sleepDailyDurations: [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])],
        referenceDate: Date
    ) {
        let calendar = Calendar.current

        // HRV: compute 7-day daily averages (excluding today)
        let hrvAverages: [Double] = (1...7).compactMap { dayOffset in
            guard let dayStart = calendar.date(byAdding: .day, value: -dayOffset, to: calendar.startOfDay(for: referenceDate)),
                  let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
            let daySamples = hrvSamples.filter { $0.date >= dayStart && $0.date < dayEnd }
            guard !daySamples.isEmpty else { return nil }
            return daySamples.map(\.value).reduce(0, +) / Double(daySamples.count)
        }
        if hrvAverages.count >= 7 {
            BackgroundNotificationEvaluator.cacheBaseline(for: .hrvAnomaly, values: hrvAverages)
        }

        // RHR: extract daily averages from rhrCollection (excluding today)
        let todayStart = calendar.startOfDay(for: referenceDate)
        let rhrAverages = rhrCollection
            .filter { calendar.startOfDay(for: $0.date) < todayStart }
            .suffix(7)
            .map(\.average)
        if rhrAverages.count >= 7 {
            BackgroundNotificationEvaluator.cacheBaseline(for: .rhrAnomaly, values: Array(rhrAverages))
        }

        let sleepDurations = sleepDailyDurations.map(CalculateSleepDeficitUseCase.Input.DayDuration.init(from:))
        if !sleepDurations.isEmpty {
            BackgroundNotificationEvaluator.cacheSleepDurations(sleepDurations)
        }
    }

    private func buildRecentScores(
        from samples: [HRVSample],
        rhrCollection: [(date: Date, min: Double, max: Double, average: Double)],
        referenceDate: Date
    ) -> [ConditionScore] {
        let calendar = Calendar.current
        let rhrDailyAverages = makeRHRDailyAverages(from: rhrCollection)

        return (0..<7).compactMap { dayOffset in
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: referenceDate),
                  let nextDay = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date)) else {
                return nil
            }

            let relevantSamples = samples.filter { $0.date < nextDay }
            let relevantRHR = rhrDailyAverages.filter { $0.date < nextDay }
            let input = CalculateConditionScoreUseCase.Input(
                hrvSamples: relevantSamples,
                rhrDailyAverages: relevantRHR,
                todayRHR: nil,
                yesterdayRHR: nil
            )
            guard let score = conditionScoreUseCase.execute(input: input).score else { return nil }

            return ConditionScore(
                score: score.score,
                date: calendar.startOfDay(for: date),
                contributions: score.contributions
            )
        }
    }

    private func makeRHRDailyAverages(
        from collection: [(date: Date, min: Double, max: Double, average: Double)]
    ) -> [CalculateConditionScoreUseCase.Input.RHRDailyAverage] {
        collection
            .filter { $0.average > 0 && $0.average.isFinite }
            .map { .init(date: $0.date, value: $0.average) }
            .sorted { $0.date < $1.date }
    }
}
