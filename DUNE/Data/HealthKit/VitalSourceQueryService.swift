import Foundation
import HealthKit

struct VitalSourceQueryService: Sendable {
    private let manager: HealthKitManager
    private let calendar: Calendar

    init(manager: HealthKitManager = .shared, calendar: Calendar = .current) {
        self.manager = manager
        self.calendar = calendar
    }

    func fetch(_ metric: VitalSourceMetric, now: Date) async throws -> [VitalSourceDay] {
        guard manager.isAvailable else { return [] }
        // UI fixtures and active simulator mock data are supplied above this adapter.
        guard !ProcessInfo.processInfo.arguments.contains("--uitesting"),
              SimulatorAdvancedMockDataProvider.current(referenceDate: now) == nil else { return [] }
        switch metric {
        case .hrv:
            return try await fetchQuantityDays(
                type: HKQuantityType(.heartRateVariabilitySDNN),
                unit: .secondUnit(with: .milli), validRange: 1...500, now: now
            )
        case .rhr:
            return try await fetchQuantityDays(
                type: HKQuantityType(.restingHeartRate),
                unit: .count().unitDivided(by: .minute()), validRange: 20...300, now: now
            )
        case .sleep:
            return try await fetchSleepDays(now: now)
        }
    }

    /// Reference readings for an hour of saved stress history, without daily aggregation.
    func fetchStressContextHRV(from start: Date, to end: Date) async throws -> [VitalSourceRecord] {
        let type = HKQuantityType(.heartRateVariabilitySDNN)
        try await manager.ensureNotDenied(for: type)
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: start)
        guard queryStart < end else { return [] }
        let samples = try await quantitySamples(
            type: type, unit: .secondUnit(with: .milli), validRange: 1...500,
            from: queryStart, to: end
        )
        return Self.quantityCandidates(
            from: samples, unit: .secondUnit(with: .milli), validRange: 1...500, through: end
        ).map(\.record)
    }

    private func fetchQuantityDays(
        type: HKQuantityType,
        unit: HKUnit,
        validRange: ClosedRange<Double>,
        now: Date
    ) async throws -> [VitalSourceDay] {
        try await manager.ensureNotDenied(for: type)
        guard let firstDay = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: now)) else {
            return []
        }
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: firstDay)
        guard queryStart < now else { return [] }

        var visibleSamples = try await quantitySamples(
            type: type, unit: unit, validRange: validRange, from: queryStart, to: now
        )
        if visibleSamples.isEmpty, queryStart == firstDay {
            let boundary = await manager.limitedReadStartDate(for: type)
            if let prior = try await quantitySamples(
                type: type, unit: unit, validRange: validRange, from: boundary, to: firstDay, limit: 1
            ).first {
                let priorDay = calendar.startOfDay(for: prior.startDate)
                let nextDay = calendar.date(byAdding: .day, value: 1, to: priorDay) ?? firstDay
                visibleSamples = try await quantitySamples(
                    type: type, unit: unit, validRange: validRange, from: max(priorDay, boundary ?? priorDay), to: nextDay
                )
            }
        }
        let records = Self.quantityCandidates(from: visibleSamples, unit: unit, validRange: validRange, through: now)
        return Self.dailyQuantityReadings(from: records, calendar: calendar)
    }

    private func quantitySamples(
        type: HKQuantityType,
        unit: HKUnit,
        validRange: ClosedRange<Double>,
        from start: Date?,
        to end: Date,
        limit: Int? = nil
    ) async throws -> [HKQuantitySample] {
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate),
            HKQuery.predicateForQuantitySamples(
                with: .greaterThanOrEqualTo, quantity: HKQuantity(unit: unit, doubleValue: validRange.lowerBound)
            ),
            HKQuery.predicateForQuantitySamples(
                with: .lessThanOrEqualTo, quantity: HKQuantity(unit: unit, doubleValue: validRange.upperBound)
            )
        ])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: type, predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: limit
        )
        return try await manager.execute(descriptor)
    }

    private static func quantityCandidates(
        from samples: [HKQuantitySample],
        unit: HKUnit,
        validRange: ClosedRange<Double>,
        through now: Date
    ) -> [QuantityCandidate] {
        samples.compactMap { sample in
            let value = sample.quantity.doubleValue(for: unit)
            guard validRange.contains(value), sample.startDate <= now else { return nil }
            let source = sample.sourceRevision.source
            let record = VitalSourceRecord(
                source: source.name,
                device: sample.device?.name,
                value: value,
                start: sample.startDate,
                end: sample.endDate,
                receivedAt: nil
            )
            return QuantityCandidate(record: record, sourceID: source.bundleIdentifier, uuid: sample.uuid)
        }

    }

    static func dailyQuantityReadings(
        from candidates: [QuantityCandidate],
        calendar: Calendar
    ) -> [VitalSourceDay] {
        let grouped = Dictionary(grouping: candidates) { calendar.startOfDay(for: $0.record.start) }
        return grouped.compactMap { day, candidates in
            guard let selected = candidates.max(by: Self.precedesAsLatestMeasurement) else { return nil }
            let alternativeCutoff = selected.record.start.addingTimeInterval(-60)
            let alternativeEnd = selected.record.start.addingTimeInterval(60)
            let overlaps = candidates
                .filter {
                    $0.sourceID != selected.sourceID
                        && $0.record.start >= alternativeCutoff
                        && $0.record.start <= alternativeEnd
                }
                .sorted(by: Self.precedesAsLatestMeasurement)
                .map(\.record)
            return VitalSourceDay(
                day: day,
                value: selected.record.value,
                measuredAt: selected.record.start,
                adopted: [selected.record],
                overlaps: overlaps
            )
        }
        .sorted { $0.day < $1.day }
    }

    private func fetchSleepDays(now: Date) async throws -> [VitalSourceDay] {
        let sleepService = SleepQueryService(manager: manager)
        guard let firstDay = calendar.date(byAdding: .day, value: -27, to: calendar.startOfDay(for: now)) else {
            return []
        }
        let days = try await sleepService.fetchVitalSourceDays(start: firstDay, end: now, calendar: calendar)
        guard days.isEmpty else { return days }

        // Retain one prior sleep day so the UI can show the real latest reading when
        // no recent sleep has arrived. This does not fetch or synthesize full history.
        let sleepType = HKCategoryType(.sleepAnalysis)
        let limitedStart = await manager.limitedReadStartDate(for: sleepType)
        if let firstWindow = SleepQueryService.sleepQueryWindow(for: firstDay, calendar: calendar),
           limitedStart.map({ $0 < firstWindow.start }) ?? true {
            let olderQuery = HKSampleQueryDescriptor(
                predicates: [.categorySample(
                    type: sleepType,
                    predicate: Self.historicalSleepPredicate(start: limitedStart, end: firstWindow.start)
                )],
                sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
                limit: 1
            )
            if let prior = try await manager.execute(olderQuery).first,
               let anchor = calendar.date(byAdding: .hour, value: 12, to: prior.startDate) {
                let candidateDay = calendar.startOfDay(for: anchor)
                // A final stage after noon may continue the preceding wake day.
                let priorDay = calendar.date(byAdding: .day, value: -1, to: candidateDay) ?? candidateDay
                let candidateEnd = calendar.date(byAdding: .day, value: 1, to: candidateDay) ?? firstDay
                let olderDays = try await sleepService.fetchVitalSourceDays(
                    start: priorDay, end: min(candidateEnd, now), calendar: calendar
                ).filter { $0.day < firstDay }
                if let latest = olderDays.max(by: { $0.measuredAt < $1.measuredAt }) {
                    return [latest]
                }
            }
        }
        return days
    }

    static func historicalSleepPredicate(start: Date?, end: Date) -> NSPredicate {
        NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: start, end: end, options: []),
            // HealthKit raises an Objective-C exception for an IN comparison on category values.
            HKCategoryValueSleepAnalysis.predicateForSamples(equalTo: HKCategoryValueSleepAnalysis.allAsleepValues)
        ])
    }

    static func precedesAsLatestMeasurement(_ lhs: QuantityCandidate, _ rhs: QuantityCandidate) -> Bool {
        if lhs.record.start != rhs.record.start { return lhs.record.start < rhs.record.start }
        if lhs.record.end != rhs.record.end { return lhs.record.end < rhs.record.end }
        if lhs.record.source != rhs.record.source { return lhs.record.source > rhs.record.source }
        return lhs.uuid.uuidString < rhs.uuid.uuidString
    }

    struct QuantityCandidate {
        let record: VitalSourceRecord
        let sourceID: String
        let uuid: UUID
    }
}
