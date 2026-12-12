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
}

/// Manages state for an iOS cardio live tracking session.
/// Tracks elapsed time, distance, pace, and motion metrics.
@Observable
@MainActor
final class CardioSessionViewModel {
    // MARK: - Configuration

    let exercise: ExerciseDefinition
    let activityType: WorkoutActivityType
    let isOutdoor: Bool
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
    private(set) var totalDistanceMeters: Double = 0
    private(set) var totalElevationGainMeters: Double = 0
    private(set) var stepCount: Int = 0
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
    var treadmillIncline: TreadmillIncline? {
        inclineTracker.summary(activity: activityType, bodyMassKg: bodyMassKg)
    }
    var treadmillAscentMeters: Double? {
        treadmillInclinePercent != nil && inclineTracker.ascentMeters > 0 ? inclineTracker.ascentMeters : nil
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

    private let locationService: LocationTrackingServiceProtocol?
    private let motionService: MotionTrackingServiceProtocol
    private let calorieService: CalorieEstimating
    private let stepsService: StepsQuerying?
    private let vitalsService: VitalsQuerying?
    private var locationStartTask: Task<Void, Never>?
    private var completedAt: Date?
    private var pauseStartedAt: Date?
    private var pauseIntervals: [DateInterval] = []
    private var timerTask: Task<Void, Never>?
    private var pausedAccumulated: TimeInterval = 0
    private var lastResumeDate: Date?
    private var baselineDaySteps: Double?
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
        self.isOutdoor = isOutdoor
        self.initialIncline = initialIncline
        self.locationService = isOutdoor ? (locationService ?? LocationTrackingService()) : nil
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
        if supportsTreadmillIncline {
            if let initialIncline { inclineTracker.setPercent(initialIncline, elapsed: 0) }
            Task { [weak self] in
                let weight = try? await BodyCompositionQueryService(manager: .shared).fetchLatestWeight(withinDays: 365)
                guard let self, self.completedAt == nil, let weight,
                      CalorieEstimationService.bodyWeightRange.contains(weight.value) else { return }
                self.bodyMassKg = weight.value
            }
        }
        baselineDaySteps = nil
        lastStepRefreshAt = nil
        startTimer()

        if let startDate {
            Task {
                do {
                    try await motionService.startTracking(from: startDate)
                } catch {
                    errorMessage = String(localized: "Could not start motion tracking. Steps may be incomplete.")
                    AppLogger.healthKit.error("[CardioSession] Motion start failed: \(error)")
                }
            }
        }

        if activityType == .walking {
            Task { @MainActor [weak self] in
                await self?.establishWalkingStepBaseline()
            }
        }

        if isOutdoor, let locationService {
            locationStartTask?.cancel()
            locationStartTask = Task {
                do {
                    try await locationService.startTracking()
                    if Task.isCancelled || state == .finished {
                        _ = await locationService.stopTracking()
                    } else if state == .paused {
                        locationService.pauseTracking()
                    }
                } catch {
                    guard !Task.isCancelled else { return }
                    errorMessage = String(localized: "Could not start GPS tracking. Distance will use step-based fallback.")
                    AppLogger.healthKit.error("[CardioSession] Location start failed: \(error)")
                }
            }
        }
    }

    func pause() {
        guard state == .running, completedAt == nil else { return }
        let date = Date()
        captureMachineLevelSegment(until: date)
        updateElapsed(at: date)
        if supportsTreadmillIncline {
            applyMotionSnapshot(motionService.latestSnapshot, at: date, isFinal: false)
            updateCalories(at: date)
        }
        if let resume = lastResumeDate {
            pausedAccumulated += date.timeIntervalSince(resume)
        }
        lastMachineLevelSampleDate = nil
        lastResumeDate = nil
        state = .paused
        pauseStartedAt = date
        locationService?.pauseTracking()
        timerTask?.cancel()
    }

    func resume() {
        guard state == .paused, completedAt == nil else { return }
        lastResumeDate = Date()
        if let pauseStartedAt, let lastResumeDate {
            pauseIntervals.append(DateInterval(start: pauseStartedAt, end: lastResumeDate))
        }
        pauseStartedAt = nil
        lastMachineLevelSampleDate = lastResumeDate
        state = .running
        locationService?.resumeTracking()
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
        locationStartTask?.cancel()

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

        // Get final distance/elevation from GPS
        if let locationService {
            gpsDistanceForCalories = Swift.max(0, await locationService.stopTracking())
            totalDistanceMeters = gpsDistanceForCalories
            totalElevationGainMeters = Swift.max(0, locationService.totalElevationGainMeters)
        }

        // Get final motion snapshot
        let motionSnapshot = await motionService.stopTracking(at: endDate)
        applyMotionSnapshot(motionSnapshot, at: endDate, isFinal: true)

        updateCurrentPace()
        updateAveragePace()
        updateCalories(at: endDate)
        if activityType == .walking {
            await refreshWalkingSteps(force: true)
        }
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
        if inclineTracker.setPercent(percent, elapsed: elapsedSeconds) {
            totalElevationGainMeters = treadmillAscentMeters ?? 0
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
                let now = Date()
                self.updateElapsed(at: now)

                if let locationService = self.locationService {
                    self.gpsDistanceForCalories = locationService.totalDistanceMeters
                    self.totalDistanceMeters = self.gpsDistanceForCalories
                    self.totalElevationGainMeters = locationService.totalElevationGainMeters
                }

                self.applyMotionSnapshot(self.motionService.latestSnapshot, at: now, isFinal: false)
                self.updateCurrentPace()
                self.updateAveragePace()
                self.updateCalories(at: now)
                if self.activityType == .walking {
                    Task { @MainActor [weak self] in
                        await self?.refreshWalkingSteps()
                    }
                }
            }
        }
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

    private func applyMotionSnapshot(_ snapshot: MotionTrackingSnapshot, at date: Date, isFinal: Bool) {
        if snapshot.stepCount > 0 {
            stepCount = max(stepCount, snapshot.stepCount)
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
           (0..<500_000).contains(motionDistance),
           supportsTreadmillIncline || totalDistanceMeters <= 0 {
            totalDistanceMeters = motionDistance
            if supportsTreadmillIncline {
                recordTreadmillDistance(motionDistance, sampleEnd: snapshot.distanceEndDate, observedAt: date)
            }
        }

        if treadmillInclinePercent != nil {
            totalElevationGainMeters = treadmillAscentMeters ?? 0
        } else if totalElevationGainMeters <= 0, floorsAscended > 0 {
            // Approximation fallback when absolute elevation data is unavailable.
            totalElevationGainMeters = floorsAscended * 3.0
        }

        if !usesGPSDistance || totalDistanceMeters <= 0 {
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
            if state == .running { inclineTracker.recordDistance(meters, elapsed: elapsedSeconds) }
            return
        }
        guard let startDate, sampleEnd >= startDate, sampleEnd <= date else { return }
        let wallElapsed = sampleEnd.timeIntervalSince(startDate)
        let pausedSeconds = pauseIntervals.reduce(0.0) { total, interval in
            total + max(0, min(sampleEnd, interval.end).timeIntervalSince(interval.start))
        }
        inclineTracker.recordDistance(meters, elapsed: max(0, wallElapsed - pausedSeconds), wallElapsed: wallElapsed)
    }

    private var effectiveCalorieMET: Double {
        guard usesGPSDistance, gpsDistanceForCalories > 0,
              activityType == .walking || activityType == .running else { return exercise.metValue }
        return CalorieEstimationService.outdoorPaceMET(
            distanceMeters: gpsDistanceForCalories,
            activeSeconds: elapsedSeconds,
            isWalking: activityType == .walking
        ) ?? exercise.metValue
    }

    private func updateCalories(at now: Date = Date()) {
        if state == .running, lastResumeDate != nil {
            captureMachineLevelSegment(until: now)
        }
        guard elapsedSeconds > 0 else { return }
        if let estimate = inclineTracker.estimatedActiveCalories(activity: activityType, bodyMassKg: bodyMassKg) {
            estimatedCalories = estimate
            return
        }
        estimatedCalories = calorieService.estimate(
            metValue: effectiveCalorieMET,
            bodyWeightKg: bodyMassKg,
            durationSeconds: elapsedSeconds,
            restSeconds: 0
        ) ?? 0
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
        totalDistanceMeters = 0
        totalElevationGainMeters = 0
        stepCount = 0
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
        guard let stepsService else { return }
        do {
            let todaySteps = try await stepsService.fetchSteps(for: Date()) ?? 0
            baselineDaySteps = max(todaySteps, 0)
            walkingStepCount = 0
        } catch {
            // HealthKit steps are optional during session; keep silent fallback.
            baselineDaySteps = nil
            walkingStepCount = 0
        }
        await refreshWalkingSteps(force: true)
    }

    private func refreshWalkingSteps(force: Bool = false) async {
        guard let stepsService else { return }
        if !force,
           let lastStepRefreshAt,
           Date().timeIntervalSince(lastStepRefreshAt) < 8 {
            return
        }

        do {
            let todaySteps = try await stepsService.fetchSteps(for: Date()) ?? 0
            let baseline = baselineDaySteps ?? todaySteps
            baselineDaySteps = baseline
            let delta = max(0, todaySteps - baseline)
            if delta.isFinite, delta < 200_000 {
                walkingStepCount = delta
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
            locationPayload: WorkoutLocationPayload(isIndoor: !isOutdoor, route: locationService?.routePoints ?? []),
            endDate: completedAt ?? startDate.addingTimeInterval(elapsedSeconds),
            pauseIntervals: pauseIntervals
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
