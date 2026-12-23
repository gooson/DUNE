import Foundation
import UserNotifications
import WatchConnectivity

@MainActor
protocol BedtimeReminderNotificationScheduling {
    func isAuthorized() async -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func pendingReminder(identifier: String) async -> UNNotificationRequest?
    func removePendingReminder(identifier: String)
}

@MainActor
struct UserNotificationCenterBedtimeReminderScheduler: BedtimeReminderNotificationScheduling {
    private let center: UNUserNotificationCenter

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func isAuthorized() async -> Bool {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus == .authorized
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await center.add(request)
    }

    func pendingReminder(identifier: String) async -> UNNotificationRequest? {
        await center.pendingNotificationRequests().first { $0.identifier == identifier }
    }

    func removePendingReminder(identifier: String) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

@MainActor
protocol BedtimeReminderWatchAvailabilityProviding {
    var isPaired: Bool { get }
}

@MainActor
struct WatchConnectivityBedtimeReminderWatchAvailabilityProvider: BedtimeReminderWatchAvailabilityProviding {
    var isPaired: Bool {
        guard WCSession.isSupported() else { return false }
        return WCSession.default.isPaired
    }
}

private enum BedtimeReminderSupport {
    static let lookbackDays = 7

    static func fetchRecentStages(
        sleepService: SleepQuerying,
        calendar: Calendar,
        currentDate: Date,
        logPrefix: String
    ) async -> [[SleepStage]] {
        await withTaskGroup(
            of: (Int, [SleepStage])?.self
        ) { group in
            for offset in 1...lookbackDays {
                guard let date = calendar.date(byAdding: .day, value: -offset, to: currentDate) else { continue }
                group.addTask {
                    do {
                        let stages = try await sleepService.fetchSleepStages(for: date)
                        return stages.isEmpty ? nil : (offset, stages)
                    } catch {
                        AppLogger.notification.error("[\(logPrefix)] Failed to fetch sleep for day offset \(offset): \(error.localizedDescription)")
                        return nil
                    }
                }
            }

            var results: [(Int, [SleepStage])] = []
            for await result in group {
                if let result { results.append(result) }
            }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    static func nextTriggerDate(
        triggerMinutes: Int,
        from referenceDate: Date,
        calendar: Calendar
    ) -> Date? {
        calendar.nextDate(
            after: referenceDate,
            matching: DateComponents(hour: triggerMinutes / 60, minute: triggerMinutes % 60),
            matchingPolicy: .nextTime
        )
    }

    static func leadDescription(
        _ leadTime: BedtimeReminderLeadTime, from trigger: Date, bedtime: DateComponents, calendar: Calendar
    ) -> String? {
        // Don't quote a countdown across a clock change that alters the elapsed interval.
        let target = trigger.addingTimeInterval(TimeInterval(leadTime.minutes * 60))
        guard calendar.component(.hour, from: target) == bedtime.hour,
              calendar.component(.minute, from: target) == bedtime.minute else { return nil }
        return Duration.seconds(leadTime.minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
    }
}

/// Schedules the general bedtime reminder based on the user's recent average bedtime.
@MainActor
final class BedtimeReminderScheduler {
    static let shared = BedtimeReminderScheduler()
    // Preserve the existing user preference key used by the general bedtime reminder.
    static let settingsKey = "isBedtimeWatchReminderEnabled"

    private enum Constants {
        static let notificationIdentifier = "com.raftel.dune.bedtime-reminder"
    }

    private let sleepService: SleepQuerying
    private let notificationScheduler: BedtimeReminderNotificationScheduling
    private let bedtimeCalculator: CalculateAverageBedtimeUseCase
    private let userDefaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date
    private var lastRefreshDate: Date?

    init(
        sleepService: SleepQuerying = SleepQueryService(manager: .shared),
        notificationScheduler: BedtimeReminderNotificationScheduling = UserNotificationCenterBedtimeReminderScheduler(),
        bedtimeCalculator: CalculateAverageBedtimeUseCase = .init(),
        userDefaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.sleepService = sleepService
        self.notificationScheduler = notificationScheduler
        self.bedtimeCalculator = bedtimeCalculator
        self.userDefaults = userDefaults
        self.calendar = calendar
        self.now = now
    }

    func refreshSchedule(force: Bool = false) async {
        let currentDate = now()
        if !force,
           let last = lastRefreshDate,
           currentDate.timeIntervalSince(last) < 30 * 60 {
            return
        }
        lastRefreshDate = currentDate

        let isEnabled = userDefaults.object(forKey: Self.settingsKey) as? Bool ?? true
        guard isEnabled else {
            await removePendingReminder()
            return
        }

        guard await notificationScheduler.isAuthorized() else {
            await removePendingReminder()
            return
        }

        let recentStages = await BedtimeReminderSupport.fetchRecentStages(
            sleepService: sleepService,
            calendar: calendar,
            currentDate: currentDate,
            logPrefix: "BedtimeReminder"
        )

        guard let bedtime = bedtimeCalculator.execute(
            input: .init(sleepStagesByDay: recentStages, calendar: calendar)
        ) else {
            await removePendingReminder()
            return
        }

        let leadTime = configuredLeadTime()
        let bedtimeMinutes = (bedtime.hour ?? 0) * 60 + (bedtime.minute ?? 0)
        let triggerMinutes = (bedtimeMinutes - leadTime.minutes + (24 * 60)) % (24 * 60)
        guard let triggerDate = BedtimeReminderSupport.nextTriggerDate(
            triggerMinutes: triggerMinutes,
            from: currentDate,
            calendar: calendar
        ) else {
            await removePendingReminder()
            return
        }

        let triggerComponents = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: triggerDate
        )

        let content = UNMutableNotificationContent()
        content.title = AdaptiveNotificationCopy.choose(
            String(localized: "🌙 Time to wind down"),
            alternatives: [String(localized: "🌙 A pause before bed"), String(localized: "🌙 Your bedtime routine")],
            on: triggerDate, calendar: calendar
        )
        if let lead = BedtimeReminderSupport.leadDescription(leadTime, from: triggerDate, bedtime: bedtime, calendar: calendar) {
            content.body = AdaptiveNotificationCopy.choose(
                String(localized: "Your usual bedtime is about \(lead) away."),
                alternatives: [String(localized: "About \(lead) until you usually go to sleep.")],
                on: triggerDate, calendar: calendar
            )
        } else {
            content.body = String(localized: "Take a moment to relax before sleep.")
        }
        content.sound = .default
        content.userInfo = NotificationResponsePayload(
            routeKind: NotificationRoute.sleepDetail.destination.rawValue,
            insightType: HealthInsight.InsightType.sleepComplete.rawValue
        ).userInfo

        let request = UNNotificationRequest(
            identifier: Constants.notificationIdentifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: triggerComponents, repeats: false)
        )

        await removePendingReminder()

        do {
            try await notificationScheduler.add(request)
            AppLogger.notification.info("[BedtimeReminder] Scheduled for \(triggerDate.formatted(date: .abbreviated, time: .shortened))")
        } catch {
            AppLogger.notification.error("[BedtimeReminder] Failed to schedule reminder: \(error.localizedDescription)")
        }
    }

    func removePendingReminder() async {
        notificationScheduler.removePendingReminder(identifier: Constants.notificationIdentifier)
    }

    private func configuredLeadTime() -> BedtimeReminderLeadTime {
        guard let rawValue = userDefaults.object(forKey: BedtimeReminderLeadTime.generalStorageKey) as? Int,
              let leadTime = BedtimeReminderLeadTime(rawValue: rawValue) else {
            return BedtimeReminderLeadTime.generalDefaultValue
        }
        return leadTime
    }
}

/// Schedules the Apple Watch bedtime reminder based on the user's recent average bedtime.
@MainActor
final class AppleWatchBedtimeReminderScheduler: WatchBedtimeReminderRechecking {
    static let shared = AppleWatchBedtimeReminderScheduler()
    static let settingsKey = "isAppleWatchBedtimeReminderEnabled"

    private enum Constants {
        static let notificationIdentifier = "com.raftel.dune.bedtime-watch-reminder"
        static let scheduledTriggerDateKey = "appleWatchBedtimeReminderScheduledTriggerDate"
        static let watchWearLookbackInterval: TimeInterval = 90 * 60
    }

    private let sleepService: SleepQuerying
    private let watchWearStateService: WatchWearStateQuerying
    private let watchAvailabilityProvider: BedtimeReminderWatchAvailabilityProviding
    private let notificationScheduler: BedtimeReminderNotificationScheduling
    private let bedtimeCalculator: CalculateAverageBedtimeUseCase
    private let userDefaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date
    private var lastRefreshDate: Date?
    private var pendingOperation: Task<Void, Never>?
    private var pendingWearCheck: Task<Void, Never>?
    private var wearCheckRequestedWhileRunning = false
    private var recoveredMissingTriggerDate = false

    init(
        sleepService: SleepQuerying = SleepQueryService(manager: .shared),
        watchWearStateService: WatchWearStateQuerying = HeartRateQueryService(manager: .shared),
        watchAvailabilityProvider: BedtimeReminderWatchAvailabilityProviding = WatchConnectivityBedtimeReminderWatchAvailabilityProvider(),
        notificationScheduler: BedtimeReminderNotificationScheduling = UserNotificationCenterBedtimeReminderScheduler(),
        bedtimeCalculator: CalculateAverageBedtimeUseCase = .init(),
        userDefaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.sleepService = sleepService
        self.watchWearStateService = watchWearStateService
        self.watchAvailabilityProvider = watchAvailabilityProvider
        self.notificationScheduler = notificationScheduler
        self.bedtimeCalculator = bedtimeCalculator
        self.userDefaults = userDefaults
        self.calendar = calendar
        self.now = now
    }

    func refreshSchedule(force: Bool = false) async {
        await scheduleSerialized { [self] in
            await performRefreshSchedule(force: force)
        }.value
    }

    private func performRefreshSchedule(force: Bool) async {
        let currentDate = now()
        if !force,
           let last = lastRefreshDate,
           currentDate.timeIntervalSince(last) < 30 * 60 {
            await recheckPendingReminder(at: currentDate)
            return
        }
        lastRefreshDate = currentDate

        let isEnabled = userDefaults.object(forKey: Self.settingsKey) as? Bool ?? true
        guard isEnabled else {
            performRemovePendingReminder()
            return
        }

        guard watchAvailabilityProvider.isPaired else {
            performRemovePendingReminder()
            return
        }

        guard await notificationScheduler.isAuthorized() else {
            performRemovePendingReminder()
            return
        }

        let recentStages = await BedtimeReminderSupport.fetchRecentStages(
            sleepService: sleepService,
            calendar: calendar,
            currentDate: currentDate,
            logPrefix: "AppleWatchBedtimeReminder"
        )

        guard let bedtime = bedtimeCalculator.execute(
            input: .init(sleepStagesByDay: recentStages, calendar: calendar)
        ) else {
            performRemovePendingReminder()
            return
        }

        let leadTime = configuredLeadTime()
        let bedtimeMinutes = (bedtime.hour ?? 0) * 60 + (bedtime.minute ?? 0)
        let triggerMinutes = (bedtimeMinutes - leadTime.minutes + (24 * 60)) % (24 * 60)
        guard let triggerDate = BedtimeReminderSupport.nextTriggerDate(
            triggerMinutes: triggerMinutes,
            from: currentDate,
            calendar: calendar
        ) else {
            performRemovePendingReminder()
            return
        }

        if await shouldSkipReminderBecauseWatchIsLikelyWorn(
            currentDate: currentDate,
            triggerDate: triggerDate
        ) {
            performRemovePendingReminder()
            AppLogger.notification.info("[AppleWatchBedtimeReminder] Skipped because Apple Watch appears to be worn near bedtime")
            return
        }

        let triggerComponents = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: triggerDate
        )

        let content = UNMutableNotificationContent()
        content.title = AdaptiveNotificationCopy.choose(
            String(localized: "⌚ Is your Apple Watch ready for bed?"),
            alternatives: [String(localized: "⌚ Apple Watch sleep tracking"), String(localized: "⌚ A quick Apple Watch check")],
            on: triggerDate, calendar: calendar
        )
        if let lead = BedtimeReminderSupport.leadDescription(leadTime, from: triggerDate, bedtime: bedtime, calendar: calendar) {
            content.body = AdaptiveNotificationCopy.choose(
                String(localized: "About \(lead) until your usual bedtime. Check that your watch is on your wrist."),
                alternatives: [String(localized: "Your usual bedtime is about \(lead) away. Wear your watch to track sleep.")],
                on: triggerDate, calendar: calendar
            )
        } else {
            content.body = String(localized: "To track sleep, make sure your Apple Watch is on your wrist.")
        }
        content.sound = .default
        content.userInfo = NotificationResponsePayload(
            routeKind: NotificationRoute.sleepDetail.destination.rawValue,
            insightType: HealthInsight.InsightType.sleepComplete.rawValue
        ).userInfo

        let request = UNNotificationRequest(
            identifier: Constants.notificationIdentifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: triggerComponents, repeats: false)
        )

        do {
            try await notificationScheduler.add(request)
            userDefaults.set(triggerDate, forKey: Constants.scheduledTriggerDateKey)
            recoveredMissingTriggerDate = true
            AppLogger.notification.info("[AppleWatchBedtimeReminder] Scheduled for \(triggerDate.formatted(date: .abbreviated, time: .shortened))")
        } catch {
            AppLogger.notification.error("[AppleWatchBedtimeReminder] Failed to schedule reminder: \(error.localizedDescription)")
        }
    }

    func removePendingReminder() async {
        await scheduleSerialized { [self] in
            performRemovePendingReminder()
        }.value
    }

    private func performRemovePendingReminder() {
        notificationScheduler.removePendingReminder(identifier: Constants.notificationIdentifier)
        userDefaults.removeObject(forKey: Constants.scheduledTriggerDateKey)
        recoveredMissingTriggerDate = true
    }

    /// Rechecks a previously scheduled reminder when new heart-rate data arrives.
    func cancelPendingReminderIfWatchIsWorn() async {
        if let pendingWearCheck {
            wearCheckRequestedWhileRunning = true
            await pendingWearCheck.value
            return
        }

        let check = scheduleSerialized { [self] in
            repeat {
                wearCheckRequestedWhileRunning = false
                await recheckPendingReminder(at: now())
            } while wearCheckRequestedWhileRunning
            pendingWearCheck = nil
        }
        pendingWearCheck = check
        await check.value
    }

    private func recheckPendingReminder(at currentDate: Date) async {
        if let cachedTriggerDate = userDefaults.object(forKey: Constants.scheduledTriggerDateKey) as? Date {
            guard currentDate < cachedTriggerDate else {
                userDefaults.removeObject(forKey: Constants.scheduledTriggerDateKey)
                return
            }
            guard currentDate >= cachedTriggerDate.addingTimeInterval(-Constants.watchWearLookbackInterval) else {
                return
            }
        } else if recoveredMissingTriggerDate {
            return
        }

        recoveredMissingTriggerDate = true
        guard let request = await notificationScheduler.pendingReminder(identifier: Constants.notificationIdentifier),
              let trigger = request.trigger as? UNCalendarNotificationTrigger,
              let triggerDate = calendar.date(from: trigger.dateComponents) else {
            userDefaults.removeObject(forKey: Constants.scheduledTriggerDateKey)
            return
        }

        userDefaults.set(triggerDate, forKey: Constants.scheduledTriggerDateKey)
        guard await shouldSkipReminderBecauseWatchIsLikelyWorn(
            currentDate: currentDate,
            triggerDate: triggerDate
        ) else { return }

        performRemovePendingReminder()
        AppLogger.notification.info("[AppleWatchBedtimeReminder] Canceled pending reminder after watch heart-rate update")
    }

    private func scheduleSerialized(
        _ operation: @escaping @MainActor () async -> Void
    ) -> Task<Void, Never> {
        let previous = pendingOperation
        let current = Task { @MainActor in
            await previous?.value
            await operation()
        }
        pendingOperation = current
        return current
    }

    private func configuredLeadTime() -> BedtimeReminderLeadTime {
        guard let rawValue = userDefaults.object(forKey: BedtimeReminderLeadTime.watchStorageKey) as? Int,
              let leadTime = BedtimeReminderLeadTime(rawValue: rawValue) else {
            return BedtimeReminderLeadTime.watchDefaultValue
        }
        return leadTime
    }

    private func shouldSkipReminderBecauseWatchIsLikelyWorn(
        currentDate: Date,
        triggerDate: Date
    ) async -> Bool {
        let evaluationWindowStart = triggerDate.addingTimeInterval(-Constants.watchWearLookbackInterval)
        guard currentDate >= evaluationWindowStart, currentDate < triggerDate else {
            return false
        }

        let sampleWindowStart = max(
            evaluationWindowStart,
            currentDate.addingTimeInterval(-Constants.watchWearLookbackInterval)
        )

        return await watchWearStateService.hasRecentWatchHeartRateSample(
            startingAt: sampleWindowStart,
            endingAt: currentDate
        )
    }
}
