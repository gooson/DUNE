import Foundation
import HealthKit
import Testing
@testable import DUNEWatch

@Suite("Watch session identity recovery", .serialized)
@MainActor
struct WorkoutManagerSessionRecoveryTests {
    private let recoveryKey = "com.raftel.dailve.workoutRecovery"
    private let dismissedWorkoutKey = "com.raftel.dailve.dismissedWorkoutStartDate"
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("Only workouts with a distance-based indoor and outdoor choice can switch")
    func environmentEligibility() {
        #expect(WatchCardioEnvironment(mode: .strength, unit: .km) == nil)
        for unit: CardioSecondaryUnit in [.timeOnly, .floors, .count] {
            #expect(WatchCardioEnvironment(mode: .cardio(activityType: .walking, isOutdoor: false), unit: unit) == nil)
        }
        for activity: WorkoutActivityType in [.running, .cycling, .walking, .swimming, .rowing] {
            #expect(WatchCardioEnvironment(mode: .cardio(activityType: activity, isOutdoor: true), unit: nil) != nil)
        }
        #expect(WatchCardioEnvironment(mode: .cardio(activityType: .elliptical, isOutdoor: false), unit: nil) == nil)
    }

    @Test("Grade calories replace only the indoor leg while HealthKit totals remain cumulative")
    func mixedEnergyAndDistance() throws {
        var environment = try #require(WatchCardioEnvironment(
            mode: .cardio(activityType: .running, isOutdoor: true), unit: .km
        ))
        environment.close(elapsed: 120, distance: 400, hasRoute: true, sensor: 50, incline: nil)
        let incline = try #require(TreadmillIncline(
            changes: [.init(elapsedSeconds: 0, percent: 5)], estimatedActiveCalories: 25
        ))
        #expect(environment.estimatedCalories(sensor: 70, currentEstimate: 25) == 75)
        environment.close(elapsed: 220, distance: 600, hasRoute: false, sensor: 70, incline: incline)
        let restored = try JSONDecoder().decode(WatchCardioEnvironment.self, from: JSONEncoder().encode(environment))
        #expect(restored.estimatedCalories(sensor: 70, currentEstimate: nil) == 75)
        #expect(restored.estimatedCalories(sensor: 80, currentEstimate: nil) == 85)
        let segments = restored.timeline.segments(elapsed: 240, distanceMeters: 650)
        #expect(segments.map(\.distanceMeters) == [400, 200, 50])
        #expect(segments.map(\.duration) == [120, 100, 20])
        #expect(segments.map(\.hasRoute) == [true, false, false])
        #expect(segments.compactMap(\.incline) == [incline])
    }

    @Test("Pending switches can be cancelled, run once on resume, and clear grade on reentry")
    func pendingEnvironmentRoundTrip() async throws {
        try await withRecoveryDefaults {
            let manager = WorkoutManager.shared
            try await manager.startCardioSession(
                activityType: .running, isOutdoor: false, secondaryUnit: .km, initialIncline: 7
            )
            manager.pause()
            let frozen = manager.activeElapsedTime
            manager.confirmEnvironmentSwitch()
            #expect(manager.hasPendingEnvironment)
            #expect(manager.treadmillInclinePercent == 7)
            manager.cancelPendingEnvironmentSwitch()
            #expect(!manager.hasPendingEnvironment)
            manager.confirmEnvironmentSwitch()
            #expect(manager.activeElapsedTime == frozen)
            manager.resume()
            #expect(!manager.hasPendingEnvironment)
            #expect(manager.workoutMode == .cardio(activityType: .running, isOutdoor: true))
            #expect(manager.treadmillIncline == nil)
            manager.setTreadmillIncline(13)
            manager.confirmEnvironmentSwitch()
            #expect(manager.treadmillInclinePercent == nil)
            manager.setTreadmillIncline(4)
            manager.end()
            #expect(manager.environmentSegments.map(\.isOutdoor) == [false, true, false])
            #expect(manager.environmentSegments.compactMap { $0.incline?.maximumPercent } == [7, 4])
            #expect(manager.treadmillIncline == nil)
            #expect(!manager.canSwitchEnvironment)
            #expect(abs(manager.environmentSegments.reduce(0) { $0 + $1.duration } - manager.activeElapsedTime) < 0.001)
        }
    }

    @Test("Ending while paused discards a pending environment")
    func endWithPendingEnvironment() async throws {
        try await withRecoveryDefaults {
            let manager = WorkoutManager.shared
            try await manager.startCardioSession(activityType: .walking, isOutdoor: true)
            manager.pause()
            manager.confirmEnvironmentSwitch()
            manager.end()
            #expect(!manager.hasPendingEnvironment)
            #expect(manager.environmentSegments.map(\.isOutdoor) == [true])
        }
    }

    @Test("The original HealthKit configuration cannot overwrite a recovered switch or resume plan")
    func recoveredEnvironment() async throws {
        try await withRecoveryDefaults {
            let manager = WorkoutManager.shared
            try await manager.startCardioSession(activityType: .walking, isOutdoor: true, secondaryUnit: .km)
            let start = try #require(manager.startDate)
            manager.confirmEnvironmentSwitch()
            manager.setTreadmillIncline(5)
            manager.pause()
            manager.confirmEnvironmentSwitch()
            let saved = try #require(UserDefaults.standard.data(forKey: recoveryKey))
            manager.reset()
            UserDefaults.standard.set(saved, forKey: recoveryKey)
            let config = configuration(.walking, outdoor: true)
            manager.restoreRecoveredSessionState(.paused, at: .now, configuration: config, startDate: start)
            #expect(manager.workoutMode == .cardio(activityType: .walking, isOutdoor: false))
            #expect(manager.treadmillInclinePercent == 5)
            #expect(manager.hasPendingEnvironment)
            manager.restoreRecoveredSessionState(.running, at: .now, configuration: config, startDate: start)
            #expect(manager.workoutMode == .cardio(activityType: .walking, isOutdoor: true))
            #expect(manager.environmentSegments.compactMap { $0.incline?.maximumPercent } == [5])
            #expect(!manager.hasPendingEnvironment)
        }
    }

    @Test("Stair recovery without a usable snapshot keeps single-workout saving", arguments: [false, true])
    func missingOrCorruptSnapshot(corrupt: Bool) {
        withRecoveryDefaults {
            if corrupt { UserDefaults.standard.set(Data("invalid".utf8), forKey: recoveryKey) }
            let manager = WorkoutManager.shared
            manager.restoreRecoveredSessionState(
                .running, at: start.addingTimeInterval(2_400),
                configuration: configuration(.stairClimbing), startDate: start
            )

            #expect(manager.workoutMode == .cardio(activityType: .stairClimbing, isOutdoor: false))
            #expect(!manager.isRecoveredSession)
            #expect(manager.templateSnapshot == nil)
            #expect(manager.startDate == start)
            #expect(manager.activeElapsedTime(at: start.addingTimeInterval(2_400)) == 2_400)
        }
    }

    @Test("A legacy snapshot without workout mode uses the live session configuration")
    func legacySnapshotWithoutMode() throws {
        try withRecoveryDefaults {
            try storeSnapshot(startDate: start)
            let manager = WorkoutManager.shared
            manager.restoreRecoveredSessionState(
                .running, at: start.addingTimeInterval(600),
                configuration: configuration(.running, outdoor: true), startDate: start
            )

            #expect(manager.workoutMode == .cardio(activityType: .running, isOutdoor: true))
            #expect(!manager.isRecoveredSession)
        }
    }

    @Test("Single-workout modes outside the cardio category are preserved", arguments: [
        HKWorkoutActivityType.flexibility, .swimming, .functionalStrengthTraining
    ])
    func nonTemplateActivities(activity: HKWorkoutActivityType) {
        withRecoveryDefaults {
            let manager = WorkoutManager.shared
            manager.restoreRecoveredSessionState(
                .running, at: start, configuration: configuration(activity), startDate: start
            )

            #expect(manager.workoutMode == .cardio(
                activityType: WorkoutActivityType(healthKit: activity), isOutdoor: false
            ))
            #expect(!manager.isRecoveredSession)
        }
    }

    @Test("Missing strength sets remain an explicit recovery failure")
    func missingStrengthTemplate() {
        withRecoveryDefaults {
            let manager = WorkoutManager.shared
            manager.restoreRecoveredSessionState(
                .running, at: start,
                configuration: configuration(.traditionalStrengthTraining), startDate: start
            )

            #expect(manager.workoutMode == .strength)
            #expect(manager.templateSnapshot == nil)
            #expect(manager.isRecoveredSession)
        }
    }

    @Test("A matching strength template and its completed sets survive recovery")
    func matchingStrengthTemplate() throws {
        try withRecoveryDefaults {
            try storeSnapshot(startDate: start, includesStrengthTemplate: true)
            let manager = WorkoutManager.shared
            manager.restoreRecoveredSessionState(
                .running, at: start.addingTimeInterval(600),
                configuration: configuration(.traditionalStrengthTraining), startDate: start
            )

            #expect(manager.workoutMode == .strength)
            #expect(manager.templateSnapshot?.entries.first?.exerciseDefinitionID == "barbell-squat")
            #expect(manager.completedSetsData.first?.first?.reps == 8)
            #expect(!manager.isRecoveredSession)
        }
    }

    @Test("A planned stair program and plan identity survive recovery")
    func plannedStairProgram() throws {
        try withRecoveryDefaults {
            let entryID = UUID()
            try storeSnapshot(startDate: start)
            let original = try #require(UserDefaults.standard.data(forKey: recoveryKey))
            var state = try #require(JSONSerialization.jsonObject(with: original) as? [String: Any])
            state["activeStairProgram"] = StairIntervalProgram.twentyFiveMinutes.rawValue
            state["menuRoutine"] = WorkoutMenuRoutine.stair25.rawValue
            state["planEntryID"] = entryID.uuidString
            UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: state), forKey: recoveryKey)

            let manager = WorkoutManager.shared
            manager.restoreRecoveredSessionState(
                .paused, at: start.addingTimeInterval(600),
                configuration: configuration(.stairClimbing), startDate: start
            )
            #expect(manager.activeStairProgram == .twentyFiveMinutes)
            #expect(manager.menuRoutine == .stair25)
            #expect(manager.planEntryID == entryID)
            let elapsed = manager.activeElapsedTime(at: start.addingTimeInterval(600))
            #expect(manager.activeStairProgram?.phase(at: elapsed)?.kind == .work)
        }
    }


    @Test("A different workout's snapshot cannot restore its template or pause totals")
    func staleSnapshot() throws {
        try withRecoveryDefaults {
            try storeSnapshot(startDate: start.addingTimeInterval(-3_600), includesStrengthTemplate: true)
            let manager = WorkoutManager.shared
            manager.restoreRecoveredSessionState(
                .running, at: start.addingTimeInterval(600),
                configuration: configuration(.stairClimbing), startDate: start
            )

            #expect(manager.workoutMode == .cardio(activityType: .stairClimbing, isOutdoor: false))
            #expect(manager.templateSnapshot == nil)
            #expect(manager.completedSetsData.isEmpty)
            #expect(manager.activeElapsedTime(at: start.addingTimeInterval(600)) == 600)
        }
    }

    @Test("Paused recovery persists the real mode and start before pause accounting")
    func pausedRecoveryPersistsIdentity() throws {
        try withRecoveryDefaults {
            let manager = WorkoutManager.shared
            let now = start.addingTimeInterval(2_400)
            manager.restoreRecoveredSessionState(
                .paused, at: now, configuration: configuration(.stairClimbing), startDate: start
            )
            #expect(manager.isPaused)
            #expect(manager.activeElapsedTime(at: now.addingTimeInterval(60)) == 2_400)

            let saved = try #require(UserDefaults.standard.data(forKey: recoveryKey))
            manager.reset()
            UserDefaults.standard.set(saved, forKey: recoveryKey)
            let restored = WorkoutManager.shared
            restored.restoreRecoveredSessionState(.paused, at: now.addingTimeInterval(60))
            #expect(restored.workoutMode == .cardio(activityType: .stairClimbing, isOutdoor: false))
            #expect(restored.startDate == start)
            #expect(restored.activeElapsedTime(at: now.addingTimeInterval(60)) == 2_400)
        }
    }

    @Test("Dismissing an ended workout survives reset and rejects that workout on return")
    func dismissedWorkoutIsNotRecovered() async throws {
        try await withRecoveryDefaults {
            let manager = WorkoutManager.shared
            try await manager.startCardioSession(activityType: .stairClimbing, isOutdoor: false)
            let startedAt = try #require(manager.startDate)
            manager.end()
            manager.reset()

            #expect(UserDefaults.standard.data(forKey: recoveryKey) == nil)
            #expect(UserDefaults.standard.object(forKey: dismissedWorkoutKey) as? Date == startedAt)
            #expect(!manager.shouldRecoverWorkout(startDate: startedAt))
            // Another reset or a fresh view must not erase the persisted acknowledgement.
            manager.reset()
            #expect(!manager.shouldRecoverWorkout(startDate: startedAt))
            #expect(manager.shouldRecoverWorkout(startDate: startedAt.addingTimeInterval(600)))
            #expect(!manager.isSessionEnded)
            #expect(!manager.isActive)
        }
    }

    @Test("Resetting an active workout does not acknowledge an unsaved workout")
    func activeWorkoutRemainsRecoverable() async throws {
        try await withRecoveryDefaults {
            let manager = WorkoutManager.shared
            try await manager.startCardioSession(activityType: .stairClimbing, isOutdoor: false)
            let startedAt = try #require(manager.startDate)
            manager.reset()

            #expect(UserDefaults.standard.object(forKey: dismissedWorkoutKey) == nil)
            #expect(manager.shouldRecoverWorkout(startDate: startedAt))
        }
    }

    private func configuration(_ activity: HKWorkoutActivityType, outdoor: Bool = false) -> HKWorkoutConfiguration {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = activity
        configuration.locationType = outdoor ? .outdoor : .indoor
        return configuration
    }

    private func storeSnapshot(startDate: Date, includesStrengthTemplate: Bool = false) throws {
        var snapshot: [String: Any] = [
            "exerciseIndex": 0, "setIndex": 0, "completedSets": [],
            "startDate": startDate.timeIntervalSinceReferenceDate,
            "machineLevelWeightedSeconds": 0, "machineLevelWeightedSum": 0,
            "pausedDuration": 120
        ]
        if includesStrengthTemplate {
            let template = WorkoutSessionTemplate(name: "Strength", entries: [TemplateEntry(
                exerciseDefinitionID: "barbell-squat", exerciseName: "Squat",
                defaultSets: 3, defaultReps: 8, defaultWeightKg: 40
            )])
            let sets = [[CompletedSetData(
                setNumber: 1, weight: 40, reps: 8, duration: nil,
                completedAt: startDate.addingTimeInterval(60)
            )]]
            snapshot["template"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(template))
            snapshot["completedSets"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(sets))
        }
        UserDefaults.standard.set(try JSONSerialization.data(withJSONObject: snapshot), forKey: recoveryKey)
    }

    private func withRecoveryDefaults(_ operation: () throws -> Void) rethrows {
        let previous = UserDefaults.standard.data(forKey: recoveryKey)
        let previousDismissal = UserDefaults.standard.object(forKey: dismissedWorkoutKey)
        WorkoutManager.shared.reset()
        UserDefaults.standard.removeObject(forKey: dismissedWorkoutKey)
        defer {
            WorkoutManager.shared.reset()
            UserDefaults.standard.removeObject(forKey: dismissedWorkoutKey)
            if let previousDismissal { UserDefaults.standard.set(previousDismissal, forKey: dismissedWorkoutKey) }
            if let previous { UserDefaults.standard.set(previous, forKey: recoveryKey) }
        }
        try operation()
    }

    private func withRecoveryDefaults(_ operation: () async throws -> Void) async rethrows {
        let previous = UserDefaults.standard.data(forKey: recoveryKey)
        let previousDismissal = UserDefaults.standard.object(forKey: dismissedWorkoutKey)
        WorkoutManager.shared.reset()
        UserDefaults.standard.removeObject(forKey: dismissedWorkoutKey)
        defer {
            WorkoutManager.shared.reset()
            UserDefaults.standard.removeObject(forKey: dismissedWorkoutKey)
            if let previousDismissal { UserDefaults.standard.set(previousDismissal, forKey: dismissedWorkoutKey) }
            if let previous { UserDefaults.standard.set(previous, forKey: recoveryKey) }
        }
        try await operation()
    }
}
