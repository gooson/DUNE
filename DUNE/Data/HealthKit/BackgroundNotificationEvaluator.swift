import Foundation
import HealthKit

struct StepGoalResolver {
    let stepsService: StepsQuerying

    func evaluate(from samples: [HKSample], now: Date = Date()) async -> HealthInsight? {
        guard let total = await resolveTotal(from: samples, now: now) else { return nil }
        return EvaluateHealthInsightUseCase.evaluateStepGoal(todaySteps: total, now: now)
    }

    func resolveTotal(from samples: [HKSample], now: Date) async -> Double? {
        let hasNewSteps = samples
            .compactMap { $0 as? HKQuantitySample }
            .contains { $0.quantity.doubleValue(for: .count()) > 0 }
        guard hasNewSteps else { return nil }

        do {
            guard let total = try await stepsService.fetchSteps(for: now), total > 0 else {
                return nil
            }
            return total
        } catch {
            AppLogger.notification.error("[BGEvaluator] Failed to resolve today's step total: \(error.localizedDescription)")
            return nil
        }
    }
}

/// Sleep observer events trigger a full-night query, never a sum of anchor deltas.
struct SleepNotificationResolver {
    let sleepService: SleepQuerying

    func evaluate(
        now: Date = Date(),
        cachedDurations: [CalculateSleepDeficitUseCase.Input.DayDuration] = []
    ) async -> HealthInsight? {
        do {
            guard let summary = try await sleepService.fetchLastNightSleepSummary(for: now),
                  summary.totalSleepMinutes.isFinite,
                  summary.totalSleepMinutes > 0 else { return nil }

            if !cachedDurations.isEmpty {
                let calendar = Calendar.current
                let today = calendar.startOfDay(for: now)
                var durationsByDay = Dictionary(
                    cachedDurations.map { (calendar.startOfDay(for: $0.date), $0) },
                    uniquingKeysWith: { _, latest in latest }
                )
                durationsByDay[today] = .init(date: today, totalMinutes: summary.totalSleepMinutes)
                let durations = durationsByDay.values.sorted { $0.date < $1.date }
                let cutoff = calendar.date(byAdding: .day, value: -14, to: today) ?? today
                let analysis = CalculateSleepDeficitUseCase().execute(input: .init(
                    recentDurations: durations.filter { $0.date >= cutoff },
                    longTermDurations: durations
                ))
                if let debt = EvaluateHealthInsightUseCase.evaluateSleepDebt(analysis: analysis, now: now, calendar: calendar) {
                    return debt
                }
            }
            let calendar = Calendar.current
            let previousNight = calendar.date(byAdding: .day, value: -1, to: now).flatMap { date in
                cachedDurations.last(where: { calendar.isDate($0.date, inSameDayAs: date) })?.totalMinutes
            }
            return EvaluateHealthInsightUseCase.evaluateSleepComplete(
                totalMinutes: summary.totalSleepMinutes, previousNightMinutes: previousNight, now: now
            )
        } catch {
            AppLogger.notification.error("[BGEvaluator] Failed to resolve last night's sleep: \(error.localizedDescription)")
            return nil
        }
    }
}

/// Bridges HealthKit observer callbacks to the notification system.
/// When an HKObserverQuery fires, fetches new samples via anchored query,
/// evaluates them for insights, and sends local notifications if criteria are met.
///
/// Designed for background execution (~30 second time limit).
final class BackgroundNotificationEvaluator: Sendable {

    private let store: HKHealthStore
    private let notificationService: NotificationService
    private let settingsStore: NotificationSettingsStore
    private let throttleStore: NotificationThrottleStore
    private let anchorStore: HealthKitAnchorStore
    private let stepGoalResolver: StepGoalResolver
    private let sleepResolver: SleepNotificationResolver
    private let trendResolver: HealthTrendNotificationResolver
    private let nightlyHRVResolver: NightlyHRVNotificationResolver
#if os(iOS)
    private let dailyGoalCoordinator: DailyGoalNotificationCoordinator
#endif

    init(
        store: HKHealthStore,
        notificationService: NotificationService,
        settingsStore: NotificationSettingsStore = .shared,
        throttleStore: NotificationThrottleStore = .shared,
        anchorStore: HealthKitAnchorStore = .shared,
        stepsService: StepsQuerying? = nil,
        sleepService: SleepQuerying? = nil,
        healthKitManager: HealthKitManager = .shared,
        nightlyHRVQuery: (any NightlyHRVQuerying)? = nil,
        trendQuery: (any HealthTrendQuerying)? = nil,
        trendSettings: HealthTrendSettingsStore = .shared,
        recordTrendInbox: @escaping @Sendable (HealthInsight) -> Void = { _ in }
    ) {
        self.trendResolver = HealthTrendNotificationResolver(query: trendQuery ?? HealthTrendQueryService(manager: healthKitManager), settings: trendSettings, throttle: throttleStore, delivery: notificationService, recordInbox: recordTrendInbox)
        self.store = store
        self.notificationService = notificationService
        self.settingsStore = settingsStore
        self.throttleStore = throttleStore
        self.anchorStore = anchorStore
        self.sleepResolver = SleepNotificationResolver(
            sleepService: sleepService ?? SleepQueryService(manager: healthKitManager)
        )
        let resolvedStepsService = stepsService ?? StepsQueryService(manager: healthKitManager)
        self.stepGoalResolver = StepGoalResolver(stepsService: resolvedStepsService)
#if os(iOS)
        self.dailyGoalCoordinator = DailyGoalNotificationCoordinator(
            delivery: notificationService, stepsService: resolvedStepsService,
            settings: settingsStore, throttle: throttleStore
        )
#endif
        self.nightlyHRVResolver = NightlyHRVNotificationResolver(
            query: nightlyHRVQuery ?? NightlyHRVQueryService(manager: healthKitManager),
            settings: settingsStore,
            throttle: throttleStore,
            delivery: notificationService
        )
    }

    private static let mergedBodyCompositionNotificationID = "com.dune.bodyComposition.merged"

    /// Rechecks all opt-in metrics at launch/foreground, independently of legacy HRV settings.
    func recheckHealthNotifications(now: Date = Date()) async {
        await trendResolver.evaluate(now: now)
        await nightlyHRVResolver.evaluate(now: now)
    }

    /// Observer callbacks query only the changed metric; foreground catches all missed updates.
    func evaluateAndNotify(sampleType: HKSampleType, now: Date = Date()) async {
        let trendMetric: HealthTrendMetric? = switch sampleType {
        case HKQuantityType(.heartRateVariabilitySDNN): .hrv
        case HKQuantityType(.restingHeartRate): .restingHeartRate
        case HKCategoryType(.sleepAnalysis): .sleep
        case HKQuantityType(.stepCount): .steps
        case HKQuantityType(.bodyMass): .weight
        default: nil
        }
        if let trendMetric { await trendResolver.evaluate(now: now, metrics: [trendMetric]) }
        if sampleType == HKQuantityType(.heartRateVariabilitySDNN) {
            await nightlyHRVResolver.evaluate(now: now)
            return
        }
        if sampleType == HKCategoryType(.sleepAnalysis) {
            async let hrv: Void = nightlyHRVResolver.evaluate(now: now)
            await evaluateOtherNotification(sampleType: sampleType, now: now)
            await hrv
            return
        }
        await evaluateOtherNotification(sampleType: sampleType, now: now)
    }

    private func evaluateOtherNotification(sampleType: HKSampleType, now: Date) async {
        let insightType = mapToInsightType(sampleType)
        guard let insightType else { return }

#if os(iOS)
        if insightType == .stepGoal {
            guard settingsStore.isEnabled(for: .stepGoal) || settingsStore.isEnabled(for: .waterGoal) else { return }
            let samples = await fetchNewSamples(for: sampleType)
            guard let total = await stepGoalResolver.resolveTotal(from: samples, now: now) else { return }
            await dailyGoalCoordinator.evaluateWithWater(now: now, steps: total)
            return
        }
#endif

        // Check user preference
        guard settingsStore.isEnabled(for: insightType) else { return }

        // Check throttle
        guard throttleStore.canSend(for: insightType) else { return }

        let insight: HealthInsight?
        if sampleType == HKCategoryType(.sleepAnalysis) {
            // A sleep night spans midnight and may arrive in several batches.
            // Re-query even when the anchored delta is empty (e.g. deletion/correction).
            insight = await sleepResolver.evaluate(now: now, cachedDurations: loadCachedSleepDurations())
        } else {
            let samples = await fetchNewSamples(for: sampleType)
            guard !samples.isEmpty else { return }
            insight = await evaluate(samples: samples, sampleType: sampleType, insightType: insightType, now: now)
        }
        guard let insight else { return }

        // Body composition types: atomically buffer + build merged notification
        if isBodyCompositionType(insightType) {
            await sendMergedBodyCompositionNotification(latestInsight: insight)
            return
        }

        guard throttleStore.shouldSendAndRecord(insight: insight) else { return }
        await notificationService.send(insight)
    }

    private func isBodyCompositionType(_ type: HealthInsight.InsightType) -> Bool {
        switch type {
        case .weightUpdate, .bodyFatUpdate, .bmiUpdate: true
        default: false
        }
    }

    private func sendMergedBodyCompositionNotification(latestInsight: HealthInsight) async {
        // Buffer the value immediately
        throttleStore.bufferBodyCompositionValue(
            type: latestInsight.type,
            formattedValue: latestInsight.body,
            title: latestInsight.title
        )

        // Debounce: wait for sibling body composition values (weight/bodyFat/BMI)
        // to arrive from concurrent HKObserverQuery callbacks before sending.
        // Sleep duration must be less than the debounce guard window.
        let sleepDuration = max(throttleStore.bodyCompositionDebounceSeconds - 1, 1)
        try? await Task.sleep(for: .seconds(sleepDuration))

        // Atomically claim the send slot and build merged body.
        // Only one concurrent caller wins; others get nil.
        guard let merged = throttleStore.claimMergedBodyComposition() else { return }

        let title: String
        if let individualTitle = merged.title {
            title = individualTitle
        } else if merged.count > 1 {
            title = AdaptiveNotificationCopy.choose(
                String(localized: "Today's body composition"),
                alternatives: [String(localized: "\(merged.count) new body measurements")],
                on: latestInsight.date,
                calendar: throttleStore.calendar
            )
        } else {
            title = String(localized: "Body Composition Update")
        }
        let mergedInsight = HealthInsight(
            type: merged.insightType,
            title: title,
            body: merged.body,
            severity: latestInsight.severity,
            date: latestInsight.date,
            route: latestInsight.route
        )

        await notificationService.send(mergedInsight, replacingIdentifier: Self.mergedBodyCompositionNotificationID)
    }

    // MARK: - Anchored Query

    private func fetchNewSamples(for sampleType: HKSampleType) async -> [HKSample] {
        let anchor = anchorStore.anchor(for: sampleType)

        // Limit to today only to avoid processing old data on first launch
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())
        let predicate = HKQuery.predicateForSamples(withStart: startOfDay, end: nil, options: .strictStartDate)

        return await withCheckedContinuation { continuation in
            let query = HKAnchoredObjectQuery(
                type: sampleType,
                predicate: predicate,
                anchor: anchor,
                limit: HKObjectQueryNoLimit
            ) { [anchorStore] _, added, _, newAnchor, error in
                if let error {
                    AppLogger.notification.error("[BGEvaluator] Anchor query failed for \(sampleType.identifier): \(error.localizedDescription)")
                    continuation.resume(returning: [])
                    return
                }

                if let newAnchor {
                    anchorStore.saveAnchor(newAnchor, for: sampleType)
                }

                continuation.resume(returning: added ?? [])
            }

            store.execute(query)
        }
    }

    // MARK: - Evaluation Dispatch

    private func evaluate(
        samples: [HKSample],
        sampleType: HKSampleType,
        insightType: HealthInsight.InsightType,
        now: Date
    ) async -> HealthInsight? {
        switch insightType {
        case .rhrAnomaly:
            return evaluateRHRSamples(samples, now: now)
        case .sleepComplete, .sleepDebt:
            return await sleepResolver.evaluate(now: now, cachedDurations: loadCachedSleepDurations())
        case .stepGoal:
            return await stepGoalResolver.evaluate(from: samples, now: now)
        case .weightUpdate:
            return evaluateWeightSamples(samples, now: now)
        case .bodyFatUpdate:
            return evaluateBodyFatSamples(samples, now: now)
        case .bmiUpdate:
            return evaluateBMISamples(samples, now: now)
        case .workoutPR:
            return evaluateWorkoutSamples(samples)
        case .hrvAnomaly, .lifeChecklistReminder, .postureReminder, .dailyDigest, .healthTrend, .waterGoal:
            return nil
        }
    }

    // MARK: - Type-specific Evaluation

    private func evaluateRHRSamples(_ samples: [HKSample], now: Date) -> HealthInsight? {
        guard let latest = samples.compactMap({ $0 as? HKQuantitySample }).last else { return nil }
        let value = latest.quantity.doubleValue(for: .count().unitDivided(by: .minute()))
        guard value >= 20, value <= 300 else { return nil }

        let baseline = loadCachedBaseline(for: .rhrAnomaly)
        guard !baseline.isEmpty else { return nil }

        return EvaluateHealthInsightUseCase.evaluateRHR(
            todayValue: value,
            recentDailyAverages: baseline,
            now: now
        )
    }

    private func evaluateWeightSamples(_ samples: [HKSample], now: Date) -> HealthInsight? {
        guard let latest = samples.compactMap({ $0 as? HKQuantitySample }).last else { return nil }
        let value = latest.quantity.doubleValue(for: .gramUnit(with: .kilo))
        let previous = loadCachedPreviousWeight()

        // Cache current weight for next delta comparison
        Self.cachePreviousWeight(value)

        return EvaluateHealthInsightUseCase.evaluateWeight(newValue: value, previousValue: previous, now: now)
    }

    private func evaluateBodyFatSamples(_ samples: [HKSample], now: Date) -> HealthInsight? {
        guard let latest = samples.compactMap({ $0 as? HKQuantitySample }).last else { return nil }
        let value = latest.quantity.doubleValue(for: .percent()) * 100.0
        return EvaluateHealthInsightUseCase.evaluateBodyFat(newValue: value, now: now)
    }

    private func evaluateBMISamples(_ samples: [HKSample], now: Date) -> HealthInsight? {
        guard let latest = samples.compactMap({ $0 as? HKQuantitySample }).last else { return nil }
        let value = latest.quantity.doubleValue(for: .count())
        return EvaluateHealthInsightUseCase.evaluateBMI(newValue: value, now: now)
    }

    private func evaluateWorkoutSamples(_ samples: [HKSample]) -> HealthInsight? {
        guard let workout = samples.compactMap({ $0 as? HKWorkout }).last else { return nil }

        let summary = buildWorkoutSummary(from: workout)
        let update = PersonalRecordStore.shared.updateIfNewRecordsWithPrevious(summary)
        let rewardOutcome = PersonalRecordStore.shared.evaluateReward(
            for: summary,
            newPRTypes: update.newTypes,
            previousRecords: update.previous
        )
        guard let representativeEvent = rewardOutcome.representativeEvent else {
            return nil
        }

        return EvaluateHealthInsightUseCase.evaluateWorkoutReward(
            activityName: summary.activityType.typeName,
            representativeEvent: representativeEvent,
            unlockedBadges: rewardOutcome.unlockedBadges,
            celebration: rewardOutcome.celebration
        )
    }

    // MARK: - Workout Summary Helpers

    private func buildWorkoutSummary(from workout: HKWorkout) -> WorkoutSummary {
        let activityType = WorkoutActivityType(healthKit: workout.workoutActivityType)
        let calories = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
            .sumQuantity()?.doubleValue(for: .kilocalorie())
        let distance = extractDistance(workout)
        let pace = extractPace(workout, distance: distance, activityType: activityType)
        let stepCount = workout.statistics(for: HKQuantityType(.stepCount))?
            .sumQuantity()?.doubleValue(for: .count())
        let hrStats = workout.statistics(for: HKQuantityType(.heartRate))
        let hrAvg = validHR(hrStats?.averageQuantity()?.doubleValue(for: .count().unitDivided(by: .minute())))
        let hrMax = validHR(hrStats?.maximumQuantity()?.doubleValue(for: .count().unitDivided(by: .minute())))
        let hrMin = validHR(hrStats?.minimumQuantity()?.doubleValue(for: .count().unitDivided(by: .minute())))
        let elevation = extractElevation(workout.metadata)
        let milestone = activityType.milestoneAchievement(
            distanceMeters: distance,
            stepCount: stepCount,
            durationSeconds: workout.duration
        )

        return WorkoutSummary(
            id: workout.uuid.uuidString,
            type: HealthKitWorkoutTitle.resolveTitle(
                metadata: workout.metadata,
                activityType: activityType
            ),
            activityType: activityType,
            duration: workout.duration,
            calories: calories,
            distance: distance,
            date: workout.startDate,
            isFromThisApp: WorkoutSourceClassifier.isFromAppFamily(
                sourceBundleIdentifier: workout.sourceRevision.source.bundleIdentifier
            ),
            heartRateAvg: hrAvg,
            heartRateMax: hrMax,
            heartRateMin: hrMin,
            averagePace: pace,
            elevationAscended: elevation,
            stepCount: stepCount,
            milestoneDistance: milestone.flatMap { achievement in
                guard achievement.metric == .distanceMeters else { return nil }
                return MilestoneDistance.detect(from: distance)
            }
        )
    }

    private func extractDistance(_ workout: HKWorkout) -> Double? {
        if let distance = workout.statistics(for: HKQuantityType(.distanceWalkingRunning))?
            .sumQuantity()?.doubleValue(for: .meter()),
           distance > 0,
           distance.isFinite,
           distance < 500_000 {
            return distance
        }

        if let distance = workout.statistics(for: HKQuantityType(.distanceCycling))?
            .sumQuantity()?.doubleValue(for: .meter()),
           distance > 0,
           distance.isFinite,
           distance < 500_000 {
            return distance
        }

        if let distance = workout.statistics(for: HKQuantityType(.distanceSwimming))?
            .sumQuantity()?.doubleValue(for: .meter()),
           distance > 0,
           distance.isFinite,
           distance < 500_000 {
            return distance
        }

        return nil
    }

    private func extractPace(
        _ workout: HKWorkout,
        distance: Double?,
        activityType: WorkoutActivityType
    ) -> Double? {
        if let speed = workout.statistics(for: HKQuantityType(.runningSpeed))?
            .averageQuantity()?.doubleValue(for: .meter().unitDivided(by: .second())),
           speed > 0,
           speed.isFinite {
            let pace = 1000.0 / speed
            if pace >= 60, pace <= 3600, pace.isFinite {
                return pace
            }
        }

        if activityType.isDistanceBased,
           let distance,
           distance > 0,
           workout.duration > 0,
           workout.duration.isFinite {
            let speed = distance / workout.duration
            guard speed > 0, speed.isFinite else { return nil }
            let pace = 1000.0 / speed
            guard pace >= 60, pace <= 3600, pace.isFinite else { return nil }
            return pace
        }

        return nil
    }

    private func extractElevation(_ metadata: [String: Any]?) -> Double? {
        guard let quantity = metadata?[HKMetadataKeyElevationAscended] as? HKQuantity else { return nil }
        let elevation = quantity.doubleValue(for: .meter())
        guard elevation >= 0, elevation <= 10_000, elevation.isFinite else { return nil }
        return elevation
    }

    private func validHR(_ value: Double?) -> Double? {
        guard let value, value >= 20, value <= 300, value.isFinite else { return nil }
        return value
    }

    // MARK: - Type Mapping

    private func mapToInsightType(_ sampleType: HKSampleType) -> HealthInsight.InsightType? {
        switch sampleType {
        case HKQuantityType(.restingHeartRate): .rhrAnomaly
        case HKCategoryType(.sleepAnalysis): .sleepDebt
        case HKQuantityType(.stepCount): .stepGoal
        case HKQuantityType(.bodyMass): .weightUpdate
        case HKQuantityType(.bodyFatPercentage): .bodyFatUpdate
        case HKQuantityType(.bodyMassIndex): .bmiUpdate
        case HKSampleType.workoutType(): .workoutPR
        default: nil  // HKSampleType is an open Apple framework type; exhaustive matching not possible
        }
    }

    // MARK: - Cached Baseline Access

    private enum CacheKeys {
        static let baselinePrefix = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationBaseline."
        static let previousWeight = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationPrevWeight"
        static let sleepDurations = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationSleepDurations"
    }

    /// Loads cached daily averages for RHR baseline comparison.
    /// Populated by `cacheBaseline(for:values:)` during foreground data loading.
    private func loadCachedBaseline(for type: HealthInsight.InsightType) -> [Double] {
        let key = CacheKeys.baselinePrefix + type.rawValue
        guard let data = UserDefaults.standard.data(forKey: key),
              let values = try? JSONDecoder().decode([Double].self, from: data) else {
            return []
        }
        return values
    }

    /// Caches baseline daily averages for background notification evaluation.
    /// Call from foreground data refresh path.
    static func cacheBaseline(for type: HealthInsight.InsightType, values: [Double]) {
        let key = CacheKeys.baselinePrefix + type.rawValue
        guard let data = try? JSONEncoder().encode(values) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    /// Caches the most recent weight for delta comparison.
    static func cachePreviousWeight(_ weight: Double) {
        UserDefaults.standard.set(weight, forKey: CacheKeys.previousWeight)
    }

    private func loadCachedPreviousWeight() -> Double? {
        let value = UserDefaults.standard.double(forKey: CacheKeys.previousWeight)
        return value > 0 ? value : nil
    }

    static func cacheSleepDurations(_ durations: [CalculateSleepDeficitUseCase.Input.DayDuration]) {
        let payload = durations
            .sorted { $0.date < $1.date }
            .suffix(90)
            .map(SleepDurationCacheEntry.init)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        UserDefaults.standard.set(data, forKey: CacheKeys.sleepDurations)
    }

    private func loadCachedSleepDurations() -> [CalculateSleepDeficitUseCase.Input.DayDuration] {
        guard let data = UserDefaults.standard.data(forKey: CacheKeys.sleepDurations),
              let payload = try? JSONDecoder().decode([SleepDurationCacheEntry].self, from: data) else {
            return []
        }
        return payload.map { .init(date: $0.date, totalMinutes: $0.totalMinutes) }
    }

    private struct SleepDurationCacheEntry: Codable {
        let date: Date
        let totalMinutes: Double

        init(date: Date, totalMinutes: Double) {
            self.date = date
            self.totalMinutes = totalMinutes
        }

        init(from raw: CalculateSleepDeficitUseCase.Input.DayDuration) {
            self.init(date: raw.date, totalMinutes: raw.totalMinutes)
        }
    }

}
