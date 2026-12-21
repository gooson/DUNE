import AVFoundation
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

    var fixture: Bool { SiriDiagnosticGate.usesSimulatorFixture }

    init() {
        if SiriDiagnosticGate.usesSimulatorFixture {
            UserDefaults.standard.removeObject(forKey: Self.currentKey)
        }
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
                RecordedRunningVoiceDiagnosticsSection()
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
                Section { Text("Diagnostics is available in Debug and verified TestFlight builds.") }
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

/// Exercises the same bundled recordings and speaker used by workout cues.
private struct RecordedRunningVoiceDiagnosticsSection: View {
    @State private var voice = RunningVoiceStyle.defaultStyle

    var body: some View {
        RunningVoiceSelectionSection(voice: $voice, diagnostics: true)
    }
}

/// Shared Korean recording selection and independent preview playback.
struct RunningVoiceSelectionSection: View {
    private enum PlaybackState {
        case ready, playing, completed, failed

        var title: LocalizedStringKey {
            switch self {
            case .ready: "Ready"
            case .playing: "Playback in progress"
            case .completed: "Completed"
            case .failed: "Playback failed"
            }
        }
    }

    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var speaker = AVRunningVoiceSpeaker()
    @Binding var voice: RunningVoiceStyle
    var diagnostics = false
    @State private var playbackState: PlaybackState = .ready
    @State private var previewedStyle: RunningVoiceStyle?
    @State private var previewGeneration = UUID()
    @State private var outputRoute = ""

    private var identifier: String {
        diagnostics ? "diagnostics-recorded-voice" : "settings-running-voice"
    }

    var body: some View {
        Group {
            if diagnostics {
                diagnosticsSection
            } else {
                detailPage
            }
        }
        .onDisappear { stopPreview() }
    }

    private var detailPage: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Running split")
                        .font(.subheadline.weight(.semibold))
                    Text("1 km, 5 minutes 12 seconds.")
                        .font(.title2.bold())
                        .accessibilityAddTraits(.isHeader)
                }
                .padding(.horizontal, DS.Spacing.md)

                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    VStack(spacing: 0) {
                        ForEach(RunningVoiceStyle.selectionOrder, id: \.self) { style in
                            if style != RunningVoiceStyle.selectionOrder.first {
                                Divider()
                                    .padding(.horizontal, DS.Spacing.lg)
                            }
                            voiceRow(style)
                        }
                    }
                    .background(theme.cardBackground, in: .rect(cornerRadius: DS.Radius.xxl))
                    .clipShape(.rect(cornerRadius: DS.Radius.xxl))

                    disclosure
                        .padding(.horizontal, DS.Spacing.md)

                    if playbackState == .failed {
                        Text(playbackState.title)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, DS.Spacing.md)
                    }
                }
            }
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .padding(.horizontal, DS.Spacing.xl)
            .padding(.vertical, DS.Spacing.xxxl)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background { DetailWaveBackground() }
    }

    private var diagnosticsSection: some View {
        Section("Running Voice") {
            ForEach(RunningVoiceStyle.selectionOrder, id: \.self) { style in
                voiceRow(style)
                    .listRowInsets(EdgeInsets())
            }

            Text(playbackState.title)
                .accessibilityIdentifier("\(identifier)-result")
                .accessibilityValue(Text(verbatim: previewedStyle?.displayName ?? voice.displayName))

            if !outputRoute.isEmpty {
                LabeledContent("Audio output", value: outputRoute)
                    .accessibilityIdentifier("\(identifier)-output")
                    .accessibilityValue(Text(verbatim: outputRoute))
            }
            disclosure
        }
    }

    private var disclosure: some View {
        Text("Korean AI-generated voice")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("\(identifier)-disclosure")
    }

    private func voiceRow(_ style: RunningVoiceStyle) -> some View {
        let isSelected = voice == style
        let isPlaying = playbackState == .playing && previewedStyle == style
        let color = isSelected ? theme.accentColor : Color.secondary

        return HStack(spacing: DS.Spacing.md) {
            Button {
                voice = style
            } label: {
                HStack(spacing: DS.Spacing.md) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(color)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(verbatim: style.displayName)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(isSelected ? theme.accentColor : .primary)
                        Text(verbatim: style.genderName)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if dynamicTypeSize.isAccessibilitySize {
                            waveform(for: style, color: color)
                        }
                    }
                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer(minLength: DS.Spacing.sm)
                        waveform(for: style, color: color)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: style.displayName))
            .accessibilityValue(Text(verbatim: style.genderName))
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier(diagnostics ? "\(identifier)-\(style.rawValue)" : "\(identifier)-style-\(style.rawValue)")

            Button {
                preview(style)
            } label: {
                Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(theme.accentColor)
                    .frame(width: 44, height: 44)
                    .background(theme.accentColor.opacity(DS.Opacity.border), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                Text(isPlaying ? LocalizedStringKey("Stop Preview") : LocalizedStringKey("Preview Voice"))
                + Text(verbatim: " \(style.displayName)")
            )
            .accessibilityValue(Text(previewedStyle == style ? playbackState.title : PlaybackState.ready.title))
            .accessibilityIdentifier("\(identifier)-preview-\(style.rawValue)")
        }
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .background(isSelected ? theme.accentColor.opacity(DS.Opacity.medium) : Color.clear)
    }

    private func waveform(for style: RunningVoiceStyle, color: Color) -> some View {
        RunningVoiceWaveform(style: style, color: color)
            .frame(maxWidth: 400)
            .frame(height: 32)
            .accessibilityHidden(true)
    }

    private func preview(_ style: RunningVoiceStyle) {
        if playbackState == .playing && previewedStyle == style {
            stopPreview()
            return
        }
        // The speaker stops its previous clip when starting another preview.
        let generation = UUID()
        previewGeneration = generation
        previewedStyle = style
        playbackState = .playing
        outputRoute = ""
        let recording = RunningVoiceRecording(
            style: style,
            prompt: .split(distanceMeters: 1_000, durationSeconds: 312, paceSecondsPerKm: 312)
        )
        let started = speaker.play(
            "일 킬로미터, 오 분 십이 초.",
            language: "ko-KR",
            volume: 1,
            recording: recording
        ) {
            guard previewGeneration == generation, previewedStyle == style else { return }
            playbackState = speaker.didCompleteRecordedPlayback ? .completed : .failed
        }
        if started {
            outputRoute = AVAudioSession.sharedInstance().currentRoute.outputs
                .map(\.portType.rawValue).joined(separator: ", ")
        } else {
            playbackState = .failed
        }
    }

    private func stopPreview() {
        previewGeneration = UUID()
        speaker.stop()
        previewedStyle = nil
        playbackState = .ready
        outputRoute = ""
    }
}

/// Amplitude envelopes sampled from the bundled Korean split previews in the approved design.
private struct RunningVoiceWaveform: View {
    let style: RunningVoiceStyle
    let color: Color

    var body: some View {
        Canvas { context, size in
            let samples = amplitudes
            // Merge adjacent samples in narrow layouts so bars remain distinct.
            let barCount = min(samples.count, max(1, Int(size.width / 3)))
            let step = size.width / CGFloat(barCount)
            let barWidth = step * 0.58
            var path = Path()
            for index in 0..<barCount {
                let start = index * samples.count / barCount
                let end = (index + 1) * samples.count / barCount
                let amplitude = samples[start..<end].max() ?? 0
                let height = CGFloat(amplitude) / 31 * size.height
                let rect = CGRect(
                    x: CGFloat(index) * step + (step - barWidth) / 2,
                    y: (size.height - height) / 2,
                    width: barWidth,
                    height: height
                )
                path.addRoundedRect(in: rect, cornerSize: CGSize(width: barWidth / 2, height: barWidth / 2))
            }
            context.fill(path, with: .color(color))
        }
    }

    private var amplitudes: [Int] {
        switch style {
        case .f5:
            [4, 14, 27, 26, 25, 20, 8, 6, 16, 10, 14, 26, 28, 27, 28, 26, 30, 29, 29, 25, 8, 5,
             5, 13, 10, 23, 25, 23, 10, 5, 4, 4, 4, 22, 29, 29, 29, 29, 27, 16, 6, 9, 22, 23,
             24, 24, 25, 24, 21, 16, 7, 5, 4, 5, 12, 16, 19, 20, 18, 31, 20, 11, 30, 29, 19,
             8, 6, 4, 16, 20, 14, 22, 28, 25, 22, 18, 10, 5, 5, 5, 5, 5, 4, 4]
        case .f1:
            [4, 7, 23, 26, 25, 22, 14, 6, 13, 11, 19, 20, 20, 25, 21, 21, 22, 23, 16, 5, 5,
             5, 13, 15, 19, 20, 19, 16, 13, 8, 4, 4, 5, 5, 19, 29, 31, 31, 28, 18, 13, 9,
             18, 24, 24, 22, 22, 19, 18, 15, 12, 6, 4, 4, 5, 7, 10, 13, 13, 12, 25, 27, 18,
             9, 21, 23, 23, 21, 9, 5, 5, 5, 13, 16, 13, 19, 25, 24, 24, 16, 14, 10, 4, 4]
        case .m1:
            [5, 5, 21, 26, 25, 26, 19, 10, 6, 13, 14, 17, 22, 23, 27, 28, 21, 20, 23, 20, 9,
             7, 6, 9, 9, 16, 18, 15, 10, 8, 5, 5, 5, 5, 19, 25, 28, 31, 31, 24, 15, 11, 11,
             19, 23, 20, 14, 12, 10, 8, 7, 6, 4, 4, 5, 6, 10, 13, 16, 16, 19, 26, 21, 14, 21,
             24, 22, 14, 7, 6, 5, 12, 16, 13, 10, 21, 23, 19, 15, 12, 9, 5, 4, 4]
        case .m5:
            [3, 5, 23, 29, 27, 26, 23, 16, 6, 18, 15, 14, 21, 25, 26, 28, 27, 28, 30, 30, 28,
             17, 7, 5, 17, 15, 14, 24, 23, 19, 15, 9, 5, 4, 4, 4, 17, 27, 27, 25, 26, 20, 15,
             8, 12, 22, 25, 24, 24, 23, 21, 19, 16, 9, 6, 4, 4, 5, 4, 3, 4, 8, 16, 18, 19,
             18, 16, 31, 24, 13, 25, 29, 24, 10, 6, 10, 18, 18, 23, 28, 16, 5, 4, 4]
        }
    }
}
