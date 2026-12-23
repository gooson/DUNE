import HealthKit

@MainActor
protocol WatchBedtimeReminderRechecking: Sendable {
    func cancelPendingReminderIfWatchIsWorn() async
}

protocol HealthKitObserverStoring: Sendable {
    func execute(_ query: HKQuery)
    func stop(_ query: HKQuery)
    func enableBackgroundDelivery(
        for type: HKObjectType,
        frequency: HKUpdateFrequency,
        withCompletion completion: @escaping @Sendable (Bool, Error?) -> Void
    )
}

extension HKHealthStore: HealthKitObserverStoring {}

/// Manages HKObserverQuery registrations and HealthKit background delivery.
///
/// Observes 9 HealthKit data types. Most changes request a coordinated refresh
/// through `AppRefreshCoordinator` and evaluate background notifications.
/// Heart-rate changes only recheck the pending Apple Watch bedtime reminder.
@MainActor
final class HealthKitObserverManager {
    private let store: any HealthKitObserverStoring
    private let coordinator: AppRefreshCoordinating
    private let notificationEvaluator: BackgroundNotificationEvaluator?
    private let refreshExerciseReminders: @MainActor @Sendable () async -> Void
    private let refreshCompetition: @MainActor @Sendable () async -> Void
    private let refreshDailyDigest: @MainActor @Sendable () async -> Void
    private let watchReminder: (any WatchBedtimeReminderRechecking)?

    /// Registration, retention, and stopping are synchronous on the same actor.
    private var queries: [HKObserverQuery] = []

    /// Sample types to observe with their background delivery frequency.
    private static let observedTypes: [(type: HKSampleType, frequency: HKUpdateFrequency)] = [
        // Core vitals — immediate delivery (affect Condition Score)
        (HKQuantityType(.heartRateVariabilitySDNN), .immediate),
        (HKQuantityType(.restingHeartRate), .immediate),
        (HKCategoryType(.sleepAnalysis), .immediate),
        (HKCategoryType(.mindfulSession), .immediate),
        // Watch heart-rate updates may arrive after a bedtime reminder was scheduled.
        (HKQuantityType(.heartRate), .immediate),
        // Infrequent body composition measurements should not wait for an hourly batch.
        (HKQuantityType(.bodyMass), .immediate),
        (HKQuantityType(.bodyFatPercentage), .immediate),
        (HKQuantityType(.bodyMassIndex), .immediate),
        // Secondary metrics — hourly delivery
        (HKQuantityType(.stepCount), .hourly),
        // Reconcile exercise-linked reminders as soon as a workout is delivered.
        (HKSampleType.workoutType(), .immediate),
    ]

    init(
        store: any HealthKitObserverStoring,
        coordinator: AppRefreshCoordinating,
        notificationEvaluator: BackgroundNotificationEvaluator? = nil,
        refreshExerciseReminders: @escaping @MainActor @Sendable () async -> Void = {},
        refreshCompetition: @escaping @MainActor @Sendable () async -> Void = {},
        refreshDailyDigest: @escaping @MainActor @Sendable () async -> Void = {},
        watchReminder: (any WatchBedtimeReminderRechecking)? = nil
    ) {
        self.store = store
        self.coordinator = coordinator
        self.notificationEvaluator = notificationEvaluator
        self.refreshExerciseReminders = refreshExerciseReminders
        self.refreshCompetition = refreshCompetition
        self.refreshDailyDigest = refreshDailyDigest
#if os(iOS)
        self.watchReminder = watchReminder ?? AppleWatchBedtimeReminderScheduler.shared
#else
        self.watchReminder = watchReminder
#endif
    }

    /// Registers observer queries for all tracked types and enables background delivery.
    /// Restore at launch after a previous authorization request, or after the first request completes.
    /// HealthKit controls access to types without read permission.
    func startObserving() {
        let needsQueries = queries.isEmpty
        for entry in Self.observedTypes {
            if needsQueries {
                registerObserver(for: entry.type)
            }
            // Retry after foreground authorization in case launch-time delivery setup failed.
            enableBackgroundDelivery(for: entry.type, frequency: entry.frequency)
        }
    }

    /// A later foreground session rechecks all opted-in trends and sleep that
    /// was still settling when the final HealthKit update arrived.
    func recheckNightlyHRV(now: Date = Date()) async {
        await notificationEvaluator?.recheckHealthNotifications(now: now)
    }

    /// Stops all observer queries. Call on dealloc or explicit cleanup.
    func stopObserving() {
        for query in queries {
            store.stop(query)
        }
        queries.removeAll()
        AppLogger.healthKit.info("[ObserverManager] Stopped all observer queries")
    }

    // MARK: - Private

    private func registerObserver(for sampleType: HKSampleType) {
        let query = HKObserverQuery(sampleType: sampleType, predicate: nil) { [coordinator, notificationEvaluator, watchReminder, refreshExerciseReminders, refreshCompetition, refreshDailyDigest] _, completionHandler, error in
            Self.handleObserverUpdate(
                sampleType: sampleType,
                error: error,
                coordinator: coordinator,
                notificationEvaluator: notificationEvaluator,
                watchReminder: watchReminder,
                refreshExerciseReminders: refreshExerciseReminders,
                refreshCompetition: refreshCompetition,
                refreshDailyDigest: refreshDailyDigest,
                completion: completionHandler
            )
        }

        queries.append(query)
        store.execute(query)

        AppLogger.healthKit.info("[ObserverManager] Registered observer for \(sampleType.identifier)")
    }

    @discardableResult
    nonisolated static func handleObserverUpdate(
        sampleType: HKSampleType,
        error: Error?,
        coordinator: AppRefreshCoordinating,
        notificationEvaluator: BackgroundNotificationEvaluator?,
        watchReminder: (any WatchBedtimeReminderRechecking)?,
        refreshExerciseReminders: @escaping @MainActor @Sendable () async -> Void = {},
        refreshCompetition: @escaping @MainActor @Sendable () async -> Void = {},
        refreshDailyDigest: @escaping @MainActor @Sendable () async -> Void = {},
        completion: @escaping () -> Void
    ) -> Task<Void, Never>? {
        if let error {
            AppLogger.healthKit.error("[ObserverManager] Observer error for \(sampleType.identifier): \(error.localizedDescription)")
            completion()
            return nil
        }

        AppLogger.healthKit.info("[ObserverManager] Change detected: \(sampleType.identifier)")

        if sampleType.identifier == HKQuantityType(.heartRate).identifier {
            return processUpdate(completion: completion) {
                await watchReminder?.cancelPendingReminderIfWatchIsWorn()
            }
        }

        return processUpdate(completion: completion) {
#if os(iOS)
            if sampleType == HKCategoryType(.mindfulSession) || sampleType == HKCategoryType(.sleepAnalysis) {
                // Seasonal evidence should still refresh if the dashboard coordinator is throttled.
                NotificationCenter.default.post(name: .seasonalMissionEvidenceDidChange, object: nil)
            }
#endif
            async let refreshTask: Void = {
                if sampleType == HKSampleType.workoutType() {
                    // A recovered workout may arrive just after the backup file refreshed history.
                    await coordinator.forceRefresh()
                } else {
                    _ = await coordinator.requestRefresh(source: .healthKitObserver)
                }
            }()
            async let notifyTask: Void = {
                await notificationEvaluator?.evaluateAndNotify(sampleType: sampleType)
            }()
            async let reminderTask: Void = {
                if sampleType == HKSampleType.workoutType() {
                    await refreshExerciseReminders()
                } else if sampleType.identifier == HKCategoryType(.sleepAnalysis).identifier {
#if os(iOS)
                    await BedtimeReminderScheduler.shared.refreshSchedule(force: true)
                    await AppleWatchBedtimeReminderScheduler.shared.refreshSchedule(force: true)
#endif
                }
            }()
            async let competitionTask: Void = {
                if sampleType == HKSampleType.workoutType() {
                    await refreshCompetition()
                }
            }()
            async let digestTask: Void = {
                if sampleType == HKSampleType.workoutType() || sampleType == HKCategoryType(.sleepAnalysis)
                    || sampleType == HKQuantityType(.stepCount) {
                    await refreshDailyDigest()
                }
            }()
            _ = await (refreshTask, notifyTask, reminderTask, competitionTask, digestTask)
        }
    }

    /// Keep HealthKit's background delivery alive until all asynchronous work finishes.
    @discardableResult
    nonisolated static func processUpdate(
        completion: @escaping () -> Void,
        operation: @escaping @Sendable () async -> Void
    ) -> Task<Void, Never> {
        let completion = ObserverCompletion(completion)
        return Task {
            defer { completion.finish() }
            await operation()
        }
    }

    private func enableBackgroundDelivery(for sampleType: HKSampleType, frequency: HKUpdateFrequency) {
        let typeName = sampleType.identifier

        store.enableBackgroundDelivery(for: sampleType, frequency: frequency) { success, error in
            if let error {
                AppLogger.healthKit.error("[ObserverManager] Background delivery failed for \(typeName): \(error.localizedDescription)")
            } else if success {
                AppLogger.healthKit.info("[ObserverManager] Background delivery enabled for \(typeName) (\(frequency.logDescription))")
            }
        }
    }
}

// MARK: - HKUpdateFrequency Debug

extension HKUpdateFrequency {
    var logDescription: String {
        switch self {
        case .immediate: return "immediate"
        case .hourly: return "hourly"
        case .daily: return "daily"
        case .weekly: return "weekly"
        @unknown default: return "unknown"
        }
    }
}

/// HealthKit supplies a non-Sendable callback. Transfer its single invocation to the task;
/// the lock ensures the callback can only be consumed once across threads.
private final class ObserverCompletion: @unchecked Sendable {
    private let lock = NSLock()
    private var handler: (() -> Void)?

    init(_ handler: @escaping () -> Void) {
        self.handler = handler
    }

    func finish() {
        let callback = lock.withLock {
            let callback = handler
            handler = nil
            return callback
        }
        callback?()
    }
}
