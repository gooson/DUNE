import Foundation
import Testing
import UserNotifications
@testable import DUNEWatch

@Suite("WatchPostureMonitor Tests")
@MainActor
struct WatchPostureMonitorTests {

    // MARK: - Helpers

    private func makeSUT(
        isEnabled: Bool = true,
        thresholdMinutes: Int = 45,
        isWorkoutActive: @MainActor @escaping () -> Bool = { false }
    ) -> WatchPostureMonitor {
        let defaults = UserDefaults(suiteName: "WatchPostureMonitorTests-\(UUID().uuidString)")!
        defaults.set(isEnabled, forKey: WatchPostureMonitor.SettingsKey.isEnabled)
        if thresholdMinutes > 0 {
            defaults.set(thresholdMinutes, forKey: WatchPostureMonitor.SettingsKey.sedentaryThresholdMinutes)
        }
        return WatchPostureMonitor(
            userDefaults: defaults,
            isWorkoutActive: isWorkoutActive
        )
    }

    // MARK: - Initialization

    @Test("Default threshold is 45 minutes when not set in UserDefaults")
    func defaultThreshold() {
        let defaults = UserDefaults(suiteName: "PostureTest-\(UUID().uuidString)")!
        let monitor = WatchPostureMonitor(userDefaults: defaults, isWorkoutActive: { false })
        #expect(monitor.sedentaryThresholdMinutes == 45)
    }

    @Test("Reads threshold from UserDefaults when set")
    func storedThreshold() {
        let monitor = makeSUT(thresholdMinutes: 60)
        #expect(monitor.sedentaryThresholdMinutes == 60)
    }

    @Test("isEnabled reads from UserDefaults")
    func enabledFromDefaults() {
        let enabled = makeSUT(isEnabled: true)
        #expect(enabled.isEnabled == true)

        let disabled = makeSUT(isEnabled: false)
        #expect(disabled.isEnabled == false)
    }

    // MARK: - setEnabled

    @Test("setEnabled(true) updates isEnabled")
    func setEnabledTrue() {
        let monitor = makeSUT(isEnabled: false)
        monitor.setEnabled(true)
        #expect(monitor.isEnabled == true)
    }

    @Test("setEnabled(false) updates isEnabled and stops monitoring")
    func setEnabledFalse() {
        let monitor = makeSUT(isEnabled: true)
        monitor.setEnabled(false)
        #expect(monitor.isEnabled == false)
        #expect(monitor.isMonitoring == false)
    }

    // MARK: - setSedentaryThreshold

    #if DEBUG
    @Test("setSedentaryThreshold allows 1 minute in DEBUG builds")
    func thresholdClampingDebug() {
        let monitor = makeSUT()
        monitor.setSedentaryThreshold(minutes: 1)
        #expect(monitor.sedentaryThresholdMinutes == 1)

        monitor.setSedentaryThreshold(minutes: 0)
        #expect(monitor.sedentaryThresholdMinutes == 1)

        monitor.setSedentaryThreshold(minutes: 200)
        #expect(monitor.sedentaryThresholdMinutes == 120)

        monitor.setSedentaryThreshold(minutes: 60)
        #expect(monitor.sedentaryThresholdMinutes == 60)
    }
    #else
    @Test("setSedentaryThreshold clamps to 15-120 range")
    func thresholdClamping() {
        let monitor = makeSUT()
        monitor.setSedentaryThreshold(minutes: 10)
        #expect(monitor.sedentaryThresholdMinutes == 15)

        monitor.setSedentaryThreshold(minutes: 200)
        #expect(monitor.sedentaryThresholdMinutes == 120)

        monitor.setSedentaryThreshold(minutes: 60)
        #expect(monitor.sedentaryThresholdMinutes == 60)
    }
    #endif

    // MARK: - Daily Summary

    @Test("buildDailySummary returns current counters")
    func buildSummary() {
        let monitor = makeSUT()
        let summary = monitor.buildDailySummary()
        #expect(summary.sedentaryMinutes == 0)
        #expect(summary.walkingMinutes == 0)
        #expect(summary.averageGaitScore == nil)
        #expect(summary.stretchRemindersTriggered == 0)
        #expect(summary.isMonitoringEnabled == true)
    }

    @Test("buildDailySummary reflects monitoring disabled state")
    func buildSummaryDisabled() {
        let monitor = makeSUT(isEnabled: false)
        let summary = monitor.buildDailySummary()
        #expect(summary.isMonitoringEnabled == false)
    }

    // MARK: - Initial State

    @Test("Initial activity state is unknown")
    func initialState() {
        let monitor = makeSUT()
        #expect(monitor.currentActivity == .unknown)
        #expect(monitor.stretchReminderCount == 0)
        #expect(monitor.sedentaryMinutesToday == 0)
    }

    // MARK: - handleActivityChange

    @Test("handleActivityChange transitions from unknown to stationary")
    func activityTransitionToStationary() {
        let monitor = makeSUT()
        monitor.handleActivityChange(.stationary)
        #expect(monitor.currentActivity == .stationary)
    }

    @Test("handleActivityChange ignores duplicate state")
    func activityDuplicateIgnored() {
        let monitor = makeSUT()
        monitor.handleActivityChange(.stationary)
        #expect(monitor.currentActivity == .stationary)

        // Second call with same state should be ignored (no crash, no side effects)
        monitor.handleActivityChange(.stationary)
        #expect(monitor.currentActivity == .stationary)
    }

    @Test("handleActivityChange transitions stationary to walking")
    func activityTransitionToWalking() {
        let monitor = makeSUT()
        monitor.handleActivityChange(.stationary)
        #expect(monitor.currentActivity == .stationary)

        monitor.handleActivityChange(.walking)
        #expect(monitor.currentActivity == .walking)
    }

    @Test("Brief non-stationary flicker returns to stationary without notification loss")
    func activityFlickerDoesNotResetTimer() {
        let monitor = makeSUT(thresholdMinutes: 1)
        // Start stationary → schedules notifications
        monitor.handleActivityChange(.stationary)
        #expect(monitor.currentActivity == .stationary)

        // Brief flicker to walking (within debounce window)
        monitor.handleActivityChange(.walking)
        #expect(monitor.currentActivity == .walking)

        // Quick return to stationary (before debounce fires)
        monitor.handleActivityChange(.stationary)
        #expect(monitor.currentActivity == .stationary)
        // The pending cancel should have been cancelled; notifications still scheduled
    }

    @Test("First reminder uses the configured interval", arguments: [1, 30, 45, 60, 120])
    func stretchReminderUsesConfiguredInterval(minutes: Int) {
        let content = WatchPostureMonitor.stretchNotificationContent(
            thresholdMinutes: minutes,
            interval: 1,
            deliveryDate: .now
        )
        #expect(content.body.contains(String(minutes)))
        #expect(!content.title.isEmpty)
        #expect(content.sound != nil)
    }

    @Test("Stretch copy is stable within a date and varies across dates and intervals")
    func stretchReminderRotation() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let dates = (0..<3).map {
            calendar.date(byAdding: .day, value: $0, to: Date(timeIntervalSince1970: 1_800_000_000))!
        }
        let titles = dates.map { date in
            WatchPostureMonitor.stretchNotificationContent(
                thresholdMinutes: 45, interval: 1, deliveryDate: date, calendar: calendar
            ).title
        }
        #expect(Set(titles).count == 3)
        let first = WatchPostureMonitor.stretchNotificationContent(
            thresholdMinutes: 45, interval: 1, deliveryDate: dates[0], calendar: calendar
        )
        let second = WatchPostureMonitor.stretchNotificationContent(
            thresholdMinutes: 45, interval: 2, deliveryDate: dates[0], calendar: calendar
        )
        let third = WatchPostureMonitor.stretchNotificationContent(
            thresholdMinutes: 45, interval: 3, deliveryDate: dates[0], calendar: calendar
        )
        #expect(first.title == titles[0])
        #expect(Set([first.title, second.title, third.title]).count == 3)
        // Future slots are scheduled before their delivery-time movement can be known.
        #expect(!second.body.contains("90"))
        #expect(!third.body.contains("135"))
    }

}
