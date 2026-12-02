import Foundation
import Testing
@testable import DUNE

@Suite("Workout menu prescriptions")
struct WorkoutMenuRoutineTests {
    @Test func customMinuteInput() {
        for invalid in ["", " ", "0", "-1", "+2", "3.5", "6m", "1 2", String(repeating: "9", count: 100)] {
            #expect(WorkoutMenuRoutine.parseMinutes(invalid) == nil)
        }
        #expect(WorkoutMenuRoutine.parseMinutes(" 027 ") == 27)
        #expect(WorkoutMenuRoutine.parseMinutes(String(Int.max)) == Int.max)
        #expect(WorkoutMenuRoutine.fitting(minutes: 1).isEmpty)
        let options = WorkoutMenuRoutine.fitting(minutes: 27)
        #expect(options == [.stair25, .stair20, .run15, .walk5])
        #expect(27 - (options.first?.minutes ?? 0) == 2)
    }

    @Test func reducedLowerBodyPreservesExercises() throws {
        let original = WorkoutMenuRoutine.strength45
        let reduced = try #require(original.lighterAlternative)
        #expect(original.exerciseIDs == reduced.exerciseIDs)
        #expect(original.exerciseIDs.count * (original.setsPerExercise ?? 0) == 12)
        #expect(reduced.exerciseIDs.count * (reduced.setsPerExercise ?? 0) == 8)
        #expect(reduced.minutes == 30)
    }

    @Test func measuredSuggestionRequiresUsableBaseline() {
        let now = Date()
        let dates = TrainingReadiness.MeasurementDates(hrv: now, restingHeartRate: now, sleep: now)
        func readiness(_ score: Int, calibrating: Bool = false, hasData: Bool = true) -> TrainingReadiness {
            TrainingReadiness(score: score, components: .init(hrvScore: score, rhrScore: score, sleepScore: score,
                                                               fatigueScore: score, trendBonus: 0),
                              isCalibrating: calibrating, measurementDates: hasData ? dates : nil)
        }
        #expect(readiness(55, hasData: false).suggestedRoutine(for: .strength45) == nil)
        #expect(readiness(55, calibrating: true).suggestedRoutine(for: .strength45) == nil)
        #expect(readiness(80).suggestedRoutine(for: .strength45) == .strength45)
        #expect(readiness(55).suggestedRoutine(for: .strength45) == .lowerBody30)
        #expect(readiness(30).suggestedRoutine(for: .strength45) == .walk5)
    }

    @Test func optionalCheckInKeepsBudget() {
        #expect(WorkoutMenuCheckIn.usual.alternative(to: .strength45) == nil)
        #expect(WorkoutMenuCheckIn.sore(.thighs).alternative(to: .strength45) == .upperBody25)
        #expect(WorkoutMenuCheckIn.sore(.thighs).alternative(to: .run15) == nil)
        #expect(WorkoutMenuCheckIn.tired.alternative(to: .run15) == .walk10)
        #expect(WorkoutMenuCheckIn.sore(.shoulders).alternative(to: .strength30) == .walk15)
        for routine in WorkoutMenuRoutine.allCases {
            for feeling in [WorkoutMenuCheckIn.tired, .sore(.back), .sore(.thighs), .usual] {
                if let choice = feeling.alternative(to: routine) {
                    #expect(choice != routine && choice.minutes <= routine.minutes)
                }
            }
        }
    }

    @Test(arguments: [WorkoutMenuRoutine.stair20, .stair25])
    func intervalBoundaries(routine: WorkoutMenuRoutine) throws {
        let program = try #require(routine.stairProgram)
        let cycles = routine.minutes / 5
        let segments: [(StairIntervalPhase.Kind, Int, Int)] = [(.warmUp, cycles * 60, 3)] +
            Array(repeating: [(.work, 120, 7), (.recovery, 60, 4)], count: cycles).flatMap { $0 } +
            [(.coolDown, cycles * 60, 3)]
        var elapsed = 0
        for (i, segment) in segments.enumerated() {
            let phase = try #require(program.phase(at: Double(elapsed)))
            #expect(phase.index == i && phase.kind == segment.0)
            #expect(phase.remainingSeconds == segment.1 && phase.targetLevel == segment.2)
            elapsed += segment.1
            #expect(program.phase(at: Double(elapsed) - 0.01)?.remainingSeconds == 1)
        }
        #expect(elapsed == routine.minutes * 60)
        for end in [Double(elapsed), .infinity, .nan, -1] {
            #expect(program.phase(at: end) == nil)
        }
    }
}
