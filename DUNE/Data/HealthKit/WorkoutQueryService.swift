import HealthKit

protocol WorkoutQuerying: Sendable {
    var isReminderHealthDataAvailable: Bool { get }
    func latestWorkoutDate(before date: Date, excludingIDs: Set<String>) async throws -> Date?
    func fetchWorkouts(days: Int) async throws -> [WorkoutSummary]
    func fetchWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary]
    func fetchActivityWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary]
    func fetchWorkouts(start: Date, end: Date, limit: Int) async throws -> [WorkoutSummary]
    func fetchArchivedWorkouts(recordIDs: Set<UUID>, excludingIDs: Set<String>) async throws -> [WorkoutSummary]
}

extension WorkoutQuerying {
    var isReminderHealthDataAvailable: Bool { true }

    func fetchActivityWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        try await fetchWorkouts(start: start, end: end)
    }

    func fetchArchivedWorkouts(recordIDs: Set<UUID>, excludingIDs: Set<String>) async throws -> [WorkoutSummary] {
        []
    }

    func latestWorkoutDate(before date: Date, excludingIDs: Set<String>) async throws -> Date? {
        try await fetchWorkouts(start: .distantPast, end: date)
            .lazy.filter {
                $0.date <= date && $0.duration.isFinite && $0.duration > 0 && !excludingIDs.contains($0.id)
            }
            .map(\.date).max()
    }

    /// Compatibility for existing providers; production applies the cap in HealthKit.
    func fetchWorkouts(start: Date, end: Date, limit: Int) async throws -> [WorkoutSummary] {
        let records = try await fetchWorkouts(start: start, end: end)
        return Array(records.sorted { $0.date > $1.date }.prefix(max(0, min(limit, 2_001))))
    }
}

struct WorkoutQueryService: WorkoutQuerying, Sendable {
    private let manager: HealthKitManager

    init(manager: HealthKitManager) {
        self.manager = manager
    }

    enum ArchiveLookupFailure: Error { case searchLimitReached }

    /// HealthKit cannot predicate on a record ID nested inside our archive metadata.
    /// Read bounded anchored pages and stop once every requested archive is found.
    func fetchArchivedWorkouts(recordIDs: Set<UUID>, excludingIDs: Set<String>) async throws -> [WorkoutSummary] {
        guard !recordIDs.isEmpty else { return [] }
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.workouts.map(\.summary)
                .filter { !excludingIDs.contains($0.id)
                    && $0.strengthArchive.map { recordIDs.contains($0.recordID)
                        && !excludingIDs.contains("record-\($0.recordID.uuidString)") } == true }
        }
        guard manager.isAvailable else {
            return try await macWorkoutHistory(start: .distantPast, end: Date().addingTimeInterval(1))
                .filter { !excludingIDs.contains($0.id)
                    && $0.strengthArchive.map { recordIDs.contains($0.recordID)
                        && !excludingIDs.contains("record-\($0.recordID.uuidString)") } == true }
        }
        try await manager.ensureNotDenied(for: HKObjectType.workoutType())
        do {
            return try await manager.archivedWorkouts(recordIDs: recordIDs, excludingIDs: excludingIDs)
        } catch let error as HKError where error.code == .errorAuthorizationNotDetermined {
            return []
        }
    }

    func fetchWorkouts(days: Int) async throws -> [WorkoutSummary] {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            let calendar = Calendar.current
            let endDate = mockData.referenceDate.addingTimeInterval(1)
            let startDate = calendar.date(byAdding: .day, value: -days, to: endDate) ?? endDate
            return mockData.workoutSummaries(start: startDate, end: endDate)
        }
        let calendar = Calendar.current
        let endDate = Date()
        guard let startDate = calendar.date(byAdding: .day, value: -days, to: endDate) else {
            return []
        }

        guard manager.isAvailable else { return try await macWorkoutHistory(start: startDate, end: endDate) }
        try await manager.ensureNotDenied(for: HKObjectType.workoutType())
        let predicate = HKQuery.predicateForSamples(
            withStart: startDate,
            end: endDate,
            options: .strictStartDate
        )

        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )

        let workouts = try await manager.execute(descriptor)

        return workouts.map { workout in
            toSummary(workout)
        }
    }

    func fetchWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        try await fetchWorkouts(start: start, end: end, includeDailyLoadDetails: false)
    }

    /// All running workouts, including history older than the paged exercise list.
    func fetchRunningWorkouts() async throws -> [WorkoutSummary] {
        let end = Date().addingTimeInterval(1)
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            let workouts = mockData.workoutSummaries(start: .distantPast, end: end)
                .filter { $0.activityType == .running }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-running-history-edge-fixture") {
                return try await RunningHistoryQueryFixture.shared.fetch(workouts)
            }
            #endif
            return workouts
        }
        guard manager.isAvailable else {
            return try await macWorkoutHistory(start: .distantPast, end: end)
                .filter { $0.activityType == .running }
        }
        try await manager.ensureNotDenied(for: HKObjectType.workoutType())
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForWorkouts(with: .running))],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )
        return try await manager.execute(descriptor).map(toSummary)
    }

    func fetchActivityWorkouts(start: Date, end: Date) async throws -> [WorkoutSummary] {
        try await fetchWorkouts(start: start, end: end, includeDailyLoadDetails: true)
    }

    /// Completed workouts that overlap this day, including sessions that began before midnight.
    func fetchStressContextWorkouts(from start: Date, to end: Date) async throws -> [CumulativeStressDay.Workout] {
        guard start < end else { return [] }
        let type = HKObjectType.workoutType()
        try await manager.ensureNotDenied(for: type)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .forward)]
        )
        return try await manager.execute(query).compactMap { workout in
            guard workout.startDate < end, workout.endDate > start,
                  workout.startDate < workout.endDate, workout.endDate <= end else { return nil }
            let name = HealthKitWorkoutTitle.resolveTitle(
                metadata: workout.metadata, activityType: WorkoutActivityType(healthKit: workout.workoutActivityType)
            )
            return CumulativeStressDay.Workout(
                id: workout.uuid, name: name,
                interval: DateInterval(start: workout.startDate, end: workout.endDate),
                source: workout.sourceRevision.source.name
            )
        }
    }

    private func fetchWorkouts(
        start: Date, end: Date, includeDailyLoadDetails: Bool
    ) async throws -> [WorkoutSummary] {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.workoutSummaries(start: start, end: end)
        }
        guard manager.isAvailable else { return try await macWorkoutHistory(start: start, end: end) }
        try await manager.ensureNotDenied(for: HKObjectType.workoutType())

        let predicate = HKQuery.predicateForSamples(
            withStart: start,
            end: end,
            options: .strictStartDate
        )

        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
        )

        let workouts = try await manager.execute(descriptor)

        let summaries = workouts.map { toSummary($0, includeDailyLoadDetails: includeDailyLoadDetails) }
        guard includeDailyLoadDetails else { return summaries }
        return await addingWorkoutEffort(to: summaries, workouts: workouts)
    }

    private func addingWorkoutEffort(
        to summaries: [WorkoutSummary], workouts: [HKWorkout]
    ) async -> [WorkoutSummary] {
        var result = summaries
        let indices = summaries.indices.filter { index in
            let summary = summaries[index]
            let input = DailyWorkoutLoadService.Workout(
                id: summary.id, name: summary.type, startedAt: summary.date, duration: summary.duration,
                zoneSeconds: summary.heartRateZoneSeconds, averageHeartRate: summary.heartRateAvg
            )
            return DailyWorkoutLoadService.contribution(input).source == .missingIntensity
        }
        let effort = EffortScoreService(manager: manager)
        let batchSize = 4
        for start in stride(from: 0, to: indices.count, by: batchSize) {
            guard !Task.isCancelled else { break }
            let batch = indices[start..<min(start + batchSize, indices.count)]
            await withTaskGroup(of: (Int, Double?).self) { tasks in
                for index in batch {
                    let workout = workouts[index]
                    tasks.addTask { (index, await effort.availableEffortScore(for: workout)) }
                }
                for await (index, score) in tasks {
                    result[index].dailyLoadEffortScore = score
                }
            }
        }
        return result
    }

    func fetchWorkouts(start: Date, end: Date, limit: Int) async throws -> [WorkoutSummary] {
        let boundedLimit = max(0, min(limit, 2_001))
        guard boundedLimit > 0 else { return [] }
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return Array(mockData.workoutSummaries(start: start, end: end)
                .sorted { $0.date > $1.date }.prefix(boundedLimit))
        }
        guard manager.isAvailable else { return Array(try await macWorkoutHistory(start: start, end: end).prefix(boundedLimit)) }
        try await manager.ensureNotDenied(for: HKObjectType.workoutType())
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: boundedLimit
        )
        return try await manager.execute(descriptor).map(toSummary)
    }

    private func macWorkoutHistory(start: Date, end: Date) async throws -> [WorkoutSummary] {
#if os(iOS)
        if ProcessInfo.processInfo.isiOSAppOnMac {
            return try await NearbyWorkoutCache.shared.workouts(
                start: start, end: end, scope: try? await NearbyWorkoutTransfer.accountScope()
            )
        }
#endif
        return []
    }

    var isReminderHealthDataAvailable: Bool {
        manager.isAvailable || SimulatorAdvancedMockDataProvider.current() != nil
    }

    func latestWorkoutDate(before date: Date, excludingIDs: Set<String>) async throws -> Date? {
        if let mockData = SimulatorAdvancedMockDataProvider.current() {
            return mockData.workoutSummaries(start: .distantPast, end: date.addingTimeInterval(1))
                .lazy.filter {
                    $0.date <= date && $0.duration.isFinite && $0.duration > 0 && !excludingIDs.contains($0.id)
                }
                .map(\.date).max()
        }
        guard manager.isAvailable else { return nil }

        let excludedUUIDs = Set(excludingIDs.compactMap { UUID(uuidString: $0) })
        let datePredicate = HKQuery.predicateForSamples(withStart: nil, end: date, options: .strictStartDate)
        let durationPredicate = HKQuery.predicateForWorkouts(with: .greaterThan, duration: 0)
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [datePredicate, durationPredicate])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(predicate)],
            sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)],
            limit: excludedUUIDs.count + 1
        )
        let workouts = try await manager.execute(descriptor, treatUnrequestedAuthorizationAsEmpty: false)
        return workouts.first { !excludedUUIDs.contains($0.uuid) }?.startDate
    }

    // MARK: - HKWorkout → WorkoutSummary

    func toSummary(_ workout: HKWorkout) -> WorkoutSummary {
        toSummary(workout, includeDailyLoadDetails: false)
    }

    private func toSummary(_ workout: HKWorkout, includeDailyLoadDetails: Bool) -> WorkoutSummary {
        let activityType = WorkoutActivityType(healthKit: workout.workoutActivityType)

        // Calories
        let calories = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
            .sumQuantity()?.doubleValue(for: .kilocalorie())

        // Distance — try activity-specific types first, fall back to walking/running
        let distance = extractDistance(workout)

        // Heart rate statistics
        let hrStats = workout.statistics(for: HKQuantityType(.heartRate))
        let hrAvg = validHR(hrStats?.averageQuantity()?.doubleValue(for: .bpmUnit))
        let hrMax = validHR(hrStats?.maximumQuantity()?.doubleValue(for: .bpmUnit))
        let hrMin = validHR(hrStats?.minimumQuantity()?.doubleValue(for: .bpmUnit))

        // Pace / Speed
        let paceAndSpeed = extractPaceAndSpeed(workout, activityType: activityType)

        // Elevation
        let elevation = extractElevation(workout.metadata)

        // Weather
        let (temp, condition, humidity) = extractWeather(workout.metadata)

        // Indoor
        let isIndoor = workout.metadata?[HKMetadataKeyIndoorWorkout] as? Bool

        // Step count
        let stepCount = workout.statistics(for: HKQuantityType(.stepCount))?
            .sumQuantity()?.doubleValue(for: .count())

        // Flights climbed (barometric altimeter, 1 flight ≈ 3m)
        let flightsClimbed = extractFlightsClimbed(workout)

        // Milestone detection
        let milestone = MilestoneDistance.detect(from: distance)

        let sourceBundleIdentifier = workout.sourceRevision.source.bundleIdentifier
        let isDUNEWorkout = WorkoutSourceClassifier.isFromAppFamily(sourceBundleIdentifier: sourceBundleIdentifier)
        let isGymKitWorkout = WorkoutSourceClassifier.isGymKitWorkout(
            sourceBundleIdentifier: sourceBundleIdentifier,
            metadata: workout.metadata
        )
        return WorkoutSummary(
            id: workout.uuid.uuidString,
            type: HealthKitWorkoutTitle.resolveTitle(
                metadata: workout.metadata,
                activityType: activityType
            ),
            activityType: activityType,
            duration: workout.duration,
            calories: calories,
            distance: distance,
            date: workout.startDate,
            isFromThisApp: isDUNEWorkout,
            isGymKitWorkout: isGymKitWorkout ? true : nil,
            strengthArchive: WorkoutStrengthArchive.read(from: workout.metadata, isDUNEWorkout: isDUNEWorkout),
            heartRateAvg: hrAvg,
            heartRateMax: hrMax,
            heartRateMin: hrMin,
            heartRateZoneSeconds: includeDailyLoadDetails ? recordedZoneSeconds(for: workout) : nil,
            endedAt: workout.endDate,
            workoutSourceName: includeDailyLoadDetails ? workout.sourceRevision.source.name : nil,
            averagePace: paceAndSpeed.pace,
            averageSpeed: paceAndSpeed.speed,
            elevationAscended: elevation,
            treadmillIncline: TreadmillIncline.read(from: workout.metadata, isDUNEWorkout: isDUNEWorkout),
            weatherTemperature: temp,
            weatherCondition: condition,
            weatherHumidity: humidity,
            isIndoor: isIndoor,
            stepCount: stepCount,
            flightsClimbed: flightsClimbed,
            milestoneDistance: milestone
        )
    }

    // MARK: - Extraction helpers

    private func recordedZoneSeconds(for workout: HKWorkout) -> [TimeInterval]? {
        guard let group = workout.zoneGroup(for: HKQuantityType(.heartRate)) else { return nil }
        return WorkoutZoneDistribution(group: group).zones.map(\.durationSeconds)
    }

    private func extractDistance(_ workout: HKWorkout) -> Double? {
        // Try walking/running first (most common) — max 500km per workout
        if let d = workout.statistics(for: HKQuantityType(.distanceWalkingRunning))?
            .sumQuantity()?.doubleValue(for: .meter()), d > 0, d.isFinite, d < 500_000 {
            return d
        }
        // Cycling
        if let d = workout.statistics(for: HKQuantityType(.distanceCycling))?
            .sumQuantity()?.doubleValue(for: .meter()), d > 0, d.isFinite, d < 500_000 {
            return d
        }
        // Swimming
        if let d = workout.statistics(for: HKQuantityType(.distanceSwimming))?
            .sumQuantity()?.doubleValue(for: .meter()), d > 0, d.isFinite, d < 500_000 {
            return d
        }
        return nil
    }

    private func extractPaceAndSpeed(
        _ workout: HKWorkout,
        activityType: WorkoutActivityType
    ) -> (pace: Double?, speed: Double?) {
        // Running speed → convert to pace (sec/km)
        if let speedStats = workout.statistics(for: HKQuantityType(.runningSpeed)) {
            if let avgSpeed = speedStats.averageQuantity()?.doubleValue(for: .metersPerSecond()),
               avgSpeed > 0, avgSpeed.isFinite {
                let paceSecPerKm = 1000.0 / avgSpeed
                // Validate: 1:00/km to 60:00/km
                let validPace = (paceSecPerKm >= 60 && paceSecPerKm <= 3600) ? paceSecPerKm : nil
                return (pace: validPace, speed: avgSpeed)
            }
        }

        // Fallback: compute pace from distance and duration for distance-based activities
        if activityType.isDistanceBased,
           let distance = extractDistance(workout),
           distance > 0, workout.duration > 0 {
            let speedMs = distance / workout.duration
            let paceSecPerKm = 1000.0 / speedMs
            let validPace = (paceSecPerKm >= 60 && paceSecPerKm <= 3600) ? paceSecPerKm : nil
            return (pace: validPace, speed: speedMs)
        }

        return (nil, nil)
    }

    private func extractElevation(_ metadata: [String: Any]?) -> Double? {
        guard let quantity = metadata?[HKMetadataKeyElevationAscended] as? HKQuantity else {
            return nil
        }
        let value = quantity.doubleValue(for: .meter())
        guard value >= 0, value.isFinite, value < 10_000 else { return nil }
        return value
    }

    private func extractWeather(_ metadata: [String: Any]?) -> (Double?, Int?, Double?) {
        let temp: Double? = {
            guard let q = metadata?[HKMetadataKeyWeatherTemperature] as? HKQuantity else { return nil }
            let value = q.doubleValue(for: .degreeCelsius())
            guard value.isFinite, value > -100, value < 100 else { return nil }
            return value
        }()

        let condition = (metadata?[HKMetadataKeyWeatherCondition] as? NSNumber)?.intValue

        let humidity: Double? = {
            guard let q = metadata?[HKMetadataKeyWeatherHumidity] as? HKQuantity else { return nil }
            let value = q.doubleValue(for: .percent())
            guard value.isFinite, value >= 0, value <= 100 else { return nil }
            return value
        }()

        return (temp, condition, humidity)
    }

    private func extractFlightsClimbed(_ workout: HKWorkout) -> Double? {
        guard let flights = workout.statistics(for: HKQuantityType(.flightsClimbed))?
            .sumQuantity()?.doubleValue(for: .count()),
              flights > 0, flights.isFinite, flights < 10_000 else { return nil }
        return flights
    }

    /// Validates heart rate is within physiological range (20-300 bpm).
    private func validHR(_ value: Double?) -> Double? {
        guard let v = value, v >= 20, v <= 300, v.isFinite else { return nil }
        return v
    }
}

// MARK: - HKUnit helpers

private extension HKUnit {
    static var bpmUnit: HKUnit {
        .count().unitDivided(by: .minute())
    }

    static func metersPerSecond() -> HKUnit {
        .meter().unitDivided(by: .second())
    }
}

#if DEBUG
/// First fetch fails; the retry simulates a removed workout and a missing HealthKit distance.
private actor RunningHistoryQueryFixture {
    static let shared = RunningHistoryQueryFixture()
    private var hasFailed = false

    func fetch(_ workouts: [WorkoutSummary]) throws -> [WorkoutSummary] {
        if !hasFailed {
            hasFailed = true
            throw HealthKitError.notAvailable
        }
        return workouts.filter { $0.id != "mock-workout-running-tempo" }.map { workout in
            guard workout.id == "mock-workout-running-older" else { return workout }
            return WorkoutSummary(id: workout.id, type: workout.type, activityType: .running,
                                  duration: workout.duration, calories: workout.calories, distance: nil,
                                  date: workout.date, isFromThisApp: workout.isFromThisApp)
        }
    }
}
#endif
