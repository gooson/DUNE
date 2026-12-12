import Foundation
import HealthKit

enum WorkoutSourceClassifier {
    /// GymKit keys are public, so only Apple-authored workouts can confirm the connection.
    static func isGymKitWorkout(sourceBundleIdentifier: String, metadata: [String: Any]?) -> Bool {
        guard sourceBundleIdentifier.hasPrefix("com.apple."), let metadata else { return false }
        return hasPositiveQuantity(metadata[HKMetadataKeyFitnessMachineDuration], unit: .second())
            || hasPositiveQuantity(metadata[HKMetadataKeyCrossTrainerDistance], unit: .meter())
            || hasPositiveQuantity(metadata[HKMetadataKeyIndoorBikeDistance], unit: .meter())
    }

    private static func hasPositiveQuantity(_ value: Any?, unit: HKUnit) -> Bool {
        guard let quantity = value as? HKQuantity, quantity.is(compatibleWith: unit) else { return false }
        let amount = quantity.doubleValue(for: unit)
        return amount.isFinite && amount > 0
    }

    /// Returns true when HealthKit sample source belongs to this app family
    /// (main iOS app or watch companion targets).
    static func isFromAppFamily(
        sourceBundleIdentifier: String,
        appBundleIdentifier: String = Bundle.main.bundleIdentifier ?? ""
    ) -> Bool {
        guard !appBundleIdentifier.isEmpty else { return false }
        if sourceBundleIdentifier == appBundleIdentifier { return true }

        // Companion/watch extensions usually use a child bundle identifier
        // (for example: com.example.app.watchkitapp).
        let isChildBundle = sourceBundleIdentifier.hasPrefix("\(appBundleIdentifier).")
        return isChildBundle && sourceBundleIdentifier.localizedCaseInsensitiveContains("watch")
    }
}
