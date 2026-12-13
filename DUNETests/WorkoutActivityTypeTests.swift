import Foundation
import Testing
@testable import DUNE

@Suite("WorkoutActivityType")
struct WorkoutActivityTypeTests {

    @Test("Running is distance-based")
    func runningIsDistanceBased() {
        #expect(WorkoutActivityType.running.isDistanceBased)
    }

    @Test("Strength training is not distance-based")
    func strengthNotDistanceBased() {
        #expect(!WorkoutActivityType.traditionalStrengthTraining.isDistanceBased)
    }

    @Test("Category mapping — running is cardio")
    func runningIsCardio() {
        #expect(WorkoutActivityType.running.category == .cardio)
    }

    @Test("Category mapping — yoga is mindBody")
    func yogaIsMindBody() {
        #expect(WorkoutActivityType.yoga.category == .mindBody)
    }

    @Test("Category mapping — boxing is combat")
    func boxingIsCombat() {
        #expect(WorkoutActivityType.boxing.category == .combat)
    }

    @Test("Step count relevant activities")
    func stepCountRelevant() {
        #expect(WorkoutActivityType.walking.isStepCountRelevant)
        #expect(WorkoutActivityType.running.isStepCountRelevant)
        #expect(WorkoutActivityType.hiking.isStepCountRelevant)
        #expect(WorkoutActivityType.stepTraining.isStepCountRelevant)
    }

    @Test("Non-step activities are not step count relevant")
    func nonStepNotRelevant() {
        #expect(!WorkoutActivityType.cycling.isStepCountRelevant)
        #expect(!WorkoutActivityType.swimming.isStepCountRelevant)
        #expect(!WorkoutActivityType.stairClimbing.isStepCountRelevant)
        #expect(!WorkoutActivityType.yoga.isStepCountRelevant)
    }

    @Test("typeName returns readable name")
    func typeNameReadable() {
        #expect(WorkoutActivityType.running.typeName == "Running")
        #expect(WorkoutActivityType.highIntensityIntervalTraining.typeName == "HIIT")
        #expect(WorkoutActivityType.other.typeName == "Workout")
    }

    @Test("All cases have non-empty typeName")
    func allTypesHaveNames() {
        for type in WorkoutActivityType.allCases {
            #expect(!type.typeName.isEmpty, "Missing typeName for \(type.rawValue)")
        }
    }
}

// MARK: - infer(from:) Tests

@Suite("WorkoutActivityType.infer")
struct WorkoutActivityTypeInferTests {

    @Test("Matches full keyword — Running")
    func matchRunning() {
        #expect(WorkoutActivityType.infer(from: "Running") == .running)
        #expect(WorkoutActivityType.infer(from: "Outdoor Running") == .running)
    }

    @Test("Matches full keyword — Walking")
    func matchWalking() {
        #expect(WorkoutActivityType.infer(from: "Walking") == .walking)
        #expect(WorkoutActivityType.infer(from: "Power Walking") == .walking)
    }

    @Test("Matches cycling keywords")
    func matchCycling() {
        #expect(WorkoutActivityType.infer(from: "Indoor Cycling") == .cycling)
        #expect(WorkoutActivityType.infer(from: "Stationary Bike") == .cycling)
        #expect(WorkoutActivityType.infer(from: "Spin Cycle") == .cycling)
    }

    @Test("Matches swimming keywords")
    func matchSwimming() {
        #expect(WorkoutActivityType.infer(from: "Swimming") == .swimming)
        #expect(WorkoutActivityType.infer(from: "Open Water Swim") == .swimming)
    }

    @Test("Matches hiking keywords")
    func matchHiking() {
        #expect(WorkoutActivityType.infer(from: "Hiking") == .hiking)
        #expect(WorkoutActivityType.infer(from: "Mountain Hike") == .hiking)
    }

    @Test("Matches mind-body keywords")
    func matchMindBody() {
        #expect(WorkoutActivityType.infer(from: "Yoga Flow") == .yoga)
        #expect(WorkoutActivityType.infer(from: "Pilates Mat") == .pilates)
    }

    @Test("Matches rowing — full word only")
    func matchRowing() {
        #expect(WorkoutActivityType.infer(from: "Rowing Machine") == .rowing)
    }

    @Test("Matches combat keywords")
    func matchCombat() {
        #expect(WorkoutActivityType.infer(from: "Boxing Bag Work") == .boxing)
        #expect(WorkoutActivityType.infer(from: "Kickboxing Class") == .kickboxing)
    }

    @Test("Matches stair climbing before generic climb")
    func matchStairClimbing() {
        #expect(WorkoutActivityType.infer(from: "Stair Climber") == .stairClimbing)
        #expect(WorkoutActivityType.infer(from: "Stair Climber Intervals") == .stairClimbing)
        #expect(WorkoutActivityType.infer(from: "Step Climber") == .stairClimbing)
        #expect(WorkoutActivityType.infer(from: "스텝 클라이머") == .stairClimbing)
        #expect(WorkoutActivityType.infer(from: "스텝클라이머") == .stairClimbing)
        #expect(WorkoutActivityType.infer(from: "Stair Stepper") == .stairStepper)
        #expect(WorkoutActivityType.infer(from: "천국의 계단") == .stairClimbing)
        #expect(WorkoutActivityType.infer(from: "천국의계단") == .stairClimbing)
        // Generic climbing should still work
        #expect(WorkoutActivityType.infer(from: "Rock Climbing") == .climbing)
    }

    @Test("Matches jump rope")
    func matchJumpRope() {
        #expect(WorkoutActivityType.infer(from: "Jump Rope HIIT") == .jumpRope)
        #expect(WorkoutActivityType.infer(from: "Jumprope Workout") == .jumpRope)
    }

    @Test("Matches dance keywords")
    func matchDance() {
        #expect(WorkoutActivityType.infer(from: "Zumba Dancing") == .socialDance)
        #expect(WorkoutActivityType.infer(from: "Dance Cardio") == .socialDance)
    }

    @Test("Matches core training")
    func matchCore() {
        #expect(WorkoutActivityType.infer(from: "Core Workout") == .coreTraining)
    }

    @Test("Case insensitive")
    func caseInsensitive() {
        #expect(WorkoutActivityType.infer(from: "SWIMMING") == .swimming)
        #expect(WorkoutActivityType.infer(from: "yOgA") == .yoga)
    }

    @Test("Returns nil for unmatched exercise names")
    func noMatch() {
        #expect(WorkoutActivityType.infer(from: "Bench Press") == nil)
        #expect(WorkoutActivityType.infer(from: "Plank") == nil)
        #expect(WorkoutActivityType.infer(from: "Deadlift") == nil)
        #expect(WorkoutActivityType.infer(from: "Lat Pulldown") == nil)
    }

    @Test("No false-positive: 'Dumbbell Row' should NOT match rowing (only 'rowing' keyword)")
    func noFalsePositiveRow() {
        // "Dumbbell Row" does not contain "rowing", so it should NOT match
        #expect(WorkoutActivityType.infer(from: "Dumbbell Row") == nil)
        #expect(WorkoutActivityType.infer(from: "Barbell Row") == nil)
        #expect(WorkoutActivityType.infer(from: "Seated Cable Row") == nil)
    }

    @Test("Empty string returns nil")
    func emptyString() {
        #expect(WorkoutActivityType.infer(from: "") == nil)
    }

    @Test("Resolves cardio activity from hyphenated stair climber ID")
    func resolveCardioFromID() {
        #expect(
            WorkoutActivityType.resolveCardioActivity(
                from: "stair-climber",
                name: "스텝 클라이머",
                inputTypeRaw: "durationDistance"
            ) == .stairClimbing
        )
    }
}

// MARK: - ExerciseCategory.defaultActivityType Tests

@Suite("ExerciseCategory.defaultActivityType")
struct ExerciseCategoryDefaultActivityTypeTests {

    @Test("Strength maps to traditionalStrengthTraining")
    func strength() {
        #expect(ExerciseCategory.strength.defaultActivityType == .traditionalStrengthTraining)
    }

    @Test("Cardio maps to mixedCardio")
    func cardio() {
        #expect(ExerciseCategory.cardio.defaultActivityType == .mixedCardio)
    }

    @Test("HIIT maps to highIntensityIntervalTraining")
    func hiit() {
        #expect(ExerciseCategory.hiit.defaultActivityType == .highIntensityIntervalTraining)
    }

    @Test("Flexibility maps to flexibility")
    func flexibility() {
        #expect(ExerciseCategory.flexibility.defaultActivityType == .flexibility)
    }

    @Test("Bodyweight maps to functionalStrengthTraining")
    func bodyweight() {
        #expect(ExerciseCategory.bodyweight.defaultActivityType == .functionalStrengthTraining)
    }
}

@Suite("MilestoneDistance")
struct MilestoneDistanceTests {

    @Test("Detects 5K from distance >= 5000m")
    func detect5K() {
        // detect returns highest matching milestone where distance >= meters
        #expect(MilestoneDistance.detect(from: 5000) == .fiveK)
        #expect(MilestoneDistance.detect(from: 5150) == .fiveK)
        // Below 5000 → nil
        #expect(MilestoneDistance.detect(from: 4850) == nil)
    }

    @Test("Detects 10K from distance >= 10000m")
    func detect10K() {
        #expect(MilestoneDistance.detect(from: 10000) == .tenK)
        // 7500 >= 5000 → fiveK (highest matching)
        #expect(MilestoneDistance.detect(from: 7500) == .fiveK)
    }

    @Test("Detects half marathon")
    func detectHalfMarathon() {
        #expect(MilestoneDistance.detect(from: 21097) == .halfMarathon)
    }

    @Test("Detects marathon")
    func detectMarathon() {
        #expect(MilestoneDistance.detect(from: 42195) == .marathon)
    }

    @Test("Returns nil for distances below 5K")
    func noMilestone() {
        #expect(MilestoneDistance.detect(from: 3000) == nil)
        #expect(MilestoneDistance.detect(from: 4999) == nil)
    }

    @Test("Returns nil for nil distance")
    func nilDistance() {
        #expect(MilestoneDistance.detect(from: nil) == nil)
    }

    @Test("Returns nil for negative distance")
    func negativeDistance() {
        #expect(MilestoneDistance.detect(from: -5000) == nil)
    }

    @Test("Prioritizes marathon over shorter milestones")
    func marathonPriority() {
        // Marathon distance is ~42195, which shouldn't match 5K or 10K
        let result = MilestoneDistance.detect(from: 42195)
        #expect(result == .marathon)
    }
}

@Suite("Stair machine floor count")
struct StairMachineFloorCountTests {
    @Test("Counts whole floors and preserves a distinction between missing and partial floors")
    func estimatesFloors() {
        #expect(StairMachineFloorCount.estimate(steps: 0) == nil)
        #expect(StairMachineFloorCount.estimate(steps: 8) == 0)
        #expect(StairMachineFloorCount.estimate(steps: 320) == 20)
        #expect(StairMachineFloorCount.estimate(steps: 1_280) == 80)
        #expect(StairMachineFloorCount.estimate(steps: 200_000) == nil)
    }

    @Test("Integrates active seconds at each PowerMill level and rounds once")
    func estimatesFloorsFromLevelHistory() throws {
        let changes = try [
            #require(CardioMachineLevelChange(elapsedSeconds: 1, level: 10)),
            #require(CardioMachineLevelChange(elapsedSeconds: 1_167, level: 9)),
            #require(CardioMachineLevelChange(elapsedSeconds: 2_323, level: 8)),
            #require(CardioMachineLevelChange(elapsedSeconds: 2_943, level: 7))
        ]
        #expect(StairMachineFloorCount.estimate(levelChanges: changes, duration: 3_000) == 255)
        #expect(StairMachineFloorCount.estimate(levelChanges: Array(changes.dropFirst()), duration: 3_000) == nil)
        #expect(StairMachineFloorCount.estimate(levelChanges: changes, duration: 2_900) == nil)
        #expect(StairMachineFloorCount.estimate(levelChanges: [], duration: 3_000) == nil)
        #expect(StairMachineFloorCount.estimate(levelChanges: [changes[0]], duration: 5) == 0)
    }

    @Test("Console correction takes precedence over measurement and estimate")
    func resolvesSource() {
        let correction = StairMachineFloorCorrection(floors: 86, editedAt: .now)
        #expect(StairMachineFloorCount.resolve(measured: 84, estimate: 80, correction: correction) == .console(86))
        #expect(StairMachineFloorCount.resolve(measured: 84, estimate: 80, correction: nil) == .measured(84))
        #expect(StairMachineFloorCount.resolve(measured: .nan, estimate: 80, correction: nil) == .estimated(80))
        #expect(StairMachineFloorCount.resolve(measured: nil, estimate: 80, levelEstimate: 255, correction: nil) == .levelEstimated(255))
        #expect(StairMachineFloorCount.resolve(measured: 150, estimate: 80, levelEstimate: 255, correction: nil) == .measured(150))
        #expect(StairMachineFloorCount.resolve(measured: nil, estimate: 80, levelEstimate: 255, correction: correction) == .console(86))
        #expect(StairMachineFloorCount.resolve(measured: nil, estimate: nil, correction: nil) == nil)
    }

    @Test("Only a current FTMS reading with a fresh device timestamp can be finalized")
    func finalizesFreshMachineReading() {
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        let readingTime = start.addingTimeInterval(100)
        let end = readingTime.addingTimeInterval(6)
        let reading = WatchFitnessMachineWorkout(
            startedAt: start, updatedAt: end, state: .connected, floorStatus: .current,
            floors: 150, floorsReceivedAt: readingTime
        )
        let disconnected = WatchFitnessMachineWorkout(
            startedAt: start, updatedAt: end, state: .disconnected, floorStatus: .last,
            floors: 150, floorsReceivedAt: readingTime
        )
        var oldSender = reading
        oldSender.floorsReceivedAt = nil
        #expect(reading.measuredFloors(at: end) == 150)
        #expect(reading.measuredFloors(at: readingTime.addingTimeInterval(11)) == nil)
        #expect(reading.measuredFloors(at: readingTime.addingTimeInterval(-1)) == nil)
        #expect(disconnected.measuredFloors(at: end) == nil)
        #expect(oldSender.measuredFloors(at: end) == nil)
    }

    @Test("A replayed correction cannot replace a more recent edit")
    func ordersCorrections() {
        let timestamp = Date(timeIntervalSinceReferenceDate: 100)
        let first = StairMachineFloorCorrection(floors: 81, editedAt: timestamp)
        let second = StairMachineFloorCorrection(floors: 79, editedAt: timestamp.addingTimeInterval(1))
        #expect(second.isNewer(than: first))
        #expect(!first.isNewer(than: second))
        #expect(!second.isNewer(than: second))
        #expect(!StairMachineFloorCorrection(floors: 0, editedAt: .now).isNewer(than: nil))
    }

    @Test("Excludes paused steps and ignores stale totals")
    func excludesPausedSteps() {
        var counter = StairMachineStepCounter()
        counter.update(total: 320)
        counter.pause(total: 320)
        counter.update(total: 400)
        #expect(counter.estimatedFloors == 20)
        counter.resume(total: 400)
        counter.update(total: 400)
        #expect(counter.estimatedFloors == 20)
        counter.update(total: 720)
        counter.update(total: 480)
        #expect(counter.estimatedFloors == 40)
        counter.invalidate()
        #expect(counter.estimatedFloors == nil)
    }

    @Test("A paused ending cannot absorb late steps after pause bookkeeping is closed", arguments: [300, 400])
    func pausedEndPreservesEstimate(lastStepTotal: Int) {
        var counter = StairMachineStepCounter()
        counter.update(total: 320)
        counter.pause(total: 320)
        counter.endWhilePaused()
        counter.resume(total: lastStepTotal)
        counter.update(total: 432)
        #expect(counter.activeSteps == 320)
        #expect(counter.estimatedFloors == 20)
    }
}
