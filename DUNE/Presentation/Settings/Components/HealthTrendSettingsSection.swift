import SwiftUI
import UserNotifications
import UIKit

struct HealthTrendSettingsSection: View {
    private let store = HealthTrendSettingsStore.shared
    @State private var enabled = false
    @State private var showsValues = false
    @State private var selected: [HealthTrendMetric: Bool] = [:]
    @State private var permissionStatus: UNAuthorizationStatus = .notDetermined
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Section {
            Toggle("Trend Change Alerts", isOn: $enabled)
                .accessibilityIdentifier("settings-health-trend-enabled")
                .onChange(of: enabled) { _, value in store.isEnabled = value }

            if enabled {
                HStack {
                    Text("System notifications")
                    Spacer()
                    Group {
                        switch permissionStatus {
                        case .authorized, .provisional, .ephemeral: Text("Allowed")
                        case .denied: Text("Not allowed")
                        case .notDetermined: Text("Not requested")
                        @unknown default: Text("Not requested")
                        }
                    }
                    .foregroundStyle(.secondary)
                }
                if permissionStatus == .denied {
                    Text("Inbox only")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open notification settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } else if permissionStatus == .notDetermined {
                    Button("Allow notifications") {
                        Task {
                            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound])
                            await refreshPermission()
                        }
                    }
                }
                Toggle("Show values on Lock Screen", isOn: $showsValues)
                    .accessibilityIdentifier("settings-health-trend-lock-values")
                    .onChange(of: showsValues) { _, value in store.showsValuesOnLockScreen = value }

                ForEach(HealthTrendMetric.allCases, id: \.self) { metric in
                    Toggle(isOn: Binding(
                        get: { selected[metric] ?? true },
                        set: { value in
                            selected[metric] = value
                            store.setEnabled(value, for: metric)
                        }
                    )) {
                        HStack {
                            Text(metric.category.displayName)
                            Spacer()
                            Text(thresholdLabel(for: metric))
                                .foregroundStyle(.secondary)
                        }
                    }

                    .accessibilityIdentifier("settings-health-trend-\(metric.rawValue)")
                }
            }
        } header: {
            Text("Trend Change Alerts")
        } footer: {
            Text("A change is shown after 5 recorded days on the same side of the previous average and a metric-specific difference. Alerts are off until enabled. Existing alerts remain in the inbox.")
        }
        .onAppear {
            enabled = store.isEnabled
            showsValues = store.showsValuesOnLockScreen
            selected = Dictionary(HealthTrendMetric.allCases.map { ($0, store.isMetricEnabled($0)) },
                                  uniquingKeysWith: { _, latest in latest })
        }
        .task { await refreshPermission() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshPermission() } }
        }
    }

    private func thresholdLabel(for metric: HealthTrendMetric) -> String {
        let unit = metric.category.unitLabel
        let value = MetricDetailValueFormatter(category: metric.category).string(from: metric.threshold)
        return unit.isEmpty ? value : "\(value) \(unit)"
    }

    private func refreshPermission() async {
        permissionStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }
}
