import Foundation
import Testing
@testable import DUNE

struct TreadmillInclineTests {
    @Test
    func walkingAtFiveKmPerHourForThirtyMinutes() throws {
        var flat = TreadmillInclineTracker()
        flat.setPercent(0, elapsed: 0)
        flat.recordDistance(2_500, elapsed: 1_800)

        var hill = TreadmillInclineTracker()
        hill.setPercent(10, elapsed: 0)
        hill.recordDistance(2_500, elapsed: 1_800)

        let flatCalories = try #require(flat.estimatedActiveCalories(activity: .walking, bodyMassKg: 70))
        let hillCalories = try #require(hill.estimatedActiveCalories(activity: .walking, bodyMassKg: 70))
        #expect(abs(flatCalories - 87.5) < 0.001)
        #expect(abs(hillCalories - 245) < 0.001)
        #expect(abs(hill.ascentMeters - 248.7593) < 0.001)

        var intervals = TreadmillInclineTracker()
        intervals.setPercent(0, elapsed: 0)
        intervals.setPercent(10, elapsed: 900)
        intervals.recordDistance(2_500, elapsed: 1_800)
        let intervalCalories = try #require(intervals.estimatedActiveCalories(activity: .walking, bodyMassKg: 70))
        #expect(abs(intervalCalories - 166.25) < 0.001)
        #expect(abs(intervals.ascentMeters - 124.37965) < 0.001)
    }

    @Test
    func batchedDistanceSpansInclineChangesOnActiveTime() throws {
        var treadmill = TreadmillInclineTracker()
        treadmill.setPercent(0, elapsed: 0)
        treadmill.setPercent(10, elapsed: 300)
        treadmill.recordDistance(1_000, elapsed: 600)
        treadmill.rebase(distanceMeters: 1_300, elapsed: 600)
        treadmill.setPercent(5, elapsed: 600)
        treadmill.setPercent(0, elapsed: 600)
        treadmill.recordDistance(1_800, elapsed: 900)

        let result = try #require(treadmill.summary(activity: .running, bodyMassKg: 70))
        let calories = try #require(result.estimatedActiveCalories)
        #expect(result.changes.map(\.percent) == [0, 10, 0])
        #expect(result.averagePercent(duration: 900) == 10.0 / 3)
        #expect(result.maximumPercent == 10)
        #expect(abs(treadmill.ascentMeters - 49.75186) < 0.001)
        #expect(abs(calories - 120.75) < 0.001)
    }

    @Test
    func timestampedDistanceDiscardsThePausedShareAndRejectsStaleSamples() throws {
        var treadmill = TreadmillInclineTracker()
        treadmill.setPercent(0, elapsed: 0)
        treadmill.recordDistance(100, elapsed: 60, wallElapsed: 60)
        treadmill.setPercent(10, elapsed: 60)
        treadmill.recordDistance(300, elapsed: 120, wallElapsed: 180)

        // Some stations deliver delayed cumulative snapshots out of order.
        treadmill.recordDistance(350, elapsed: 120, wallElapsed: 170)
        // A batch entirely within a pause moves only the baselines.
        treadmill.recordDistance(400, elapsed: 120, wallElapsed: 240)
        treadmill.recordDistance(500, elapsed: 180, wallElapsed: 300)

        let calories = try #require(treadmill.estimatedActiveCalories(activity: .walking, bodyMassKg: 70))
        #expect(abs(calories - 23.1) < 0.001)
        #expect(abs(treadmill.ascentMeters - 19.90074) < 0.001)
    }

    @Test
    func delayedDistanceKeepsItsOriginalGradeWhenDeliveredAfterAChange() throws {
        var treadmill = TreadmillInclineTracker()
        treadmill.setPercent(0, elapsed: 0)
        treadmill.setPercent(10, elapsed: 120)
        treadmill.recordDistance(100, elapsed: 60, wallElapsed: 60)
        treadmill.recordDistance(100, elapsed: 120, wallElapsed: 120)
        treadmill.recordDistance(200, elapsed: 180, wallElapsed: 180)

        let calories = try #require(treadmill.estimatedActiveCalories(activity: .walking, bodyMassKg: 70))
        #expect(abs(calories - 13.3) < 0.001)
        #expect(abs(treadmill.ascentMeters - 9.95037) < 0.001)
    }

    @Test
    func invalidInputsAndMissingDistanceNeverProduceAnEstimate() {
        var treadmill = TreadmillInclineTracker()
        for grade in [-1, 40.5, .nan] {
            let accepted = treadmill.setPercent(grade, elapsed: 0)
            #expect(!accepted)
        }
        let acceptedInfiniteTime = treadmill.setPercent(1, elapsed: .infinity)
        let acceptedMaximum = treadmill.setPercent(40, elapsed: 60)
        let acceptedEarlierTime = treadmill.setPercent(5, elapsed: 59)
        #expect(!acceptedInfiniteTime)
        #expect(acceptedMaximum)
        #expect(!acceptedEarlierTime)
        treadmill.recordDistance(.nan, elapsed: 120)
        treadmill.recordDistance(0, elapsed: 120)
        #expect(treadmill.estimatedActiveCalories(activity: .walking, bodyMassKg: 70) == nil)
        #expect(treadmill.ascentMeters == 0)
        treadmill.recordDistance(100, elapsed: 120)
        #expect(treadmill.estimatedActiveCalories(activity: .walking, bodyMassKg: .nan) == nil)
        #expect(treadmill.estimatedActiveCalories(activity: .cycling, bodyMassKg: 70) == nil)
    }

    @Test
    func historyRoundTripsAlongsideLegacyMachineRecords() throws {
        let incline = try #require(TreadmillIncline(
            changes: [.init(elapsedSeconds: 0, percent: 7.5)], estimatedActiveCalories: 245
        ))
        let level = try #require(CardioMachineLevelChange(elapsedSeconds: 0, level: 7))
        let treadmill = ExerciseRecord(treadmillIncline: incline)
        let stairs = ExerciseRecord(cardioMachineLevelChanges: [level])
        #expect(treadmill.treadmillIncline == incline)
        #expect(treadmill.cardioMachineLevelChanges.isEmpty)
        #expect(stairs.cardioMachineLevelChanges == [level])
        #expect(stairs.treadmillIncline == nil)

        let payload = try #require(incline.encodedMetadata())
        let metadata = [TreadmillIncline.metadataKey: payload]
        #expect(TreadmillIncline.read(from: metadata, isDUNEWorkout: true) == incline)
        #expect(TreadmillIncline.read(from: metadata, isDUNEWorkout: false) == nil)
        #expect(TreadmillIncline.read(
            from: [TreadmillIncline.metadataKey: #"{"changes":[{"elapsedSeconds":0,"percent":120}]}"#],
            isDUNEWorkout: true
        ) == nil)
    }
}
