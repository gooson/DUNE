import SwiftUI
import OSLog

enum NightlyBedtimePlanPreferences {
    static let wakeKey = "com.raftel.dailve.nightlyPlanWakeMinutes"
    static let sleepKey = "com.raftel.dailve.nightlyPlanSleepMinutes"
    static let leadKey = "com.raftel.dailve.nightlyPlanLeadMinutes"
}

struct NightlyBedtimePlanView: View {
    let recentSleep: [SleepDailySample]
    var isMirrored = false

    @AppStorage(NightlyBedtimePlanPreferences.wakeKey) private var customWake = -1
    @AppStorage(NightlyBedtimePlanPreferences.sleepKey) private var sleepMinutes = NightlyBedtimePlan().sleepMinutes
    @AppStorage(NightlyBedtimePlanPreferences.leadKey) private var leadMinutes = NightlyBedtimePlan().leadMinutes
    @Environment(\.calendar) private var calendar
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var now = NightSleepFlowFixture.now ?? .now
    @State private var showingEditor = false
    @State private var reminderStatus = NightlyBedtimeReminder.Status.notScheduled
    @State private var isChangingReminder = false
    @State private var reminderFailed = false
    @State private var context: SleepDeficitAnalysis?

    private let reminder = NightlyBedtimeReminder()

    private var preference: NightlyBedtimePlan {
        NightlyBedtimePlan(
            sleepMinutes: sleepMinutes,
            wakeMinutes: customWake >= 0 ? customWake : NightlyBedtimePlan().wakeMinutes,
            leadMinutes: leadMinutes
        )
    }

    private var schedule: NightlyBedtimePlan.Schedule? {
        preference.schedule(now: now, calendar: calendar)
    }

    private var pendingDate: Date? {
        guard case .pending(let date) = reminderStatus else { return nil }
        return date
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                planCard
                reminderCard
                basisCard
            }
            .frame(maxWidth: 680)
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity)
        }
        .background {
            DetailWaveBackground()
                .environment(\.waveColor, DS.Color.sleep)
        }
        .englishNavigationTitle("Tonight’s Plan")
        .accessibilityIdentifier("nightly-plan-screen")
        .sheet(isPresented: $showingEditor) {
            NightlyBedtimeEditor(
                initialPlan: preference,
                hasCustomWake: customWake >= 0,
                now: now
            ) { edited, isCustom in
                let reschedule = pendingDate != nil
                customWake = isCustom ? edited.wakeMinutes : -1
                sleepMinutes = edited.sleepMinutes
                leadMinutes = edited.leadMinutes
                showingEditor = false
                if reschedule { requestReminder(true) }
            }
        }
        .task {
            await refreshReminder()
            await loadContext()
        }
        .task(id: phase) {
            if phase == .active, !isChangingReminder {
                await refreshReminder()
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
            Task { await refreshPlan() }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSSystemTimeZoneDidChange)) { _ in
            Task { await refreshPlan() }
        }
    }

    private var planCard: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Sleep Goal").font(.headline)
                    Text(duration(sleepMinutes))
                        .font(.largeTitle.monospacedDigit().bold())
                        .foregroundStyle(DS.Color.sleep)
                    Text("Your sleep goal sets the time between bedtime and your wake goal.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                if let schedule {
                    ViewThatFits(in: .horizontal) {
                        if !dynamicType.isAccessibilitySize {
                            HStack(alignment: .top, spacing: DS.Spacing.sm) {
                                planSteps(schedule, fitWidth: true)
                            }
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            planSteps(schedule, fitWidth: false)
                        }
                    }
                } else {
                    Text("The plan times are unavailable.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Divider()
                Button {
                    showingEditor = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text("Edit Bedtime Plan").font(.subheadline.weight(.semibold))
                            Text(customWake >= 0 ? LocalizedStringKey("Custom Wake Goal") : LocalizedStringKey("Default Wake Goal"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isChangingReminder)
                .accessibilityIdentifier("nightly-plan-edit")
            }
        }
    }

    private func planSteps(_ schedule: NightlyBedtimePlan.Schedule, fitWidth: Bool) -> some View {
        Group {
            planStep("Wind-Down", date: schedule.reminder, icon: "bell", id: "nightly-plan-wind-down")
            planStep("Bedtime", date: schedule.bedtime, icon: "moon", id: "nightly-plan-bedtime")
            planStep("Wake Goal", date: schedule.wake, icon: "sunrise", id: "nightly-plan-wake")
        }
        .fixedSize(horizontal: fitWidth, vertical: false)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func planStep(_ title: LocalizedStringKey, date: Date, icon: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            Text(date, format: .dateTime.hour().minute())
                .font(.headline.monospacedDigit())
                .foregroundStyle(.primary)
            Text(date, format: .dateTime.month(.abbreviated).day())
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, DS.Spacing.sm)
        .overlay(alignment: .top) {
            Rectangle().fill(DS.Color.sleep.opacity(0.45)).frame(height: 2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private var reminderCard: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Toggle(isOn: Binding(get: { pendingDate != nil }, set: requestReminder(_:))) {
                    Text("Tonight’s Wind-Down Reminder").font(.headline)
                }
                .disabled(isChangingReminder || permissionDenied ||
                          (pendingDate == nil && (schedule?.reminder ?? .distantPast) <= now))
                .accessibilityIdentifier("nightly-plan-reminder-toggle")
                Label {
                    Text(reminderDescription)
                } icon: {
                    Image(systemName: pendingDate != nil ? "checkmark.circle" : "info.circle")
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("nightly-plan-reminder-status")
                .font(.subheadline)
                .foregroundStyle(.secondary)

                if permissionDenied {
                    #if os(iOS)
                    Button("Open Notification Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(DS.Color.sleep)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("nightly-plan-notification-settings")
                    #endif
                }
                Text("Your usual bedtime and Apple Watch reminders are managed in Settings.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var reminderDescription: String {
        if isChangingReminder { return String(localized: "Updating reminder…") }
        if permissionDenied { return String(localized: "Notifications are turned off in Settings.") }
        if reminderFailed { return String(localized: "Couldn’t schedule the reminder. Try turning it on again.") }
        if let pendingDate {
            let date = pendingDate.formatted(.dateTime.month(.abbreviated).day().hour().minute())
            return String(localized: "Scheduled for \(date)")
        }
        if let schedule, schedule.reminder <= now {
            return String(localized: "The reminder time has passed. Change your plan to pick a later time.")
        }
        if case .permissionRequired = reminderStatus {
            return String(localized: "Turn on the reminder to allow notifications.")
        }
        return String(localized: "Reminder Off")
    }

    private var permissionDenied: Bool {
        if case .permissionDenied = reminderStatus { return true }
        return false
    }

    private var basisCard: some View {
        StandardCard {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    if let context, context.level != .insufficient {
                        LabeledContent("Recent Sleep Average", value: duration(Int(context.shortTermAverage.rounded())))
                        LabeledContent("Sleep Debt", value: duration(Int(context.weeklyDeficit.rounded())))
                    } else if let average = weeklyAverage {
                        LabeledContent("Recent Sleep Average", value: duration(average))
                        LabeledContent("Sleep Debt", value: String(localized: "Not Enough Sleep Records"))
                    } else {
                        Text("Not Enough Sleep Records")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("nightly-plan-insufficient-context")
                    }
                    Text("Sleep debt is measured against your recent average. Your goal sets the plan times.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .padding(.top, DS.Spacing.sm)
            } label: {
                Text("Sleep Records and Plan").font(.subheadline.weight(.semibold))
            }
            .accessibilityIdentifier("nightly-plan-context")
        }
    }

    private var weeklyAverage: Int? {
        if NightSleepFlowFixture.scenario == .scarce { return nil }
        let minutes = recentSleep.map(\.minutes).filter { $0.isFinite && $0 > 0 && $0 <= 1440 }
        guard minutes.count >= 2 else { return nil }
        return Int((minutes.reduce(0, +) / Double(minutes.count)).rounded())
    }

    private func loadContext() async {
        let day = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -13, to: day),
              let end = calendar.date(byAdding: .day, value: 1, to: day) else { return }
        if isMirrored {
            let samples = recentSleep.sleepMinutesByDay(calendar: calendar)
                .filter { $0.key >= start && $0.key < end }
                .map { CalculateSleepDeficitUseCase.Input.DayDuration(date: $0.key, totalMinutes: $0.value) }
            context = CalculateSleepDeficitUseCase().execute(input: .init(recentDurations: samples, longTermDurations: []))
            return
        }
        if NightSleepFlowFixture.scenario != nil { return }
        do {
            let records = try await SleepQueryService(manager: .shared).fetchDailySleepDurations(start: start, end: end)
            try Task.checkCancellation()
            context = CalculateSleepDeficitUseCase().execute(input: .init(
                recentDurations: records.map(CalculateSleepDeficitUseCase.Input.DayDuration.init(from:)),
                longTermDurations: []
            ))
        } catch is CancellationError {
            return
        } catch {
            AppLogger.healthKit.warning("Nightly plan sleep history could not be loaded")
        }
    }

    private func duration(_ minutes: Int) -> String {
        if minutes < 60 { return String(localized: "\(minutes) min") }
        return String(localized: "\(minutes / 60)h \(minutes % 60)min")
    }

    private func refreshPlan() async {
        await refreshReminder()
        await loadContext()
    }

    private func refreshReminder() async {
        now = NightSleepFlowFixture.now ?? .now
        if NightSleepFlowFixture.scenario == .blocked {
            reminderStatus = .permissionDenied
        } else if NightSleepFlowFixture.scenario != nil {
            reminderStatus = NightSleepFlowFixture.pendingReminder.map(NightlyBedtimeReminder.Status.pending) ?? .notScheduled
        } else {
            let status = await reminder.status()
            if !isChangingReminder { reminderStatus = status }
        }
    }

    private func requestReminder(_ enabled: Bool) {
        guard !isChangingReminder else { return }
        reminderFailed = false
        isChangingReminder = true
        let attemptedPlan = preference
        Task {
            defer { isChangingReminder = false }
            now = NightSleepFlowFixture.now ?? .now
            if NightSleepFlowFixture.scenario != nil {
                NightSleepFlowFixture.pendingReminder = enabled ? schedule?.reminder : nil
                await refreshReminder()
                return
            }
            guard enabled else {
                reminder.cancel()
                reminderStatus = .notScheduled
                return
            }
            do {
                var permission = await reminder.permission()
                if permission == .notDetermined {
                    permission = try await reminder.requestPermission()
                }
                guard permission == .authorized else {
                    reminderStatus = permission == .denied ? .permissionDenied : .permissionRequired
                    return
                }
                switch await reminder.schedule(plan: attemptedPlan) {
                case .scheduled(let date):
                    reminderStatus = .pending(date)
                case .permissionRequired:
                    reminderStatus = .permissionRequired
                case .permissionDenied:
                    reminderStatus = .permissionDenied
                case .expired:
                    reminder.cancel()
                    reminderStatus = .notScheduled
                    now = .now
                case .invalidPlan, .failed:
                    reminder.cancel()
                    reminderStatus = .notScheduled
                    reminderFailed = true
                }
            } catch {
                reminderFailed = true
                AppLogger.notification.warning("Could not request tonight's reminder permission")
            }
        }
    }
}

private struct NightlyBedtimeEditor: View {
    let now: Date
    let save: (NightlyBedtimePlan, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.calendar) private var calendar
    @State private var draft: NightlyBedtimePlan
    @State private var custom: Bool

    init(
        initialPlan: NightlyBedtimePlan,
        hasCustomWake: Bool,
        now: Date,
        save: @escaping (NightlyBedtimePlan, Bool) -> Void
    ) {
        self.now = now
        self.save = save
        _draft = State(initialValue: NightlyBedtimePlan(
            sleepMinutes: initialPlan.sleepMinutes,
            wakeMinutes: hasCustomWake ? initialPlan.wakeMinutes : 435,
            leadMinutes: initialPlan.leadMinutes
        ))
        _custom = State(initialValue: hasCustomWake)
    }

    private var effectivePlan: NightlyBedtimePlan {
        NightlyBedtimePlan(
            sleepMinutes: draft.sleepMinutes,
            wakeMinutes: custom ? draft.wakeMinutes : NightlyBedtimePlan().wakeMinutes,
            leadMinutes: draft.leadMinutes
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Wake Goal", selection: $custom) {
                        Text("Default").tag(false)
                        Text("Custom").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("nightly-plan-wake-mode")

                    if custom {
                        DatePicker("Wake Goal", selection: Binding(get: wakeDate, set: setWake(_:)), displayedComponents: .hourAndMinute)
                            .accessibilityIdentifier("nightly-plan-wake-time")
                    }
                    Stepper(value: Binding(get: { draft.sleepMinutes }, set: setSleep(_:)),
                            in: 240...720, step: 15) {
                        LabeledContent("Sleep Goal", value: sleepLabel)
                    }
                    Menu {
                        leadOption(30, title: "30 Minutes Before")
                        leadOption(60, title: "1 Hour Before")
                        leadOption(120, title: "2 Hours Before")
                    } label: {
                        LabeledContent("Wind-Down Lead Time") {
                            Text(leadLabel)
                            Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                        }
                    }
                    .accessibilityIdentifier("nightly-plan-lead-time")
                }
                if let proposed = effectivePlan.schedule(now: now, calendar: calendar) {
                    Section {
                        LabeledContent("Bedtime") { Text(proposed.bedtime, format: .dateTime.month(.abbreviated).day().hour().minute()) }
                        LabeledContent("Wind-Down") { Text(proposed.reminder, format: .dateTime.month(.abbreviated).day().hour().minute()) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { DetailWaveBackground().environment(\.waveColor, DS.Color.sleep) }
            .englishNavigationTitle("Edit Bedtime Plan")
            .accessibilityIdentifier("nightly-plan-editor")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(effectivePlan, custom) }
                        .accessibilityIdentifier("nightly-plan-save")
                }
            }
        }
    }

    private var sleepLabel: String {
        let minutes = draft.sleepMinutes
        return String(localized: "\(minutes / 60)h \(minutes % 60)min")
    }

    private var leadLabel: LocalizedStringKey {
        switch draft.leadMinutes {
        case 60: "1 Hour Before"
        case 120: "2 Hours Before"
        default: "30 Minutes Before"
        }
    }

    private func leadOption(_ minutes: Int, title: LocalizedStringKey) -> some View {
        Button(title) {
            draft = NightlyBedtimePlan(sleepMinutes: draft.sleepMinutes, wakeMinutes: draft.wakeMinutes, leadMinutes: minutes)
        }
        .accessibilityIdentifier("nightly-plan-lead-\(minutes)")
    }

    private func wakeDate() -> Date {
        calendar.date(bySettingHour: draft.wakeMinutes / 60, minute: draft.wakeMinutes % 60,
                      second: 0, of: now) ?? now
    }

    private func setWake(_ date: Date) {
        let time = calendar.dateComponents([.hour, .minute], from: date)
        if let hour = time.hour, let minute = time.minute {
            draft = NightlyBedtimePlan(sleepMinutes: draft.sleepMinutes, wakeMinutes: hour * 60 + minute, leadMinutes: draft.leadMinutes)
        }
    }

    private func setSleep(_ minutes: Int) {
        draft = NightlyBedtimePlan(sleepMinutes: minutes, wakeMinutes: draft.wakeMinutes, leadMinutes: draft.leadMinutes)
    }
}
