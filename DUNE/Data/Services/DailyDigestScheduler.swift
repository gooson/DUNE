import Foundation
import UserNotifications

/// Keeps rotating weekday reminders and, when today's data is available, replaces
/// only today's occurrence with a dated snapshot. Short future fallbacks bridge
/// that weekday until the next eligible foreground or HealthKit refresh.
@MainActor
final class DailyDigestScheduler {
    static let shared = DailyDigestScheduler()
    static let settingsKey = "isDailyDigestEnabled"
    static let showsValuesKey = "dailyDigestShowsValues"
    nonisolated static let identifier = "com.raftel.dune.daily-digest"

    private let notificationScheduler: BedtimeReminderNotificationScheduling
    private let userDefaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date
    private let facts: @MainActor (Date) async -> AdaptiveDailyDigestCopy.Facts?
    private let availableSlots: @MainActor () async -> Int
    private var generation = UUID()
    private var tail: Task<Void, Never>?
    private var lastRefresh: Date?

    init(
        notificationScheduler: BedtimeReminderNotificationScheduling = UserNotificationCenterBedtimeReminderScheduler(),
        userDefaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init,
        facts: @escaping @MainActor (Date) async -> AdaptiveDailyDigestCopy.Facts? = { date in
            await DailyDigestScheduler.loadConfirmedFacts(for: date)
        },
        availableSlots: @escaping @MainActor () async -> Int = {
            let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
            return max(0, 64 - pending.filter { !DailyDigestScheduler.owns($0.identifier) }.count)
        }
    ) {
        self.notificationScheduler = notificationScheduler
        self.userDefaults = userDefaults
        self.calendar = calendar
        self.now = now
        self.facts = facts
        self.availableSlots = availableSlots
    }

    private var enabled: Bool { userDefaults.object(forKey: Self.settingsKey) as? Bool ?? true }
    private var showsValues: Bool { userDefaults.bool(forKey: Self.showsValuesKey) }

    nonisolated static func owns(_ identifier: String) -> Bool {
        identifier == Self.identifier || identifier.hasPrefix(Self.identifier + ".weekday.")
            || identifier.hasPrefix(Self.identifier + ".fallback.")
    }

    static func weekdayID(_ value: Int) -> String { "\(identifier).weekday.\(value)" }
    static func fallbackID(_ value: Int) -> String { "\(identifier).fallback.\(value)" }

    private static var identifiers: [String] {
        [identifier] + (1...7).map(weekdayID) + (1...4).map(fallbackID)
    }

    func refreshSchedule(force: Bool = false, condition: AdaptiveDailyDigestCopy.Facts? = nil) async {
        let token = UUID()
        generation = token
        let previous = tail
        let operation = Task { [self] in
            await previous?.value
            guard generation == token else { return }
            guard enabled, await notificationScheduler.isAuthorized() else {
                removeAllPending()
                return
            }
            let currentDate = now()
            // No query for an already elapsed evening. Retain future general copies.
            let isBeforeDigest = calendar.component(.hour, from: currentDate) < 21
            if !showsValues {
                for identifier in Self.identifiers {
                    if let request = await notificationScheduler.pendingReminder(identifier: identifier),
                       NotificationPreviewMetric.decode(request.content.userInfo) != nil {
                        notificationScheduler.removePendingReminder(identifier: identifier)
                    }
                }
            }
            let fetched = isBeforeDigest && showsValues ? await facts(currentDate) : nil
            await NotificationScheduleCapacityGate.shared.acquire()
            defer { NotificationScheduleCapacityGate.shared.release() }
            let hasDaily = await notificationScheduler.pendingReminder(identifier: Self.identifier) != nil
            let slots = await availableSlots()
            let refreshedAt = now()
            guard generation == token, enabled, calendar.isDate(refreshedAt, inSameDayAs: currentDate) else { return }
            let validFacts = fetched.flatMap { calendar.isDate($0.date, inSameDayAs: currentDate) && $0.date <= refreshedAt ? $0 : nil }
            let confirmed: AdaptiveDailyDigestCopy.Facts?
            if showsValues, let condition, calendar.isDate(condition.date, inSameDayAs: currentDate),
               abs(condition.date.timeIntervalSince(currentDate)) < 60, condition.date <= refreshedAt {
                confirmed = .init(date: currentDate, steps: validFacts?.steps ?? condition.steps,
                                  sleepMinutes: validFacts?.sleepMinutes ?? condition.sleepMinutes,
                                  workoutMinutes: validFacts?.workoutMinutes, workoutCount: validFacts?.workoutCount,
                                  conditionScore: condition.conditionScore, conditionDelta: condition.conditionDelta)
            } else {
                confirmed = validFacts
            }
            // Keep a working daily request until its replacements are accepted.
            let budget = hasDaily && slots > 1 ? slots - 1 : slots
            let requests = makeRequests(now: refreshedAt, facts: confirmed, slots: budget)
            guard !requests.isEmpty else { return }
            let desired = Set(requests.map(\.identifier))
            do {
                for request in requests {
                    guard generation == token, enabled,
                          showsValues || NotificationPreviewMetric.decode(request.content.userInfo) == nil else { return }
                    try await addWithTextFallback(request, token: token)
                    guard generation == token, enabled,
                          showsValues || NotificationPreviewMetric.decode(request.content.userInfo) == nil else {
                        notificationScheduler.removePendingReminder(identifier: request.identifier)
                        return
                    }
                }
                removePending(except: desired)
                lastRefresh = refreshedAt
            } catch {
                guard generation == token, enabled else { return }
                if hasDaily {
                    removePending(except: [Self.identifier])
                    return
                }
                do {
                    try await notificationScheduler.add(genericDailyRequest(now: refreshedAt))
                    guard generation == token, enabled else {
                        notificationScheduler.removePendingReminder(identifier: Self.identifier)
                        return
                    }
                    removePending(except: [Self.identifier])
                } catch {
                    AppLogger.notification.error("[DailyDigest] Failed to schedule fallback: \(error.localizedDescription)")
                    // Keep valid weekdays. A previous snapshot's one-off bridges
                    // must not overlap a weekly repeat restored by the partial update.
                    await removeRedundantBridges(token: token)
                }
            }
        }
        tail = operation
        await operation.value
    }

    /// HealthKit may deliver repeated events in quick succession. Keep the next
    /// scheduled snapshot current without multiplying full-day reads.
    func refreshAfterHealthUpdate() async {
        let date = now()
        if let lastRefresh, date.timeIntervalSince(lastRefresh) < 5 * 60 { return }
        await refreshSchedule()
    }

    func removePendingReminder() {
        generation = UUID()
        removeAllPending()
    }

    /// Called synchronously from Settings, before waiting on any in-flight HealthKit query.
    func revokePendingValuesIfNeeded() {
        guard enabled else {
            removePendingReminder()
            return
        }
        guard !showsValues else { return }
        generation = UUID()
        // Date and time zone may have changed since the snapshot was scheduled.
        // Daily and bridge requests never contain values and can stay in place.
        for weekday in 1...7 {
            notificationScheduler.removePendingReminder(identifier: Self.weekdayID(weekday))
        }
    }

    private func removeAllPending() {
        removePending(except: [])
    }

    private func removePending(except retained: Set<String>) {
        for identifier in Self.identifiers where !retained.contains(identifier) {
            notificationScheduler.removePendingReminder(identifier: identifier)
        }
    }

    private func removeRedundantBridges(token: UUID) async {
        for index in 1...4 {
            let id = Self.fallbackID(index)
            guard let bridge = await notificationScheduler.pendingReminder(identifier: id),
                  let trigger = bridge.trigger as? UNCalendarNotificationTrigger,
                  let date = calendar.date(from: trigger.dateComponents) else { continue }
            let weekday = Self.weekdayID(calendar.component(.weekday, from: date))
            let weekly = await notificationScheduler.pendingReminder(identifier: weekday)
            guard generation == token, enabled else { return }
            if weekly?.trigger?.repeats == true {
                notificationScheduler.removePendingReminder(identifier: id)
            }
        }
    }

    func makeRequests(now: Date, facts: AdaptiveDailyDigestCopy.Facts?, slots: Int) -> [UNNotificationRequest] {
        guard slots >= 7 else { return slots > 0 ? [genericDailyRequest(now: now)] : [] }
        let matching = DateComponents(hour: 21, minute: 0)
        let today = calendar.component(.weekday, from: now)
        let dated = AdaptiveDailyDigestCopy.make(for: now, facts: facts, calendar: calendar)
        let useSnapshot = showsValues && dated.metric != nil && calendar.component(.hour, from: now) < 21 && slots >= 8
        var requests = (1...7).compactMap { weekday -> UNNotificationRequest? in
            var components = matching
            components.weekday = weekday
            guard let date = calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime) else { return nil }
            if weekday == today, useSnapshot, calendar.isDate(date, inSameDayAs: now) {
                let exact = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                return makeRequest(id: Self.weekdayID(weekday), copy: dated, trigger: .init(dateMatching: exact, repeats: false))
            }
            return makeRequest(id: Self.weekdayID(weekday), copy: .generic(for: date, calendar: calendar),
                               trigger: .init(dateMatching: components, repeats: true))
        }
        if useSnapshot {
            for offset in 1...min(4, slots - 7) {
                guard let day = calendar.date(byAdding: .day, value: offset * 7, to: now),
                      let date = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: day) else { continue }
                let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
                requests.append(makeRequest(id: Self.fallbackID(offset), copy: .generic(for: date, calendar: calendar),
                                            trigger: .init(dateMatching: components, repeats: false)))
            }
        }
        return requests
    }

    private func genericDailyRequest(now: Date) -> UNNotificationRequest {
        let components = DateComponents(hour: 21, minute: 0)
        let date = calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime) ?? now
        return makeRequest(id: Self.identifier, copy: .generic(for: date, calendar: calendar),
                           trigger: .init(dateMatching: components, repeats: true))
    }

    private func makeRequest(id: String, copy: AdaptiveDailyDigestCopy, trigger: UNCalendarNotificationTrigger) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = copy.title
        content.body = copy.body
        content.sound = .default
        content.userInfo = NotificationResponsePayload(
            routeKind: NotificationRoute.dailyDigest.destination.rawValue,
            insightType: HealthInsight.InsightType.dailyDigest.rawValue,
            previewMetric: copy.metric
        ).userInfo
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }

    private func addWithTextFallback(_ request: UNNotificationRequest, token: UUID) async throws {
        let preview = NotificationPreviewMetric.decode(request.content.userInfo)
        guard generation == token, enabled, showsValues || preview == nil else { throw CancellationError() }
#if os(iOS)
        if let metric = preview,
           let media = NotificationPreviewAttachment.make(for: .metric(metric)),
           let content = request.content.mutableCopy() as? UNMutableNotificationContent {
            defer { media.cleanup() }
            content.attachments = [media.attachment]
            do {
                try await notificationScheduler.add(UNNotificationRequest(identifier: request.identifier, content: content, trigger: request.trigger))
                return
            } catch {
                // If the OS rejects the prepared image, keep the same dated alert as text.
            }
        }
#endif
        guard generation == token, enabled, showsValues || preview == nil else { throw CancellationError() }
        try await notificationScheduler.add(request)
    }

    private static func loadConfirmedFacts(for date: Date) async -> AdaptiveDailyDigestCopy.Facts? {
        guard HealthKitManager.shared.isAvailable else { return nil }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        async let steps = try? StepsQueryService(manager: .shared).fetchSteps(for: date)
        async let sleep = try? SleepQueryService(manager: .shared).fetchLastNightSleepSummary(for: date)
        async let workouts = try? WorkoutQueryService(manager: .shared).fetchWorkouts(start: start, end: date, limit: 50)
        let (stepValue, sleepValue, workoutValues) = await (steps, sleep, workouts)
        let validSteps = stepValue.flatMap { $0.isFinite && (1...200_000).contains($0) ? Int($0) : nil }
        let deleted = DeletedWorkoutTombstoneStore.shared.tombstonedIDs
        let completed = workoutValues.flatMap { $0.count < 50 ? $0 : nil }?.filter {
            !deleted.contains($0.id) && $0.duration.isFinite && $0.duration > 0 && $0.duration <= 86_400
        }
        let minutes = completed.map { Int($0.reduce(0) { $0 + $1.duration } / 60) }
        return .init(date: date, steps: validSteps, sleepMinutes: sleepValue?.totalSleepMinutes,
                     workoutMinutes: minutes, workoutCount: completed?.count)
    }
}
