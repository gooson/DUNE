import Foundation

/// Manages per-type notification enable/disable settings in UserDefaults.
/// Key prefix uses bundle identifier for test/production isolation (correction #76).
final class NotificationSettingsStore: @unchecked Sendable {
    static let shared = NotificationSettingsStore()

    private let defaults: UserDefaults
    private let keyPrefix: String

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.keyPrefix = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationSettings."
        let waterKey = keyPrefix + HealthInsight.InsightType.waterGoal.rawValue
        let stepKey = keyPrefix + HealthInsight.InsightType.stepGoal.rawValue
        // Respect the previous goal-alert preference on upgrade. After initialization,
        // the two goal settings can be controlled independently.
        if defaults.object(forKey: waterKey) == nil {
            defaults.set(defaults.object(forKey: stepKey) == nil || defaults.bool(forKey: stepKey), forKey: waterKey)
        }
    }

    /// Returns whether notifications are enabled for the given insight type.
    /// Defaults to true (all types enabled by default).
    func isEnabled(for type: HealthInsight.InsightType) -> Bool {
        // Trend opt-in is managed separately and must not inherit the legacy default.
        if type == .healthTrend { return false }
        let key = keyPrefix + type.rawValue
        // If key doesn't exist, object(forKey:) returns nil → default to true
        guard defaults.object(forKey: key) != nil else { return true }
        return defaults.bool(forKey: key)
    }

    /// Sets whether notifications are enabled for the given insight type.
    func setEnabled(_ enabled: Bool, for type: HealthInsight.InsightType) {
        let key = keyPrefix + type.rawValue
        defaults.set(enabled, forKey: key)
    }

    /// Master toggle: enables or disables all notification types at once.
    func setAllEnabled(_ enabled: Bool) {
        for type in HealthInsight.InsightType.allCases {
            setEnabled(enabled, for: type)
        }
    }

    /// Returns true if at least one type is enabled.
    var hasAnyEnabled: Bool {
        HealthInsight.InsightType.allCases.contains { isEnabled(for: $0) }
    }
}
