import Foundation
import HealthKit
import Testing
@testable import DUNE

@Suite("WorkoutSourceClassifier")
struct WorkoutSourceClassifierTests {
    @Test("A verified Apple workout can carry GymKit machine duration or distance")
    func appleWorkoutWithGymKitMetadata() {
        for (key, unit) in [
            (HKMetadataKeyFitnessMachineDuration, HKUnit.second()),
            (HKMetadataKeyCrossTrainerDistance, HKUnit.meter()),
            (HKMetadataKeyIndoorBikeDistance, HKUnit.meter()),
        ] {
            #expect(WorkoutSourceClassifier.isGymKitWorkout(
                sourceBundleIdentifier: "com.apple.NanoWorkout",
                metadata: [key: HKQuantity(unit: unit, doubleValue: 120)]
            ))
        }
    }

    @Test("Third-party sources and unrelated or malformed metadata do not confirm GymKit")
    func unverifiedGymKitWorkouts() {
        let validDuration = HKQuantity(unit: .second(), doubleValue: 120)
        #expect(!WorkoutSourceClassifier.isGymKitWorkout(
            sourceBundleIdentifier: "com.vendor.workout",
            metadata: [HKMetadataKeyFitnessMachineDuration: validDuration]
        ))

        let invalidMetadata: [[String: Any]?] = [
            nil,
            [HKMetadataKeyIndoorWorkout: true],
            [HKMetadataKeyFitnessMachineDuration: validDuration.doubleValue(for: .second())],
            [HKMetadataKeyFitnessMachineDuration: HKQuantity(unit: .meter(), doubleValue: 120)],
            [HKMetadataKeyFitnessMachineDuration: HKQuantity(unit: .second(), doubleValue: 0)],
        ]
        for metadata in invalidMetadata {
            #expect(!WorkoutSourceClassifier.isGymKitWorkout(
                sourceBundleIdentifier: "com.apple.NanoWorkout",
                metadata: metadata
            ))
        }
    }

    @Test("Workout summaries decode with or without recorded GymKit provenance")
    func decodingGymKitProvenance() throws {
        let summary = WorkoutSummary(
            id: "stair-fixture", type: "Stair Stepper", duration: 120,
            calories: nil, distance: nil, date: .distantPast, isGymKitWorkout: true
        )
        let data = try JSONEncoder().encode(summary)
        #expect(try JSONDecoder().decode(WorkoutSummary.self, from: data).isGymKitWorkout == true)

        var legacyPayload = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        legacyPayload.removeValue(forKey: "isGymKitWorkout")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyPayload)
        #expect(try JSONDecoder().decode(WorkoutSummary.self, from: legacyData).isGymKitWorkout == nil)
    }

    @Test("Main bundle source is app family")
    func mainBundleMatch() {
        let result = WorkoutSourceClassifier.isFromAppFamily(
            sourceBundleIdentifier: "com.raftel.dailve",
            appBundleIdentifier: "com.raftel.dailve"
        )

        #expect(result == true)
    }

    @Test("Watch companion child bundle is app family")
    func watchCompanionMatch() {
        let result = WorkoutSourceClassifier.isFromAppFamily(
            sourceBundleIdentifier: "com.raftel.dailve.watchkitapp",
            appBundleIdentifier: "com.raftel.dailve"
        )

        #expect(result == true)
    }

    @Test("Non-watch child bundle is not app family workout source")
    func nonWatchChildBundleNoMatch() {
        let result = WorkoutSourceClassifier.isFromAppFamily(
            sourceBundleIdentifier: "com.raftel.dailve.widget",
            appBundleIdentifier: "com.raftel.dailve"
        )

        #expect(result == false)
    }

    @Test("Unrelated bundle is not app family")
    func unrelatedBundleNoMatch() {
        let result = WorkoutSourceClassifier.isFromAppFamily(
            sourceBundleIdentifier: "com.thirdparty.fitness",
            appBundleIdentifier: "com.raftel.dailve"
        )

        #expect(result == false)
    }

    @Test("Empty app bundle fails closed")
    func emptyAppBundleFailsClosed() {
        let result = WorkoutSourceClassifier.isFromAppFamily(
            sourceBundleIdentifier: "com.raftel.dailve.watchkitapp",
            appBundleIdentifier: ""
        )

        #expect(result == false)
    }
}
