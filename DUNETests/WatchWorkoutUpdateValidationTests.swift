import Foundation
import SwiftData
import Testing
@testable import DUNE

@Suite("Watch Workout Update Validation")
struct WatchWorkoutUpdateValidationTests {
    private func makeBaseUpdate(
        completedSets: [WatchSetData] = [
            WatchSetData(setNumber: 1, weight: 100, reps: 5, duration: 60, restDuration: 90, isCompleted: true)
        ],
        heartRateSamples: [WatchHeartRateSample] = [
            WatchHeartRateSample(bpm: 120, timestamp: Date(timeIntervalSince1970: 1_738_000_100))
        ],
        rpe: Int? = nil
    ) -> WatchWorkoutUpdate {
        WatchWorkoutUpdate(
            exerciseID: "squat",
            exerciseName: "Back Squat",
            completedSets: completedSets,
            startTime: Date(timeIntervalSince1970: 1_738_000_000),
            endTime: Date(timeIntervalSince1970: 1_738_000_300),
            heartRateSamples: heartRateSamples,
            rpe: rpe
        )
    }

    @MainActor
    @Test("The phone stores simultaneous Watch completions once and honors deletions on replay")
    func phonePersistsDistinctCompletions() throws {
        let schema = Schema([ExerciseRecord.self, WorkoutSet.self, PendingWorkoutReflection.self])
        let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: config)
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tombstones = DeletedWorkoutTombstoneStore(defaults: defaults)
        func receive(_ update: WatchWorkoutUpdate) -> Bool {
            DUNEApp.persistWatchCompletion(update, includesEffortEdit: true, context: container.mainContext, tombstones: tombstones)
        }
        var first = makeBaseUpdate()
        let id = UUID()
        first.recordID = id
        first.completedSets[0].id = UUID()
        var other = first
        other.recordID = UUID()
        other.completedSets[0].id = UUID()
        #expect(receive(first))
        first.rpe = 8
        #expect(receive(first))
        #expect(receive(other))
        let saved = try container.mainContext.fetch(FetchDescriptor<ExerciseRecord>())
        #expect(saved.count == 2)
        let record = try #require(saved.first { $0.id == id })
        #expect(record.rpe == 8)
        #expect(record.sets?.first?.id == first.completedSets.first?.id)
        tombstones.recordDeletion(recordID: id)
        container.mainContext.delete(record)
        try container.mainContext.save()
        #expect(receive(first))
        #expect(try container.mainContext.fetchCount(FetchDescriptor<ExerciseRecord>()) == 1)
    }

    @MainActor
    @Test("Only submitted phone drafts join the matching Watch record, once")
    func reflectionReconnect() throws {
        let schema = Schema([ExerciseRecord.self, WorkoutSet.self, PendingWorkoutReflection.self])
        let container = try ModelContainer(for: schema, configurations:
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tombstones = DeletedWorkoutTombstoneStore(defaults: defaults)
        let hkID = UUID().uuidString
        var update = makeBaseUpdate()
        let recordID = UUID()
        update.recordID = recordID
        update.healthKitWorkoutID = hkID
        let otherDraft = PendingWorkoutReflection(id: UUID(), healthKitWorkoutID: hkID, text: "Other", isSubmitted: true)
        let draft = PendingWorkoutReflection(id: recordID, healthKitWorkoutID: hkID, text: "Easy last set")
        let sibling = ExerciseRecord(exerciseType: "Other exercise", memo: "Separate reflection", healthKitWorkoutID: hkID)
        context.insert(sibling)
        context.insert(otherDraft)
        context.insert(draft)
        try context.save()
        func receive() -> Bool {
            DUNEApp.persistWatchCompletion(update, includesEffortEdit: true, context: context, tombstones: tombstones)
        }
        #expect(receive())
        let received = try context.fetch(FetchDescriptor<ExerciseRecord>())
        let record = try #require(received.first { $0.id == recordID })
        #expect(record.memo.isEmpty)
        #expect(sibling.memo == "Separate reflection")
        #expect(try context.fetchCount(FetchDescriptor<PendingWorkoutReflection>()) == 2)
        draft.isSubmitted = true
        record.memo = "Newer phone reflection"
        try context.save()
        #expect(receive())
        #expect(record.memo == "Newer phone reflection")
        #expect(try context.fetchCount(FetchDescriptor<PendingWorkoutReflection>()) == 2)
        record.memo = ""
        try context.save()
        #expect(receive())
        #expect(record.memo == "Easy last set")
        #expect(receive())
        #expect(try context.fetchCount(FetchDescriptor<ExerciseRecord>()) == 2)
        #expect(try context.fetch(FetchDescriptor<PendingWorkoutReflection>()).map(\.id) == [otherDraft.id])
    }

    @MainActor
    @Test("Stair measurements and corrections update one record and survive older replays")
    func persistsStairFloorCorrection() throws {
        let schema = Schema([ExerciseRecord.self, WorkoutSet.self, PendingWorkoutReflection.self])
        let container = try ModelContainer(for: schema, configurations:
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tombstones = DeletedWorkoutTombstoneStore(defaults: defaults)
        var watch = WatchWorkoutUpdate(
            exerciseID: WorkoutActivityType.stairClimbing.rawValue,
            exerciseName: WorkoutActivityType.stairClimbing.typeName,
            completedSets: [], startTime: .now.addingTimeInterval(-300), endTime: .now,
            heartRateSamples: [], recordID: UUID()
        )
        watch.cardio = WatchCardioDetails(
            distance: nil, steps: 1_280, pace: nil, floors: nil, averageLevel: 8,
            maximumLevel: 8, levelChanges: [], autoIntensity: nil, stairFloorEstimate: 80
        )
        let estimate = watch
        func receive(_ update: WatchWorkoutUpdate, includesEffortEdit: Bool) throws -> Bool {
            let data = try JSONEncoder().encode(update)
            let decoded = try JSONDecoder().decode(WatchWorkoutUpdate.self, from: data).validated()
            return DUNEApp.persistWatchCompletion(
                decoded, includesEffortEdit: includesEffortEdit, context: context, tombstones: tombstones
            )
        }
        #expect(try receive(estimate, includesEffortEdit: true))
        let first = try #require(context.fetch(FetchDescriptor<ExerciseRecord>()).first)
        first.rpe = 7
        try context.save()
        let level = try #require(CardioMachineLevelChange(elapsedSeconds: 0, level: 8))
        watch.cardio = WatchCardioDetails(
            distance: nil, steps: 1_280, pace: nil, floors: 150, averageLevel: 8,
            maximumLevel: 8, levelChanges: [level], autoIntensity: nil, stairFloorEstimate: 80
        )
        watch.cardio?.stairFloorCorrection = StairMachineFloorCorrection(
            floors: 83, editedAt: Date(timeIntervalSinceReferenceDate: 100)
        )
        #expect(try receive(watch, includesEffortEdit: false))
        #expect(try receive(estimate, includesEffortEdit: false))
        let saved = try context.fetch(FetchDescriptor<ExerciseRecord>())
        let record = try #require(saved.first)
        #expect(saved.count == 1)
        #expect(record.stairFloorEstimate == 80)
        #expect(record.stairFloorCorrection?.floors == 83)
        #expect(record.rpe == 7)
        #expect(record.floorsAscended == 150)
        #expect(record.cardioMachineLevelChanges == [level])
    }

    @Test("Watch completions retain distinct record and set identities without HealthKit")
    func completionIdentities() throws {
        var first = makeBaseUpdate()
        first.recordID = UUID()
        first.completedSets[0].id = UUID()
        var second = first
        second.recordID = UUID()
        let decoder = JSONDecoder()
        let replay = try decoder.decode(WatchWorkoutUpdate.self, from: JSONEncoder().encode(first)).validated()
        #expect(replay.recordID == first.recordID && replay.recordID != second.recordID)
        #expect(replay.completedSets[0].id == first.completedSets[0].id)
        #expect(replay.startTime == second.startTime && replay.healthKitWorkoutID == nil)
        let old = try decoder.decode(WatchWorkoutUpdate.self, from: JSONEncoder().encode(makeBaseUpdate()))
        #expect(old.recordID == nil)
    }

    @Test("validated filters out invalid set and heart rate samples")
    func validatedFiltersOutInvalidSamples() {
        let update = WatchWorkoutUpdate(
            exerciseID: "squat",
            exerciseName: "Back Squat",
            completedSets: [
                WatchSetData(setNumber: 1, weight: 100, reps: 5, duration: nil, restDuration: nil, isCompleted: true),
                WatchSetData(setNumber: 2, weight: 999, reps: 5, duration: nil, restDuration: nil, isCompleted: true),
                WatchSetData(setNumber: 3, weight: 80, reps: 5000, duration: nil, restDuration: nil, isCompleted: true),
            ],
            startTime: Date(timeIntervalSince1970: 1_738_000_000),
            endTime: Date(timeIntervalSince1970: 1_738_000_300),
            heartRateSamples: [
                WatchHeartRateSample(bpm: 120, timestamp: Date(timeIntervalSince1970: 1_738_000_100)),
                WatchHeartRateSample(bpm: 10, timestamp: Date(timeIntervalSince1970: 1_738_000_110)),
            ]
        )

        let validated = update.validated()

        #expect(validated.completedSets.count == 1)
        #expect(validated.completedSets[0].setNumber == 1)
        #expect(validated.heartRateSamples.count == 1)
        #expect(validated.heartRateSamples[0].bpm == 120)
    }

    @Test("validated preserves legal boundary values")
    func validatedPreservesBoundaryValues() {
        let update = makeBaseUpdate(
            completedSets: [
                WatchSetData(setNumber: 1, weight: 0, reps: 0, duration: 0, restDuration: nil, isCompleted: true),
                WatchSetData(setNumber: 2, weight: 500, reps: 1000, duration: 28_800, restDuration: nil, isCompleted: true),
            ],
            heartRateSamples: [
                WatchHeartRateSample(bpm: 20, timestamp: Date(timeIntervalSince1970: 1_738_100_100)),
                WatchHeartRateSample(bpm: 300, timestamp: Date(timeIntervalSince1970: 1_738_100_110)),
            ]
        )

        let validated = update.validated()

        #expect(validated.completedSets.count == 2)
        #expect(validated.heartRateSamples.count == 2)
    }

    @Test("validated clears out-of-range RPE and preserves boundary values")
    func validatedRPEBounds() {
        let tooLow = makeBaseUpdate(rpe: 0).validated()
        let tooHigh = makeBaseUpdate(rpe: 11).validated()
        let lowerBound = makeBaseUpdate(rpe: 1).validated()
        let upperBound = makeBaseUpdate(rpe: 10).validated()

        #expect(tooLow.rpe == nil)
        #expect(tooHigh.rpe == nil)
        #expect(lowerBound.rpe == 1)
        #expect(upperBound.rpe == 10)
    }

    @Test("validated rejects invalid duration and restDuration values")
    func validatedRejectsInvalidDurationAndRest() {
        let update = makeBaseUpdate(
            completedSets: [
                WatchSetData(setNumber: 1, weight: 80, reps: 8, duration: -1, restDuration: 60, isCompleted: true),
                WatchSetData(setNumber: 2, weight: 80, reps: 8, duration: 30, restDuration: -1, isCompleted: true),
                WatchSetData(setNumber: 3, weight: 80, reps: 8, duration: 30, restDuration: 3601, isCompleted: true),
                WatchSetData(setNumber: 4, weight: 80, reps: 8, duration: 28_800, restDuration: 3600, isCompleted: true),
            ]
        )

        let validated = update.validated()

        #expect(validated.completedSets.count == 1)
        #expect(validated.completedSets[0].setNumber == 4)
    }

    @Test("validated heart-rate boundaries keep 20...300 and filter outliers")
    func validatedHeartRateBoundaries() {
        let update = makeBaseUpdate(
            heartRateSamples: [
                WatchHeartRateSample(bpm: 19.9, timestamp: Date(timeIntervalSince1970: 1_738_200_100)),
                WatchHeartRateSample(bpm: 20, timestamp: Date(timeIntervalSince1970: 1_738_200_110)),
                WatchHeartRateSample(bpm: 300, timestamp: Date(timeIntervalSince1970: 1_738_200_120)),
                WatchHeartRateSample(bpm: 300.1, timestamp: Date(timeIntervalSince1970: 1_738_200_130)),
            ]
        )

        let validated = update.validated()
        #expect(validated.heartRateSamples.map(\.bpm) == [20, 300])
    }
}

extension WatchWorkoutUpdateValidationTests {
    @MainActor
    @Test("Mixed workout history survives a Watch delivery, a replay and a fresh model context")
    func mixedCardioReadback() throws {
        let schema = Schema([ExerciseRecord.self, WorkoutSet.self, PendingWorkoutReflection.self])
        let container = try ModelContainer(for: schema, configurations:
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let tombstones = DeletedWorkoutTombstoneStore(defaults: defaults)
        let started = Date(timeIntervalSince1970: 1_738_000_000)
        var timeline = CardioEnvironmentTimeline(isOutdoor: false)
        timeline.switchNow(elapsed: 100, distanceMeters: 160)
        let legs = timeline.segments(elapsed: 300, distanceMeters: 510, hasRoute: true)
        var update = WatchWorkoutUpdate(
            exerciseID: "walking", exerciseName: "Walking", completedSets: [], startTime: started,
            endTime: started.addingTimeInterval(300), heartRateSamples: [], recordID: UUID()
        )
        update.cardio = WatchCardioDetails(
            distance: 0.51, steps: 530, pace: nil, floors: nil, averageLevel: nil,
            maximumLevel: nil, levelChanges: [], autoIntensity: nil, environmentSegments: legs
        )
        let payload = try JSONEncoder().encode(update)
        let decoded = try JSONDecoder().decode(WatchWorkoutUpdate.self, from: payload).validated()
        for _ in 0..<2 {
            #expect(DUNEApp.persistWatchCompletion(
                decoded, includesEffortEdit: false, context: ModelContext(container), tombstones: tombstones
            ))
        }
        let reader = ModelContext(container)
        let saved = try reader.fetch(FetchDescriptor<ExerciseRecord>())
        #expect(saved.count == 1)
        #expect(saved.first?.environmentSegments == legs)
        #expect(saved.first?.distance == 0.51)
    }
}
