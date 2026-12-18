import Foundation
import Testing
@testable import DUNE

@Suite("NotificationSettingsStore")
struct NotificationSettingsStoreTests {

    // MARK: - Helpers

    private func makeStore() -> NotificationSettingsStore {
        let defaults = UserDefaults(suiteName: "test.notifSettings.\(UUID().uuidString)")!
        return NotificationSettingsStore(defaults: defaults)
    }

    // MARK: - Defaults

    @Test("All types enabled by default")
    func allEnabledByDefault() {
        let store = makeStore()
        for type in HealthInsight.InsightType.allCases where type != .healthTrend {
            #expect(store.isEnabled(for: type) == true)
        }
    }

    @Test("hasAnyEnabled returns true by default")
    func hasAnyEnabledDefault() {
        let store = makeStore()
        #expect(store.hasAnyEnabled == true)
    }

    // MARK: - Toggle individual

    @Test("Disabling a type persists")
    func disableType() {
        let store = makeStore()
        store.setEnabled(false, for: .hrvAnomaly)
        #expect(store.isEnabled(for: .hrvAnomaly) == false)
    }

    @Test("Re-enabling a type persists")
    func reEnableType() {
        let store = makeStore()
        store.setEnabled(false, for: .hrvAnomaly)
        store.setEnabled(true, for: .hrvAnomaly)
        #expect(store.isEnabled(for: .hrvAnomaly) == true)
    }

    @Test("Disabling one type does not affect others")
    func disableOneTypeIndependent() {
        let store = makeStore()
        store.setEnabled(false, for: .stepGoal)
        #expect(store.isEnabled(for: .hrvAnomaly) == true)
        #expect(store.isEnabled(for: .workoutPR) == true)
    }

    @Test("Existing disabled goal alerts remain disabled on upgrade, then can be controlled independently")
    func migrateGoalPreference() {
        let defaults = UserDefaults(suiteName: "test.notifSettings.\(UUID().uuidString)")!
        let legacyKey = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationSettings.stepGoal"
        defaults.set(false, forKey: legacyKey)
        let updated = NotificationSettingsStore(defaults: defaults)
        #expect(!updated.isEnabled(for: .waterGoal))
        updated.setEnabled(true, for: .waterGoal)
        #expect(updated.isEnabled(for: .waterGoal))
        #expect(!updated.isEnabled(for: .stepGoal))
    }

    // MARK: - Master toggle

    @Test("setAllEnabled(false) disables all types")
    func disableAll() {
        let store = makeStore()
        store.setAllEnabled(false)
        for type in HealthInsight.InsightType.allCases where type != .healthTrend {
            #expect(store.isEnabled(for: type) == false)
        }
        #expect(store.hasAnyEnabled == false)
    }

    @Test("setAllEnabled(true) re-enables all types")
    func enableAll() {
        let store = makeStore()
        store.setAllEnabled(false)
        store.setAllEnabled(true)
        for type in HealthInsight.InsightType.allCases where type != .healthTrend {
            #expect(store.isEnabled(for: type) == true)
        }
    }
}
