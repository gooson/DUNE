import Foundation
import HealthKit

protocol NightlyHRVQuerying: Sendable {
    func fetchNights(through now: Date, calendar: Calendar) async throws -> [EvaluateNightlyHRVAlertUseCase.Night]
}

struct NightlyHRVQueryService: NightlyHRVQuerying {
    struct Sample: Sendable {
        let start: Date
        let end: Date
        let value: Double
        let stream: EvaluateNightlyHRVAlertUseCase.Stream
    }

    let manager: HealthKitManager

    func fetchNights(through now: Date, calendar: Calendar) async throws -> [EvaluateNightlyHRVAlertUseCase.Night] {
        guard manager.isAvailable else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let firstDay = calendar.date(byAdding: .day, value: 1 - EvaluateNightlyHRVAlertUseCase.historyDays, to: today) else {
            return []
        }
        let sleep = SleepQueryService(manager: manager)
        // Avoid looking up a month of history on each HRV update before the latest
        // sleep record has arrived. Either HealthKit observer can wake this path.
        let currentSleep = try await sleep.fetchVitalSourceDays(start: today, end: now, calendar: calendar)
        let currentNights = currentSleep.compactMap { Self.sleepIntervals(for: $0, through: now, calendar: calendar) }
        guard let current = currentNights.first,
              let firstInterval = current.intervals.first, let lastInterval = current.intervals.last else { return [] }
        let recentSamples = try await fetchSamples(from: firstInterval.start, to: lastInterval.end)
        let latest = Self.nightlyMedians(sleep: [current], samples: recentSamples)
        guard !latest.isEmpty else { return [] }

        let historySleep = try await sleep.fetchVitalSourceDays(start: firstDay, end: today, calendar: calendar)
        // Yesterday's wake day can extend past noon, but never into today's night.
        let history = historySleep.compactMap { Self.sleepIntervals(for: $0, through: today, calendar: calendar) }
        guard let start = history.first?.intervals.first?.start,
              let end = history.last?.intervals.last?.end else { return latest }
        let historicalSamples = try await fetchSamples(from: start, to: end)
        return Self.nightlyMedians(sleep: history, samples: historicalSamples) + latest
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
        guard settings.isEnabled(for: .hrvAnomaly), !throttle.hasEvaluatedNightlyHRV(now: now) else { return }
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
        guard !throttle.hasEvaluatedNightlyHRV(now: now), await delivery.isAuthorized() else { return }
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
