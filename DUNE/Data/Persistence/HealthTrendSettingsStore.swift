import Foundation

final class HealthTrendSettingsStore: @unchecked Sendable {
    static let shared = HealthTrendSettingsStore()
    private let defaults: UserDefaults
    private let prefix = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".healthTrend."

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var isEnabled: Bool {
        get { defaults.bool(forKey: prefix + "enabled") }
        set { defaults.set(newValue, forKey: prefix + "enabled") }
    }
    var showsValuesOnLockScreen: Bool {
        get { defaults.bool(forKey: prefix + "showValues") }
        set { defaults.set(newValue, forKey: prefix + "showValues") }
    }
    func isMetricEnabled(_ metric: HealthTrendMetric) -> Bool {
        let key = prefix + "metric." + metric.rawValue
        return defaults.object(forKey: key) == nil || defaults.bool(forKey: key)
    }
    func isEnabled(for metric: HealthTrendMetric) -> Bool { isEnabled && isMetricEnabled(metric) }
    func setEnabled(_ enabled: Bool, for metric: HealthTrendMetric) {
        defaults.set(enabled, forKey: prefix + "metric." + metric.rawValue)
    }
}
