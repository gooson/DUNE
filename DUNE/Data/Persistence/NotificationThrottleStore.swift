import Foundation

/// Tracks when the last notification was sent per insight type to prevent notification fatigue.
/// Health data types: max once per calendar day, except nightly HRV.
/// Workout PR: no throttle (every PR triggers a notification).
final class NotificationThrottleStore: @unchecked Sendable {
    static let shared = NotificationThrottleStore()

    private let defaults: UserDefaults
    private let keyPrefix: String
    let calendar: Calendar
    private let dailyBudgetLimit: Int
    private let dedupWindowSeconds: TimeInterval
    private let bodyCompositionMergeWindowSeconds: TimeInterval
    /// Duration to wait before claiming the send slot, allowing sibling values to buffer.
    /// The evaluator should sleep for slightly less than this value before calling `claimAndBuildMergedBody()`.
    let bodyCompositionDebounceSeconds: TimeInterval
    private let queue = DispatchQueue(label: "com.dune.notification-throttle-store")

    private enum Keys {
        static let dailyCountDateSuffix = "dailyCountDate"
        static let dailyCountSuffix = "dailyCount"
        static let dedupPrefix = "dedup."
        static let bodyCompositionLastSentSuffix = "bodyCompositionLastSent"
        static let bodyCompositionBufferSuffix = "bodyCompositionBuffer"
        static let nightlyHRV = "nightlyHRV"
    }

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        dailyBudgetLimit: Int = 6,
        dedupWindowSeconds: TimeInterval = 60 * 60,
        bodyCompositionMergeWindowSeconds: TimeInterval = 60 * 5,
        bodyCompositionDebounceSeconds: TimeInterval = 3
    ) {
        self.defaults = defaults
        self.keyPrefix = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationThrottle."
        self.calendar = calendar
        self.dailyBudgetLimit = max(dailyBudgetLimit, 1)
        self.dedupWindowSeconds = max(dedupWindowSeconds, 0)
        self.bodyCompositionMergeWindowSeconds = max(bodyCompositionMergeWindowSeconds, 0)
        self.bodyCompositionDebounceSeconds = max(bodyCompositionDebounceSeconds, 0)
    }

    /// Returns true if a notification of this type can be sent now.
    func canSend(for type: HealthInsight.InsightType, now: Date = Date()) -> Bool {
        queue.sync {
            canSendTypeLocked(for: type, now: now)
        }
    }

    /// Returns true if this specific insight should be delivered now.
    /// Applies type throttle + dedup window + daily budget.
    func canSend(insight: HealthInsight, now: Date = Date()) -> Bool {
        queue.sync {
            canSendInsightLocked(insight: insight, now: now)
        }
    }

    /// Atomically checks policy and records the send when allowed.
    /// Use this from background delivery paths to avoid race-condition duplicates.
    func shouldSendAndRecord(insight: HealthInsight, now: Date = Date()) -> Bool {
        queue.sync {
            guard canSendInsightLocked(insight: insight, now: now) else { return false }
            recordSentInsightLocked(insight: insight, now: now)
            return true
        }
    }

    /// Records that a notification of this type was sent now.
    func recordSent(for type: HealthInsight.InsightType) {
        let now = Date()
        queue.sync {
            recordSentTypeLocked(for: type, now: now)
        }
    }

    /// Records this specific insight as delivered.
    func recordSent(insight: HealthInsight, now: Date = Date()) {
        queue.sync {
            recordSentInsightLocked(insight: insight, now: now)
        }
    }

    /// Resets throttle for a specific type (for testing).
    func reset(for type: HealthInsight.InsightType) {
        queue.sync {
            let key = keyPrefix + type.rawValue
            defaults.removeObject(forKey: key)
            if type == .hrvAnomaly { defaults.removeObject(forKey: keyPrefix + Keys.nightlyHRV) }
        }
    }

    // Evaluate through the cooldown so recovery and suppressed episodes are also
    // recorded. Only a new, eligible episode claims a delivery slot.
    func claimNightlyHRVAlert(nights: [EvaluateNightlyHRVAlertUseCase.Night], now: Date) -> Double? {
        queue.sync {
            let today = calendar.startOfDay(for: now)
            var state = nightlyHRVStateLocked()
            guard state.episode.map({ $0.beganOn < today }) ?? true,
                  let evaluation = EvaluateNightlyHRVAlertUseCase.evaluate(
                      nights: nights, activeEpisode: state.episode, today: today, calendar: calendar
                  ) else { return nil }

            let alertValue = canSendTypeLocked(for: .hrvAnomaly, now: now) ? evaluation.alertValue : nil
            guard state.episode != evaluation.episode || alertValue != nil else { return nil }
            state.episode = evaluation.episode
            if alertValue != nil { state.lastSentAt = now }
            guard let data = try? JSONEncoder().encode(state) else { return nil }
            defaults.set(data, forKey: keyPrefix + Keys.nightlyHRV)
            return alertValue
        }
    }

    func hasClaimedNightlyHRVEpisode(now: Date) -> Bool {
        queue.sync {
            nightlyHRVStateLocked().episode.map { $0.beganOn >= calendar.startOfDay(for: now) } ?? false
        }
    }

    private struct NightlyHRVState: Codable {
        var episode: EvaluateNightlyHRVAlertUseCase.Episode?
        var lastSentAt: Date?
    }

    private func nightlyHRVStateLocked() -> NightlyHRVState {
        if let data = defaults.data(forKey: keyPrefix + Keys.nightlyHRV),
           let state = try? JSONDecoder().decode(NightlyHRVState.self, from: data) {
            return state
        }
        return NightlyHRVState()
    }

    // MARK: - Type Throttle

    private func canSendTypeLocked(for type: HealthInsight.InsightType, now: Date) -> Bool {
        // Workout PRs are never throttled at type level.
        if type == .workoutPR { return true }

        let key = keyPrefix + type.rawValue
        let lastDate = defaults.object(forKey: key) as? Date
        if type == .hrvAnomaly {
            // Respect a recent send made by the previous daily policy on upgrade.
            let lastHRVSend = [lastDate, nightlyHRVStateLocked().lastSentAt].compactMap { $0 }.max()
            return lastHRVSend.map { now.timeIntervalSince($0) >= EvaluateNightlyHRVAlertUseCase.minimumSendInterval } ?? true
        }
        guard let lastDate else {
            return true  // Never sent before
        }

        // Health data: throttle to once per calendar day.
        return !calendar.isDate(lastDate, inSameDayAs: now)
    }

    private func recordSentTypeLocked(for type: HealthInsight.InsightType, now: Date) {
        let key = keyPrefix + type.rawValue
        defaults.set(now, forKey: key)
    }

    private func canSendInsightLocked(insight: HealthInsight, now: Date) -> Bool {
        guard canSendBodyCompositionGroupLocked(for: insight.type, now: now) else { return false }
        guard canSendTypeLocked(for: insight.type, now: now) else { return false }
        guard !isRecentDuplicateLocked(of: insight, now: now) else { return false }
        guard hasRemainingDailyBudgetLocked(for: insight, now: now) else { return false }
        return true
    }

    private func recordSentInsightLocked(insight: HealthInsight, now: Date) {
        recordSentTypeLocked(for: insight.type, now: now)
        recordBodyCompositionSentLocked(for: insight.type, now: now)
        recordDedupSentLocked(insight: insight, now: now)
        incrementDailyCountIfNeededLocked(for: insight, now: now)
    }

    private func canSendBodyCompositionGroupLocked(for type: HealthInsight.InsightType, now: Date) -> Bool {
        guard isBodyCompositionInsight(type) else { return true }
        guard bodyCompositionMergeWindowSeconds > 0 else { return true }

        let key = keyPrefix + Keys.bodyCompositionLastSentSuffix
        guard let lastDate = defaults.object(forKey: key) as? Date else { return true }

        return now.timeIntervalSince(lastDate) >= bodyCompositionMergeWindowSeconds
    }

    private func recordBodyCompositionSentLocked(for type: HealthInsight.InsightType, now: Date) {
        guard isBodyCompositionInsight(type) else { return }
        let key = keyPrefix + Keys.bodyCompositionLastSentSuffix
        defaults.set(now, forKey: key)
    }

    private func isBodyCompositionInsight(_ type: HealthInsight.InsightType) -> Bool {
        switch type {
        case .weightUpdate, .bodyFatUpdate, .bmiUpdate:
            return true
        default:
            return false
        }
    }

    // MARK: - Body Composition Merge Buffer

    private static let bufferEncoder = JSONEncoder()
    private static let bufferDecoder = JSONDecoder()

    /// Buffers a body composition value for later merged delivery.
    /// Call this immediately when a body composition sample arrives,
    /// then call `claimAndBuildMergedBody()` after a short debounce delay.
    func bufferBodyCompositionValue(
        type: HealthInsight.InsightType,
        formattedValue: String,
        now: Date = Date()
    ) {
        queue.sync {
            var buffer = loadBodyCompositionBufferLocked()
            buffer[type.rawValue] = BodyCompositionBufferEntry(
                formattedValue: formattedValue,
                timestamp: now
            )
            saveBodyCompositionBufferLocked(buffer)
        }
    }

    /// Atomically claims the send slot and returns the merged body string.
    /// Returns nil if another caller already sent within the debounce window,
    /// or if no pending entries exist, or if daily budget is exhausted.
    func claimAndBuildMergedBody(now: Date = Date()) -> String? {
        queue.sync {
            // Debounce: if already sent within debounce window, another task won the race
            let sentKey = keyPrefix + Keys.bodyCompositionLastSentSuffix
            if let lastSent = defaults.object(forKey: sentKey) as? Date,
               now.timeIntervalSince(lastSent) < bodyCompositionDebounceSeconds {
                return nil
            }

            // Collect pending within merge window
            let buffer = loadBodyCompositionBufferLocked()
            let pending = buffer
                .filter { now.timeIntervalSince($0.value.timestamp) < bodyCompositionMergeWindowSeconds }
                .sorted { $0.key < $1.key }
                .map(\.value.formattedValue)
            guard !pending.isEmpty else { return nil }

            // Check daily budget before sending
            let count = dailyCountLocked(now: now)
            guard count < dailyBudgetLimit else { return nil }

            // Claim the send slot — record group throttle timestamp
            defaults.set(now, forKey: sentKey)

            // Record per-type throttle for each buffered type within merge window
            for (typeKey, entry) in buffer where now.timeIntervalSince(entry.timestamp) < bodyCompositionMergeWindowSeconds {
                defaults.set(now, forKey: keyPrefix + typeKey)
            }

            // Increment daily informational count
            let countKey = keyPrefix + Keys.dailyCountSuffix
            defaults.set(count + 1, forKey: countKey)
            defaults.set(now, forKey: keyPrefix + Keys.dailyCountDateSuffix)

            // Clear buffer to prevent stale values from appearing in the next notification
            saveBodyCompositionBufferLocked([:])

            return pending.joined(separator: "\n")
        }
    }

    private struct BodyCompositionBufferEntry: Codable {
        let formattedValue: String
        let timestamp: Date
    }

    private func loadBodyCompositionBufferLocked() -> [String: BodyCompositionBufferEntry] {
        let key = keyPrefix + Keys.bodyCompositionBufferSuffix
        guard let data = defaults.data(forKey: key),
              let buffer = try? Self.bufferDecoder.decode([String: BodyCompositionBufferEntry].self, from: data) else {
            return [:]
        }
        return buffer
    }

    private func saveBodyCompositionBufferLocked(_ buffer: [String: BodyCompositionBufferEntry]) {
        let key = keyPrefix + Keys.bodyCompositionBufferSuffix
        guard let data = try? Self.bufferEncoder.encode(buffer) else {
            AppLogger.notification.error("[ThrottleStore] Failed to encode body composition buffer")
            return
        }
        defaults.set(data, forKey: key)
    }

    // MARK: - Dedup

    private func isRecentDuplicateLocked(of insight: HealthInsight, now: Date) -> Bool {
        guard dedupWindowSeconds > 0 else { return false }
        let key = dedupKey(for: insight)
        guard let lastDate = defaults.object(forKey: key) as? Date else { return false }
        return now.timeIntervalSince(lastDate) < dedupWindowSeconds
    }

    private func recordDedupSentLocked(insight: HealthInsight, now: Date) {
        let key = dedupKey(for: insight)
        defaults.set(now, forKey: key)
    }

    private func dedupKey(for insight: HealthInsight) -> String {
        let routeKey: String
        if let route = insight.route {
            switch route.destination {
            case .workoutDetail:
                routeKey = "workout:\(route.workoutID ?? "-")"
            case .activityPersonalRecords:
                routeKey = "activityPersonalRecords"
            case .notificationHub:
                routeKey = "hub"
            case .sleepDetail:
                routeKey = "sleepDetail"
            case .postureAssessment:
                routeKey = "postureAssessment"
            case .dailyDigest:
                routeKey = "dailyDigest"
            case .lifeChecklist:
                routeKey = "lifeChecklist"
            }
        } else {
            routeKey = "none"
        }
        let signature = [
            insight.type.rawValue,
            routeKey,
            insight.title,
            insight.body
        ].joined(separator: "|")
        return keyPrefix + Keys.dedupPrefix + signature
    }

    // MARK: - Daily Budget

    private func hasRemainingDailyBudgetLocked(for insight: HealthInsight, now: Date) -> Bool {
        // Always deliver high-signal alerts even when budget is exhausted.
        switch insight.severity {
        case .attention, .celebration:
            return true
        case .informational:
            break
        }

        let count = dailyCountLocked(now: now)
        return count < dailyBudgetLimit
    }

    private func incrementDailyCountIfNeededLocked(for insight: HealthInsight, now: Date) {
        // High-signal alerts are not counted against the informational budget.
        guard insight.severity == .informational else { return }
        let key = keyPrefix + Keys.dailyCountSuffix
        defaults.set(dailyCountLocked(now: now) + 1, forKey: key)
        defaults.set(now, forKey: keyPrefix + Keys.dailyCountDateSuffix)
    }

    private func dailyCountLocked(now: Date) -> Int {
        let dateKey = keyPrefix + Keys.dailyCountDateSuffix
        let countKey = keyPrefix + Keys.dailyCountSuffix
        guard let savedDate = defaults.object(forKey: dateKey) as? Date else {
            return 0
        }
        guard calendar.isDate(savedDate, inSameDayAs: now) else {
            return 0
        }
        return defaults.integer(forKey: countKey)
    }
}
