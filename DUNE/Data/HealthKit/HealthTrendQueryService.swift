import Foundation

protocol HealthTrendQuerying: Sendable {
    func fetchDays(for metric: HealthTrendMetric, referenceDate: Date, calendar: Calendar) async throws -> [HealthTrendDay]
}

struct HealthTrendQueryService: HealthTrendQuerying {
    private let sleep: any SleepQuerying
    private let hrv: any HRVQuerying
    private let steps: any StepsQuerying
    private let body: any BodyCompositionQuerying

    init(manager: HealthKitManager = .shared) {
        sleep = SleepQueryService(manager: manager)
        hrv = HRVQueryService(manager: manager)
        steps = StepsQueryService(manager: manager)
        body = BodyCompositionQueryService(manager: manager)
    }

    init(sleep: any SleepQuerying, hrv: any HRVQuerying, steps: any StepsQuerying, body: any BodyCompositionQuerying) {
        self.sleep = sleep
        self.hrv = hrv
        self.steps = steps
        self.body = body
    }

    func fetchDays(for metric: HealthTrendMetric, referenceDate: Date, calendar: Calendar = .current) async throws -> [HealthTrendDay] {
        let end = calendar.startOfDay(for: referenceDate)
        guard let start = calendar.date(byAdding: .day, value: -31, to: end) else { return [] }
        let days: [HealthTrendDay]
        switch metric {
        case .sleep:
            days = try await sleep.fetchDailySleepDurations(start: start, end: end).map { .init(date: $0.date, value: $0.totalMinutes) }
        case .hrv:
            days = try await hrv.fetchHRVCollection(start: start, end: end, interval: DateComponents(day: 1)).map { .init(date: $0.date, value: $0.average) }
        case .restingHeartRate:
            days = try await hrv.fetchRHRCollection(start: start, end: end, interval: DateComponents(day: 1)).map { .init(date: $0.date, value: $0.average) }
        case .steps:
            days = try await steps.fetchStepsCollection(start: start, end: end, interval: DateComponents(day: 1)).map { .init(date: $0.date, value: $0.sum) }
        case .weight:
            let samples = try await body.fetchWeight(start: start, end: end)
            days = EvaluateHealthTrendUseCase.dailyWeightAverages(
                samples.map { .init(date: $0.date, value: $0.value) }, calendar: calendar
            )
        }
        return days.filter { $0.date >= start && $0.date < end }.sorted { $0.date < $1.date }
    }
}
