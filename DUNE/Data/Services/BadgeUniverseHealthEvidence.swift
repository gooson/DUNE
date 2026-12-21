import Foundation
import HealthKit
import SwiftData

@MainActor
enum BadgeUniverseHealthEvidence {
    static func load(context: ModelContext, canLoadHealthKitData: Bool,
                     now: Date = Date(), calendar: Calendar = .current) async -> [BadgeUniverseEvidence] {
        typealias Aggregation = BadgeUniverseHealthAggregation
        let snapshots = (try? context.fetch(FetchDescriptor<HourlyScoreSnapshot>())) ?? []
        let observations = snapshots.map { snapshot in
            Aggregation.ScoreObservation(date: snapshot.date, updatedAt: snapshot.createdAt,
                scores: ["condition": snapshot.conditionScore, "readiness": snapshot.readinessScore,
                         "wellness": snapshot.wellnessScore, "sleep": snapshot.sleepScore].compactMapValues { $0 },
                sourceID: "snapshot:\(snapshot.date.timeIntervalSince1970):\(snapshot.createdAt.timeIntervalSince1970)")
        }
        var result: [BadgeUniverseEvidence] = []
        var sleepFallback: [Aggregation.ScoreObservation] = []
#if os(iOS)
        if let ledger = IntakePhoneStore.shared.badgeEvidenceLedger {
            result += Aggregation.intake(ledger, now: now, calendar: calendar)
        }
#endif
        var bodyPoints: [String: [BadgeUniverseEvidence]] = [:]
        for record in (try? context.fetch(FetchDescriptor<BodyCompositionRecord>())) ?? [] where record.date <= now {
            let values: [(String, Double?, ClosedRange<Double>)] = [
                ("body.weight.weeks", record.weight, 0.01...500),
                ("body.bodyFat.weeks", record.bodyFatPercentage, 0.01...100)
            ]
            for (series, value, range) in values {
                guard let value, value.isFinite, range.contains(value) else { continue }
                bodyPoints[series, default: []].append(.init(series: series, date: record.date, value: 1, sourceID: record.id.uuidString))
            }
            // Muscle mass is not lean body mass: never substitute one for the other.
        }
        let inbody = ((try? context.fetch(FetchDescriptor<InBodyMeasurementRecord>())) ?? []).filter {
            $0.date <= now && $0.measurement?.isValid(at: now) == true
        }.map { BadgeUniverseEvidence(series: "", date: $0.date, value: 1, sourceID: $0.id.uuidString) }
        result += Aggregation.countDays(inbody, series: "body.inbody.weeks", calendar: calendar, weekly: true)
        let posture = ((try? context.fetch(FetchDescriptor<PostureAssessmentRecord>())) ?? []).filter {
            $0.date <= now && !$0.allMetrics.isEmpty
        }.map { BadgeUniverseEvidence(series: "", date: $0.date, value: 1, sourceID: $0.id.uuidString) }
        result += Aggregation.countDays(posture, series: "wellness.posture-record", calendar: calendar, weekly: true)

        // HabitLog has no historical goal/schedule/category and completedAt is set even
        // for partial records. Those plan-dependent series intentionally remain pending.
        if canLoadHealthKitData && HealthKitManager.shared.isAvailable && !Task.isCancelled {
            async let quantities = quantityHistory(now: now, calendar: calendar)
            async let sleep = sleepHistory(now: now, calendar: calendar)
            async let mindful = mindfulHistory(now: now)
            let (measurements, sleepDays, intervals) = await (quantities, sleep, mindful)
            let sleepPoints = sleepDays.map { day in
                BadgeUniverseEvidence(series: "", date: day.source.measuredAt, value: 1,
                                      sourceID: "sleep:\(day.source.day.timeIntervalSince1970)")
            }
            let sleepObservations = sleepDays.map {
                Aggregation.SleepObservation(day: $0.source.day, stages: $0.stages, isComplete: $0.isComplete)
            }
            let sleepResult = await Task.detached(priority: .utility) {
                Aggregation.sleep(sleepObservations, now: now, calendar: calendar)
            }.value
            result += sleepResult.evidence
            sleepFallback = sleepResult.scores
            for (series, points) in measurements {
                if series.hasPrefix("body.") { bodyPoints[series, default: []] += points }
                else if series.hasPrefix("wellness.coverage.") {
                    result += Aggregation.coverage(points, series: series, calendar: calendar)
                } else { result += Aggregation.countDays(points, series: series, calendar: calendar) }
            }
            let hrvDays = Set((measurements["vital.hrv.days"] ?? []).map { calendar.startOfDay(for: $0.date) })
            let baseline = (measurements["vital.rhr.days"] ?? []).filter { hrvDays.contains(calendar.startOfDay(for: $0.date)) }
            result += Aggregation.countDays(baseline, series: "condition.baseline", calendar: calendar)
            result += Aggregation.coverage(sleepPoints, series: "wellness.coverage.sleep", calendar: calendar)
            result += Aggregation.coverageAll([
                sleepPoints, measurements["wellness.coverage.rhr"] ?? [],
                measurements["wellness.coverage.steps"] ?? [], measurements["wellness.coverage.vo2max"] ?? []
            ], calendar: calendar)
            result += Aggregation.mindfulness(intervals, now: now, calendar: calendar)
        }
        for (series, points) in bodyPoints {
            result += Aggregation.countDays(points, series: series, calendar: calendar, weekly: true)
        }
        let capturedSleepFallback = sleepFallback
        result += await Task.detached(priority: .utility) {
            Aggregation.scores(observations, sleepFallback: capturedSleepFallback, now: now, calendar: calendar)
        }.value
        return result.sorted { $0.date == $1.date ? $0.series < $1.series : $0.date < $1.date }
    }

    /// Statistics retain measured-day presence without loading millions of pulse samples.
    /// At most three independent metric queries run together; every range ends at now.
    private static func quantityHistory(now: Date, calendar: Calendar) async -> [String: [BadgeUniverseEvidence]] {
        struct Metric: Sendable {
            let series: String
            let identifier: HKQuantityTypeIdentifier
            let unit: HKUnit
            let range: ClosedRange<Double>
        }
        let metrics: [Metric] = [
            .init(series: "vital.hrv.days", identifier: .heartRateVariabilitySDNN, unit: .secondUnit(with: .milli), range: 0.01...500),
            .init(series: "vital.rhr.days", identifier: .restingHeartRate, unit: .count().unitDivided(by: .minute()), range: 20...300),
            .init(series: "vital.heartRate.days", identifier: .heartRate, unit: .count().unitDivided(by: .minute()), range: 20...300),
            .init(series: "vital.spo2.days", identifier: .oxygenSaturation, unit: .percent(), range: 0.01...1),
            .init(series: "vital.respiratoryRate.days", identifier: .respiratoryRate, unit: .count().unitDivided(by: .minute()), range: 1...100),
            .init(series: "vital.wristTemperature.days", identifier: .appleSleepingWristTemperature, unit: .degreeCelsius(), range: 20...45),
            .init(series: "vital.heartRateRecovery.days", identifier: .heartRateRecoveryOneMinute, unit: .count().unitDivided(by: .minute()), range: 0...200),
            .init(series: "vital.breathingDisturbances.days", identifier: .appleSleepingBreathingDisturbances, unit: .count(), range: 0...1000),
            .init(series: "vital.vo2Max.days", identifier: .vo2Max, unit: HKUnit(from: "ml/kg*min"), range: 1...100),
            .init(series: "body.weight.weeks", identifier: .bodyMass, unit: .gramUnit(with: .kilo), range: 0.01...500),
            .init(series: "body.bodyFat.weeks", identifier: .bodyFatPercentage, unit: .percent(), range: 0.0001...1),
            .init(series: "body.leanBodyMass.weeks", identifier: .leanBodyMass, unit: .gramUnit(with: .kilo), range: 0.01...500),
            .init(series: "body.bmi.weeks", identifier: .bodyMassIndex, unit: .count(), range: 0.01...100),
            .init(series: "wellness.coverage.steps", identifier: .stepCount, unit: .count(), range: 0...200_000)
        ]
        var output: [String: [BadgeUniverseEvidence]] = [:]
        for offset in stride(from: 0, to: metrics.count, by: 3) {
            guard !Task.isCancelled else { break }
            let batch = Array(metrics[offset..<min(offset + 3, metrics.count)])
            let values = await withTaskGroup(of: (String, [BadgeUniverseEvidence]).self) { group in
                for metric in batch {
                    group.addTask {
                        let type = HKQuantityType(metric.identifier)
                        let manager = HealthKitManager.shared
                        let earliestQuery = HKSampleQueryDescriptor(predicates: [.quantitySample(type: type,
                            predicate: HKQuery.predicateForSamples(withStart: nil, end: now, options: .strictEndDate))],
                            sortDescriptors: [SortDescriptor(\HKQuantitySample.startDate)], limit: 1)
                        guard let earliest = try? await manager.execute(earliestQuery).first?.startDate else { return (metric.series, []) }
                        let boundary = await manager.limitedReadStartDate(for: type)
                        let start = max(calendar.startOfDay(for: earliest), boundary ?? .distantPast)
                        guard start < now else { return (metric.series, []) }
                        let cumulative = metric.identifier == .stepCount
                        let query = HKStatisticsCollectionQueryDescriptor(predicate: .quantitySample(type: type,
                            predicate: HKQuery.predicateForSamples(withStart: start, end: now, options: .strictEndDate)),
                            options: cumulative ? .cumulativeSum : .discreteAverage,
                            anchorDate: calendar.startOfDay(for: start), intervalComponents: DateComponents(day: 1))
                        guard let collection = try? await manager.executeStatisticsCollection(query) else { return (metric.series, []) }
                        var points: [BadgeUniverseEvidence] = []
                        collection.enumerateStatistics(from: start, to: now) { statistic, _ in
                            let quantity = cumulative ? statistic.sumQuantity() : statistic.averageQuantity()
                            guard let value = quantity?.doubleValue(for: metric.unit), value.isFinite, metric.range.contains(value) else { return }
                            // A completed measurement day is observable at its close. This avoids
                            // claiming midnight achievement before that day's measurements existed.
                            let date = min(statistic.endDate, now).addingTimeInterval(-0.001)
                            points.append(.init(series: metric.series, date: date, value: 1,
                                                sourceID: "hk:\(metric.series):\(statistic.startDate.timeIntervalSince1970)"))
                        }
                        return (metric.series, points)
                    }
                }
                var results: [(String, [BadgeUniverseEvidence])] = []
                for await value in group { results.append(value) }
                return results
            }
            for (series, points) in values { output[series] = points }
        }
        output["wellness.coverage.rhr"] = output["vital.rhr.days"]
        output["wellness.coverage.vo2max"] = output["vital.vo2Max.days"]
        return output
    }

    private static func sleepHistory(now: Date, calendar: Calendar) async -> [SleepQueryService.SourceStageDay] {
        guard let earliest = try? await MetricHistoryQueryService().earliestDate(for: .sleep) else { return [] }
        let boundary = await HealthKitManager.shared.limitedReadStartDate(for: HKCategoryType(.sleepAnalysis))
        var start = max(calendar.startOfDay(for: earliest), boundary ?? .distantPast)
        var points: [SleepQueryService.SourceStageDay] = []
        let service = SleepQueryService(manager: .shared)
        // Existing source-aware deduplication, restricted-access trimming and wake-day policy.
        while start < now && !Task.isCancelled {
            let end = min(calendar.date(byAdding: .day, value: 366, to: start) ?? now, now)
            guard end > start else { break }
            if let days = try? await service.fetchSourceStageDays(start: start, end: end, calendar: calendar) {
                points += days.filter { $0.source.value.isFinite && $0.source.value > 0
                    && $0.source.measuredAt <= now && !$0.source.adopted.isEmpty }
            }
            start = end
        }
        return points
    }

    private static func mindfulHistory(now: Date) async -> [DateInterval] {
        let manager = HealthKitManager.shared
        let type = HKCategoryType(.mindfulSession)
        let boundary = await manager.limitedReadStartDate(for: type)
        let query = HKSampleQueryDescriptor(predicates: [.categorySample(type: type,
            predicate: HKQuery.predicateForSamples(withStart: boundary, end: now, options: .strictEndDate))],
            sortDescriptors: [SortDescriptor(\HKCategorySample.startDate)])
        guard let samples = try? await manager.execute(query) else { return [] }
        return samples.compactMap { $0.startDate < $0.endDate && $0.endDate <= now ? DateInterval(start: $0.startDate, end: $0.endDate) : nil }
    }
}
