import Foundation
import Testing
@testable import DUNE

@Suite("CalorieEstimationService")
struct CalorieEstimationTests {
    let service = CalorieEstimationService()

    @Test("MET calculation excludes one MET of resting energy")
    func normalCalc() {
        // MET 6.0, 70kg, 30min active, 0 rest
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 70.0,
            durationSeconds: 1800,
            restSeconds: 0
        )
        // (6.0 - 1) * 70 * (1800/3600) = 175
        #expect(result != nil)
        #expect(abs(result! - 175.0) < 0.01)
    }

    @Test("Rest time is subtracted from duration")
    func restTimeSubtracted() {
        // 30min total, 10min rest = 20min active
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 70.0,
            durationSeconds: 1800,
            restSeconds: 600
        )
        // (6.0 - 1) * 70 * (1200/3600) = 116.67
        #expect(result != nil)
        #expect(abs(result! - (350.0 / 3)) < 0.01)
    }

    @Test("Returns nil for zero MET value")
    func zeroMET() {
        let result = service.estimate(
            metValue: 0,
            bodyWeightKg: 70,
            durationSeconds: 1800,
            restSeconds: 0
        )
        #expect(result == nil)
    }

    @Test("Returns nil for negative MET value")
    func negativeMET() {
        let result = service.estimate(
            metValue: -1,
            bodyWeightKg: 70,
            durationSeconds: 1800,
            restSeconds: 0
        )
        #expect(result == nil)
    }

    @Test("Returns nil for zero body weight")
    func zeroWeight() {
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 0,
            durationSeconds: 1800,
            restSeconds: 0
        )
        #expect(result == nil)
    }

    @Test("Returns nil for zero duration")
    func zeroDuration() {
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 70,
            durationSeconds: 0,
            restSeconds: 0
        )
        #expect(result == nil)
    }

    @Test("Returns nil when rest equals duration")
    func restEqualsDuration() {
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 70,
            durationSeconds: 1800,
            restSeconds: 1800
        )
        #expect(result == nil)
    }

    @Test("Returns nil when rest exceeds duration")
    func restExceedsDuration() {
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 70,
            durationSeconds: 1800,
            restSeconds: 3600
        )
        #expect(result == nil)
    }

    @Test("Default body weight constant is 70kg")
    func defaultWeight() {
        #expect(CalorieEstimationService.defaultBodyWeightKg == 70.0)
    }

    @Test("Returns nil for MET value exceeding domain range (>= 30)")
    func metTooHigh() {
        let result = service.estimate(
            metValue: 30,
            bodyWeightKg: 70,
            durationSeconds: 1800,
            restSeconds: 0
        )
        #expect(result == nil)
    }

    @Test("Returns nil for body weight exceeding the configured range")
    func weightTooHigh() {
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 501,
            durationSeconds: 1800,
            restSeconds: 0
        )
        #expect(result == nil)
    }

    @Test("Returns nil for duration exceeding 8 hours (>= 28800s)")
    func durationTooLong() {
        let result = service.estimate(
            metValue: 6.0,
            bodyWeightKg: 70,
            durationSeconds: 28800,
            restSeconds: 0
        )
        #expect(result == nil)
    }
    @Test("Walking active calories match the audit case at three body weights")
    func walkingActiveCalories() {
        for (kilograms, expected) in [(50.0, 62.5), (70.0, 87.5), (90.0, 112.5), (500.0, 625.0)] {
            #expect(service.estimate(
                metValue: 3.5, bodyWeightKg: kilograms, durationSeconds: 1800, restSeconds: 0
            ) == expected)
        }
    }

    @Test("Invalid rest cannot increase active calories")
    func invalidRest() {
        for rest in [-60.0, .nan, .infinity] {
            #expect(service.estimate(
                metValue: 6, bodyWeightKg: 70, durationSeconds: 600, restSeconds: rest
            ) == nil)
        }
    }

    @Test("Resting activity has no active calories")
    func restingMET() {
        #expect(service.estimate(
            metValue: 0.9, bodyWeightKg: 70, durationSeconds: 600, restSeconds: 0
        ) == 0)
    }

    @Test("Outdoor pace uses activity-specific bands only with enough plausible distance")
    func outdoorPaceMET() {
        #expect(CalorieEstimationService.outdoorPaceMET(distanceMeters: 4_650, activeSeconds: 3600, isWalking: true) == 3.8)
        #expect(CalorieEstimationService.outdoorPaceMET(distanceMeters: 6_475, activeSeconds: 3600, isWalking: true) == 5.5)
        #expect(CalorieEstimationService.outdoorPaceMET(distanceMeters: 7_500, activeSeconds: 3600, isWalking: false) == 7.8)
        #expect(CalorieEstimationService.outdoorPaceMET(distanceMeters: 11_400, activeSeconds: 3600, isWalking: false) == 11.0)
        #expect(CalorieEstimationService.outdoorPaceMET(distanceMeters: 5_000, activeSeconds: 40, isWalking: false) == nil)
        #expect(CalorieEstimationService.outdoorPaceMET(distanceMeters: 1_000, activeSeconds: 90, isWalking: false) == nil)
        #expect(CalorieEstimationService.outdoorPaceMET(distanceMeters: .nan, activeSeconds: 1800, isWalking: false) == nil)
    }

    @Test("Strength allocation preserves sensor total and uses disjoint measured durations")
    func strengthSensorAllocation() {
        let exercises = [
            StrengthExerciseEnergy(duration: 400, timedWork: nil, recordedRest: 60, metValue: 3.5),
            StrengthExerciseEnergy(duration: 1200, timedWork: nil, recordedRest: 0, metValue: 5)
        ]
        let result = StrengthExerciseEnergy.allocate(
            exercises, sessionDuration: 1800, sensorCalories: 200, bodyWeightKg: 70
        )
        #expect(result.map(\.duration) == [400, 1200])
        #expect(result.map(\.calories) == [50, 150])
    }

    @Test("Strength fallback uses known work time and synced weight")
    func strengthMETAllocation() {
        let exercises = [
            StrengthExerciseEnergy(duration: 600, timedWork: 120, recordedRest: 400, metValue: 6),
            StrengthExerciseEnergy(duration: 1200, timedWork: nil, recordedRest: 600, metValue: 5),
            StrengthExerciseEnergy(duration: 1200, timedWork: nil, recordedRest: 0, metValue: nil)
        ]
        let result = StrengthExerciseEnergy.allocate(
            exercises, sessionDuration: 3000, sensorCalories: nil, bodyWeightKg: 90
        )
        #expect(result.map(\.calories) == [15, 60, nil])
    }

    @Test("Legacy strength recovery preserves the sensor total when timing is missing")
    func strengthLegacyAllocation() {
        let exercise = StrengthExerciseEnergy(duration: 0, timedWork: nil, recordedRest: 0, metValue: 6)
        let result = StrengthExerciseEnergy.allocate(
            [exercise, exercise], sessionDuration: 900, sensorCalories: 150, bodyWeightKg: 70
        )
        #expect(result.map(\.duration) == [450, 450])
        #expect(result.map(\.calories) == [75, 75])
    }
}
