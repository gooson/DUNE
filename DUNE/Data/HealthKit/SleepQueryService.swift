import HealthKit

protocol SleepQuerying: Sendable {
    func fetchSleepStages(for date: Date) async throws -> [SleepStage]
    func fetchLatestSleepStages(withinDays days: Int) async throws -> (stages: [SleepStage], date: Date)?
    func fetchPreviousSleepDay(before day: Date, now: Date) async throws -> SleepQueryService.SourceStageDay?
    func fetchDailySleepDurations(start: Date, end: Date) async throws -> [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])]
    func fetchDailySleepDurations(start: Date, end: Date, calendar: Calendar) async throws -> [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])]
    func fetchLastNightSleepSummary(for date: Date) async throws -> SleepSummary?
}

extension SleepQuerying {
    func fetchPreviousSleepDay(before day: Date, now: Date) async throws -> SleepQueryService.SourceStageDay? { nil }

    /// Existing providers remain compatible; native queries override this to honor local days.
    func fetchDailySleepDurations(start: Date, end: Date, calendar: Calendar) async throws
        -> [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])] {
        try await fetchDailySleepDurations(start: start, end: end)
    }
}

struct SleepQueryService: SleepQuerying, Sendable {
    private let manager: HealthKitManager
    private static let primarySleepWindowEndHour = 12
    private static let extendedSleepWindowEndHour = 18
    private static let lateWakeContinuationGap: TimeInterval = 90 * 60

    init(manager: HealthKitManager) {
        self.manager = manager
    }

    func fetchSleepStages(for date: Date) async throws -> [SleepStage] {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.sleepStages(for: date)
        }
        guard manager.isAvailable else { return [] }
        try await manager.ensureNotDenied(for: HKCategoryType(.sleepAnalysis))
        let calendar = Calendar.current
        guard let queryWindow = Self.sleepQueryWindow(for: date, calendar: calendar) else {
            return [] 
        }

        let predicate = HKQuery.predicateForSamples(
            withStart: queryWindow.start,
            end: queryWindow.extendedEnd,
            options: .strictStartDate
        )

        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )

        let samples = try await manager.execute(descriptor)

        // Deduplicate with time-range-aware cross-source handling:
        // Watch data is preferred, but non-Watch fills gaps where Watch has no coverage.
        let stages = deduplicateAndConvert(samples)
        return Self.trimLateWakeContinuation(
            stages,
            primaryWindowEnd: queryWindow.primaryEnd
        )
    }

    // Keep the existing noon-anchored sleep day, but query a few more hours so
    // late wake stages after 12:00 are still available for trimming.
    static func sleepQueryWindow(
        for date: Date,
        calendar: Calendar = .current
    ) -> (start: Date, primaryEnd: Date, extendedEnd: Date)? {
        guard
            let previousDay = calendar.date(byAdding: .day, value: -1, to: date),
            let start = calendar.date(
                bySettingHour: Self.primarySleepWindowEndHour, minute: 0, second: 0, of: previousDay
            ),
            let primaryEnd = calendar.date(
                bySettingHour: Self.primarySleepWindowEndHour, minute: 0, second: 0, of: date
            ),
            let extendedEnd = calendar.date(
                bySettingHour: Self.extendedSleepWindowEndHour, minute: 0, second: 0, of: date
            )
        else {
            return nil
        }

        return (start: start, primaryEnd: primaryEnd, extendedEnd: extendedEnd)
    }

    // Only extend beyond the noon anchor when the later stages are still part of
    // the same contiguous sleep session. This avoids pulling in afternoon naps.
    static func trimLateWakeContinuation(
        _ stages: [SleepStage],
        primaryWindowEnd: Date,
        maxGap: TimeInterval = SleepQueryService.lateWakeContinuationGap
    ) -> [SleepStage] {
        guard !stages.isEmpty else { return [] }
        guard let lastPrimaryIndex = stages.lastIndex(where: { $0.startDate < primaryWindowEnd }) else {
            return stages
        }

        var endIndex = lastPrimaryIndex
        var previousEnd = stages[lastPrimaryIndex].endDate

        for index in stages.index(after: lastPrimaryIndex)..<stages.endIndex {
            let nextStage = stages[index]
            let gap = nextStage.startDate.timeIntervalSince(previousEnd)
            guard gap <= maxGap else { break }
            endIndex = index
            previousEnd = nextStage.endDate
        }

        return Array(stages[...endIndex])
    }

    private func mapSleepCategory(_ value: Int) -> SleepStage.Stage? {
        guard let category = HKCategoryValueSleepAnalysis(rawValue: value) else {
            return nil
        }
        switch category {
        case .awake:
            return .awake
        case .asleepCore:
            return .core
        case .asleepDeep:
            return .deep
        case .asleepREM:
            return .rem
        case .asleepUnspecified:
            return .unspecified
        case .inBed:
            return nil
        @unknown default:
            return nil
        }
    }

    // MARK: - Time-range-aware dedup

    /// Deduplicates sleep samples and converts to SleepStage in one pass.
    /// Watch data takes priority, but non-Watch data fills time gaps where Watch has no coverage.
    /// This prevents data loss when the Watch only covers part of the sleep session.
    private func deduplicateAndConvert(_ samples: [HKCategorySample]) -> [SleepStage] {
        deduplicateTagged(samples).map(\.stage)
    }

    private struct TaggedSleepStage {
        let sample: HKCategorySample
        let stage: SleepStage
    }

    private func deduplicateTagged(_ samples: [HKCategorySample]) -> [TaggedSleepStage] {
        guard !samples.isEmpty else { return [] }

        // 1. Partition by Watch vs non-Watch
        var watchSamples: [HKCategorySample] = []
        var nonWatchSamples: [HKCategorySample] = []
        for sample in samples {
            if isWatchSource(sample) {
                watchSamples.append(sample)
            } else {
                nonWatchSamples.append(sample)
            }
        }

        // 2. Same-source dedup within each group
        let dedupedWatch = deduplicateSameSourceGroup(watchSamples)
        let dedupedNonWatch = deduplicateSameSourceGroup(nonWatchSamples)

        // 3. Convert Watch samples → SleepStage
        var stages: [TaggedSleepStage] = dedupedWatch.compactMap { sample in
            guard let stage = mapSleepCategory(sample.value) else { return nil }
            return TaggedSleepStage(
                sample: sample,
                stage: SleepStage(
                    stage: stage,
                    duration: sample.endDate.timeIntervalSince(sample.startDate),
                    startDate: sample.startDate,
                    endDate: sample.endDate,
                    sourceName: sample.sourceRevision.source.name
                )
            )
        }

        // 4. Build merged Watch coverage intervals
        let watchCoverage = Self.mergedIntervals(stages.map { ($0.stage.startDate, $0.stage.endDate) })

        // 5. Non-Watch: trim against Watch coverage, keep remainder
        for sample in dedupedNonWatch {
            guard let stage = mapSleepCategory(sample.value) else { continue }
            let trimmed = Self.subtractIntervals(
                from: (sample.startDate, sample.endDate),
                subtracting: watchCoverage
            )
            for (start, end) in trimmed {
                let duration = end.timeIntervalSince(start)
                guard duration > 0 else { continue }
                stages.append(TaggedSleepStage(
                    sample: sample,
                    stage: SleepStage(
                        stage: stage,
                        duration: duration,
                        startDate: start,
                        endDate: end,
                        sourceName: sample.sourceRevision.source.name
                    )
                ))
            }
        }

        return stages.sorted { $0.stage.startDate < $1.stage.startDate }
    }

    /// Dedup within a single priority group (all-Watch or all-non-Watch).
    /// Same-source overlaps are kept (stage transitions). Cross-source uses longer-duration wins.
    private func deduplicateSameSourceGroup(_ samples: [HKCategorySample]) -> [HKCategorySample] {
        let sorted = samples.sorted { $0.startDate < $1.startDate }
        var result: [HKCategorySample] = []

        for sample in sorted {
            var overlapIndices: [Int] = []
            // Full scan instead of break-early sweep to handle unsorted result after mutations
            for i in 0..<result.count {
                let existing = result[i]
                if existing.startDate < sample.endDate && sample.startDate < existing.endDate {
                    overlapIndices.append(i)
                }
            }

            if overlapIndices.isEmpty {
                result.append(sample)
                continue
            }

            let sampleSource = sample.sourceRevision.source.bundleIdentifier
            let allSameSource = overlapIndices.allSatisfy {
                result[$0].sourceRevision.source.bundleIdentifier == sampleSource
            }
            if allSameSource {
                // Skip broad unspecified when specific stages already cover the period
                let category = HKCategoryValueSleepAnalysis(rawValue: sample.value)
                if category == .asleepUnspecified {
                    let hasSpecificOverlap = overlapIndices.contains { i in
                        let existing = HKCategoryValueSleepAnalysis(rawValue: result[i].value)
                        return existing != .asleepUnspecified && existing != .inBed
                    }
                    if hasSpecificOverlap { continue }
                }
                result.append(sample)
                continue
            }

            // Cross-source within same priority group: keep longer duration
            let sampleDuration = sample.endDate.timeIntervalSince(sample.startDate)
            let maxExistingDuration = overlapIndices.map {
                result[$0].endDate.timeIntervalSince(result[$0].startDate)
            }.max() ?? 0
            if sampleDuration > maxExistingDuration {
                for i in overlapIndices.sorted(by: >) {
                    result.remove(at: i)
                }
                result.append(sample)
            }
        }
        return result
    }

    // MARK: - Interval helpers

    /// Merges overlapping time intervals into non-overlapping sorted intervals.
    static func mergedIntervals(_ intervals: [(Date, Date)]) -> [(Date, Date)] {
        guard !intervals.isEmpty else { return [] }
        let sorted = intervals.sorted { $0.0 < $1.0 }
        var merged: [(Date, Date)] = [sorted[0]]
        for interval in sorted.dropFirst() {
            if interval.0 <= merged[merged.count - 1].1 {
                // Overlaps or adjacent — extend
                merged[merged.count - 1].1 = max(merged[merged.count - 1].1, interval.1)
            } else {
                merged.append(interval)
            }
        }
        return merged
    }

    /// Subtracts sorted non-overlapping intervals from a single interval.
    /// Returns the remaining portions of `from` not covered by `subtracting`.
    static func subtractIntervals(
        from interval: (Date, Date),
        subtracting: [(Date, Date)]
    ) -> [(Date, Date)] {
        guard !subtracting.isEmpty else { return [interval] }
        var result: [(Date, Date)] = []
        var currentStart = interval.0

        for sub in subtracting {
            // Skip subtraction intervals that end before our current position
            guard sub.1 > currentStart else { continue }
            // Stop if subtraction interval starts after our interval ends
            guard sub.0 < interval.1 else { break }

            // Keep the gap before this subtraction interval
            if sub.0 > currentStart {
                result.append((currentStart, min(sub.0, interval.1)))
            }
            currentStart = max(currentStart, sub.1)
        }

        // Keep the remainder after the last subtraction interval
        if currentStart < interval.1 {
            result.append((currentStart, interval.1))
        }
        return result
    }

    func fetchPreviousSleepDay(before day: Date, now: Date) async throws -> SourceStageDay? {
        try await VitalSourceQueryService(manager: manager).previousSleepDay(before: day, now: now)
    }

    func fetchLatestSleepStages(withinDays days: Int) async throws -> (stages: [SleepStage], date: Date)? {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.latestSleepStages(withinDays: days)
        }
        guard manager.isAvailable else { return nil }
        let calendar = Calendar.current
        let today = Date()
        for dayOffset in 0...days {
            guard let date = calendar.date(byAdding: .day, value: -dayOffset, to: today) else { continue }
            let stages = try await fetchSleepStages(for: date)
            let sleepStages = stages.filter { $0.stage != .awake }
            if !sleepStages.isEmpty {
                return (stages: stages, date: date)
            }
        }
        return nil
    }

    func fetchDailySleepDurations(
        start: Date,
        end: Date
    ) async throws -> [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])] {
        try await fetchDailySleepDurations(start: start, end: end, calendar: .current)
    }

    func fetchDailySleepDurations(
        start: Date,
        end: Date,
        calendar: Calendar
    ) async throws -> [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])] {
        if let dates = MetricHistoryQueryService.longHistoryFixtureDates(start: start, end: end, interval: DateComponents(day: 1)) {
            return dates.map { (date: $0, totalMinutes: 420, stageBreakdown: [.core: 300, .deep: 60, .rem: 60]) }
        }
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.sleepDailyDurations(start: start, end: end).map {
                (date: $0.date, totalMinutes: $0.totalMinutes, stageBreakdown: $0.stageBreakdown)
            }
        }
        guard manager.isAvailable, start < end else { return [] }
        let days = Self.sleepHistoryDays(start: start, end: end, calendar: calendar)
        guard let first = days.first, let last = days.last,
              let firstWindow = Self.sleepQueryWindow(for: first, calendar: calendar),
              let lastWindow = Self.sleepQueryWindow(for: last, calendar: calendar) else { return [] }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(
                type: HKCategoryType(.sleepAnalysis),
                predicate: HKQuery.predicateForSamples(withStart: firstWindow.start, end: lastWindow.extendedEnd, options: .strictStartDate)
            )],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        // One query for the window instead of hundreds of simultaneous daily queries.
        let samples = try await manager.execute(descriptor)
        let processing = Task.detached(priority: .userInitiated) { [self] in
            var results: [(date: Date, totalMinutes: Double, stageBreakdown: [SleepStage.Stage: Double])] = []
            var lower = 0
            for date in days {
                try Task.checkCancellation()
                guard let window = Self.sleepQueryWindow(for: date, calendar: calendar) else { continue }
                while lower < samples.count, samples[lower].startDate < window.start { lower += 1 }
                var upper = lower
                while upper < samples.count, samples[upper].startDate < window.extendedEnd { upper += 1 }
                // Preserve exactly the same daily source deduplication and late-wake policy.
                let stages = Self.trimLateWakeContinuation(
                    deduplicateAndConvert(Array(samples[lower..<upper])), primaryWindowEnd: window.primaryEnd
                ).filter { $0.stage != .awake }
                guard !stages.isEmpty else { continue }
                var breakdown: [SleepStage.Stage: Double] = [:]
                for stage in stages { breakdown[stage.stage, default: 0] += stage.duration / 60 }
                results.append((date, stages.reduce(0.0) { $0 + $1.duration / 60 }, breakdown))
            }
            return results // oldest-first
        }
        return try await withTaskCancellationHandler {
            try await processing.value
        } onCancel: {
            processing.cancel()
        }
    }

    struct SourceStageDay: Sendable {
        let source: VitalSourceDay
        let stages: [SleepStage]
        /// False when the access/query boundary can truncate this noon-anchored night.
        let isComplete: Bool
    }

    func fetchVitalSourceDays(
        start: Date, end: Date, calendar: Calendar = .current
    ) async throws -> [VitalSourceDay] {
        try await fetchSourceStageDays(start: start, end: end, calendar: calendar).map(\.source)
    }

    func fetchSourceStageDays(
        start: Date, end: Date, calendar: Calendar = .current
    ) async throws -> [SourceStageDay] {
        guard manager.isAvailable, start < end else { return [] }
        try await manager.ensureNotDenied(for: HKCategoryType(.sleepAnalysis))
        // Include the preceding wake day so a continuation after noon is not
        // counted again as the following day's sleep.
        let contextStart = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        let days = Self.sleepHistoryDays(start: contextStart, end: end, calendar: calendar)
        guard let first = days.first, let last = days.last,
              let firstWindow = Self.sleepQueryWindow(for: first, calendar: calendar),
              let lastWindow = Self.sleepQueryWindow(for: last, calendar: calendar) else { return [] }
        let limitedStart = await manager.limitedReadStartDate(for: HKCategoryType(.sleepAnalysis))
        let queryStart = max(firstWindow.start, limitedStart ?? firstWindow.start)
        let queryEnd = min(lastWindow.extendedEnd, end)
        guard queryStart < queryEnd else { return [] }
        let predicate = HKQuery.predicateForSamples(
            withStart: queryStart,
            end: queryEnd,
            options: [] // Keep intervals crossing a limited-access boundary.
        )
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: HKCategoryType(.sleepAnalysis), predicate: predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        let samples = try await manager.execute(descriptor)
        return try sourceStageDays(
            from: samples, start: start, end: end, calendar: calendar, limitedStart: limitedStart
        )
    }

    /// Existing source consumers keep the identical adoption/overlap result.
    func vitalSourceDays(
        from samples: [HKCategorySample], start: Date, end: Date,
        calendar: Calendar, limitedStart: Date? = nil
    ) throws -> [VitalSourceDay] {
        try sourceStageDays(from: samples, start: start, end: end,
                            calendar: calendar, limitedStart: limitedStart).map(\.source)
    }

    /// Shared replay exposes retained awake stages as well as source evidence.
    func sourceStageDays(
        from samples: [HKCategorySample], start: Date, end: Date,
        calendar: Calendar, limitedStart: Date? = nil
    ) throws -> [SourceStageDay] {
        let contextStart = calendar.date(byAdding: .day, value: -1, to: start) ?? start
        let days = Self.sleepHistoryDays(start: contextStart, end: end, calendar: calendar)
        let orderedSamples = samples.sorted { $0.startDate < $1.startDate }
        var consumedThrough: Date?
        var readings: [SourceStageDay] = []
        for date in days {
            try Task.checkCancellation()
            guard let window = Self.sleepQueryWindow(for: date, calendar: calendar) else { continue }
            let lowerBound = max(max(window.start, limitedStart ?? window.start), consumedThrough ?? window.start)
            let upperBound = min(window.extendedEnd, end)
            guard lowerBound < upperBound else { continue }
            let dailySamples = orderedSamples.filter {
                $0.endDate > lowerBound && $0.startDate < upperBound
            }
            let taggedStages = deduplicateTagged(dailySamples).compactMap { tagged -> TaggedSleepStage? in
                let stageStart = max(tagged.stage.startDate, lowerBound)
                let stageEnd = min(tagged.stage.endDate, upperBound)
                guard stageStart < stageEnd else { return nil }
                return TaggedSleepStage(sample: tagged.sample, stage: SleepStage(
                    stage: tagged.stage.stage, duration: stageEnd.timeIntervalSince(stageStart),
                    startDate: stageStart, endDate: stageEnd, sourceName: tagged.stage.sourceName
                ))
            }
            // An afternoon-only session belongs to the next noon-anchored day.
            guard taggedStages.contains(where: { $0.stage.startDate < window.primaryEnd }) else { continue }
            let retainedCount = Self.trimLateWakeContinuation(
                taggedStages.map(\.stage), primaryWindowEnd: window.primaryEnd
            ).count
            let retainedStages = Array(taggedStages.prefix(retainedCount))
            consumedThrough = retainedStages.map(\.stage.endDate).max() ?? consumedThrough
            let stages = retainedStages.map(\.stage).filter { $0.stage != .awake }
            guard !stages.isEmpty, date >= calendar.startOfDay(for: start) else { continue }

            let asleep = retainedStages.filter { $0.stage.stage != .awake }
            let bySample = Dictionary(grouping: asleep, by: { $0.sample.uuid })
            let usedBySample = bySample.mapValues { tagged in
                Self.mergedIntervals(tagged.map { ($0.stage.startDate, $0.stage.endDate) })
            }
            let adopted = bySample.values.flatMap { tagged -> [VitalSourceRecord] in
                guard let sample = tagged.first?.sample else { return [] }
                return (usedBySample[sample.uuid] ?? []).map { Self.sourceRecord(sample, interval: $0) }
            }
            let bySource = Dictionary(grouping: asleep, by: { $0.sample.sourceRevision.source.bundleIdentifier })
            let sourceIDs = Set(dailySamples.map { $0.sourceRevision.source.bundleIdentifier })
            let competingBySource = Dictionary(uniqueKeysWithValues: sourceIDs.map { sourceID in
                (sourceID, Self.mergedIntervals(bySource.filter { $0.key != sourceID }.values
                    .flatMap { $0.map { ($0.stage.startDate, $0.stage.endDate) } }))
            })
            let overlaps = dailySamples.flatMap { sample -> [VitalSourceRecord] in
                guard let stage = mapSleepCategory(sample.value), stage != .awake else { return [] }
                let interval = (max(sample.startDate, lowerBound), min(sample.endDate, upperBound))
                return Self.discardedSleepIntervals(
                    within: interval,
                    adopted: usedBySample[sample.uuid] ?? [],
                    competing: competingBySource[sample.sourceRevision.source.bundleIdentifier] ?? []
                ).map { Self.sourceRecord(sample, interval: $0) }
            }
            let totalMinutes = stages.reduce(0.0) { $0 + $1.duration / 60 }
            guard totalMinutes.isFinite, totalMinutes > 0, totalMinutes <= 1_440 else { continue }
            readings.append(SourceStageDay(source: VitalSourceDay(
                day: date,
                value: totalMinutes,
                measuredAt: stages.map(\.endDate).max() ?? date,
                adopted: adopted.sorted { $0.start < $1.start },
                overlaps: overlaps.sorted { $0.start < $1.start }
            ), stages: retainedStages.map(\.stage),
                isComplete: (limitedStart.map { $0 <= window.start } ?? true)
                    && end >= window.extendedEnd))
        }
        return readings
    }

    private static func sourceRecord(_ sample: HKCategorySample, interval: (Date, Date)) -> VitalSourceRecord {
        VitalSourceRecord(
            source: sample.sourceRevision.source.name,
            device: sample.device?.name,
            value: interval.1.timeIntervalSince(interval.0) / 60,
            start: interval.0,
            end: interval.1,
            receivedAt: nil
        )
    }

    /// Both source interval arrays are sorted and disjoint.
    static func discardedSleepIntervals(
        within sample: (Date, Date),
        adopted: [(Date, Date)],
        competing: [(Date, Date)]
    ) -> [(Date, Date)] {
        competing.flatMap { other -> [(Date, Date)] in
            let intersection = (max(sample.0, other.0), min(sample.1, other.1))
            guard intersection.0 < intersection.1 else { return [] }
            return subtractIntervals(from: intersection, subtracting: adopted)
        }
    }

    static func sleepHistoryDays(start: Date, end: Date, calendar: Calendar = .current) -> [Date] {
        guard start < end else { return [] }
        var days: [Date] = []
        var day = calendar.startOfDay(for: start)
        while day < end {
            days.append(day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let nextDay = calendar.startOfDay(for: next)
            guard nextDay > day else { break }
            day = nextDay
        }
        return days
    }

    func fetchLastNightSleepSummary(for date: Date) async throws -> SleepSummary? {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            let stages = mockData.sleepStages(for: date)
            return SleepSummary(stages: stages, date: date)
        }
        guard manager.isAvailable else { return nil }
        let stages = try await fetchSleepStages(for: date)
        return SleepSummary(stages: stages, date: date)
    }

    private func isWatchSource(_ sample: HKSample) -> Bool {
        Self.isWatchSource(
            productType: sample.sourceRevision.productType,
            bundleIdentifier: sample.sourceRevision.source.bundleIdentifier
        )
    }

    static func isWatchSource(productType: String?, bundleIdentifier: String) -> Bool {
        // 1. Product type check: most reliable (e.g., "Watch6,18", "Watch7,1")
        if let productType, productType.hasPrefix("Watch") {
            return true
        }
        // 2. Bundle ID fallback (e.g., com.apple.NanoHealthApp, watchkit child bundles)
        return bundleIdentifier.localizedCaseInsensitiveContains("watch")
            || bundleIdentifier.localizedCaseInsensitiveContains("nano")
    }
}
