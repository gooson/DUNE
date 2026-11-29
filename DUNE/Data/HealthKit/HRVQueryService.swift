import HealthKit

protocol HRVQuerying: Sendable {
    func fetchHRVSamples(days: Int) async throws -> [HRVSample]
    func fetchHRVSamples(start: Date, end: Date) async throws -> [HRVSample]
    func fetchRestingHeartRate(for date: Date) async throws -> Double?
    func fetchLatestRestingHeartRate(withinDays days: Int) async throws -> (value: Double, date: Date)?
    func fetchLatestRestingHeartRate(withinCalendarDays days: Int) async throws -> (value: Double, date: Date)?
    func fetchHRVCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, average: Double)]
    func fetchRHRCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, min: Double, max: Double, average: Double)]
}

extension HRVQuerying {
    func fetchHRVSamples(start: Date, end: Date) async throws -> [HRVSample] {
        let days = max(1, Int(ceil(Date().timeIntervalSince(start) / 86400)))
        return try await fetchHRVSamples(days: days).filter { $0.date >= start && $0.date < end }
    }

    func fetchLatestRestingHeartRate(withinCalendarDays days: Int) async throws -> (value: Double, date: Date)? {
        try await fetchLatestRestingHeartRate(withinDays: days)
    }
}

struct HRVQueryService: HRVQuerying, Sendable {
    private let manager: HealthKitManager

    init(manager: HealthKitManager) {
        self.manager = manager
    }

    func fetchHRVSamples(days: Int) async throws -> [HRVSample] {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.hrvSamples(days: days)
        }
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -days, to: end) ?? end
        return try await fetchHRVSamples(start: start, end: end)
    }

    func fetchHRVSamples(start: Date, end: Date) async throws -> [HRVSample] {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            let days = max(1, Int(ceil(mockData.referenceDate.timeIntervalSince(start) / 86400)))
            return mockData.hrvSamples(days: days).filter { $0.date >= start && $0.date < end }
        }
        guard manager.isAvailable else { return [] }
        let type = HKQuantityType(.heartRateVariabilitySDNN)
        try await manager.ensureNotDenied(for: type)
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: start)
        guard queryStart < end else { return [] }
        let predicate = HKQuery.predicateForSamples(
            withStart: queryStart,
            end: end,
            options: .strictStartDate
        )

        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.heartRateVariabilitySDNN), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )

        let samples = try await manager.execute(descriptor)

        return samples.compactMap { sample in
            let value = sample.quantity.doubleValue(for: HKUnit.secondUnit(with: .milli))
            guard value >= 1, value <= 500 else { return nil } // Filter out invalid SDNN values
            return HRVSample(value: value, date: sample.startDate)
        }
    }

    func fetchRestingHeartRate(for date: Date) async throws -> Double? {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.restingHeartRate(for: date)
        }
        guard manager.isAvailable else { return nil }
        let type = HKQuantityType(.restingHeartRate)
        try await manager.ensureNotDenied(for: type)
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        guard let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            return nil
        }
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: startOfDay)
        guard queryStart < endOfDay else { return nil }

        let predicate = HKQuery.predicateForSamples(
            withStart: queryStart,
            end: endOfDay,
            options: .strictStartDate
        )

        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.restingHeartRate), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )

        let samples = try await manager.execute(descriptor)
        guard let value = samples.first?.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute())),
              value >= 20, value <= 300 else {
            return nil
        }
        return value
    }

    func fetchLatestRestingHeartRate(withinDays days: Int) async throws -> (value: Double, date: Date)? {
        let end = Date()
        let start = Calendar.current.date(byAdding: .day, value: -days, to: end)
        return try await fetchLatestRestingHeartRate(days: days, start: start, end: end)
    }

    func fetchLatestRestingHeartRate(withinCalendarDays days: Int) async throws -> (value: Double, date: Date)? {
        let end = Date()
        let start = Self.recentRestingHeartRateStart(days: days, referenceDate: end)
        return try await fetchLatestRestingHeartRate(days: days, start: start, end: end)
    }

    private func fetchLatestRestingHeartRate(days: Int, start: Date?, end: Date) async throws -> (value: Double, date: Date)? {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.latestRestingHeartRate(withinDays: days)
        }
        guard let start, manager.isAvailable else { return nil }
        let type = HKQuantityType(.restingHeartRate)
        try await manager.ensureNotDenied(for: type)
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: start)
        guard queryStart < end else { return nil }

        let predicate = HKQuery.predicateForSamples(
            withStart: queryStart,
            end: end,
            options: .strictStartDate
        )

        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.restingHeartRate), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: 1
        )

        let samples = try await manager.execute(descriptor)
        guard let sample = samples.first else { return nil }
        let value = sample.quantity.doubleValue(for: HKUnit.count().unitDivided(by: .minute()))
        guard value >= 20, value <= 300 else { return nil }
        return (value: value, date: sample.startDate)
    }

    static func recentRestingHeartRateStart(days: Int, referenceDate: Date, calendar: Calendar = .current) -> Date? {
        calendar.date(byAdding: .day, value: -days, to: calendar.startOfDay(for: referenceDate))
    }

    func fetchHRVCollection(
        start: Date,
        end: Date,
        interval: DateComponents
    ) async throws -> [(date: Date, average: Double)] {
        if let dates = MetricHistoryQueryService.longHistoryFixtureDates(start: start, end: end, interval: interval) {
            return dates.map { (date: $0, average: 50 + sin($0.timeIntervalSince1970 / 86400) * 5) }
        }
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.sharedHealthSnapshot.hrvSamples
                .filter { $0.date >= start && $0.date < end }
                .map { (date: Calendar.current.startOfDay(for: $0.date), average: $0.value) }
                .sorted { $0.date < $1.date }
        }
        guard manager.isAvailable else { return [] }
        let type = HKQuantityType(.heartRateVariabilitySDNN)
        try await manager.ensureNotDenied(for: type)
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: start)
        guard queryStart < end else { return [] }

        let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.heartRateVariabilitySDNN), predicate: predicate),
            options: .discreteAverage,
            anchorDate: start,
            intervalComponents: interval
        )

        let collection = try await manager.executeStatisticsCollection(descriptor)
        let unit = HKUnit.secondUnit(with: .milli)

        var results: [(date: Date, average: Double)] = []
        collection.enumerateStatistics(from: start, to: end) { statistics, _ in
            if let avg = statistics.averageQuantity()?.doubleValue(for: unit), avg >= 1, avg <= 500 {
                results.append((date: statistics.startDate, average: avg))
            }
        }
        return results
    }

    func fetchRHRCollection(
        start: Date,
        end: Date,
        interval: DateComponents
    ) async throws -> [(date: Date, min: Double, max: Double, average: Double)] {
        if let dates = MetricHistoryQueryService.longHistoryFixtureDates(start: start, end: end, interval: interval) {
            return dates.map { (date: $0, min: 55, max: 65, average: 60) }
        }
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.rhrCollection(start: start, end: end)
        }
        guard manager.isAvailable else { return [] }
        let type = HKQuantityType(.restingHeartRate)
        try await manager.ensureNotDenied(for: type)
        let queryStart = await manager.pointSampleQueryStart(for: type, intendedStart: start)
        guard queryStart < end else { return [] }

        let predicate = HKQuery.predicateForSamples(withStart: queryStart, end: end, options: .strictStartDate)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.restingHeartRate), predicate: predicate),
            options: [.discreteMin, .discreteMax, .discreteAverage],
            anchorDate: start,
            intervalComponents: interval
        )

        let collection = try await manager.executeStatisticsCollection(descriptor)
        let unit = HKUnit.count().unitDivided(by: .minute())

        var results: [(date: Date, min: Double, max: Double, average: Double)] = []
        collection.enumerateStatistics(from: start, to: end) { statistics, _ in
            guard let avg = statistics.averageQuantity()?.doubleValue(for: unit),
                  avg >= 20, avg <= 300 else { return }
            let minVal = max(20, statistics.minimumQuantity()?.doubleValue(for: unit) ?? avg)
            let maxVal = min(300, statistics.maximumQuantity()?.doubleValue(for: unit) ?? avg)
            results.append((date: statistics.startDate, min: minVal, max: maxVal, average: avg))
        }
        return results
    }
}
