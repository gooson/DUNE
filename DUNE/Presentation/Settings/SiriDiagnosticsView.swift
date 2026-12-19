import SwiftUI
import UIKit
@preconcurrency import WatchConnectivity

private struct SiriDiagnosticRecord: Codable, Identifiable {
    enum Observation: String, Codable, CaseIterable { case unverified, yes, no }
    enum Status: String, Codable { case unknown, scheduled, failed, cancelled, cleared, elapsed }
    let id: UUID
    let target: SiriDiagnosticTarget
    let options: SiriDiagnosticOptions
    let requestedAt: Date
    var scheduledAt: Date?
    var status: Status
    var settings: SiriDiagnosticSettings?
    var error: SiriDiagnosticError?
    var speech: Observation = .unverified
    var visual: Observation = .unverified
    var list: Observation = .unverified
    var haptic: Observation = .unverified
    var chime: Observation = .unverified
}

@MainActor
private final class SiriDiagnosticsStore: ObservableObject {
    @Published var target: SiriDiagnosticTarget = .phone
    @Published var options = SiriDiagnosticOptions()
    @Published var settings: SiriDiagnosticSettings?
    @Published var current: SiriDiagnosticRecord?
    @Published var history: [SiriDiagnosticRecord] = []
    @Published var busy = false
    @Published var message: String?
    private static let storageKey = "siriDiagnosticRecordsV1"
    private static let currentKey = "siriDiagnosticCurrentV1"
    private var pendingID: UUID?
    private var refreshingTargets: Set<SiriDiagnosticTarget> = []
    var hasOutstandingRequest: Bool { pendingID != nil }
    var watchUnavailable: Bool { target == .watch && !fixture && (!WCSession.isSupported() || !WCSession.default.isReachable) }

    var fixture: Bool {
        #if DEBUG && targetEnvironment(simulator)
        return ProcessInfo.processInfo.arguments.contains("--uitesting-siri-diagnostics")
        #else
        return false
        #endif
    }

    init() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--uitesting-siri-diagnostics") {
            UserDefaults.standard.removeObject(forKey: Self.currentKey)
        }
        #endif
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let saved = try? JSONDecoder().decode([SiriDiagnosticRecord].self, from: data) {
            history = Array(saved.prefix(20))
        }
        if let data = UserDefaults.standard.data(forKey: Self.currentKey) {
            current = try? JSONDecoder().decode(SiriDiagnosticRecord.self, from: data)
            if current?.status == .scheduled || current?.status == .unknown { pendingID = current?.id }
            releaseElapsedReservation()
        }
    }

    func refresh() async {
        guard await SiriDiagnosticGate.isAvailable() else { return }
        releaseElapsedReservation()
        if fixture {
            settings = SiriDiagnosticSettings(authorization: .enabled, announcement: .enabled,
                                              lockScreen: target == .watch ? .notSupported : .disabled,
                                              notificationCenter: .disabled, alert: .disabled,
                                              sound: .enabled, timeSensitive: .enabled)
            return
        }
        let selected = target
        guard refreshingTargets.insert(selected).inserted else { return }
        defer { refreshingTargets.remove(selected) }
        settings = nil
        let reply = await request(.settings, target: selected)
        if target == selected { settings = reply?.settings }
    }

    func schedule() async {
        releaseElapsedReservation()
        guard !busy, pendingID == nil, !watchUnavailable else { return }
        busy = true
        defer { busy = false }
        guard await SiriDiagnosticGate.isAvailable() else { return }
        let chosenTarget = target
        let chosenOptions = options
        let id = UUID()
        let requestedAt = Date()
        // Persist the captured request before dispatch; a terminated app must not lose
        // an in-flight request and then offer a duplicate schedule.
        pendingID = id
        current = SiriDiagnosticRecord(id: id, target: chosenTarget, options: chosenOptions,
                                       requestedAt: requestedAt, scheduledAt: nil,
                                       status: .unknown, settings: settings, error: nil)
        persistCurrent()
        let reply: SiriDiagnosticReply?
        if fixture {
            reply = nil
        } else {
            reply = await request(.schedule(id: id, options: chosenOptions), target: chosenTarget)
        }
        guard var record = current, record.id == id else { return }
        record.scheduledAt = reply?.scheduledAt
        record.settings = reply?.settings ?? record.settings
        record.error = reply?.error
        if fixture {
            record.scheduledAt = requestedAt.addingTimeInterval(TimeInterval(chosenOptions.delay.rawValue))
            record.status = .scheduled
        } else if reply?.scheduledAt != nil, reply?.error == nil {
            record.status = .scheduled
        } else if reply?.error != nil {
            record.status = .failed
        }
        pendingID = record.status == .failed ? nil : id
        current = record
        persistCurrent()
        if target == chosenTarget { settings = reply?.settings ?? settings }
        message = record.status == .scheduled ? String(localized: "Test notification scheduled") :
            record.status == .failed ? String(localized: "Could not schedule the test notification") :
            String(localized: "Request status unknown. Check the target device before trying again")
        if let scheduledAt = record.scheduledAt {
            Task { @MainActor [weak self] in
                let remaining = max(0, scheduledAt.timeIntervalSinceNow)
                try? await Task.sleep(for: .seconds(remaining))
                self?.releaseElapsedReservation()
            }
        }
    }

    func requestAuthorization() async {
        guard !busy, !watchUnavailable else { return }
        busy = true
        defer { busy = false }
        guard await SiriDiagnosticGate.isAvailable() else { return }
        let selected = target
        if fixture {
            message = String(localized: "Notification permission is unavailable in the simulator test")
        } else {
            if let reply = await request(.requestAuthorization, target: selected) {
                if target == selected { settings = reply.settings }
                message = reply.error == nil ? String(localized: "Notification permission updated") :
                    String(localized: "Notification permission was not granted")
            } else {
                message = String(localized: "Request status unknown. Check the target device before trying again")
            }
        }
    }

    func cancel() async {
        releaseElapsedReservation()
        guard let id = pendingID, let target = current?.target, !busy else { return }
        busy = true
        if fixture {
            pendingID = nil
        } else if let reply = await request(.cancel(id: id), target: target), reply.error == nil {
            pendingID = nil
        }
        if pendingID == nil { current?.status = .cancelled }
        persistCurrent()
        message = pendingID == nil ? String(localized: "Test notification cancelled") :
            String(localized: "Cancellation status unknown")
        busy = false
    }

    func clear() async {
        guard !busy else { return }
        busy = true
        let selected = current?.target ?? target
        let reply = fixture ? SiriDiagnosticReply() : await request(.clear, target: selected)
        if let reply, reply.error == nil {
            if current?.target == selected {
                pendingID = nil
                if current?.status == .scheduled || current?.status == .unknown { current?.status = .cleared }
                persistCurrent()
            }
            message = String(localized: "Test notifications cleared")
        } else {
            message = String(localized: "Could not confirm test notification cleanup")
        }
        busy = false
    }

    func save() {
        guard let current else { return }
        history.removeAll { $0.id == current.id }
        history.insert(current, at: 0)
        history = Array(history.prefix(20))
        persist()
        message = String(localized: "Result saved on this device")
    }

    func copy(_ record: SiriDiagnosticRecord? = nil) {
        guard let current = record ?? current, let data = try? JSONEncoder().encode(current),
              let json = String(data: data, encoding: .utf8) else { return }
        UIPasteboard.general.string = json
        message = String(localized: "Result copied as JSON")
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    func updateObservation(_ keyPath: WritableKeyPath<SiriDiagnosticRecord, SiriDiagnosticRecord.Observation>,
                           _ value: SiriDiagnosticRecord.Observation) {
        current?[keyPath: keyPath] = value
        persistCurrent()
    }

    private func persistCurrent() {
        if let current, let data = try? JSONEncoder().encode(current) {
            UserDefaults.standard.set(data, forKey: Self.currentKey)
        }
    }

    private func releaseElapsedReservation() {
        guard let current, current.status == .scheduled, let date = current.scheduledAt,
              date <= Date() else { return }
        pendingID = nil
        self.current?.status = .elapsed
        persistCurrent()
    }

    private func request(_ command: SiriDiagnosticCommand, target: SiriDiagnosticTarget) async -> SiriDiagnosticReply? {
        if target == .phone { return await SiriDiagnosticNotificationService.shared.handle(command) }
        return await SiriDiagnosticsWatchBridge.send(command)
    }
}

@MainActor
private enum SiriDiagnosticsWatchBridge {
    static func send(_ command: SiriDiagnosticCommand) async -> SiriDiagnosticReply? {
        guard WCSession.isSupported(), WCSession.default.isReachable,
              let data = try? JSONEncoder().encode(command) else { return nil }
        return await withCheckedContinuation { continuation in
            let pending = SiriDiagnosticPendingReply(continuation)
            WCSession.default.sendMessage([SiriDiagnosticNotificationService.messageKey: data], replyHandler: { message in
                let reply = (message[SiriDiagnosticNotificationService.replyKey] as? Data)
                    .flatMap { try? JSONDecoder().decode(SiriDiagnosticReply.self, from: $0) }
                Task { @MainActor in pending.finish(reply) }
            }, errorHandler: { _ in
                Task { @MainActor in pending.finish(nil) }
            })
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(8))
                pending.finish(nil)
            }
        }
    }
}

@MainActor
private final class SiriDiagnosticPendingReply {
    private var continuation: CheckedContinuation<SiriDiagnosticReply?, Never>?
    init(_ continuation: CheckedContinuation<SiriDiagnosticReply?, Never>) { self.continuation = continuation }
    func finish(_ reply: SiriDiagnosticReply?) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(returning: reply)
    }
}

struct SiriDiagnosticsView: View {
    @StateObject private var store = SiriDiagnosticsStore()
    @State private var available = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var selectedSavedID: UUID?

    var body: some View {
        Form {
            if available {
                Section("Test device") {
                    Picker("Notification on", selection: $store.target) {
                        Text("iPhone").tag(SiriDiagnosticTarget.phone)
                        Text("Apple Watch").tag(SiriDiagnosticTarget.watch)
                    }
                    .pickerStyle(.segmented)
                    .disabled(store.busy)
                    .accessibilityIdentifier("diagnostics-target")
                    if store.target == .phone {
                        Text("The test notification is created on iPhone.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("The test notification is created on Apple Watch.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if store.watchUnavailable {
                        Text("Apple Watch is disconnected. Its notification settings cannot be checked.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Notification settings") {
                    status("Notification permission", value: store.settings?.authorization)
                    status("Announce Notifications", value: store.settings?.announcement)
                    status("Lock Screen", value: store.settings?.lockScreen)
                    status("Notification Center", value: store.settings?.notificationCenter)
                    status("Alerts", value: store.settings?.alert)
                    status("Sound", value: store.settings?.sound)
                    status("Time Sensitive", value: store.settings?.timeSensitive)
                    if store.settings?.authorization == .notDetermined {
                        Button("Allow test notifications") { Task { await store.requestAuthorization() } }
                            .disabled(store.busy)
                    }
                    if store.target == .phone {
                        Button("Open notification settings") {
                            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                        }
                        Text("Change display settings in the system Settings app, then return here to refresh.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("On Apple Watch, open Settings, then Notifications and Announce Notifications. Return here to refresh.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button("Refresh settings") { Task { await store.refresh() } }
                    }
                }
                .accessibilityIdentifier("diagnostics-status")
                Section("Test message") {
                    Text("Running Split Test").font(.headline)
                    Text("3 km reached. Last kilometer: 5 minutes 12 seconds.")
                }
                Section("Send options") {
                    Picker("Notification level", selection: $store.options.level) {
                        Text("Standard").tag(SiriDiagnosticLevel.active)
                        Text("Time Sensitive").tag(SiriDiagnosticLevel.timeSensitive)
                    }.accessibilityIdentifier("diagnostics-level")
                    Toggle("Notification sound", isOn: $store.options.sound)
                        .accessibilityIdentifier("diagnostics-sound")
                    Picker("Send after", selection: $store.options.delay) {
                        Text("Immediately").tag(SiriDiagnosticDelay.immediate)
                        Text("10 seconds").tag(SiriDiagnosticDelay.tenSeconds)
                        Text("20 seconds").tag(SiriDiagnosticDelay.twentySeconds)
                    }.accessibilityIdentifier("diagnostics-delay")
                    Picker("When app is open", selection: $store.options.foreground) {
                        Text("System display").tag(SiriDiagnosticForeground.normal)
                        Text("Sound only").tag(SiriDiagnosticForeground.soundOnly)
                        Text("No display").tag(SiriDiagnosticForeground.hidden)
                    }.accessibilityIdentifier("diagnostics-foreground")
                    Text("The foreground option applies only while DUNE is open on the target device.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button(scheduleTitle) { Task { await store.schedule() } }
                        .disabled(store.busy || store.hasOutstandingRequest || store.watchUnavailable)
                        .accessibilityIdentifier("diagnostics-schedule")
                    if store.hasOutstandingRequest {
                        Button("Cancel scheduled test") { Task { await store.cancel() } }
                            .disabled(store.busy).accessibilityIdentifier("diagnostics-cancel")
                    }
                    if store.options.foreground == .normal {
                        Text(store.target == .phone
                             ? "Put on AirPods, schedule the test, then lock the iPhone screen."
                             : "Connect AirPods to Apple Watch, then lower your wrist after scheduling.")
                            .font(.footnote).foregroundStyle(.secondary)
                    } else {
                        Text("Keep DUNE open on the target device to check the selected foreground display.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Latest test") {
                    if let current = store.current {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(statusTitle(current.status)).font(.headline)
                            Text(current.target == .phone ? "iPhone" : "Apple Watch")
                            (dynamicTypeSize.isAccessibilitySize
                             ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                             : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))) {
                                Text(current.options.level == .active ? "Standard" : "Time Sensitive")
                                Text(current.options.sound ? "Sound on" : "Sound off")
                                Text(foregroundTitle(current.options.foreground))
                            }
                            .font(.caption).foregroundStyle(.secondary)
                            if let error = current.error { Text(errorTitle(error)).font(.caption).foregroundStyle(.secondary) }
                            if let scheduledAt = current.scheduledAt {
                                Text(scheduledAt, format: .dateTime.hour().minute().second())
                            }
                            Text("A scheduled notification does not confirm Siri spoke.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }.accessibilityIdentifier("diagnostics-receipt")
                        Text("What did you observe?").font(.subheadline.weight(.semibold))
                        observation("Siri speech", keyPath: \.speech, id: "diagnostics-result-speech")
                        observation("Screen display", keyPath: \.visual, id: "diagnostics-result-visual")
                        observation("Notification Center", keyPath: \.list, id: "diagnostics-result-list")
                        observation("Vibration", keyPath: \.haptic, id: "diagnostics-result-haptic")
                        observation("Separate chime", keyPath: \.chime, id: "diagnostics-result-chime")
                        Button("Save result") { store.save() }.accessibilityIdentifier("diagnostics-save")
                        Button("Copy result as JSON") { store.copy() }.accessibilityIdentifier("diagnostics-copy")
                        Button(store.current?.target == .watch
                               ? "Clear Apple Watch test notifications"
                               : "Clear iPhone test notifications") { Task { await store.clear() } }
                            .disabled(store.busy).accessibilityIdentifier("diagnostics-clear")
                    } else {
                        Text("Run a test to see its request status here.")
                            .accessibilityIdentifier("diagnostics-receipt")
                    }
                    if let message = store.message { Text(verbatim: message).font(.footnote) }
                    Text("Saved tests: \(store.history.count)").font(.footnote).foregroundStyle(.secondary)
                }
                if !store.history.isEmpty {
                    Section("Saved test results") {
                        ForEach(store.history) { record in
                            Button {
                                selectedSavedID = selectedSavedID == record.id ? nil : record.id
                            } label: {
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(record.target == .phone ? "iPhone" : "Apple Watch")
                                        .font(.body.weight(.semibold))
                                    Text(record.requestedAt, format: .dateTime.year().month().day().hour().minute())
                                        .font(.footnote).foregroundStyle(.secondary)
                                    Text(statusTitle(record.status)).font(.footnote)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if selectedSavedID == record.id {
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text("Siri speech: \(observationText(record.speech))")
                                    Text("Screen display: \(observationText(record.visual))")
                                    Text("Notification Center: \(observationText(record.list))")
                                    Text("Vibration: \(observationText(record.haptic))")
                                    Text("Separate chime: \(observationText(record.chime))")
                                    Button("Copy saved result as JSON") { store.copy(record) }
                                }.font(.footnote)
                            }
                        }
                    }
                }
            } else {
                Section { Text("Diagnostics is available in verified TestFlight builds.") }
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, DS.Spacing.md, for: .scrollContent)
        .contentMargins(.horizontal, DS.Spacing.lg, for: .scrollContent)
        .contentMargins(.bottom, DS.Spacing.lg, for: .scrollContent)
        .listSectionSpacing(DS.Spacing.xl)
        .background { DetailWaveBackground() }
        .task { available = await SiriDiagnosticGate.isAvailable(); if available { await store.refresh() } }
        .onChange(of: store.target) { _, _ in Task { await store.refresh() } }
        .onChange(of: scenePhase) { _, new in if new == .active { Task { await store.refresh() } } }
    }

    private var scheduleTitle: LocalizedStringKey {
        switch store.options.delay {
        case .immediate: "Send test notification now"
        case .tenSeconds: "Send test notification in 10 seconds"
        case .twentySeconds: "Send test notification in 20 seconds"
        }
    }

    private func status(_ title: LocalizedStringKey, value: SiriDiagnosticSetting?) -> some View {
        (dynamicTypeSize.isAccessibilitySize
         ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
         : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))) {
            Text(title)
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            Text(settingTitle(value)).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func observationText(_ value: SiriDiagnosticRecord.Observation) -> String {
        switch value {
        case .yes: String(localized: "Yes")
        case .no: String(localized: "No")
        case .unverified: String(localized: "Not checked")
        }
    }

    private func observation(_ title: LocalizedStringKey,
                             keyPath: WritableKeyPath<SiriDiagnosticRecord, SiriDiagnosticRecord.Observation>,
                             id: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(title).font(.subheadline.weight(.semibold))
            Picker(title, selection: Binding(get: { store.current?[keyPath: keyPath] ?? .unverified },
                                             set: { store.updateObservation(keyPath, $0) })) {
                Text("Yes").tag(SiriDiagnosticRecord.Observation.yes)
                Text("No").tag(SiriDiagnosticRecord.Observation.no)
                Text("Not checked").tag(SiriDiagnosticRecord.Observation.unverified)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier(id)
        }
    }

    private func settingTitle(_ value: SiriDiagnosticSetting?) -> LocalizedStringKey {
        switch value {
        case .enabled: "On"
        case .disabled: "Off"
        case .notSupported: "Not supported"
        case .notDetermined: "Not requested"
        case .unknown, nil: "Unknown"
        }
    }

    private func foregroundTitle(_ value: SiriDiagnosticForeground) -> LocalizedStringKey {
        switch value {
        case .normal: "System display"
        case .soundOnly: "Sound only"
        case .hidden: "No display"
        }
    }

    private func errorTitle(_ error: SiriDiagnosticError) -> LocalizedStringKey {
        switch error {
        case .unavailable: "Diagnostics unavailable on this device"
        case .authorizationDenied, .authorizationRequired, .authorizationFailed: "Notification permission was not granted"
        case .timeSensitiveDisabled: "Time Sensitive notifications are disabled"
        case .busy: "A test is already pending"
        case .invalidRequest, .schedulingFailed: "Could not schedule the test notification"
        }
    }

    private func statusTitle(_ value: SiriDiagnosticRecord.Status) -> LocalizedStringKey {
        switch value {
        case .scheduled: "Notification scheduled"
        case .failed: "Request failed"
        case .cancelled: "Test cancelled"
        case .cleared: "Test notifications cleared"
        case .elapsed: "Scheduled time passed"
        case .unknown: "Request status unknown"
        }
    }
}
