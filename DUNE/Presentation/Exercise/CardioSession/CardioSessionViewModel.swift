import Foundation
import Observation

/// Data produced by a completed cardio session — passed from ViewModel to View for persistence.
struct CardioSessionRecord: Sendable {
    let exerciseID: String
    let exerciseName: String
    let category: ExerciseCategory
    let duration: TimeInterval
    let distanceKm: Double?
    let stepCount: Int?
    let averagePaceSecondsPerKm: Double?
    let averageCadenceStepsPerMinute: Double?
    let elevationGainMeters: Double?
    let floorsAscended: Double?
    let cardioMachineLevelAverage: Double?
    let cardioMachineLevelMax: Int?
    let cardioMachineLevelChanges: [CardioMachineLevelChange]
    let treadmillIncline: TreadmillIncline?
    let estimatedCalories: Double
    let metValue: Double
    let autoIntensityRaw: Double?
    let startDate: Date
    /// VO2 Max (cardio fitness) from HealthKit at workout time (ml/kg/min).
    let cardioFitnessVO2Max: Double?
    let locationPayload: WorkoutLocationPayload
    let endDate: Date
    let pauseIntervals: [DateInterval]
    let environmentSegments: [CardioEnvironmentSegment]
}

/// Manages state for an iOS cardio live tracking session.
/// Tracks elapsed time, distance, pace, and motion metrics.
@Observable
@MainActor
final class CardioSessionViewModel {
    // MARK: - Configuration

    let exercise: ExerciseDefinition
    let activityType: WorkoutActivityType
    private var environment: CardioEnvironmentTimeline
    var isOutdoor: Bool { environment.isOutdoor }
    var canSwitchEnvironment: Bool {
        cardioUnit.usesDistanceField && !cardioUnit.isIndoorOnly
    }
    var pendingEnvironmentSwitch: Bool { environment.pending }
    var hasCompletedEnvironmentSegment: Bool { !environment.completed.isEmpty }
    var currentSegmentSeconds: TimeInterval { max(0, elapsedSeconds - environment.completedSeconds) }
    private var liveSegmentMeters: Double { max(0, liveDistanceMeters - environment.completedMeters) }
    var currentSegmentMeters: Double { liveSegmentMeters + currentAdjustment.meters }
    private(set) var hasCurrentGPSFix = false
    private(set) var recordedRoutePoints: [WorkoutRoutePoint] = []
    private var previousRouteEnd: Date?
    var currentRoutePoints: [WorkoutRoutePoint] {
        guard isOutdoor else { return [] }
        // Only the live preview is bounded. Persistence uses the complete recorded route.
        let cutoff = previousRouteEnd ?? .distantPast
        return Array(recordedRoutePoints.suffix(150).drop { $0.timestamp <= cutoff })
    }
    private var segmentHasRoute: Bool {
        isOutdoor && (recordedRoutePoints.last?.timestamp ?? .distantPast) > (previousRouteEnd ?? .distantPast)
    }
    private var segmentEstimatedMeters: Double = 0
    private var completedCalories: Double = 0
    private var completedElevation: Double = 0
    private var segmentStartFloors: Double = 0
    private var segmentStartGPSElevation: Double = 0
    private var lastMotionDistance: Double = 0
    private var lastGPSDistance: Double = 0

    // Corrections stay outside the live sensor baselines. A query may complete after
    // several switches, or after a pause that resumed in the same environment.
    private struct MotionAdjustment {
        var meters = 0.0
        var ascent = 0.0
        var calories: Double?

        func adjusted(_ incline: TreadmillIncline?) -> TreadmillIncline? {
            guard let incline, let calories else { return incline }
            return TreadmillIncline(
                changes: incline.changes,
                estimatedActiveCalories: (incline.estimatedActiveCalories ?? 0) + calories
            )
        }
    }

    private var motionAdjustments: [Int: MotionAdjustment] = [:]
    private var currentAdjustment: MotionAdjustment {
        motionAdjustments[environment.completed.count] ?? MotionAdjustment()
    }
    private var intervalStart: Date?
    private var intervalStartSteps = 0
    private var intervalStartMeters = 0.0
    private var intervalUsedGPS = false
    private var lateSteps = 0
    private var lateMeters = 0.0
    private var closedSegmentCalories: [Double] = []
    private var boundaryQueries: [UUID: Task<Void, Never>] = [:]

    var environmentSegments: [CardioEnvironmentSegment] {
        environment.segments(
            elapsed: elapsedSeconds, distanceMeters: liveDistanceMeters, hasRoute: segmentHasRoute,
            incline: segmentIncline, estimatedMeters: segmentEstimatedMeters
        ).enumerated().map { index, segment in
            guard let extra = motionAdjustments[index] else { return segment }
            return CardioEnvironmentSegment(
                isOutdoor: segment.isOutdoor, duration: segment.duration,
                distanceMeters: segment.distanceMeters + extra.meters, hasRoute: segment.hasRoute,
                incline: extra.adjusted(segment.incline),
                estimatedMeters: segment.estimatedMeters + (segment.isOutdoor ? extra.meters : 0)
            )
        }
    }
    private let initialIncline: Double?

    // MARK: - Session State

    enum SessionState: Sendable {
        case idle
        case running
        case paused
        case finished
    }

    private(set) var state: SessionState = .idle
    private(set) var startDate: Date?
    private(set) var elapsedSeconds: TimeInterval = 0
    private var liveDistanceMeters: Double = 0
    var totalDistanceMeters: Double { liveDistanceMeters + lateMeters }
    private(set) var totalElevationGainMeters: Double = 0
    private var liveSteps = 0
    var stepCount: Int { min(200_000, liveSteps + lateSteps) }
    private(set) var cadenceStepsPerMinute: Double = 0
    private(set) var floorsAscended: Double = 0
    private var machineReportedFloors: Int?

    func recordFitnessMachineFloors(_ floors: Int?) {
        guard activityType == .stairClimbing, completedAt == nil else { return }
        machineReportedFloors = floors.flatMap { (0..<20_000).contains($0) ? $0 : nil }
    }
    private(set) var currentMachineLevel: Int?
    private(set) var averageMachineLevel: Double?
    private(set) var maxMachineLevel: Int?
    private(set) var machineLevelChanges: [CardioMachineLevelChange] = []
    private(set) var currentPaceSecondsPerKm: Double = 0
    private(set) var averagePaceSecondsPerKm: Double = 0
    private(set) var estimatedCalories: Double = 0
    private(set) var heartRate: Double = 0
    private(set) var walkingStepCount: Double = 0
    private var inclineTracker = TreadmillInclineTracker()
    private var bodyMassKg: Double
    /// Latest VO2 Max (cardio fitness) fetched from HealthKit (ml/kg/min).
    private(set) var cardioFitnessVO2Max: Double?
    var errorMessage: String?

    /// Formatted elapsed time "M:SS" or "H:MM:SS".
    var formattedElapsed: String {
        let total = Int(elapsedSeconds)
        let hours = total / 3600
        let mins = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, mins, secs)
        }
        return String(format: "%d:%02d", mins, secs)
    }

    /// Distance in kilometers.
    var distanceKm: Double { totalDistanceMeters / 1000.0 }

    /// Formatted distance "0.00".
    var formattedDistance: String {
        String(format: "%.2f", distanceKm)
    }

    /// Current pace in "M:SS /km" format. Returns "--:--" when no valid pace.
    var formattedPace: String {
        Self.formatPace(currentPaceSecondsPerKm)
    }

    /// Formatted steps.
    var formattedStepCount: String {
        stepCount > 0 ? stepCount.formattedWithSeparator : "--"
    }

    /// Formatted cadence "###" or "--".
    var formattedCadence: String {
        guard cadenceStepsPerMinute > 0, cadenceStepsPerMinute.isFinite else { return "--" }
        return Int(cadenceStepsPerMinute).formattedWithSeparator
    }

    /// Formatted elevation gain in meters "###" or "--".
    var formattedElevationGain: String {
        guard totalElevationGainMeters > 0, totalElevationGainMeters.isFinite else { return "--" }
        return Int(totalElevationGainMeters).formattedWithSeparator
    }

    var cardioUnit: CardioSecondaryUnit {
        exercise.cardioSecondaryUnit ?? .km
    }

    /// Whether distance/pace should be shown for this activity type.
    var showsDistance: Bool {
        exercise.cardioSecondaryUnit?.usesDistanceField ?? activityType.isDistanceBased
    }

    var supportsMachineLevel: Bool {
        cardioUnit.supportsMachineLevel
    }

    var supportsTreadmillIncline: Bool { !isOutdoor && showsDistance && activityType.supportsTreadmillIncline }
    var treadmillInclinePercent: Double? { inclineTracker.percent }
    // A mixed workout only has segment-local grade histories.
    var treadmillIncline: TreadmillIncline? {
        environment.completed.isEmpty ? currentAdjustment.adjusted(segmentIncline) : nil
    }
    private var segmentIncline: TreadmillIncline? {
        inclineTracker.summary(activity: activityType, bodyMassKg: bodyMassKg)
    }
    var treadmillAscentMeters: Double? {
        let ascent = inclineTracker.ascentMeters + currentAdjustment.ascent
        return treadmillInclinePercent != nil && ascent > 0 ? ascent : nil
    }

    var formattedCurrentMachineLevel: String {
        currentMachineLevel.map { $0.formattedWithSeparator } ?? "--"
    }

    var formattedAverageMachineLevel: String {
        guard let averageMachineLevel, averageMachineLevel.isFinite else { return "--" }
        return averageMachineLevel.formatted(.number.precision(.fractionLength(1)))
    }

    var formattedMaxMachineLevel: String {
        maxMachineLevel.map { $0.formattedWithSeparator } ?? "--"
    }

    // MARK: - Dependencies

    private var locationService: LocationTrackingServiceProtocol?
    private let motionService: MotionTrackingServiceProtocol
    private let calorieService: CalorieEstimating
    private let stepsService: StepsQuerying?
    private let vitalsService: VitalsQuerying?
    private var motionStartTask: Task<Void, Never>?
    private var locationStartTask: Task<Void, Never>?
    private var completedAt: Date?
    private var pauseStartedAt: Date?
    private var pauseIntervals: [DateInterval] = []
    private var timerTask: Task<Void, Never>?
    private var pausedAccumulated: TimeInterval = 0
    private var lastResumeDate: Date?
    private var baselineDaySteps: Double?
    private var completedWalkingSteps: Double = 0
    private var lastStepRefreshAt: Date?
    private var machineLevelWeightedSeconds: TimeInterval = 0
    private var machineLevelWeightedSum: Double = 0
    private var lastMachineLevelSampleDate: Date?
    private var gpsDistanceForCalories: Double = 0

    private var usesGPSDistance: Bool {
        isOutdoor && locationService != nil
    }

    // MARK: - Init

    init(
        exercise: ExerciseDefinition,
        activityType: WorkoutActivityType,
        isOutdoor: Bool,
        initialIncline: Double? = nil,
        locationService: LocationTrackingServiceProtocol? = nil,
        motionService: MotionTrackingServiceProtocol? = nil,
        calorieService: CalorieEstimating = CalorieEstimationService(),
        bodyWeightKg: Double = WorkoutDefaults.bodyWeightKg,
        stepsService: StepsQuerying? = nil,
        vitalsService: VitalsQuerying? = nil
    ) {
        self.exercise = exercise
        self.activityType = activityType
        self.environment = CardioEnvironmentTimeline(isOutdoor: isOutdoor)
        self.initialIncline = initialIncline
        self.locationService = locationService
        self.motionService = motionService ?? MotionTrackingService()
        self.calorieService = calorieService
        self.bodyMassKg = CalorieEstimationService.bodyWeightRange.contains(bodyWeightKg)
            ? bodyWeightKg : CalorieEstimationService.defaultBodyWeightKg
        self.stepsService = activityType == .walking
            ? (stepsService ?? StepsQueryService(manager: .shared))
            : nil
        self.vitalsService = vitalsService ?? VitalsQueryService(manager: .shared)
    }

    // MARK: - Session Lifecycle

    func start() {
        guard state == .idle else { return }

        startDate = Date()
        lastResumeDate = startDate
        pausedAccumulated = 0
        resetLiveMetrics()
        lastMachineLevelSampleDate = startDate
        state = .running
        if supportsTreadmillIncline, let initialIncline { inclineTracker.setPercent(initialIncline, elapsed: 0) }
        if supportsTreadmillIncline { loadTreadmillWeight() }
        baselineDaySteps = nil
        lastStepRefreshAt = nil
        startTimer()

        if let startDate { startSensors(at: startDate) }
        if activityType == .walking {
            Task { @MainActor [weak self] in
                await self?.establishWalkingStepBaseline()
            }
        }
    }

    private func loadTreadmillWeight() {
        Task { [weak self] in
            let weight = try? await BodyCompositionQueryService(manager: .shared).fetchLatestWeight(withinDays: 365)
            guard let self, self.completedAt == nil, self.supportsTreadmillIncline, let weight,
                  CalorieEstimationService.bodyWeightRange.contains(weight.value) else { return }
            self.bodyMassKg = weight.value
        }
    }

    private func startSensors(at date: Date) {
        intervalStart = date
        intervalStartSteps = liveSteps
        intervalStartMeters = lastMotionDistance
        intervalUsedGPS = false
        motionStartTask = Task { [weak self, motionService] in
            guard !Task.isCancelled else { return }
            do {
                try await motionService.startTracking(from: date)
            } catch {
                guard !Task.isCancelled else { return }
                self?.errorMessage = String(localized: "Could not start motion tracking. Steps may be incomplete.")
                AppLogger.healthKit.error("[CardioSession] Motion start failed: \(error)")
            }
        }

        guard isOutdoor else { return }
        if locationStartTask != nil {
            // Reuse a single route and outstanding permission request for the session.
            locationService?.resumeTracking()
            return
        }
        let service = locationService ?? LocationTrackingService()
        locationService = service
        locationStartTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            guard self?.isOutdoor == true, self?.state == .running else {
                self?.locationStartTask = nil
                return
            }
            do {
                try await service.startTracking()
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.locationStartTask = nil
                guard self.isOutdoor else { return }
                self.hasCurrentGPSFix = false
                AppLogger.healthKit.error("[CardioSession] Location start failed: \(error)")
            }
        }
    }

    private func freezeSensors(at date: Date) {
        motionStartTask?.cancel()
        motionService.pauseTracking()
        updateElapsed(at: date)
        sample(motionService.latestSnapshot, at: date)
        reconcileMotion(through: date)
        if isOutdoor { locationService?.pauseTracking() }
        hasCurrentGPSFix = false
    }

    private func reconcileMotion(through end: Date) {
        guard let start = intervalStart, start < end, currentSegmentSeconds > 0 else { return }
        intervalStart = nil
        let index = environment.completed.count
        let steps = liveSteps - intervalStartSteps
        let meters = lastMotionDistance - intervalStartMeters
        let useDistance = !intervalUsedGPS
        let tracker = inclineTracker
        let distance = liveSegmentMeters
        let seconds = currentSegmentSeconds
        let mass = bodyMassKg
        let id = UUID()
        boundaryQueries[id] = Task { [weak self, motionService] in
            let result = await motionService.intervalSnapshot(from: start, to: end)
            guard let self else { return }
            self.boundaryQueries[id] = nil
            guard let result, self.state != .finished else { return }
            if (0...200_000).contains(result.stepCount) {
                self.lateSteps += max(0, result.stepCount - steps)
            }
            guard useDistance, let final = result.distanceMeters, final > meters,
                  final.isFinite, self.totalDistanceMeters + (final - meters) < 500_000 else { return }
            let delta = final - meters
            var correction = MotionAdjustment()
            correction.meters = delta
            if tracker.percent != nil {
                var resolved = tracker
                // Only this leg's frozen grade history can apply to its delayed tail.
                resolved.recordDistance(distance + delta, elapsed: seconds.nextUp)
                correction.ascent = resolved.ascentMeters - tracker.ascentMeters
                let activity = self.activityType
                let before = tracker.estimatedActiveCalories(activity: activity, bodyMassKg: mass) ?? 0
                if let after = resolved.estimatedActiveCalories(activity: activity, bodyMassKg: mass) {
                    correction.calories = max(0, after - before)
                }
            }
            self.applyCorrection(correction, to: index)
        }
    }

    private func applyCorrection(_ correction: MotionAdjustment, to index: Int) {
        var extra = motionAdjustments[index] ?? MotionAdjustment()
        extra.meters += correction.meters
        extra.ascent += correction.ascent
        if let calories = correction.calories { extra.calories = (extra.calories ?? 0) + calories }
        motionAdjustments[index] = extra
        lateMeters += correction.meters
        totalElevationGainMeters += correction.ascent
        if index < environment.completed.count {
            completedElevation += correction.ascent
            if let calories = extra.adjusted(environment.completed[index].incline)?.estimatedActiveCalories {
                let delta = calories - closedSegmentCalories[index]
                closedSegmentCalories[index] = calories
                completedCalories += delta
                estimatedCalories += delta
            }
        } else {
            updateCalories()
        }
        updateCurrentPace()
        updateAveragePace()
    }

    func switchEnvironment() {
        guard canSwitchEnvironment, completedAt == nil else { return }
        switch state {
        case .running:
            let date = Date()
            freezeSensors(at: date)
            closeEnvironment()
            startSensors(at: date)
        case .paused:
            environment.togglePending()
        case .idle, .finished:
            return
        }
    }

    private func closeEnvironment() {
        environment.switchNow(
            elapsed: elapsedSeconds, distanceMeters: liveDistanceMeters, hasRoute: segmentHasRoute,
            incline: segmentIncline, estimatedMeters: segmentEstimatedMeters
        )
        if closedSegmentCalories.count < environment.completed.count {
            closedSegmentCalories.append(estimatedCalories - completedCalories)
        }
        completedCalories = estimatedCalories
        completedElevation = totalElevationGainMeters
        segmentStartFloors = floorsAscended
        segmentStartGPSElevation = locationService?.totalElevationGainMeters ?? 0
        previousRouteEnd = recordedRoutePoints.last?.timestamp
        segmentEstimatedMeters = 0
        gpsDistanceForCalories = 0
        inclineTracker = TreadmillInclineTracker()
        if supportsTreadmillIncline { loadTreadmillWeight() }
    }

    func pause() {
        guard state == .running, completedAt == nil else { return }
        let date = Date()
        captureMachineLevelSegment(until: date)
        freezeSensors(at: date)
        if let resume = lastResumeDate {
            pausedAccumulated += date.timeIntervalSince(resume)
        }
        lastMachineLevelSampleDate = nil
        lastResumeDate = nil
        state = .paused
        completedWalkingSteps = max(walkingStepCount, Double(stepCount))
        baselineDaySteps = nil
        pauseStartedAt = date
        timerTask?.cancel()
    }

    func resume() {
        guard state == .paused, completedAt == nil else { return }
        let date = Date()
        lastResumeDate = date
        if let pauseStartedAt, let lastResumeDate {
            pauseIntervals.append(DateInterval(start: pauseStartedAt, end: lastResumeDate))
        }
        pauseStartedAt = nil
        lastMachineLevelSampleDate = lastResumeDate
        if pendingEnvironmentSwitch { closeEnvironment() }
        state = .running
        startSensors(at: date)
        if activityType == .walking {
            Task { [weak self] in await self?.establishWalkingStepBaseline() }
        }
        startTimer()
    }

    func end() async {
        guard completedAt == nil, state == .running || state == .paused else { return }
        let endDate = Date()
        completedAt = endDate
        if let pauseStartedAt {
            pauseIntervals.append(DateInterval(start: pauseStartedAt, end: endDate))
            self.pauseStartedAt = nil
        }
        if pendingEnvironmentSwitch { environment.togglePending() }
        locationStartTask?.cancel()
        motionStartTask?.cancel()

        // Cancel timer FIRST to prevent race condition
        timerTask?.cancel()
        timerTask = nil

        // Compute final elapsed time
        captureMachineLevelSegment(until: endDate)
        if state == .running, let resume = lastResumeDate {
            pausedAccumulated += endDate.timeIntervalSince(resume)
            lastResumeDate = nil
        }
        lastMachineLevelSampleDate = nil
        elapsedSeconds = pausedAccumulated

        // Ignore the final query while paused. No paused movement belongs to the workout.
        var finalGPSDistance: Double?
        let finalGPSFix = isOutdoor && locationService?.hasCurrentGPSFix == true
        if let locationService, locationStartTask != nil {
            finalGPSDistance = await locationService.stopTracking()
        }
        let motionSnapshot = await motionService.stopTracking(at: endDate)
        if state == .running {
            sample(motionSnapshot, at: endDate, finalGPSDistance: finalGPSDistance, finalGPSFix: finalGPSFix)
            if activityType == .walking { await refreshWalkingSteps(force: true) }
        }
        // The queries were started concurrently at their boundaries, each with a deadline.
        for query in Array(boundaryQueries.values) { await query.value }
        await fetchCardioFitness()
        state = .finished
    }

    func setTreadmillIncline(_ percent: Double) {
        guard supportsTreadmillIncline, completedAt == nil, state == .running || state == .paused else { return }
        let date = Date()
        if state == .running {
            updateElapsed(at: date)
            applyMotionSnapshot(motionService.latestSnapshot, at: date, isFinal: false)
        }
        if inclineTracker.setPercent(percent, elapsed: currentSegmentSeconds) {
            totalElevationGainMeters = completedElevation + (treadmillAscentMeters ?? 0)
            updateCalories(at: date)
        }
    }

    func setMachineLevel(_ level: Int) {
        guard completedAt == nil, (state == .running || state == .paused),
              supportsMachineLevel,
              let normalized = cardioUnit.normalizedMachineLevel(level),
              normalized != currentMachineLevel else { return }
        let now = Date()
        captureMachineLevelSegment(until: now)
        let activeSeconds = pausedAccumulated + (lastResumeDate.map { now.timeIntervalSince($0) } ?? 0)
        if let change = CardioMachineLevelChange(elapsedSeconds: max(0, activeSeconds), level: normalized) {
            machineLevelChanges.append(change)
        }
        currentMachineLevel = normalized
        maxMachineLevel = max(maxMachineLevel ?? normalized, normalized)
        updateCalories(at: now)
    }

    func adjustMachineLevel(by delta: Int) {
        guard supportsMachineLevel, let range = cardioUnit.machineLevelRange else { return }
        let baseline = currentMachineLevel ?? range.lowerBound
        setMachineLevel(baseline + delta)
    }

    // MARK: - Timer

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { break }
                guard let self else { break }
                self.refreshLiveMetrics()
                if self.activityType == .walking {
                    Task { @MainActor [weak self] in
                        await self?.refreshWalkingSteps()
                    }
                }
            }
        }
    }

    func refreshLiveMetrics() {
        guard state == .running, completedAt == nil else { return }
        let now = Date()
        updateElapsed(at: now)
        sample(motionService.latestSnapshot, at: now)
    }

    private func updateElapsed(at now: Date) {
        guard let resume = lastResumeDate else { return }
        elapsedSeconds = pausedAccumulated + now.timeIntervalSince(resume)
    }

    private func updateCurrentPace() {
        guard elapsedSeconds > 0 else {
            currentPaceSecondsPerKm = 0
            return
        }

        let km = totalDistanceMeters / 1000.0
        if km > 0.05 {
            let pace = elapsedSeconds / km
            if Self.isValidPace(pace) {
                currentPaceSecondsPerKm = pace
                return
            }
        }

        if !Self.isValidPace(currentPaceSecondsPerKm) {
            currentPaceSecondsPerKm = 0
        }
    }

    private func updateAveragePace() {
        let km = totalDistanceMeters / 1000.0
        guard elapsedSeconds > 0, km > 0 else {
            if !Self.isValidPace(averagePaceSecondsPerKm) {
                averagePaceSecondsPerKm = 0
            }
            return
        }

        let pace = elapsedSeconds / km
        if Self.isValidPace(pace) {
            averagePaceSecondsPerKm = pace
        }
    }

    /// Both sensors are cumulative. Advance their baselines together, crediting at most
    /// one source for each interval. A GPS fix never replaces an earlier estimate.
    private func sample(
        _ snapshot: MotionTrackingSnapshot, at date: Date,
        finalGPSDistance: Double? = nil, finalGPSFix: Bool? = nil
    ) {
        var motionPredatesFix = false
        if isOutdoor, let locationService {
            let points = locationService.routePoints
            let receivedPoint = points.last?.timestamp != recordedRoutePoints.last?.timestamp && !points.isEmpty
            if receivedPoint {
                // A delayed pedometer update can arrive in the same timer tick as
                // the first GPS reading. Keep only samples ending before that fix.
                if !hasCurrentGPSFix, let sampleEnd = snapshot.distanceEndDate {
                    let previousEnd = recordedRoutePoints.last?.timestamp ?? .distantPast
                    if let first = points.first(where: { $0.timestamp > previousEnd }) {
                        motionPredatesFix = sampleEnd <= first.timestamp
                    }
                }
                recordedRoutePoints = points
            }
            let distance = max(finalGPSDistance ?? 0, locationService.totalDistanceMeters)
            let delta = (lastGPSDistance..<500_000).contains(distance) ? distance - lastGPSDistance : 0
            hasCurrentGPSFix = (finalGPSFix ?? locationService.hasCurrentGPSFix)
                || receivedPoint || delta > 0
            if hasCurrentGPSFix { intervalUsedGPS = true }
            if delta > 0 {
                lastGPSDistance = distance
                gpsDistanceForCalories += delta
                liveDistanceMeters += delta
            }
        }
        applyMotionSnapshot(snapshot, at: date, isFinal: completedAt != nil, motionPredatesFix: motionPredatesFix)
        updateCurrentPace()
        updateAveragePace()
        updateCalories(at: date)
    }

    private func applyMotionSnapshot(
        _ snapshot: MotionTrackingSnapshot, at date: Date, isFinal: Bool, motionPredatesFix: Bool = false
    ) {
        if (1...200_000).contains(snapshot.stepCount) {
            liveSteps = max(liveSteps, snapshot.stepCount)
        }

        if let cadence = snapshot.cadenceStepsPerMinute,
           cadence > 0, cadence.isFinite, cadence < 300 {
            cadenceStepsPerMinute = cadence
        }

        if let floors = snapshot.floorsAscended,
           floors >= 0, floors.isFinite, floors < 20_000 {
            floorsAscended = floors
        }

        if let motionDistance = snapshot.distanceMeters,
           (lastMotionDistance..<500_000).contains(motionDistance) {
            let delta = motionDistance - lastMotionDistance
            lastMotionDistance = motionDistance
            if !hasCurrentGPSFix || motionPredatesFix {
                liveDistanceMeters += delta
                if isOutdoor { segmentEstimatedMeters += delta }
                if supportsTreadmillIncline {
                    recordTreadmillDistance(liveSegmentMeters, sampleEnd: snapshot.distanceEndDate, observedAt: date)
                }
            }
        }

        let gpsElevation = isOutdoor ? (locationService?.totalElevationGainMeters ?? 0) - segmentStartGPSElevation : 0
        if treadmillInclinePercent != nil {
            totalElevationGainMeters = completedElevation + (treadmillAscentMeters ?? 0)
        } else if gpsElevation > 0, gpsElevation.isFinite {
            totalElevationGainMeters = completedElevation + gpsElevation
        } else {
            totalElevationGainMeters = completedElevation + max(0, floorsAscended - segmentStartFloors) * 3
        }

        if !hasCurrentGPSFix {
            if let pace = snapshot.currentPaceSecondsPerKm, Self.isValidPace(pace) {
                currentPaceSecondsPerKm = pace
            }
        }

        if isFinal,
           averagePaceSecondsPerKm <= 0,
           let averagePace = snapshot.averagePaceSecondsPerKm,
           Self.isValidPace(averagePace) {
            averagePaceSecondsPerKm = averagePace
        }
    }

    private func recordTreadmillDistance(_ meters: Double, sampleEnd: Date?, observedAt date: Date) {
        guard let sampleEnd else {
            if state == .running { inclineTracker.recordDistance(meters, elapsed: currentSegmentSeconds) }
            return
        }
        guard let startDate, sampleEnd >= startDate, sampleEnd <= date else { return }
        let wallElapsed = sampleEnd.timeIntervalSince(startDate)
        let pausedSeconds = pauseIntervals.reduce(0.0) { total, interval in
            total + max(0, min(sampleEnd, interval.end).timeIntervalSince(interval.start))
        }
        // The motion service restarts after each pause, so its totals already exclude paused movement.
        let active = wallElapsed - pausedSeconds - environment.completedSeconds
        if active > 0 { inclineTracker.recordDistance(meters, elapsed: active) }
    }

    private var effectiveCalorieMET: Double {
        guard usesGPSDistance, gpsDistanceForCalories > 0,
              activityType == .walking || activityType == .running else { return exercise.metValue }
        return CalorieEstimationService.outdoorPaceMET(
            distanceMeters: currentSegmentMeters,
            activeSeconds: currentSegmentSeconds,
            isWalking: activityType == .walking
        ) ?? exercise.metValue
    }

    private func updateCalories(at now: Date = Date()) {
        if state == .running, lastResumeDate != nil {
            captureMachineLevelSegment(until: now)
        }
        guard currentSegmentSeconds > 0 else { return }
        if let estimate = currentAdjustment.adjusted(segmentIncline)?.estimatedActiveCalories {
            estimatedCalories = completedCalories + estimate
            return
        }
        estimatedCalories = completedCalories + (calorieService.estimate(
            metValue: effectiveCalorieMET,
            bodyWeightKg: bodyMassKg,
            durationSeconds: currentSegmentSeconds,
            restSeconds: 0
        ) ?? 0)
    }

    private func fetchCardioFitness() async {
        guard let vitalsService else { return }
        do {
            let sample = try await vitalsService.fetchLatestVO2Max(withinDays: 30)
            if let sample {
                cardioFitnessVO2Max = sample.value
            }
        } catch {
            // VO2Max is optional — keep nil on failure.
            AppLogger.healthKit.warning("[CardioSession] VO2Max fetch failed: \(error)")
        }
    }

    private func resetLiveMetrics() {
        inclineTracker = TreadmillInclineTracker()
        elapsedSeconds = 0
        liveDistanceMeters = 0
        totalElevationGainMeters = 0
        liveSteps = 0
        cadenceStepsPerMinute = 0
        floorsAscended = 0
        machineReportedFloors = nil
        currentMachineLevel = nil
        averageMachineLevel = nil
        maxMachineLevel = nil
        machineLevelChanges = []
        currentPaceSecondsPerKm = 0
        averagePaceSecondsPerKm = 0
        estimatedCalories = 0
        heartRate = 0
        walkingStepCount = 0
        cardioFitnessVO2Max = nil
        machineLevelWeightedSeconds = 0
        machineLevelWeightedSum = 0
        gpsDistanceForCalories = 0
        lastMachineLevelSampleDate = nil
    }

    private func establishWalkingStepBaseline() async {
        guard let stepsService, state == .running, completedAt == nil else { return }
        let interval = pauseIntervals.count
        do {
            let todaySteps = try await stepsService.fetchSteps(for: Date()) ?? 0
            guard interval == pauseIntervals.count, state == .running, completedAt == nil else { return }
            baselineDaySteps = max(todaySteps, 0)
        } catch {
            // Motion tracking remains available if the daily baseline is unavailable.
            return
        }
        await refreshWalkingSteps(force: true)
    }

    private func refreshWalkingSteps(force: Bool = false) async {
        guard let stepsService, state == .running else { return }
        let interval = pauseIntervals.count
        if !force,
           let lastStepRefreshAt,
           Date().timeIntervalSince(lastStepRefreshAt) < 8 {
            return
        }

        do {
            let todaySteps = try await stepsService.fetchSteps(for: Date()) ?? 0
            guard interval == pauseIntervals.count, state == .running else { return }
            let baseline = baselineDaySteps ?? todaySteps
            baselineDaySteps = baseline
            let delta = completedWalkingSteps + max(0, todaySteps - baseline)
            if delta.isFinite, delta < 200_000 {
                walkingStepCount = max(walkingStepCount, delta)
            }
            lastStepRefreshAt = Date()
        } catch {
            // Keep previous value on transient query errors.
        }
    }

    private func captureMachineLevelSegment(until date: Date) {
        guard supportsMachineLevel else { return }
        guard let lastMachineLevelSampleDate else {
            self.lastMachineLevelSampleDate = date
            return
        }
        let delta = max(date.timeIntervalSince(lastMachineLevelSampleDate), 0)
        guard delta > 0 else { return }

        if let currentMachineLevel {
            machineLevelWeightedSeconds += delta
            machineLevelWeightedSum += Double(currentMachineLevel) * delta
            averageMachineLevel = machineLevelWeightedSum / machineLevelWeightedSeconds
        }

        self.lastMachineLevelSampleDate = date
    }

    // MARK: - Record Creation

    /// Creates a record from the completed cardio session.
    func createExerciseRecord() -> CardioSessionRecord? {
        guard state == .finished, let startDate, elapsedSeconds > 0 else { return nil }

        let distance: Double? = totalDistanceMeters > 0 ? totalDistanceMeters / 1000.0 : nil
        let safePace = Self.isValidPace(averagePaceSecondsPerKm) ? averagePaceSecondsPerKm : nil
        let safeCadence = (cadenceStepsPerMinute > 0 && cadenceStepsPerMinute.isFinite && cadenceStepsPerMinute < 300)
            ? cadenceStepsPerMinute
            : nil
        let safeElevation = (totalElevationGainMeters > 0 && totalElevationGainMeters.isFinite && totalElevationGainMeters < 20_000)
            ? totalElevationGainMeters
            : nil
        let preferredFloors = machineReportedFloors.map(Double.init) ?? floorsAscended
        let safeFloors = (preferredFloors > 0 && preferredFloors.isFinite && preferredFloors < 20_000)
            ? preferredFloors
            : nil
        let safeAverageMachineLevel = averageMachineLevel.flatMap {
            ($0.isFinite && $0 > 0) ? $0 : nil
        }
        let safeMaxMachineLevel = maxMachineLevel.flatMap { cardioUnit.normalizedMachineLevel($0) }
        let combinedSteps = max(stepCount, Int(walkingStepCount.rounded()))

        let segments = environmentSegments
        let startedOutside = segments.first?.isOutdoor ?? isOutdoor
        let mixed = segments.contains { $0.isOutdoor != startedOutside }
        return CardioSessionRecord(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            category: exercise.category,
            duration: elapsedSeconds,
            distanceKm: distance,
            stepCount: combinedSteps > 0 ? combinedSteps : nil,
            averagePaceSecondsPerKm: safePace,
            averageCadenceStepsPerMinute: safeCadence,
            elevationGainMeters: safeElevation,
            floorsAscended: safeFloors,
            cardioMachineLevelAverage: safeAverageMachineLevel,
            cardioMachineLevelMax: safeMaxMachineLevel,
            cardioMachineLevelChanges: machineLevelChanges,
            treadmillIncline: treadmillIncline,
            estimatedCalories: estimatedCalories,
            metValue: effectiveCalorieMET,
            autoIntensityRaw: cardioUnit.normalizedMachineLevelScore(safeAverageMachineLevel),
            startDate: startDate,
            cardioFitnessVO2Max: cardioFitnessVO2Max,
            locationPayload: WorkoutLocationPayload(
                isIndoor: mixed ? nil : !startedOutside, route: recordedRoutePoints
            ),
            endDate: completedAt ?? startDate.addingTimeInterval(elapsedSeconds),
            pauseIntervals: pauseIntervals,
            environmentSegments: segments
        )
    }
}

private extension CardioSessionViewModel {
    static func formatPace(_ paceSecondsPerKm: Double) -> String {
        guard isValidPace(paceSecondsPerKm) else { return "--:--" }
        let mins = Int(paceSecondsPerKm) / 60
        let secs = Int(paceSecondsPerKm) % 60
        return String(format: "%d:%02d", mins, secs)
    }

    static func isValidPace(_ paceSecondsPerKm: Double) -> Bool {
        paceSecondsPerKm >= 30
            && paceSecondsPerKm.isFinite
            && paceSecondsPerKm < 3600
    }
}
