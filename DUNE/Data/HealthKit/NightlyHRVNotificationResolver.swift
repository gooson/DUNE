import Foundation
import HealthKit

protocol NightlyHRVQuerying: Sendable {
    func fetchNights(through now: Date, calendar: Calendar) async throws -> [EvaluateNightlyHRVAlertUseCase.Night]
}

actor NightlyHRVQueryService: NightlyHRVQuerying {
    struct Sample: Sendable {
        let start: Date
        let end: Date
        let value: Double
        let stream: EvaluateNightlyHRVAlertUseCase.Stream
    }

    private let manager: HealthKitManager
    private var history: BaselineSnapshot?

    struct HistoryWindow: Equatable {
        let sleepStart: Date
        let hrvStart: Date
        let end: Date
    }

    struct BaselineSnapshot {
        let window: HistoryWindow
        let sleepCursor: Data
        let hrvCursor: Data
        let nights: [EvaluateNightlyHRVAlertUseCase.Night]

        func reusableNights(in window: HistoryWindow, sleepChanged: Bool, hrvChanged: Bool) -> [EvaluateNightlyHRVAlertUseCase.Night]? {
            self.window == window && !sleepChanged && !hrvChanged ? nights : nil
        }
    }

    init(manager: HealthKitManager) {
        self.manager = manager
    }

    func fetchNights(through now: Date, calendar: Calendar) async throws -> [EvaluateNightlyHRVAlertUseCase.Night] {
        guard manager.isAvailable else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let firstDay = calendar.date(byAdding: .day, value: 1 - EvaluateNightlyHRVAlertUseCase.historyDays, to: today),
              let recentStart = calendar.date(byAdding: .day, value: -2, to: today) else {
            return []
        }
        let sleep = SleepQueryService(manager: manager)
        // The decision window is read again on every observer update so a partial
        // sync cannot hide a later HRV or sleep correction.
        let recentSleep = try await sleep.fetchVitalSourceDays(start: recentStart, end: now, calendar: calendar)
        let recent = recentSleep.compactMap { day in
            // Do not finish a night inside the same gap that joins two sleep segments.
            let cutoff = day.day == today ? now.addingTimeInterval(-DetectNapsUseCase.sleepSessionGap) : now
            return Self.sleepIntervals(for: day, through: cutoff, calendar: calendar)
        }
        guard recent.last?.day == today else { return [] }
        let latest = try await medians(in: recent)
        guard latest.contains(where: { $0.day == today }) else { return [] }

        let baseline = try await baselineNights(sleep: sleep, start: firstDay, end: recentStart, calendar: calendar)
        return baseline + latest
    }

    private func baselineNights(
        sleep: SleepQueryService, start: Date, end: Date, calendar: Calendar
    ) async throws -> [EvaluateNightlyHRVAlertUseCase.Night] {
        let sleepType = HKCategoryType(.sleepAnalysis)
        let hrvType = HKQuantityType(.heartRateVariabilitySDNN)
        let contextDay = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        guard let contextStart = SleepQueryService.sleepQueryWindow(for: contextDay, calendar: calendar)?.start else { return [] }
        let sleepStart = await manager.limitedReadStartDate(for: sleepType) ?? contextStart
        let hrvStart = await manager.pointSampleQueryStart(for: hrvType, intendedStart: contextStart)
        let window = HistoryWindow(sleepStart: max(sleepStart, contextStart), hrvStart: hrvStart, end: end)
        guard window.sleepStart < end, window.hrvStart < end else {
            history = nil
            return []
        }
        let previous = history.flatMap { $0.window == window ? $0 : nil }
        let sleepDates = HKQuery.predicateForSamples(withStart: window.sleepStart, end: end, options: [])
        let hrvDates = HKQuery.predicateForSamples(withStart: window.hrvStart, end: end, options: [.strictStartDate, .strictEndDate])
        async let sleepUpdate = manager.historyChanges(matching: .categorySample(type: sleepType, predicate: sleepDates), after: previous?.sleepCursor)
        async let hrvUpdate = manager.historyChanges(matching: .quantitySample(type: hrvType, predicate: hrvDates), after: previous?.hrvCursor)
        let (sleepChanges, hrvChanges) = try await (sleepUpdate, hrvUpdate)

        let nights: [EvaluateNightlyHRVAlertUseCase.Night]
        if let unchanged = previous?.reusableNights(in: window, sleepChanged: sleepChanges.changed, hrvChanged: hrvChanges.changed) {
            nights = unchanged
        } else {
            let days = try await sleep.fetchVitalSourceDays(start: start, end: end, calendar: calendar)
            nights = try await medians(in: days.compactMap { Self.sleepIntervals(for: $0, through: end, calendar: calendar) })
        }
        history = BaselineSnapshot(window: window, sleepCursor: sleepChanges.cursor, hrvCursor: hrvChanges.cursor, nights: nights)
        return nights
    }

    private func medians(in sleep: [SleepIntervals]) async throws -> [EvaluateNightlyHRVAlertUseCase.Night] {
        guard let start = sleep.first?.intervals.first?.start,
              let end = sleep.last?.intervals.last?.end else { return [] }
        return Self.nightlyMedians(sleep: sleep, samples: try await fetchSamples(from: start, to: end))
    }

    private func fetchSamples(from start: Date, to end: Date) async throws -> [Sample] {
        let type = HKQuantityType(.heartRateVariabilitySDNN)
        try await manager.ensureNotDenied(for: type)
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: start)
        guard queryStart < end else { return [] }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: HKQuery.predicateForSamples(
                withStart: queryStart, end: end, options: [.strictStartDate, .strictEndDate]
            ))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        return try await manager.execute(descriptor).compactMap { sample in
            let value = sample.quantity.doubleValue(for: .secondUnit(with: .milli))
            guard (1...500).contains(value), sample.endDate >= sample.startDate,
                  sample.metadata?[HKMetadataKeyWasUserEntered] as? Bool != true else { return nil }
            let device = sample.device
            let fallback = [sample.sourceRevision.productType, device?.manufacturer, device?.model, device?.name]
                .compactMap { $0 }.joined(separator: "/")
            let stream = EvaluateNightlyHRVAlertUseCase.Stream(
                source: sample.sourceRevision.source.bundleIdentifier,
                device: device?.localIdentifier ?? fallback
            )
            return Sample(start: sample.startDate, end: sample.endDate, value: value, stream: stream)
        }
    }

    struct SleepIntervals: Sendable {
        let day: Date
        let intervals: [DateInterval]
    }

    static func sleepIntervals(for day: VitalSourceDay, through now: Date, calendar: Calendar) -> SleepIntervals? {
        let stages = day.adopted.map {
            SleepStage(stage: .unspecified, duration: $0.end.timeIntervalSince($0.start), startDate: $0.start, endDate: $0.end)
        }
        let primary = DetectNapsUseCase.sleepSessions(from: stages)
            .filter { calendar.isDate($0.end, inSameDayAs: day.day) }
            .max { $0.end.timeIntervalSince($0.start) < $1.end.timeIntervalSince($1.start) }
        guard let primary, primary.end < now else { return nil }
        var intervals: [DateInterval] = []
        for stage in primary.stages where stage.startDate < stage.endDate {
            if let last = intervals.last, stage.startDate <= last.end {
                intervals[intervals.count - 1] = DateInterval(start: last.start, end: max(last.end, stage.endDate))
            } else {
                intervals.append(DateInterval(start: stage.startDate, end: stage.endDate))
            }
        }
        return SleepIntervals(day: day.day, intervals: intervals)
    }

    static func nightlyMedians(sleep: [SleepIntervals], samples: [Sample]) -> [EvaluateNightlyHRVAlertUseCase.Night] {
        sleep.flatMap { night -> [EvaluateNightlyHRVAlertUseCase.Night] in
            guard let start = night.intervals.first?.start, let end = night.intervals.last?.end else { return [] }
            let asleep = samples.filter { sample in
                sample.start >= start && sample.start < end && (1...500).contains(sample.value)
                    && night.intervals.contains { sample.start >= $0.start && sample.start < $0.end && sample.end <= $0.end }
            }
            return Dictionary(grouping: asleep, by: \.stream).map { stream, readings in
                let sorted = readings.map(\.value).sorted()
                let middle = sorted.count / 2
                let median = (sorted[(sorted.count - 1) / 2] + sorted[middle]) / 2
                return EvaluateNightlyHRVAlertUseCase.Night(day: night.day, stream: stream, value: median)
            }
        }
    }
}

/// Coalesces overlapping HRV and sleep updates while allowing one recheck if a
/// second delivery arrived while the first query was waiting for HealthKit.
actor NightlyHRVNotificationResolver {
    let query: any NightlyHRVQuerying
    let settings: NotificationSettingsStore
    let throttle: NotificationThrottleStore
    let delivery: any NotificationService

    private var pendingUpdate: Date?
    private var evaluating = false

    init(
        query: any NightlyHRVQuerying,
        settings: NotificationSettingsStore,
        throttle: NotificationThrottleStore,
        delivery: any NotificationService
    ) {
        self.query = query
        self.settings = settings
        self.throttle = throttle
        self.delivery = delivery
    }

    func evaluate(now: Date) async {
        guard settings.isEnabled(for: .hrvAnomaly), !throttle.hasClaimedNightlyHRVEpisode(now: now) else { return }
        if evaluating {
            pendingUpdate = max(now, pendingUpdate ?? now)
            return
        }
        evaluating = true
        defer { evaluating = false }
        var next: Date? = now
        while let date = next {
            await evaluateOnce(now: date)
            next = pendingUpdate
            pendingUpdate = nil
        }
    }

    private func evaluateOnce(now: Date) async {
        guard !throttle.hasClaimedNightlyHRVEpisode(now: now), await delivery.isAuthorized() else { return }
        do {
            let nights = try await query.fetchNights(through: now, calendar: throttle.calendar)
            guard settings.isEnabled(for: .hrvAnomaly),
                  let value = throttle.claimNightlyHRVAlert(nights: nights, now: now) else { return }
            await delivery.send(EvaluateHealthInsightUseCase.nightlyHRVAlert(value: value, date: now))
        } catch {
            AppLogger.notification.error("[BGEvaluator] Failed to resolve overnight HRV: \(error.localizedDescription)")
        }
    }
}
