import Foundation
import Testing
@testable import DUNE

@Suite("CardioSessionViewModel")
@MainActor
struct CardioSessionViewModelTests {

    // MARK: - Test Doubles

    private final class MockLocationTrackingService: LocationTrackingServiceProtocol, @unchecked Sendable {
        var totalDistanceMeters: Double
        var totalElevationGainMeters: Double
        var finalDistanceMeters: Double
        var shouldThrowStart = false
        var routePoints: [WorkoutRoutePoint] = []
        var pauseCount = 0
        var resumeCount = 0
        var startCount = 0
        func pauseTracking() { pauseCount += 1 }
        func resumeTracking() { resumeCount += 1 }

        init(
            totalDistanceMeters: Double = 0,
            totalElevationGainMeters: Double = 0,
            finalDistanceMeters: Double = 0
        ) {
            self.totalDistanceMeters = totalDistanceMeters
            self.totalElevationGainMeters = totalElevationGainMeters
            self.finalDistanceMeters = finalDistanceMeters
        }

        func startTracking() async throws {
            startCount += 1
            if shouldThrowStart {
                throw LocationTrackingError.notAuthorized
            }
        }

        func stopTracking() async -> Double {
            finalDistanceMeters
        }
    }

    private final class MockMotionTrackingService: MotionTrackingServiceProtocol, @unchecked Sendable {
        var latestSnapshot: MotionTrackingSnapshot
        var finalSnapshot: MotionTrackingSnapshot
        var shouldThrowStart = false

        init(
            latestSnapshot: MotionTrackingSnapshot = .empty,
            finalSnapshot: MotionTrackingSnapshot = .empty
        ) {
            self.latestSnapshot = latestSnapshot
            self.finalSnapshot = finalSnapshot
        }

        func startTracking(from startDate: Date) async throws {
            if shouldThrowStart {
                throw MotionTrackingError.notAuthorized
            }
        }

        func stopTracking(at endDate: Date) async -> MotionTrackingSnapshot {
            finalSnapshot
        }
    }

    private actor MockStepsService: StepsQuerying {
        var todaySteps: Double

        init(todaySteps: Double) {
            self.todaySteps = todaySteps
        }

        func setTodaySteps(_ value: Double) {
            todaySteps = value
        }

        func fetchSteps(for date: Date) async throws -> Double? { todaySteps }
        func fetchLatestSteps(withinDays days: Int) async throws -> (value: Double, date: Date)? { nil }
        func fetchStepsCollection(start: Date, end: Date, interval: DateComponents) async throws -> [(date: Date, sum: Double)] { [] }
    }

    private actor MockVitalsService: VitalsQuerying {
        var vo2MaxValue: Double?
        var shouldThrow = false

        init(vo2MaxValue: Double? = nil) {
            self.vo2MaxValue = vo2MaxValue
        }

        func setThrow(_ value: Bool) {
            shouldThrow = value
        }

        func fetchLatestSpO2(withinDays days: Int) async throws -> VitalSample? { nil }
        func fetchLatestRespiratoryRate(withinDays days: Int) async throws -> VitalSample? { nil }
        func fetchLatestVO2Max(withinDays days: Int) async throws -> VitalSample? {
            if shouldThrow { throw HealthKitError.queryFailed("mock") }
            guard let value = vo2MaxValue else { return nil }
            return VitalSample(value: value, date: Date())
        }
        func fetchLatestHeartRateRecovery(withinDays days: Int) async throws -> VitalSample? { nil }
        func fetchLatestWristTemperature(withinDays days: Int) async throws -> VitalSample? { nil }
        func fetchSpO2Collection(days: Int) async throws -> [VitalSample] { [] }
        func fetchRespiratoryRateCollection(days: Int) async throws -> [VitalSample] { [] }
        func fetchVO2MaxHistory(days: Int) async throws -> [VitalSample] { [] }
        func fetchHeartRateRecoveryHistory(days: Int) async throws -> [VitalSample] { [] }
        func fetchWristTemperatureCollection(days: Int) async throws -> [VitalSample] { [] }
        func fetchSpO2Collection(start: Date, end: Date) async throws -> [VitalSample] { [] }
        func fetchRespiratoryRateCollection(start: Date, end: Date) async throws -> [VitalSample] { [] }
        func fetchVO2MaxHistory(start: Date, end: Date) async throws -> [VitalSample] { [] }
        func fetchHeartRateRecoveryHistory(start: Date, end: Date) async throws -> [VitalSample] { [] }
        func fetchWristTemperatureCollection(start: Date, end: Date) async throws -> [VitalSample] { [] }
        func fetchWristTemperatureBaseline(days: Int) async throws -> Double? { nil }
    }

    private final class MockCalorieService: CalorieEstimating, @unchecked Sendable {
        private(set) var lastMetValue: Double?

        func estimate(
            metValue: Double,
            bodyWeightKg: Double,
            durationSeconds: TimeInterval,
            restSeconds: TimeInterval
        ) -> Double? {
            lastMetValue = metValue
            return metValue * bodyWeightKg * (max(durationSeconds - restSeconds, 0) / 3600.0)
        }
    }

    // MARK: - Helpers

    @Test("Machine cardio classified as walking keeps its level history")
    func walkingMachineWorkoutKeepsItsLevelHistory() async throws {
        let viewModel = CardioSessionViewModel(
            exercise: makeExercise(cardioSecondaryUnit: .floors),
            activityType: .walking, isOutdoor: false, initialIncline: 10,
            motionService: MockMotionTrackingService(), stepsService: MockStepsService(todaySteps: 0),
            vitalsService: MockVitalsService()
        )
        viewModel.start()
        viewModel.setMachineLevel(5)
        viewModel.setTreadmillIncline(15)
        await viewModel.end()

        let record = try #require(viewModel.createExerciseRecord())
        #expect(record.treadmillIncline == nil)
        #expect(record.cardioMachineLevelChanges.map(\.level) == [5])
    }

    @Test("Indoor incline uses the configured weight and remains the active calorie estimate")
    func indoorInclineActiveCalories() async throws {
        let motion = MockMotionTrackingService(
            finalSnapshot: MotionTrackingSnapshot(
                stepCount: 1_000, distanceMeters: 1_000, currentPaceSecondsPerKm: nil,
                averagePaceSecondsPerKm: nil, cadenceStepsPerMinute: nil, floorsAscended: nil
            )
        )
        let viewModel = CardioSessionViewModel(
            exercise: makeExercise(), activityType: .running, isOutdoor: false, initialIncline: 10,
            motionService: motion, bodyWeightKg: 80, vitalsService: MockVitalsService()
        )
        viewModel.start()
        await viewModel.end()

        let record = try #require(viewModel.createExerciseRecord())
        let inclineCalories = try #require(record.treadmillIncline?.estimatedActiveCalories)
        #expect(abs(inclineCalories - 116) < 0.01)
        #expect(record.estimatedCalories == inclineCalories)
    }

    private func makeExercise(
        id: String = "running",
        name: String = "Running",
        inputType: ExerciseInputType = .durationDistance,
        equipment: Equipment = .bodyweight,
        metValue: Double = 9.8,
        cardioSecondaryUnit: CardioSecondaryUnit? = .km
    ) -> ExerciseDefinition {
        ExerciseDefinition(
            id: id,
            name: name,
            localizedName: "러닝",
            category: .cardio,
            inputType: inputType,
            primaryMuscles: [.quadriceps, .hamstrings],
            secondaryMuscles: [.calves],
            equipment: equipment,
            metValue: metValue,
            cardioSecondaryUnit: cardioSecondaryUnit
        )
    }

    private func makeVM(
        id: String = "running",
        name: String = "Running",
        isOutdoor: Bool = true,
        activityType: WorkoutActivityType = .running,
        inputType: ExerciseInputType = .durationDistance,
        equipment: Equipment = .bodyweight,
        metValue: Double = 9.8,
        cardioSecondaryUnit: CardioSecondaryUnit? = .km,
        locationService: MockLocationTrackingService? = nil,
        motionService: MockMotionTrackingService? = nil,
        calorieService: CalorieEstimating = CalorieEstimationService(),
        stepsService: StepsQuerying? = nil,
        vitalsService: VitalsQuerying? = nil
    ) -> CardioSessionViewModel {
        let exercise = makeExercise(
            id: id,
            name: name,
            inputType: inputType,
            equipment: equipment,
            metValue: metValue,
            cardioSecondaryUnit: cardioSecondaryUnit
        )
        let location = locationService ?? MockLocationTrackingService()
        let motion = motionService ?? MockMotionTrackingService()
        return CardioSessionViewModel(
            exercise: exercise,
            activityType: activityType,
            isOutdoor: isOutdoor,
            locationService: location,
            motionService: motion,
            calorieService: calorieService,
            stepsService: stepsService ?? MockStepsService(todaySteps: 0),
            vitalsService: vitalsService ?? MockVitalsService()
        )
    }

    @Test("Outdoor completion preserves route and pause intervals; pause controls capture")
    func routeCaptureLifecycle() async throws {
        let location = MockLocationTrackingService()
        let point = try #require(WorkoutRoutePoint(latitude: 37, longitude: 127, timestamp: Date()))
        location.routePoints = [point]
        let vm = makeVM(locationService: location)
        vm.start()
        await Task.yield()
        vm.pause()
        #expect(location.pauseCount >= 1)
        vm.resume()
        #expect(location.resumeCount == 1)
        await vm.end()
        let record = try #require(vm.createExerciseRecord())
        #expect(record.locationPayload.isIndoor == false)
        #expect(record.locationPayload.route.first?.latitude == 37)
        #expect(record.pauseIntervals.count == 1)
        #expect(record.endDate >= record.startDate)
    }

    @Test("Indoor completion neither requests GPS nor fabricates a route")
    func indoorOmitsGPS() async throws {
        let location = MockLocationTrackingService()
        location.routePoints = [try #require(WorkoutRoutePoint(latitude: 37, longitude: 127, timestamp: Date()))]
        let vm = makeVM(isOutdoor: false, locationService: location)
        vm.start()
        await Task.yield()
        await vm.end()
        let record = try #require(vm.createExerciseRecord())
        #expect(location.startCount == 0)
        #expect(record.locationPayload.isIndoor == true)
        #expect(record.locationPayload.route.isEmpty)
        #expect(record.locationPayload.place == nil)
    }

    // MARK: - Initial State

    @Test("Initial state is idle")
    func initialStateIdle() {
        let vm = makeVM()
        #expect(vm.state == .idle)
        #expect(vm.startDate == nil)
        #expect(vm.elapsedSeconds == 0)
    }

    // MARK: - Record Creation

    @Test("createExerciseRecord returns nil when state is idle")
    func noRecordWhenIdle() {
        let vm = makeVM()
        let result = vm.createExerciseRecord()
        #expect(result == nil)
    }

    @Test("createExerciseRecord returns nil when state is running")
    func noRecordWhenRunning() {
        let vm = makeVM()
        vm.start()
        let result = vm.createExerciseRecord()
        #expect(result == nil)
    }

    @Test("Record has correct exerciseID")
    func recordExerciseID() async {
        let vm = makeVM(id: "cycling", name: "Cycling", activityType: .cycling)
        vm.start()
        try? await Task.sleep(for: .milliseconds(100))
        await vm.end()
        let record = vm.createExerciseRecord()
        #expect(record?.exerciseID == "cycling")
    }

    @Test("Record duration matches elapsed time")
    func recordDuration() async {
        let vm = makeVM()
        vm.start()
        try? await Task.sleep(for: .seconds(2))
        await vm.end()
        let record = vm.createExerciseRecord()
        #expect(record != nil)
        let duration = record?.duration ?? 0
        #expect(duration >= 1.5)
        #expect(duration < 4)
    }

    @Test("Record distanceKm is nil when no measured distance")
    func zeroDistanceIsNil() async {
        let vm = makeVM(isOutdoor: false)
        vm.start()
        try? await Task.sleep(for: .milliseconds(100))
        await vm.end()
        let record = vm.createExerciseRecord()
        #expect(record?.distanceKm == nil)
    }

    @Test("Record has correct category")
    func recordCategory() async {
        let vm = makeVM()
        vm.start()
        try? await Task.sleep(for: .milliseconds(100))
        await vm.end()
        let record = vm.createExerciseRecord()
        #expect(record?.category == .cardio)
    }

    @Test("Record includes motion step and cadence metrics")
    func recordIncludesMotionMetrics() async {
        let motion = MockMotionTrackingService(
            finalSnapshot: MotionTrackingSnapshot(
                stepCount: 6_500,
                distanceMeters: 4_300,
                currentPaceSecondsPerKm: 330,
                averagePaceSecondsPerKm: 345,
                cadenceStepsPerMinute: 168,
                floorsAscended: 12
            )
        )

        let vm = makeVM(isOutdoor: false, motionService: motion)
        vm.start()
        try? await Task.sleep(for: .milliseconds(200))
        await vm.end()

        let record = vm.createExerciseRecord()
        #expect(record?.stepCount == 6_500)
        #expect(record?.averageCadenceStepsPerMinute == 168)
        #expect(record?.averagePaceSecondsPerKm == 345)
        #expect(record?.floorsAscended == 12)
        #expect(record?.distanceKm == 4.3)
    }

    @Test("Uses motion distance fallback when GPS final distance is unavailable")
    func motionDistanceFallback() async {
        let location = MockLocationTrackingService(
            totalDistanceMeters: 0,
            totalElevationGainMeters: 0,
            finalDistanceMeters: 0
        )
        let motion = MockMotionTrackingService(
            finalSnapshot: MotionTrackingSnapshot(
                stepCount: 2_000,
                distanceMeters: 1_500,
                currentPaceSecondsPerKm: 420,
                averagePaceSecondsPerKm: 430,
                cadenceStepsPerMinute: 140,
                floorsAscended: 0
            )
        )

        let vm = makeVM(isOutdoor: true, locationService: location, motionService: motion)
        vm.start()
        try? await Task.sleep(for: .milliseconds(200))
        await vm.end()

        let record = vm.createExerciseRecord()
        #expect(record?.distanceKm == 1.5)
    }

    @Test("Elevation gain falls back to floors when direct elevation is unavailable")
    func floorsFallbackElevationGain() async {
        let motion = MockMotionTrackingService(
            finalSnapshot: MotionTrackingSnapshot(
                stepCount: 1_000,
                distanceMeters: 900,
                currentPaceSecondsPerKm: 500,
                averagePaceSecondsPerKm: 510,
                cadenceStepsPerMinute: 120,
                floorsAscended: 8
            )
        )

        let vm = makeVM(isOutdoor: false, motionService: motion)
        vm.start()
        try? await Task.sleep(for: .milliseconds(200))
        await vm.end()

        let record = vm.createExerciseRecord()
        #expect((record?.elevationGainMeters ?? 0) > 20)
    }

    // MARK: - Formatted Values

    @Test("formattedElapsed shows M:SS format")
    func formattedElapsedMinutes() {
        let vm = makeVM()
        #expect(vm.formattedElapsed == "0:00")
    }

    @Test("formattedPace returns dashes when no distance")
    func formattedPaceNoDist() {
        let vm = makeVM()
        #expect(vm.formattedPace == "--:--")
    }

    // MARK: - showsDistance

    @Test("showsDistance is true for running regardless of indoor/outdoor")
    func showsDistanceForDistanceType() {
        let outdoor = makeVM(isOutdoor: true)
        let indoor = makeVM(isOutdoor: false)
        #expect(outdoor.showsDistance == true)
        #expect(indoor.showsDistance == true)
    }

    @Test("showsDistance is false for time-only machine cardio")
    func hidesDistanceForTimeOnlyMachineCardio() {
        let vm = makeVM(
            id: "elliptical",
            name: "Elliptical",
            isOutdoor: false,
            activityType: .elliptical,
            cardioSecondaryUnit: .timeOnly
        )
        #expect(vm.showsDistance == false)
        #expect(vm.supportsMachineLevel == true)
    }

    // MARK: - Pause / Resume

    @Test("Pause changes state from running to paused")
    func pauseState() {
        let vm = makeVM()
        vm.start()
        vm.pause()
        #expect(vm.state == .paused)
    }

    @Test("Resume changes state from paused to running")
    func resumeState() {
        let vm = makeVM()
        vm.start()
        vm.pause()
        vm.resume()
        #expect(vm.state == .running)
    }

    @Test("Pause is no-op when idle")
    func pauseWhenIdle() {
        let vm = makeVM()
        vm.pause()
        #expect(vm.state == .idle)
    }

    @Test("Resume is no-op when idle")
    func resumeWhenIdle() {
        let vm = makeVM()
        vm.resume()
        #expect(vm.state == .idle)
    }

    @Test("End from paused state produces finished state")
    func endFromPaused() async {
        let vm = makeVM()
        vm.start()
        try? await Task.sleep(for: .milliseconds(100))
        vm.pause()
        await vm.end()
        #expect(vm.state == .finished)
    }

    @Test("Walking session computes step delta from session baseline")
    func walkingSessionStepDelta() async {
        let steps = MockStepsService(todaySteps: 1_200)
        let vm = makeVM(
            id: "walking",
            name: "Walking",
            isOutdoor: false,
            activityType: .walking,
            stepsService: steps
        )

        vm.start()
        try? await Task.sleep(for: .milliseconds(200))
        #expect(vm.walkingStepCount == 0)

        await steps.setTodaySteps(1_450)
        try? await Task.sleep(for: .milliseconds(150))
        await vm.end()

        #expect(vm.walkingStepCount == 250)
    }

    @Test("Machine cardio records levels without applying an uncalibrated MET multiplier")
    func machineCardioLevelSummary() async {
        let calorieService = MockCalorieService()
        let vm = makeVM(
            id: "stair-climber",
            name: "Stair Climber",
            isOutdoor: false,
            activityType: .stairClimbing,
            metValue: 8.0,
            cardioSecondaryUnit: .floors,
            calorieService: calorieService
        )

        vm.start()
        vm.setMachineLevel(5)
        vm.setMachineLevel(5)
        try? await Task.sleep(for: .milliseconds(1200))
        vm.setMachineLevel(10)
        try? await Task.sleep(for: .milliseconds(1200))
        await vm.end()

        let record = vm.createExerciseRecord()
        #expect(record != nil)
        #expect(vm.currentMachineLevel == 10)
        #expect((record?.cardioMachineLevelAverage ?? 0) > 5)
        #expect((record?.cardioMachineLevelAverage ?? 0) < 10.5)
        #expect(record?.cardioMachineLevelMax == 10)
        #expect(record?.cardioMachineLevelChanges.map(\.level) == [5, 10])
        #expect((record?.cardioMachineLevelChanges.last?.elapsedSeconds ?? 0) >= 1)
        #expect(record?.cardioMachineLevelChanges.last?.elapsedSeconds == vm.machineLevelChanges.last?.elapsedSeconds)
        #expect((record?.autoIntensityRaw ?? 0) > 0)
        #expect(record?.metValue == 8.0)
        #expect(calorieService.lastMetValue == 8.0)
    }

    @Test("Level changes during pause use active elapsed time")
    func machineLevelChangesExcludePause() async {
        let vm = makeVM(
            id: "stair-climber", name: "Stair Climber", isOutdoor: false,
            activityType: .stairClimbing, cardioSecondaryUnit: .floors
        )
        vm.start()
        vm.setMachineLevel(5)
        vm.pause()
        vm.setMachineLevel(7)
        let pausedTime = vm.machineLevelChanges.last?.elapsedSeconds
        try? await Task.sleep(for: .milliseconds(100))
        vm.setMachineLevel(8)
        #expect(vm.machineLevelChanges.last?.elapsedSeconds == pausedTime)
        vm.resume()
        await vm.end()
    }

    // MARK: - Cardio Fitness (VO2 Max)

    @Test("Record includes cardioFitnessVO2Max when available")
    func recordIncludesVO2Max() async {
        let vitals = MockVitalsService(vo2MaxValue: 42.5)
        let vm = makeVM(isOutdoor: false, vitalsService: vitals)
        vm.start()
        try? await Task.sleep(for: .milliseconds(200))
        await vm.end()

        #expect(vm.cardioFitnessVO2Max == 42.5)
        let record = vm.createExerciseRecord()
        #expect(record?.cardioFitnessVO2Max == 42.5)
    }

    @Test("Record cardioFitnessVO2Max is nil when not available")
    func recordVO2MaxNilWhenUnavailable() async {
        let vitals = MockVitalsService(vo2MaxValue: nil)
        let vm = makeVM(isOutdoor: false, vitalsService: vitals)
        vm.start()
        try? await Task.sleep(for: .milliseconds(200))
        await vm.end()

        #expect(vm.cardioFitnessVO2Max == nil)
        let record = vm.createExerciseRecord()
        #expect(record?.cardioFitnessVO2Max == nil)
    }

    @Test("VO2Max fetch failure does not block session end")
    func vo2MaxFetchFailureNonBlocking() async {
        let vitals = MockVitalsService()
        await vitals.setThrow(true)
        let vm = makeVM(isOutdoor: false, vitalsService: vitals)
        vm.start()
        try? await Task.sleep(for: .milliseconds(200))
        await vm.end()

        #expect(vm.state == .finished)
        #expect(vm.cardioFitnessVO2Max == nil)
    }
}
