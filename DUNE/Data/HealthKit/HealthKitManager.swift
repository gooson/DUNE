import Foundation
import HealthKit
import OSLog

protocol HealthKitManaging: Sendable {
    var isAvailable: Bool { get }
    func requestAuthorization() async throws
    func saveMindfulSession(start: Date, end: Date) async throws
}

actor HealthKitManager: HealthKitManaging {
    static let shared = HealthKitManager()
    private static let persistedWindowKey = "healthkit.limitedReadAccessWindow.v1"
    private static let pendingConditionChangeKey = "healthkit.pendingConditionAccessChange.v1"
    private static let pendingWidgetChangeKey = "healthkit.pendingWidgetAccessChange.v1"
    private static let pendingWidgetMetricsKey = "healthkit.pendingWidgetAccessMetrics.v1"

    private let store = HKHealthStore()
    private let logger = AppLogger.healthKit
    private var accessWindow: HealthDataAccessWindow
    private var hasPendingConditionAccessChange: Bool
    private var pendingWidgetAccessChangeID: String?
    private var pendingWidgetMetrics: [WidgetSurfaceMetric]

    struct WidgetAccessChange: Sendable {
        let id: String
        let metrics: [WidgetSurfaceMetric]
    }

    init() {
        pendingWidgetAccessChangeID = UserDefaults.standard.string(forKey: Self.pendingWidgetChangeKey)
        pendingWidgetMetrics = UserDefaults.standard.stringArray(forKey: Self.pendingWidgetMetricsKey)?
            .compactMap(WidgetSurfaceMetric.init(rawValue:)) ?? WidgetSurfaceMetric.allCases
        hasPendingConditionAccessChange = UserDefaults.standard.bool(
            forKey: Self.pendingConditionChangeKey
        )
        if let saved = UserDefaults.standard.data(forKey: Self.persistedWindowKey),
           let window = try? JSONDecoder().decode(HealthDataAccessWindow.self, from: saved) {
            accessWindow = window
        } else {
            accessWindow = HealthDataAccessWindow()
        }
    }

    private let readTypes: Set<HKSampleType> = [
        HKQuantityType(.heartRateVariabilitySDNN),
        HKQuantityType(.restingHeartRate),
        HKQuantityType(.heartRate),
        HKQuantityType(.stepCount),
        HKQuantityType(.flightsClimbed),
        HKCategoryType(.sleepAnalysis),
        HKCategoryType(.mindfulSession),
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.distanceWalkingRunning),
        HKQuantityType(.distanceCycling),
        HKQuantityType(.distanceSwimming),
        HKQuantityType(.runningSpeed),
        HKSeriesType.workoutRoute(),
        HKQuantityType(.bodyMass),
        HKQuantityType(.bodyFatPercentage),
        HKQuantityType(.leanBodyMass),
        HKQuantityType(.height),
        HKQuantityType(.bodyMassIndex),
        HKQuantityType(.workoutEffortScore),
        HKQuantityType(.estimatedWorkoutEffortScore),
        // Vitals (Wellness tab)
        HKQuantityType(.oxygenSaturation),
        HKQuantityType(.respiratoryRate),
        HKQuantityType(.vo2Max),
        HKQuantityType(.heartRateRecoveryOneMinute),
        HKQuantityType(.appleSleepingWristTemperature),
        HKQuantityType(.appleSleepingBreathingDisturbances),
    ]

    /// Exposed for `HKWorkoutBuilder` which requires a store reference at init.
    var healthStore: HKHealthStore { store }

    nonisolated var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    private let standardShareTypes: Set<HKSampleType> = [
        HKQuantityType(.activeEnergyBurned),
        HKQuantityType(.distanceWalkingRunning),
        HKQuantityType.workoutType(),
        HKSeriesType.workoutRoute(),
        HKCategoryType(.mindfulSession),
    ]

    private var standardReadTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>(readTypes)
        types.insert(HKObjectType.workoutType())
        types.insert(HKObjectType.activitySummaryType())
        return types
    }

    func requestAuthorization() async throws {
        try await requestAuthorization(toShare: standardShareTypes)
    }

    func requestWorkoutContextAuthorization() async throws -> Bool {
        try await requestAuthorization(toShare: standardShareTypes, refreshAccessWindow: false)
        return store.authorizationStatus(for: .workoutType()) == .sharingAuthorized
    }

    func needsAuthorizationRequest() async throws -> Bool {
        guard isAvailable else { return false }
        return try await store.statusForAuthorizationRequest(
            toShare: standardShareTypes,
            read: standardReadTypes
        ) == .shouldRequest
    }

    func requestBodyCompositionWriteAuthorization() async throws {
        try await requestBodyCompositionWriteAuthorization(for: [
            HKQuantityType(.bodyMass), HKQuantityType(.bodyFatPercentage), HKQuantityType(.leanBodyMass),
        ])
    }

    func requestBodyCompositionWriteAuthorization(for types: Set<HKQuantityType>) async throws {
        try await requestAuthorization(toShare: Set(types.map { $0 as HKSampleType }))
    }

    private func requestAuthorization(
        toShare shareTypes: Set<HKSampleType>,
        refreshAccessWindow: Bool = true
    ) async throws {
        guard isAvailable else {
            logger.error("HealthKit not available on this device")
            throw HealthKitError.notAvailable
        }
        do {
            try await store.requestAuthorization(
                toShare: shareTypes,
                read: standardReadTypes
            )
            if refreshAccessWindow { _ = await refreshLimitedReadAccessWindow() }
            logger.info("HealthKit authorization requested successfully")
        } catch {
            logger.error("HealthKit authorization failed: \(error.localizedDescription)")
            throw error
        }
    }

    func authorizationStatus(for type: HKObjectType) -> HKAuthorizationStatus {
        store.authorizationStatus(for: type)
    }

    /// Recheck after authorization and when the app resumes from Health settings.
    /// A missing result is ambiguous and never means that read access was granted.
    @discardableResult
    func refreshLimitedReadAccessWindow() async -> Bool {
        let previous = accessWindow
        guard isAvailable else {
            accessWindow = HealthDataAccessWindow()
            recordWidgetAccessChange(comparedTo: previous)
            return previous != accessWindow
        }
        do {
            let dates = try await store.earliestAuthorizedSampleDate(
                for: readTypes.union([HKObjectType.workoutType()])
            )
            accessWindow = HealthDataAccessWindow(
                limitedStartDates: Dictionary(
                    uniqueKeysWithValues: dates.map { ($0.key.identifier, $0.value) }
                )
            )
        } catch {
            // Preserve a known limited boundary until HealthKit can confirm a
            // replacement; a temporary error is not evidence of full access.
            logger.error("HealthKit read window unavailable: \(error.localizedDescription)")
            return false
        }
        let conditionTypes = [
            HKQuantityType(.heartRateVariabilitySDNN).identifier,
            HKQuantityType(.restingHeartRate).identifier
        ]
        let conditionChanged = accessWindow.changesConditionAccess(
            comparedTo: previous, for: conditionTypes
        )
        if conditionChanged {
            hasPendingConditionAccessChange = true
            UserDefaults.standard.set(true, forKey: Self.pendingConditionChangeKey)
        }
        recordWidgetAccessChange(comparedTo: previous)
        if let saved = try? JSONEncoder().encode(accessWindow) {
            UserDefaults.standard.set(saved, forKey: Self.persistedWindowKey)
        }
        return previous != accessWindow
    }

    /// Authorization can refresh the window before the app's foreground path runs.
    /// Keep this durable until invalidation succeeds, including across a crash.
    func conditionAccessChangePending() -> Bool {
        hasPendingConditionAccessChange
    }

    func acknowledgeConditionAccessChange() {
        hasPendingConditionAccessChange = false
        UserDefaults.standard.set(false, forKey: Self.pendingConditionChangeKey)
    }

    /// Authorization helpers may consume the changed-window return value before the app resumes.
    /// Keep a durable token until the widget file has actually been invalidated.
    func widgetAccessChangePending() -> WidgetAccessChange? {
        pendingWidgetAccessChangeID.map { WidgetAccessChange(id: $0, metrics: pendingWidgetMetrics) }
    }

    func acknowledgeWidgetAccessChange(_ changeID: String) {
        guard pendingWidgetAccessChangeID == changeID else { return }
        pendingWidgetAccessChangeID = nil
        pendingWidgetMetrics = []
        UserDefaults.standard.removeObject(forKey: Self.pendingWidgetChangeKey)
        UserDefaults.standard.removeObject(forKey: Self.pendingWidgetMetricsKey)
    }

    private func recordWidgetAccessChange(comparedTo previous: HealthDataAccessWindow) {
        let affected = Self.affectedWidgetMetrics(previous: previous, current: accessWindow)
        guard !affected.isEmpty else { return }
        let existing = pendingWidgetAccessChangeID == nil ? [] : pendingWidgetMetrics
        pendingWidgetMetrics = Self.mergingWidgetMetrics(existing, with: affected)
        let changeID = UUID().uuidString
        pendingWidgetAccessChangeID = changeID
        UserDefaults.standard.set(pendingWidgetMetrics.map(\.rawValue), forKey: Self.pendingWidgetMetricsKey)
        UserDefaults.standard.set(changeID, forKey: Self.pendingWidgetChangeKey)
    }

    nonisolated static func mergingWidgetMetrics(
        _ existing: [WidgetSurfaceMetric],
        with affected: [WidgetSurfaceMetric]
    ) -> [WidgetSurfaceMetric] {
        WidgetSurfaceMetric.allCases.filter { existing.contains($0) || affected.contains($0) }
    }

    /// Match the inputs of the condition, training readiness, and wellness use cases.
    nonisolated static func affectedWidgetMetrics(
        previous: HealthDataAccessWindow,
        current: HealthDataAccessWindow
    ) -> [WidgetSurfaceMetric] {
        func changed(_ identifiers: [String]) -> Bool {
            current.changesConditionAccess(comparedTo: previous, for: identifiers)
        }
        let conditionChanged = changed([
            HKQuantityType(.heartRateVariabilitySDNN).identifier,
            HKQuantityType(.restingHeartRate).identifier
        ])
        let sleepChanged = changed([HKCategoryType(.sleepAnalysis).identifier])
        let workoutsChanged = changed([HKObjectType.workoutType().identifier])
        let weightChanged = changed([HKQuantityType(.bodyMass).identifier])
        return WidgetSurfaceMetric.allCases.filter { metric in
            switch metric {
            case .condition: conditionChanged
            case .readiness: conditionChanged || sleepChanged || workoutsChanged
            case .wellness: conditionChanged || sleepChanged || weightChanged
            }
        }
    }

    func limitedReadStartDate(for type: HKObjectType) -> Date? {
#if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        let limitedMetricTypes = [
            HKQuantityType(.heartRateVariabilitySDNN).identifier,
            HKQuantityType(.restingHeartRate).identifier
        ]
        if arguments.contains("--uitesting"),
           arguments.contains("--uitest-limited-health-history"),
           limitedMetricTypes.contains(type.identifier) {
            // Deterministic authorization window for simulator UI coverage.
            return Calendar.current.date(
                byAdding: .day,
                value: -2,
                to: Calendar.current.startOfDay(for: Date())
            )
        }
#endif
        return accessWindow.limitedStartDate(for: type.identifier)
    }

    func currentLimitedWorkoutReadStartDate() async throws -> Date? {
        let type = HKObjectType.workoutType()
        return try await store.earliestAuthorizedSampleDate(for: [type])[type]
    }

    func wellnessCoverageReadBoundaries() async throws -> [WellnessRecordCoverage.Metric: Date] {
        let types: [WellnessRecordCoverage.Metric: HKSampleType] = [
            .sleep: HKCategoryType(.sleepAnalysis), .rhr: HKQuantityType(.restingHeartRate),
            .steps: HKQuantityType(.stepCount), .vo2max: HKQuantityType(.vo2Max)
        ]
        let dates = try await store.earliestAuthorizedSampleDate(for: Set(types.values.map { $0 as HKObjectType }))
        return types.reduce(into: [:]) { result, pair in result[pair.key] = dates[pair.value] }
    }

    func pointSampleQueryStart(for type: HKObjectType, intendedStart: Date) -> Date {
        accessWindow.pointSampleQueryStart(for: type.identifier, intendedStart: intendedStart)
    }

    /// No-op for read-only types. HealthKit's `authorizationStatus` only reflects
    /// **sharing (write)** permission. For read-only access, it always returns
    /// `.notDetermined` regardless of the user's actual choice (Apple privacy policy).
    /// Queries will simply return empty results if the user denied read access.
    func ensureNotDenied(for type: HKObjectType) throws {
        // This app only requests read access. authorizationStatus is unreliable
        // for read types, so we skip the check and let queries return empty data.
    }

    func execute<S: HKSample>(
        _ query: HKSampleQueryDescriptor<S>,
        treatUnrequestedAuthorizationAsEmpty: Bool = true
    ) async throws -> [S] {
        do {
            return try await query.result(for: store)
        } catch let error as HKError where treatUnrequestedAuthorizationAsEmpty && error.code == .errorAuthorizationNotDetermined {
            logger.info("HK sample query skipped: authorization not yet requested")
            return []
        } catch {
            logger.error("HK sample query failed: \(error.localizedDescription)")
            throw HealthKitError.queryFailed(error.localizedDescription)
        }
    }

    /// Compare a bounded history window without reloading unchanged samples.
    /// The archived cursor keeps the HealthKit anchor inside this actor.
    func historyChanges<S: HKSample>(
        matching predicate: HKSamplePredicate<S>, after cursor: Data?
    ) async throws -> (cursor: Data, changed: Bool) {
        let anchor = try cursor.flatMap { try NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: $0) }
        let query = HKAnchoredObjectQueryDescriptor(predicates: [predicate], anchor: anchor)
        let result = try await query.result(for: store)
        let next = try NSKeyedArchiver.archivedData(withRootObject: result.newAnchor, requiringSecureCoding: true)
        return (next, anchor == nil || !result.addedSamples.isEmpty || !result.deletedObjects.isEmpty)
    }

    /// Keep non-Sendable HealthKit result and anchor values inside this actor.
    func archivedWorkouts(recordIDs: Set<UUID>, excludingIDs: Set<String>) async throws -> [WorkoutSummary] {
        let metadataPredicate = HKQuery.predicateForObjects(withMetadataKey: WorkoutStrengthArchive.metadataKey)
        let datePredicate = HKQuery.predicateForSamples(
            withStart: .distantPast, end: Date().addingTimeInterval(1), options: .strictStartDate
        )
        let predicate = NSCompoundPredicate(andPredicateWithSubpredicates: [metadataPredicate, datePredicate])
        var anchor: HKQueryAnchor?
        var remaining = recordIDs
        var matches: [UUID: WorkoutSummary] = [:]
        let pageSize = 256
        let maximumPages = 128
        for _ in 0..<maximumPages {
            try Task.checkCancellation()
            let query = HKAnchoredObjectQueryDescriptor(predicates: [.workout(predicate)], anchor: anchor, limit: pageSize)
            let page = try await query.result(for: store)
            for workout in page.addedSamples {
                guard !excludingIDs.contains(workout.uuid.uuidString) else { continue }
                let fromApp = WorkoutSourceClassifier.isFromAppFamily(
                    sourceBundleIdentifier: workout.sourceRevision.source.bundleIdentifier
                )
                guard let archive = WorkoutStrengthArchive.read(from: workout.metadata, isDUNEWorkout: fromApp),
                      !excludingIDs.contains("record-\(archive.recordID.uuidString)"),
                      remaining.remove(archive.recordID) != nil else { continue }
                matches[archive.recordID] = WorkoutQueryService(manager: self).toSummary(workout)
            }
            if remaining.isEmpty { return Array(matches.values) }
            // The limit also covers deleted objects. Only an empty page proves exhaustion.
            if page.addedSamples.isEmpty && page.deletedObjects.isEmpty { return Array(matches.values) }
            anchor = page.newAnchor
        }
        throw WorkoutQueryService.ArchiveLookupFailure.searchLimitReached
    }

    func executeStatistics(_ query: sending HKStatisticsQueryDescriptor) async throws -> HKStatistics? {
        do {
            return try await query.result(for: store)
        } catch let error as HKError where error.code == .errorAuthorizationNotDetermined {
            logger.info("HK statistics query skipped: authorization not yet requested")
            return nil
        } catch {
            logger.error("HK statistics query failed: \(error.localizedDescription)")
            throw HealthKitError.queryFailed(error.localizedDescription)
        }
    }

    func executeStatisticsCollection(
        _ query: sending HKStatisticsCollectionQueryDescriptor
    ) async throws -> HKStatisticsCollection {
        do {
            return try await query.result(for: store)
        } catch let error as HKError where error.code == .errorAuthorizationNotDetermined {
            // HKStatisticsCollection has no public empty initializer, so we must rethrow.
            // Log at info (not error) since this is expected during deferred authorization.
            logger.info("HK statistics collection query deferred: authorization not yet requested")
            throw HealthKitError.queryFailed(error.localizedDescription)
        } catch {
            logger.error("HK statistics collection query failed: \(error.localizedDescription)")
            throw HealthKitError.queryFailed(error.localizedDescription)
        }
    }

    func saveMindfulSession(start: Date, end: Date) async throws {
        guard isAvailable else {
            logger.error("HealthKit not available while saving mindful session")
            throw HealthKitError.notAvailable
        }

        let resolvedEnd = max(end, start.addingTimeInterval(60))
        let sample = HKCategorySample(
            type: HKCategoryType(.mindfulSession),
            value: 0,
            start: start,
            end: resolvedEnd
        )

        do {
            try await store.save(sample)
            logger.info("Saved mindful session to HealthKit")
        } catch {
            logger.error("Saving mindful session failed: \(error.localizedDescription)")
            throw HealthKitError.queryFailed(error.localizedDescription)
        }
    }
}

enum HealthKitError: Error, LocalizedError {
    case notAvailable
    case notAuthorized
    case queryFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAvailable:
            return "HealthKit is not available on this device"
        case .notAuthorized:
            return "HealthKit authorization was not granted"
        case .queryFailed(let message):
            return "HealthKit query failed: \(message)"
        }
    }
}

extension HealthKitManager {
    func requestBodyAgeBirthDateAccess() async throws {
        guard isAvailable else { throw HealthKitError.notAvailable }
        try await store.requestAuthorization(toShare: [], read: [HKCharacteristicType(.dateOfBirth)])
    }

    func bodyAgeBirthDate() -> DateComponents? {
        guard isAvailable else { return nil }
        return try? store.dateOfBirthComponents()
    }

    func bodyAgeWatchDays(
        start: Date, end: Date, calendar: Calendar
    ) async throws -> [Date: WellnessBodyAgeExperiment.WatchDay] {
        let heartRate = HKQuantityType(.heartRate)
        try ensureNotDenied(for: heartRate)
        let dates = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
        let bpmUnit = HKUnit.count().unitDivided(by: .minute())
        var anchor: HKQueryAnchor?
        var days: [Date: WellnessBodyAgeExperiment.WatchDay] = [:]

        for _ in 0..<128 {
            try Task.checkCancellation()
            let query = HKAnchoredObjectQueryDescriptor(
                predicates: [.quantitySample(type: heartRate, predicate: dates)], anchor: anchor, limit: 512
            )
            let page = try await query.result(for: store)
            for sample in page.addedSamples where sample.startDate >= start && sample.startDate < end {
                guard HeartRateQueryService.isWatchSource(
                    productType: sample.sourceRevision.productType,
                    bundleIdentifier: sample.sourceRevision.source.bundleIdentifier
                ) else { continue }
                days[calendar.startOfDay(for: sample.startDate), default: .init()].record(
                    bpm: sample.quantity.doubleValue(for: bpmUnit), at: sample.startDate, calendar: calendar
                )
            }
            if page.addedSamples.isEmpty && page.deletedObjects.isEmpty { return days }
            anchor = page.newAnchor
        }
        throw BodyAgeReadError.pageLimitReached
    }

    func bodyAgeReadBoundaries() async throws -> [WellnessBodyAgeExperiment.Metric: WellnessBodyAgeExperiment.ReadEvidence] {
        let rhr = HKQuantityType(.restingHeartRate)
        let sleep = HKCategoryType(.sleepAnalysis)
        let pulse = HKQuantityType(.heartRate)
        let workouts = HKObjectType.workoutType()
        let dates = try await store.earliestAuthorizedSampleDate(for: [rhr, sleep, pulse, workouts])
        return [
            .restingHeartRate: .init(limitedStart: dates[rhr]),
            .sleep: .init(limitedStart: dates[sleep]),
            .zones: .init(limitedStart: dates[pulse], workoutLimitedStart: dates[workouts]),
            .strength: .init(limitedStart: dates[workouts])
        ]
    }

    private enum BodyAgeReadError: Error { case pageLimitReached }
}
