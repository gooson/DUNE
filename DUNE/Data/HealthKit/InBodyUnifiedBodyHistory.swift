import Foundation

/// Local body measurements stay queryable even when HealthKit writes are disabled.
/// This value snapshot can be shared with the existing detail and all-data query services.
struct InBodyUnifiedBodyHistory: BodyCompositionQuerying, MetricHistoryQuerying {
    let samples: [HealthMetric.Category: [BodyCompositionSample]]
    private let bodyService: any BodyCompositionQuerying
    private let historyService: any MetricHistoryQuerying

    init(
        samples: [HealthMetric.Category: [BodyCompositionSample]],
        bodyService: any BodyCompositionQuerying = BodyCompositionQueryService(manager: .shared),
        historyService: any MetricHistoryQuerying = MetricHistoryQueryService()
    ) {
        self.samples = samples
        self.bodyService = bodyService
        self.historyService = historyService
    }

    static func merge(local: [BodyCompositionSample], healthKit: [BodyCompositionSample]) -> [BodyCompositionSample] {
        let byMinute = Dictionary(grouping: local, by: { minute($0.date) })
        let unmatched = healthKit.filter { sample in
            !(byMinute[minute(sample.date)] ?? []).contains { abs($0.value - sample.value) < 0.001 }
        }
        return (local + unmatched).sorted { $0.date > $1.date }
    }

    private static func minute(_ date: Date) -> Double {
        floor(date.timeIntervalSince1970 / 60)
    }

    private func query(
        _ category: HealthMetric.Category, start: Date, end: Date,
        remote: @Sendable (Date, Date) async throws -> [BodyCompositionSample]
    ) async throws -> [BodyCompositionSample] {
        let local = (samples[category] ?? []).filter { $0.date >= start && $0.date < end }
        do {
            return Self.merge(local: local, healthKit: try await remote(start, end))
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            guard !local.isEmpty || samples[category]?.isEmpty == false else { throw error }
            return local.sorted { $0.date > $1.date }
        }
    }

    func fetchWeight(start: Date, end: Date) async throws -> [BodyCompositionSample] {
        try await query(.weight, start: start, end: end, remote: bodyService.fetchWeight)
    }

    func fetchBodyFat(start: Date, end: Date) async throws -> [BodyCompositionSample] {
        try await query(.bodyFat, start: start, end: end, remote: bodyService.fetchBodyFat)
    }

    func fetchLeanBodyMass(start: Date, end: Date) async throws -> [BodyCompositionSample] {
        try await query(.leanBodyMass, start: start, end: end, remote: bodyService.fetchLeanBodyMass)
    }

    func fetchBMI(start: Date, end: Date) async throws -> [BodyCompositionSample] {
        try await query(.bmi, start: start, end: end, remote: bodyService.fetchBMI)
    }

    func fetchWeight(days: Int) async throws -> [BodyCompositionSample] {
        let end = Date()
        return try await fetchWeight(start: start(days: days, before: end), end: end)
    }

    func fetchBodyFat(days: Int) async throws -> [BodyCompositionSample] {
        let end = Date()
        return try await fetchBodyFat(start: start(days: days, before: end), end: end)
    }

    func fetchLeanBodyMass(days: Int) async throws -> [BodyCompositionSample] {
        let end = Date()
        return try await fetchLeanBodyMass(start: start(days: days, before: end), end: end)
    }

    func fetchBMI(for date: Date) async throws -> Double? {
        let day = Calendar.current.startOfDay(for: date)
        guard let end = Calendar.current.date(byAdding: .day, value: 1, to: day) else { return nil }
        return try await fetchBMI(start: day, end: end).first?.value
    }

    func fetchLatestWeight(withinDays days: Int) async throws -> (value: Double, date: Date)? {
        try await latest(days: days, fetch: fetchWeight)
    }

    func fetchLatestBodyFat(withinDays days: Int) async throws -> (value: Double, date: Date)? {
        try await latest(days: days, fetch: fetchBodyFat)
    }

    func fetchLatestLeanBodyMass(withinDays days: Int) async throws -> (value: Double, date: Date)? {
        try await latest(days: days, fetch: fetchLeanBodyMass)
    }

    func fetchLatestBMI(withinDays days: Int) async throws -> (value: Double, date: Date)? {
        try await latest(days: days, fetch: fetchBMI)
    }

    private func latest(
        days: Int, fetch: @Sendable (Date, Date) async throws -> [BodyCompositionSample]
    ) async throws -> (value: Double, date: Date)? {
        let end = Calendar.current.startOfDay(for: Date())
        let sample = try await fetch(start(days: days, before: end), end).first
        return sample.map { ($0.value, $0.date) }
    }

    private func start(days: Int, before end: Date) -> Date {
        Calendar.current.date(byAdding: .day, value: -max(0, days), to: end) ?? end
    }

    func earliestDate(for category: HealthMetric.Category) async throws -> Date? {
        let local = samples[category]?.map(\.date).min()
        return try await combineDate(local: local, remote: { try await historyService.earliestDate(for: category) }, earliest: true)
    }

    func latestDate(for category: HealthMetric.Category, before end: Date) async throws -> Date? {
        let local = samples[category]?.map(\.date).filter { $0 < end }.max()
        return try await combineDate(local: local, remote: { try await historyService.latestDate(for: category, before: end) }, earliest: false)
    }

    private func combineDate(local: Date?, remote: () async throws -> Date?, earliest: Bool) async throws -> Date? {
        do {
            let other = try await remote()
            let dates = [local, other].compactMap { $0 }
            return earliest ? dates.min() : dates.max()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            guard let local else { throw error }
            return local
        }
    }

    func limitedReadStartDate(for category: HealthMetric.Category) async -> Date? {
        // The HealthKit access window does not restrict records entered in DUNE.
        if samples[category]?.isEmpty == false { return nil }
        return await historyService.limitedReadStartDate(for: category)
    }
}
