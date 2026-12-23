import SwiftUI

/// Per-type notification toggles for the Settings screen.
struct NotificationSettingsSection: View {
    enum Scope {
        case all
        case healthAlerts
        case bedtime
        case otherAlerts
    }

    let scope: Scope

    init(scope: Scope = .all) {
        self.scope = scope
    }

    @State private var settingsStore = NotificationSettingsStore.shared
    @AppStorage(BedtimeReminderScheduler.settingsKey) private var isBedtimeReminderEnabled = true
    @AppStorage(BedtimeReminderLeadTime.generalStorageKey)
    private var bedtimeReminderLeadTime: BedtimeReminderLeadTime = BedtimeReminderLeadTime.generalDefaultValue
    @AppStorage(AppleWatchBedtimeReminderScheduler.settingsKey)
    private var isAppleWatchBedtimeReminderEnabled = true
    @AppStorage(BedtimeReminderLeadTime.watchStorageKey)
    private var appleWatchBedtimeReminderLeadTime: BedtimeReminderLeadTime = BedtimeReminderLeadTime.watchDefaultValue
    @AppStorage(PostureReminderScheduler.settingsKey) private var isPostureReminderEnabled = false
    @AppStorage(DailyDigestScheduler.settingsKey) private var isDailyDigestEnabled = true
    @AppStorage(DailyDigestScheduler.showsValuesKey) private var showsDailyDigestValues = false

    /// Grouped insight types for display.
    private static let healthTypes: [HealthInsight.InsightType] = [
        .hrvAnomaly, .rhrAnomaly, .sleepComplete, .sleepDebt, .stepGoal, .waterGoal,
        .weightUpdate, .bodyFatUpdate, .bmiUpdate
    ]

    var body: some View {
        Group {
            switch scope {
            case .all:
                notificationsSection
                bedtimeReminderSection
                postureReminderSection
            case .healthAlerts:
                healthAlertsSection
                HealthTrendSettingsSection()
            case .bedtime:
                bedtimeReminderSection
            case .otherAlerts:
                otherAlertsSection
                postureReminderSection
            }
        }
        .onChange(of: isBedtimeReminderEnabled) { _, _ in
            rescheduleBedtimeReminder()
        }
        .onChange(of: bedtimeReminderLeadTime) { _, _ in
            rescheduleBedtimeReminder()
        }
        .onChange(of: isAppleWatchBedtimeReminderEnabled) { _, _ in
            rescheduleAppleWatchBedtimeReminder()
        }
        .onChange(of: appleWatchBedtimeReminderLeadTime) { _, _ in
            rescheduleAppleWatchBedtimeReminder()
        }
        .onChange(of: isPostureReminderEnabled) { _, _ in
            reschedulePostureReminder()
        }
        .onChange(of: isDailyDigestEnabled) { _, _ in
            rescheduleDailyDigest()
        }
        .onChange(of: showsDailyDigestValues) { _, _ in
            rescheduleDailyDigest()
        }
    }

    private var notificationsSection: some View {
        Section {
            ForEach(Self.healthTypes, id: \.self) { type in
                notificationToggle(for: type)
            }
            otherNotificationToggles
        } header: {
            Text("Notifications")
        } footer: {
            Text("Health alerts are sent at most once per day, duplicates are suppressed for one hour, and informational alerts use a daily budget.")
        }
    }

    private var healthAlertsSection: some View {
        Section {
            ForEach(Self.healthTypes, id: \.self) { type in
                notificationToggle(for: type)
            }
        } header: {
            Text("Health Alerts")
        } footer: {
            Text("Health alerts are sent at most once per day, duplicates are suppressed for one hour, and informational alerts use a daily budget.")
        }
    }

    private var otherAlertsSection: some View {
        Section {
            otherNotificationToggles
        } header: {
            Text("Other Alerts")
        } footer: {
            Text("Depending on your device's notification preview settings, health values and a summary image may appear on the Lock Screen.")
        }
    }

    @ViewBuilder
    private var otherNotificationToggles: some View {
        notificationToggle(for: .workoutPR)
        Toggle(isOn: $isDailyDigestEnabled) {
            Label(HealthInsight.InsightType.dailyDigest.settingsDisplayName,
                  systemImage: HealthInsight.InsightType.dailyDigest.settingsIcon)
        }
        .accessibilityIdentifier("settings-row-daily-digest")
        Toggle(isOn: $showsDailyDigestValues) {
            Label("Show Daily Digest Values", systemImage: "eye")
        }
        .accessibilityHint(Text("Depending on your device's notification preview settings, health values and a summary image may appear on the Lock Screen."))
        .accessibilityIdentifier("settings-row-daily-digest-values")
        .disabled(!isDailyDigestEnabled)
    }

    private var bedtimeReminderSection: some View {
        Section {
            Toggle(isOn: $isBedtimeReminderEnabled) {
                Label("Bedtime Reminder", systemImage: "moon.stars.fill")
            }
            .accessibilityIdentifier("settings-row-bedtime-reminder")

            Picker(selection: $bedtimeReminderLeadTime) {
                ForEach(BedtimeReminderLeadTime.allCases, id: \.self) { leadTime in
                    Text(leadTime.displayName).tag(leadTime)
                }
            } label: {
                Label("Reminder Lead Time", systemImage: "timer")
            }
            .accessibilityIdentifier("settings-row-bedtime-reminder-leadtime")
            .disabled(!isBedtimeReminderEnabled)

            Toggle(isOn: $isAppleWatchBedtimeReminderEnabled) {
                Label("Watch Reminder", systemImage: "applewatch")
            }
            .accessibilityIdentifier("settings-row-applewatch-bedtime-reminder")

            Picker(selection: $appleWatchBedtimeReminderLeadTime) {
                ForEach(BedtimeReminderLeadTime.allCases, id: \.self) { leadTime in
                    Text(leadTime.displayName).tag(leadTime)
                }
            } label: {
                Label("Watch Reminder Lead Time", systemImage: "timer")
            }
            .accessibilityIdentifier("settings-row-applewatch-bedtime-reminder-leadtime")
            .disabled(!isAppleWatchBedtimeReminderEnabled)
        } header: {
            Text("Bedtime")
        } footer: {
            if isAppleWatchBedtimeReminderEnabled {
                Text("DUNE skips this reminder when recent heart-rate data suggests you're already wearing your watch.")
            }
        }
    }

    private var postureReminderSection: some View {
        Section {
            Toggle(isOn: $isPostureReminderEnabled) {
                Label("Posture Reminder", systemImage: "figure.stand")
            }
            .accessibilityIdentifier("settings-row-posture-reminder")
        } header: {
            Text("Posture")
        }
    }

    private func notificationToggle(for type: HealthInsight.InsightType) -> some View {
        Toggle(isOn: Binding(
            get: { settingsStore.isEnabled(for: type) },
            set: { settingsStore.setEnabled($0, for: type) }
        )) {
            Label(type.settingsDisplayName, systemImage: type.settingsIcon)
        }
        .accessibilityIdentifier(type == .stepGoal ? "settings-row-step-goal" :
            type == .waterGoal ? "settings-row-water-goal" : "settings-row-\(type.rawValue)")
    }

    private func rescheduleBedtimeReminder() {
        Task {
            await BedtimeReminderScheduler.shared.refreshSchedule(force: true)
        }
    }

    private func rescheduleAppleWatchBedtimeReminder() {
        Task {
            await AppleWatchBedtimeReminderScheduler.shared.refreshSchedule(force: true)
        }
    }

    private func reschedulePostureReminder() {
        Task {
            await PostureReminderScheduler.shared.refreshSchedule()
        }
    }

    private func rescheduleDailyDigest() {
        let scheduler = DailyDigestScheduler.shared
        scheduler.revokePendingValuesIfNeeded()
        guard isDailyDigestEnabled else { return }
        Task {
            await scheduler.refreshSchedule()
        }
    }
}

// MARK: - Display Properties

extension HealthInsight.InsightType {
    /// Localized name for the Settings toggle label.
    var settingsDisplayName: LocalizedStringKey {
        switch self {
        case .hrvAnomaly: "HRV Anomaly"
        case .rhrAnomaly: "Resting HR Alert"
        case .sleepComplete: "Sleep Recorded"
        case .sleepDebt: "Sleep Debt"
        case .stepGoal: "Step Goal"
        case .waterGoal: "Water Goal"
        case .weightUpdate: "Weight Update"
        case .bodyFatUpdate: "Body Fat Update"
        case .bmiUpdate: "BMI Update"
        case .workoutPR: "Workout Records"
        case .lifeChecklistReminder: "Life Checklist"
        case .postureReminder: "Posture Reminder"
        case .dailyDigest: "Daily Digest"
        case .healthTrend: "Trend Change"
        }
    }

    /// SF Symbol for the Settings toggle.
    var settingsIcon: String {
        switch self {
        case .hrvAnomaly: "waveform.path.ecg"
        case .rhrAnomaly: "heart.fill"
        case .sleepComplete: "moon.fill"
        case .sleepDebt: "moon.zzz.fill"
        case .stepGoal: "figure.walk"
        case .waterGoal: "drop.fill"
        case .weightUpdate: "scalemass"
        case .bodyFatUpdate: "percent"
        case .bmiUpdate: "number"
        case .workoutPR: "trophy.fill"
        case .lifeChecklistReminder: "checklist"
        case .postureReminder: "figure.stand"
        case .dailyDigest: "doc.text"
        case .healthTrend: "chart.line.uptrend.xyaxis"
        }
    }
}

#Preview {
    Form {
        NotificationSettingsSection()
    }
}
