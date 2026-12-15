import Foundation
import HealthKit
import OSLog
import SwiftData

enum WellnessRecordCoverageLoader {
    typealias Coverage = WellnessRecordCoverage

    static func fetch(now: Date = .now, service: SharedHealthDataService? = nil) async throws -> Coverage {
        let window = Coverage.Window(now: now)
        if usesMirror, let service {
            return coverage(from: await service.fetchSnapshot(), window: window)
        }
        let limitedStarts = try await readBoundaries(window: window)
        let incompleteSleepDays = sleepDaysCrossingBoundary(limitedStarts[.sleep], in: window)
        return try await withThrowingTaskGroup(of: (Coverage.Metric, Coverage.History).self) { group in
            for metric in Coverage.Metric.allCases {
                group.addTask {
                    do {
                        let readings = try await fetch(metric, window: window, boundary: limitedStarts[metric])
                        try Task.checkCancellation()
                        return (metric, .init(readings: readings, window: window))
                    } catch {
                        try Task.checkCancellation()
                        return (metric, .unavailable)
                    }
                }
            }
            var histories: [Coverage.Metric: Coverage.History] = [:]
            for try await (metric, history) in group {
                histories[metric] = history
            }
            try Task.checkCancellation()
            return Coverage(window: window, histories: histories, limitedStarts: limitedStarts,
                            checkedAt: .now, incompleteSleepDays: incompleteSleepDays)
        }
    }

    private static func readBoundaries(window: Coverage.Window) async throws -> [Coverage.Metric: Date] {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--uitesting"), let scenario = process.environment["DUNE_UI_VITAL_SOURCE"] {
            guard scenario == "coverage-limited",
                  let day = window.days.dropLast(2).last,
                  let boundary = window.calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)
            else { return [:] }
            return [.sleep: boundary, .rhr: boundary, .steps: boundary]
        }
        #endif
        guard HealthKitManager.shared.isAvailable else { return [:] }
        do {
            return try await HealthKitManager.shared.wellnessCoverageReadBoundaries()
        } catch {
            AppLogger.healthKit.notice("Could not confirm Wellness record history boundaries")
            throw error
        }
    }

    static func sleepDaysCrossingBoundary(_ boundary: Date?, in window: Coverage.Window) -> Set<Date> {
        guard let boundary else { return [] }
        return Set(window.days.filter { day in
            guard let interval = SleepQueryService.sleepQueryWindow(for: day, calendar: window.calendar) else { return false }
            return interval.start < boundary && boundary < interval.primaryEnd
        })
    }

    private static func fetch(_ metric: Coverage.Metric, window: Coverage.Window, boundary: Date?) async throws -> [Coverage.Reading] {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--uitesting"), let scenario = process.environment["DUNE_UI_VITAL_SOURCE"] {
            if scenario == "coverage-partial", metric == .rhr { throw QueryError.unavailable }
            if metric == .steps {
                return window.days.suffix(4).map {
                    .init(day: $0, measuredAt: $0, value: 6_400, sources: [])
                }
            }
            if metric == .vo2max {
                guard scenario == "forming" || scenario == "coverage-limited" else { return [] }
                let measurement = window.lastDay.addingTimeInterval(13 * 3600)
                return [.init(day: measurement, measuredAt: measurement, value: 38.5,
                              sources: ["Apple Watch · Apple Health"])]
            }
        }
        #endif
        guard HealthKitManager.shared.isAvailable else { throw QueryError.unavailable }

        switch metric {
        case .sleep, .rhr:
            // The vital reader uses the reference date as both its inclusive last day
            // and its upper timestamp. End just before the start of today.
            let lastInstant = Date(timeIntervalSinceReferenceDate: window.end.timeIntervalSinceReferenceDate.nextDown)
            let days = try await VitalSourceLoader.fetch(metric == .sleep ? .sleep : .rhr, now: lastInstant)
            return days.map { day in
                let sources = day.adopted.map { record in
                    [record.device, record.source].compactMap { $0 }.joined(separator: " · ")
                }
                return .init(day: day.day, measuredAt: day.measuredAt, value: day.value,
                             sources: Array(Set(sources)).sorted(), vitalDay: day)
            }
        case .steps:
            let start = window.firstCompleteDay(from: boundary)
            guard start < window.end else { return [] }
            let steps = try await StepsQueryService(manager: .shared).fetchStepsCollection(
                start: start, end: window.end, interval: DateComponents(day: 1)
            )
            return steps.map { .init(day: $0.date, measuredAt: $0.date, value: $0.sum, sources: []) }
        case .vo2max:
            let start = max(window.start, boundary ?? window.start)
            guard start < window.end else { return [] }
            let samples = try await VitalsQueryService(manager: .shared).fetchVO2MaxHistory(start: start, end: window.end)
            return samples.map { sample in
                let source = [sample.deviceName, sample.sourceName].compactMap { $0 }.joined(separator: " · ")
                return .init(day: sample.date, measuredAt: sample.date, value: sample.value,
                             sources: source.isEmpty ? [] : [source])
            }
        }
    }

    private enum QueryError: Error { case unavailable }
}

extension WellnessRecordCoverageLoader {
    typealias BodyAge = WellnessBodyAgeExperiment

    private static var usesMirror: Bool {
        #if os(iOS)
        if ProcessInfo.processInfo.isiOSAppOnMac { return true }
        #endif
        return !HealthKitManager.shared.isAvailable
    }

    static func bodyAgeResearchAccess(service: SharedHealthDataService?, container: ModelContainer) -> WellnessBodyAgeResearchAccess {
        #if DEBUG
        let process = ProcessInfo.processInfo
        if process.arguments.contains("--uitesting"),
           let scenario = process.environment["DUNE_UI_BODY_AGE"] {
            return .init(load: {
                let coverage = Coverage.Window(now: .now)
                let dates = coverage.days.suffix(BodyAge.dayCount)
                let ready = scenario == "ready"
                let partial = scenario == "partial"
                let days = dates.enumerated().map { index, date in
                    BodyAge.Day(
                        date: date, restingBPM: ready || (partial && index >= 9) ? 60 : nil,
                        sleepMinutes: ready ? 420 : nil,
                        activity: .init(date: date, steps: 7_057, watchHours: 14, zoneMinutes: 35,
                                        runMinutes: partial && index == 13 ? 5 : nil,
                                        strengthMinutes: ready && index < 4 ? 45 : nil,
                                        fallbackMinutes: partial && index == 13 ? 5 : nil,
                                        measuredZoneMinutes: ready ? 35 : nil)
                    )
                }
                var reads: [BodyAge.Metric: BodyAge.ReadEvidence] = [:]
                if scenario == "failed" { reads[.sleep] = .init(failed: true) }
                if partial { reads[.restingHeartRate] = .init(limitedStart: dates.suffix(5).first) }
                return BodyAge(chronologicalAge: 43, days: days, window: ageWindow(coverage), reads: reads)
            }, requestBirthDateAccess: nil)
        }
        #endif
        if usesMirror {
            return .init(load: {
                guard let service else { return .init(chronologicalAge: nil, days: []) }
                await service.invalidateCache()
                let snapshot = await withBodyAgeSupplement(service.fetchSnapshot(), container: container)
                return bodyAge(from: snapshot, now: .now)
            }, requestBirthDateAccess: nil)
        }
        let load: @Sendable () async -> BodyAge = {
            await nativeBodyAge(service: service, container: container)
        }
        return .init(
            load: load,
            requestBirthDateAccess: { try await HealthKitManager.shared.requestBodyAgeBirthDateAccess() },
            loadAfterPermissionChange: {
                // HealthKit also represents denied reads as absent records. Re-read
                // on return even when the explicit history boundary has not changed.
                await service?.invalidateCache()
                return await load()
            }
        )
    }

    private static func nativeBodyAge(service: SharedHealthDataService?, container: ModelContainer) async -> BodyAge {
        guard let service else { return failedBodyAge(window: ageWindow(Coverage.Window(now: .now))) }
        async let snapshotRead = service.fetchSnapshot()
        let boundaries = try? await HealthKitManager.shared.bodyAgeReadBoundaries()
        var snapshot = await snapshotRead
        let supplement = await loadSupplement(snapshot, container: container)
        snapshot.bodyAgeSupplement = supplement.value
        let reads = bodyAgeReads(snapshot: snapshot, boundaries: boundaries ?? [:], failures: supplement.failures)
        return bodyAge(from: snapshot, now: .now, reads: reads, historyCheckFailed: boundaries == nil)
    }

    private static func ageWindow(_ coverage: Coverage.Window) -> DateInterval? {
        guard let start = coverage.days.suffix(BodyAge.dayCount).first else { return nil }
        return DateInterval(start: start, end: coverage.end)
    }

    private static func failedBodyAge(window: DateInterval?) -> BodyAge {
        let reads = Dictionary(uniqueKeysWithValues: BodyAge.Metric.allCases.map { ($0, BodyAge.ReadEvidence(failed: true)) })
        return .init(chronologicalAge: nil, days: [], window: window, reads: reads)
    }

    private static func bodyAgeReads(
        snapshot: SharedHealthSnapshot, boundaries: [BodyAge.Metric: BodyAge.ReadEvidence], failures: Set<BodyAge.Metric>
    ) -> [BodyAge.Metric: BodyAge.ReadEvidence] {
        var failures = failures
        if !snapshot.failedSources.isDisjoint(with: [.rhrCollection, .latestRHR, .yesterdayRHR]) {
            failures.insert(.restingHeartRate)
        }
        if !snapshot.failedSources.isDisjoint(with: [.sleepDailyDurations, .yesterdaySleepStages]) {
            failures.insert(.sleep)
        }
        return Dictionary(uniqueKeysWithValues: BodyAge.Metric.allCases.map {
            var evidence = boundaries[$0] ?? .init()
            evidence.failed = failures.contains($0)
            return ($0, evidence)
        })
    }

    static func coverage(from snapshot: SharedHealthSnapshot, window: Coverage.Window) -> Coverage {
        func history(_ values: [(Date, Double)], failed: Bool = false) -> Coverage.History {
            let readings = values.map { Coverage.Reading(day: $0.0, measuredAt: $0.0, value: $0.1, sources: []) }
            return failed && values.isEmpty ? .unavailable : .init(readings: readings, window: window)
        }
        var rhr = snapshot.rhrCollection.map { ($0.date, $0.average) }
        if let latest = snapshot.latestRHR { rhr.append((latest.date, latest.value)) }
        var sleep = snapshot.sleepDailyDurations.map { ($0.date, $0.totalMinutes) }
        if let yesterday = window.calendar.date(byAdding: .day, value: -1, to: snapshot.fetchedAt) {
            let day = window.calendar.startOfDay(for: yesterday)
            if let bpm = snapshot.yesterdayRHR { rhr.append((day, bpm)) }
            if let summary = SleepSummary(stages: snapshot.yesterdaySleepStages, date: day) {
                sleep.append((day, summary.totalSleepMinutes))
            }
        }
        let steps = (snapshot.bodyAgeSupplement?.activity ?? []).compactMap { row in
            row.steps.map { (row.date, $0) }
        }
        return .init(window: window, histories: [
            .rhr: history(rhr, failed: snapshot.failedSources.contains(.rhrCollection)),
            .sleep: history(sleep, failed: snapshot.failedSources.contains(.sleepDailyDurations)),
            .steps: history(steps),
            .vo2max: .records([:])
        ])
    }

    static func bodyAge(
        from snapshot: SharedHealthSnapshot, now: Date, calendar: Calendar = .current,
        reads: [BodyAge.Metric: BodyAge.ReadEvidence]? = nil, historyCheckFailed: Bool = false
    ) -> BodyAge {
        let window = Coverage.Window(now: now, calendar: calendar)
        let records = coverage(from: snapshot, window: window)
        let supplement = snapshot.bodyAgeSupplement
        // Yesterday's snapshot can contain a partial day that must not become a completed night at midnight.
        let sourceEnd = calendar.startOfDay(for: snapshot.fetchedAt)
        let days = window.days.suffix(BodyAge.dayCount).filter { $0 < sourceEnd }.map { day in
            func value(_ metric: Coverage.Metric) -> Double? {
                guard case .records(let values) = records[metric] else { return nil }
                return values[day]?.value
            }
            return BodyAge.Day(
                date: day, restingBPM: value(.rhr), sleepMinutes: value(.sleep),
                activity: supplement?.activity.first { $0.date == day }
            )
        }
        let sameDay = calendar.isDate(snapshot.fetchedAt, inSameDayAs: now)
        let age = supplement?.age.flatMap { BodyAge.ageRange.contains($0) ? $0 : nil }
        return .init(
            chronologicalAge: days.isEmpty ? nil : age, days: days, peakVO2: sameDay ? supplement?.peakVO2 : nil,
            window: ageWindow(window), reads: reads ?? bodyAgeReads(snapshot: snapshot, boundaries: [:], failures: []),
            historyCheckFailed: historyCheckFailed
        )
    }

    private static let supplements = BodyAgeSupplementCache()

    static func withBodyAgeSupplement(
        _ snapshot: SharedHealthSnapshot, container: ModelContainer
    ) async -> SharedHealthSnapshot {
        if snapshot.bodyAgeSupplement != nil { return snapshot }
        var copy = snapshot
        copy.bodyAgeSupplement = await loadSupplement(snapshot, container: container).value
        return copy
    }

    private static func loadSupplement(_ snapshot: SharedHealthSnapshot, container: ModelContainer) async -> BodyAgeSupplementCache.Read {
        let birth = usesMirror ? nil : await HealthKitManager.shared.bodyAgeBirthDate()
        let age = birth.flatMap { BodyAge.age(from: $0, on: snapshot.fetchedAt, timeZone: .current) }
        return await supplements.load(snapshot: snapshot, age: age, container: container, mirrored: usesMirror)
    }
}

// Coalesce on-screen, nearby and background reads for the same source snapshot.
private actor BodyAgeSupplementCache {
    typealias BodyAge = WellnessBodyAgeExperiment
    struct Read: Sendable {
        let value: BodyAge.Supplement
        let failures: Set<BodyAge.Metric>
    }

    private var current: (date: Date, age: Int?, container: ObjectIdentifier, task: Task<Read, Never>)?

    func load(
        snapshot: SharedHealthSnapshot, age: Int?, container: ModelContainer, mirrored: Bool
    ) async -> Read {
        let identity = ObjectIdentifier(container)
        if !mirrored, let current, current.date == snapshot.fetchedAt, current.age == age,
           current.container == identity { return await current.task.value }
        let task = Task {
            let calendar = Calendar.current
            let days = WellnessRecordCoverageLoader.bodyAge(from: snapshot, now: snapshot.fetchedAt).days
            let end = calendar.startOfDay(for: snapshot.fetchedAt)
            let start = days.first?.date ?? end
            let window = DateInterval(start: start, end: end)
            async let steps = mirrored ? nil : try? StepsQueryService(manager: .shared).fetchStepsCollection(
                start: start, end: end, interval: DateComponents(day: 1)
            )
            async let watch = mirrored || age == nil ? nil : try? HealthKitManager.shared.bodyAgeWatchDays(
                start: start, end: end, calendar: calendar
            )
            async let oxygen = mirrored ? nil : try? VitalsQueryService(manager: .shared).fetchVO2MaxHistory(start: start, end: end)
            async let workouts = try? Self.workouts(window: window, mirrored: mirrored)
            let local = Self.localWorkouts(window: window, container: container)
            let (counts, pulse, vo2, sessions) = await (steps, watch, oxygen, workouts)
            var readings = pulse ?? [:]
            for workout in (sessions ?? []) + (local ?? []) {
                workout.merge(into: &readings, window: window, calendar: calendar)
            }
            let activity = days.map { day in
                (readings[day.date] ?? .init()).activity(
                    date: day.date, age: age, restingBPM: day.restingBPM,
                    steps: counts?.first { $0.date == day.date }?.sum
                )
            }
            let peak = vo2?.filter { $0.date >= start && $0.date < end }.map(\.value).max()
            var failures = Set<BodyAge.Metric>()
            if !mirrored && age != nil && pulse == nil { failures.insert(.zones) }
            if sessions == nil || local == nil { failures.formUnion([.zones, .strength]) }
            return Read(value: .init(age: age, activity: activity, peakVO2: peak), failures: failures)
        }
        if !mirrored { current = (snapshot.fetchedAt, age, identity, task) }
        return await task.value
    }

    private static func localWorkouts(window: DateInterval, container: ModelContainer) -> [BodyAge.Workout]? {
        let start = window.start.addingTimeInterval(-86_400)
        let end = window.end
        let context = ModelContext(container)
        let query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate {
            $0.date >= start && $0.date < end && !$0.isFromHealthKit
        })
        return (try? context.fetch(query))?.compactMap { record in
            guard record.healthKitWorkoutID == nil else { return nil }
            let hasReps = record.completedSets.contains { ($0.reps ?? 0) > 0 }
            let type: WorkoutActivityType? = hasReps ? .traditionalStrengthTraining : .resolveCardioActivity(
                from: record.exerciseDefinitionID ?? "", name: record.exerciseType
            )
            guard let type else { return nil }
            return BodyAge.Workout(
                type: type, start: record.date, duration: record.duration,
                steps: record.stepCount.map(Double.init), cadence: record.averageCadenceStepsPerMinute
            )
        }
    }

    private static func workouts(window: DateInterval, mirrored: Bool) async throws -> [BodyAge.Workout] {
        if mirrored {
            let records = try await WorkoutQueryService(manager: .shared).fetchWorkouts(
                start: window.start.addingTimeInterval(-86_400), end: window.end
            )
            return records.compactMap {
                BodyAge.Workout(type: $0.activityType, start: $0.date, duration: $0.duration, steps: $0.stepCount)
            }
        }
        let manager = HealthKitManager.shared
        try await manager.ensureNotDenied(for: HKObjectType.workoutType())
        let predicate = HKQuery.predicateForSamples(withStart: window.start, end: window.end, options: [])
        let query = HKSampleQueryDescriptor(predicates: [.workout(predicate)], sortDescriptors: [SortDescriptor(\.startDate)])
        return try await manager.execute(query).compactMap { workout in
            guard workout.startDate < workout.endDate else { return nil }
            let steps = workout.statistics(for: HKQuantityType(.stepCount))?.sumQuantity()?.doubleValue(for: .count())
            guard var session = BodyAge.Workout(
                type: WorkoutActivityType(healthKit: workout.workoutActivityType), start: workout.startDate,
                duration: min(workout.duration, workout.endDate.timeIntervalSince(workout.startDate)), steps: steps
            ) else { return nil }
            let events = (workout.workoutEvents ?? []).sorted { $0.dateInterval.start < $1.dateInterval.start }
            session.pauses = CardioWorkoutDetailQuery.pauseIntervals(
                events, in: .init(start: workout.startDate, end: workout.endDate)
            )
            session.end = workout.endDate
            return session
        }
    }
}

extension WellnessBodyAgeExperiment.Workout {
    init?(type: WorkoutActivityType, start: Date, duration: TimeInterval, steps: Double?, cadence: Double? = nil) {
        guard (60...86_400).contains(duration) else { return nil }
        let kind: Kind
        switch type {
        case .running:
            let rate = cadence ?? steps.map { $0 * 60 / duration }
            kind = (130...300).contains(rate ?? 0) ? .fastRun : .run
        case .stairClimbing, .stairStepper, .stepTraining:
            kind = .stairs
        case .traditionalStrengthTraining, .functionalStrengthTraining:
            kind = .strength
        default:
            return nil
        }
        self.init(kind: kind, start: start, duration: duration)
    }
}
