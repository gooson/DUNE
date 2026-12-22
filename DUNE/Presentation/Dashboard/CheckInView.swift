import SwiftUI
import SwiftData
import UIKit

private extension CheckInAnswer {
    var title: String {
        switch self {
        case .followedPlan: String(localized: "I followed my plan")
        case .partial: String(localized: "I did some of it")
        case .rested: String(localized: "I took a break")
        }
    }
}

private extension CheckInNotificationStatus {
    var title: String {
        switch self {
        case .unknown: String(localized: "Checking notification schedule…")
        case .off: String(localized: "Reminders off")
        case .denied: String(localized: "Notifications are disabled in Settings")
        case .notAuthorized: String(localized: "No notification scheduled")
        case .unavailable: String(localized: "Could not verify notification schedule")
        case .scheduled: String(localized: "Notification scheduled")
        }
    }

    var nextTitle: String {
        if case .scheduled(let date) = self {
            date.formatted(date: .abbreviated, time: .shortened)
        } else if self == .unavailable || self == .unknown {
            title
        } else {
            String(localized: "No notification scheduled")
        }
    }
}

private extension CheckInSchedule {
    var recurrenceTitle: String {
        let date = Calendar.current.date(from: DateComponents(hour: hour, minute: minute)) ?? .now
        let time = date.formatted(date: .omitted, time: .shortened)
        if repetition == .weekly {
            let weekdayName = Calendar.current.weekdaySymbols[weekday - 1]
            return String(localized: "Every \(weekdayName) at \(time)")
        }
        return String(localized: "Every day at \(time)")
    }
}

private struct CheckInColumn<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg, content: content)
                .padding(DS.Spacing.lg)
                .frame(maxWidth: DS.Layout.rootContentMaxWidth)
                .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { DetailWaveBackground() }
    }
}

private struct CheckInNextNotificationCard: View {
    let store: CheckInStore

    var body: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Label("Next Notification", systemImage: "bell")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                if store.notificationStatus.nextTitle != store.notificationStatus.title {
                    Text(store.notificationStatus.nextTitle)
                        .font(.title2.bold())
                        .accessibilityIdentifier("checkin-next-notification")
                    if store.schedule.enabled {
                        Text(store.schedule.recurrenceTitle)
                            .font(.subheadline)
                    }
                    Text(store.notificationStatus.title)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("checkin-notification-status")
                } else {
                    Text(store.notificationStatus.title)
                        .font(.title2.bold())
                        .accessibilityIdentifier("checkin-notification-status")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct CheckInLinkLabel: View {
    let title: LocalizedStringKey
    let icon: String
    var subtitle: String? = nil

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text(title).font(.headline)
                if let subtitle {
                    Text(subtitle).foregroundStyle(.secondary).font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct CheckInScheduleView: View {
    let canReadHealth: Bool
    var showsArchiveLink = true
    @State private var store = CheckInStore.shared
    @State private var referenceDate = Date.now
    @State private var evidence: CheckInEvidence?
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        CheckInColumn {
            CheckInNextNotificationCard(store: store)
            InlineCard {
                NavigationLink {
                    CheckInSettingsView(store: store)
                } label: {
                    CheckInLinkLabel(title: "Edit Reminder", icon: "bell")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("checkin-settings-link")
                .disabled(store.readUnavailable)
            }

            Text(referenceDate, format: .dateTime.month(.wide).day().weekday(.wide))
                .font(DS.Typography.sectionTitle)
            InlineCard {
                NavigationLink {
                    CheckInDayView(day: referenceDate, canReadHealth: canReadHealth, store: store,
                                   showsArchiveLink: showsArchiveLink)
                } label: {
                    CheckInLinkLabel(title: store.record(on: referenceDate) == nil ? "Check in Now" : "Check-in Record",
                                     icon: "checklist", subtitle: store.record(on: referenceDate) == nil ? evidence?.summary : store.statusSummary(on: referenceDate))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("checkin-start")
                .disabled(store.readUnavailable)
            }
            if store.readUnavailable {
                Text("Check-ins unavailable").foregroundStyle(.secondary)
                Button("Retry") {
                    Task { await store.retryRead() }
                }
                .frame(minHeight: 44)
                .accessibilityIdentifier("checkin-retry-storage")
                if store.notificationStatus != .off {
                    Button("Turn Off Reminder") {
                        Task { await store.cancelReminderWhenStorageUnavailable() }
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("checkin-cancel-unavailable-reminder")
                }
            }
            if showsArchiveLink {
                InlineCard {
                    NavigationLink {
                        BriefingArchiveView(canReadHealth: canReadHealth, showsCheckInLink: false)
                    } label: {
                        CheckInLinkLabel(title: "Past Briefings", icon: "archivebox")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("checkin-archive-link")
                }
            }
        }
        .englishNavigationTitle("Check-in Schedule")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("checkin-schedule-screen")
        .task(id: referenceDate) {
            let day = referenceDate
            evidence = nil
            await store.refreshSchedule()
            let loaded = await CheckInEvidence.load(day: day, context: context, canReadHealth: canReadHealth)
            guard !Task.isCancelled, day == referenceDate else { return }
            evidence = loaded
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { referenceDate = .now }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
            referenceDate = .now
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSSystemTimeZoneDidChange)) { _ in
            referenceDate = .now
        }
    }
}

private struct CheckInSettingsView: View {
    let store: CheckInStore
    @State private var draft: CheckInSchedule
    @State private var time: Date
    @State private var isSaving = false
    @State private var saveError = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    init(store: CheckInStore) {
        self.store = store
        let schedule = store.schedule
        _draft = State(initialValue: schedule)
        _time = State(initialValue: Calendar.current.date(from: DateComponents(hour: schedule.hour, minute: schedule.minute)) ?? .now)
    }

    private var currentDraft: CheckInSchedule {
        let components = Calendar.current.dateComponents([.hour, .minute], from: time)
        var schedule = draft
        schedule.hour = components.hour ?? schedule.hour
        schedule.minute = components.minute ?? schedule.minute
        return schedule
    }

    var body: some View {
        CheckInColumn {
            draftPreview
            StandardCard {
                Toggle("Check-in Reminder", isOn: $draft.enabled)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("checkin-enabled")
            }

            if draft.enabled {
                Text("Repeat").font(DS.Typography.sectionTitle)
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        HStack {
                            repeatButton("Daily", repetition: .daily, id: "checkin-daily")
                            repeatButton("Weekly", repetition: .weekly, id: "checkin-weekly")
                        }
                        if draft.repetition == .weekly {
                            Picker("Weekday", selection: $draft.weekday) {
                                ForEach(1...7, id: \.self) { day in
                                    Text(Calendar.current.weekdaySymbols[day - 1])
                                        .tag(day)
                                        .accessibilityIdentifier("checkin-weekday-\(day)")
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("checkin-weekday")
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text("Reminder Time").font(.subheadline.weight(.medium))
                            DatePicker("Reminder Time", selection: $time, displayedComponents: .hourAndMinute)
                                .datePickerStyle(.wheel)
                                .labelsHidden()
                                .frame(maxWidth: .infinity)
                                .accessibilityIdentifier("checkin-time")
                        }
                    }
                }
                if store.notificationsDenied {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Notifications are disabled in Settings")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("checkin-open-system-settings")
                        .disabled(CheckInStore.isUITestFixture && !CheckInStore.usesRealUITestNotifications)
                    }
                }
            }

            Text("Check-in Items").font(DS.Typography.sectionTitle)
            InlineCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Label("Today's Workouts", systemImage: "figure.walk")
                    Divider()
                    Label("Life Habits", systemImage: "checklist")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .disabled(isSaving)
        .navigationBarBackButtonHidden(isSaving)
        .englishNavigationTitle("Check-in Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button { save() } label: {
                    if isSaving { ProgressView() }
                    else { Text("Save") }
                }
                .disabled(isSaving)
                .accessibilityIdentifier("checkin-settings-save")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("checkin-settings-screen")
        .alert("Could not save check-in settings", isPresented: $saveError) {
            Button("OK", role: .cancel) {}
        }
    }

    private var draftPreview: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Label("Reminder Preview", systemImage: "bell")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                if currentDraft.enabled {
                    Text(store.notificationsDenied ? String(localized: "No notification scheduled")
                         : currentDraft.expectedNextDate()?.formatted(date: .abbreviated, time: .shortened) ?? "—")
                        .font(.title2.bold())
                    Text(currentDraft.recurrenceTitle).font(.subheadline)
                    Text(store.notificationsDenied ? String(localized: "Notifications are disabled in Settings")
                         : String(localized: "Expected after saving"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text("Reminders off").font(.title2.bold())
                    Text("Expected after saving").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("checkin-reminder-preview")
        }
    }

    private func repeatButton(_ title: LocalizedStringKey, repetition: CheckInSchedule.Repetition, id: String) -> some View {
        Button {
            draft.repetition = repetition
        } label: {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(draft.repetition == repetition ? Color.accentColor.opacity(0.16) : Color.clear,
                            in: RoundedRectangle(cornerRadius: DS.Radius.sm))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(draft.repetition == repetition ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func save() {
        do {
            try store.save(currentDraft)
            isSaving = true
            Task {
                await store.refreshSchedule(requestPermission: draft.enabled)
                isSaving = false
                dismiss()
            }
        } catch {
            saveError = true
        }
    }
}

@MainActor
struct CheckInEvidence {
    struct Habit: Identifiable {
        let id: UUID
        let title: String
        let status: String
        let completed: Bool
    }

    var workouts: [LifeJournalWorkout] = []
    var habits: [Habit] = []
    var workoutsUnavailable = false
    var healthUnavailable = false
    var habitsUnavailable = false
    let checkedAt = Date()

    var summary: String {
        if workoutsUnavailable || healthUnavailable || habitsUnavailable {
            return String(localized: "Some records could not be loaded.")
        }
        if workouts.isEmpty && habits.isEmpty {
            return String(localized: "No workout or habit records")
        }
        let workoutCount = workouts.count
        let completedCount = habits.filter(\.completed).count
        let workoutSummary = String(localized: "\(workoutCount) workouts")
        let habitLabel = String(localized: "Habits")
        return "\(workoutSummary) · \(habitLabel) \(completedCount.formatted())/\(habits.count.formatted())"
    }

    static func formattedDuration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, (0...31_622_400).contains(seconds) else { return "—" }
        return Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    static func habitRows(
        definitions: [HabitDefinition], logs: [HabitLog], workouts: [LifeJournalWorkout], day: Date
    ) -> [Habit] {
        let knownLogs = Dictionary(grouping: logs, by: { $0.habitDefinition?.id })
        let relevantHabits = definitions.filter {
            !$0.isArchived && (knownLogs[$0.id] != nil || ($0.isAutoLinked && $0.autoLinkSourceRaw == "exercise" && !workouts.isEmpty))
        }
        let model = LifeViewModel()
        model.setWorkoutDates(workouts.map(\.date))
        model.calculateProgresses(habits: relevantHabits, todayExerciseExists: !workouts.isEmpty,
                                  referenceDate: day, additionalLogs: logs)

        return model.habitProgresses.map { progress in
            let dailyLogs = HabitLogResolution.resolve(knownLogs[progress.id, default: []], habitID: progress.id)
            let status: String
            if progress.isCompleted {
                status = String(localized: "Done")
            } else if dailyLogs.contains(where: HabitLogResolution.isExplicitlyNotDone) {
                status = String(localized: "Did not do")
            } else if progress.isCycleBased, dailyLogs.contains(where: { HabitLogResolution.action(for: $0) == .skip }) {
                status = String(localized: "Skipped")
            } else if progress.isCycleBased, dailyLogs.contains(where: { HabitLogResolution.action(for: $0) == .snooze }) {
                status = String(localized: "Snoozed")
            } else if progress.todayValue.isFinite, progress.todayValue > 0, progress.goalValue.isFinite, progress.goalValue > 0 {
                let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...2))
                status = "\(progress.todayValue.formatted(format)) / \(progress.goalValue.formatted(format))"
            } else {
                status = String(localized: "Not recorded")
            }
            return .init(id: progress.id, title: progress.name, status: status, completed: progress.isCompleted)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func load(day: Date, context: ModelContext, canReadHealth: Bool) async -> Self? {
#if DEBUG
        if CheckInStore.isUITestFixture {
            let empty = ProcessInfo.processInfo.arguments.contains("--ui-briefing-checkin-empty")
            if empty { return Self() }
            return Self(
                workouts: [.init(id: "fixture", title: String(localized: "Walking"), date: day, duration: 1800, fromHealth: true)],
                habits: [.init(id: UUID(), title: String(localized: "Reading"), status: String(localized: "Done"), completed: true)]
            )
        }
#endif
        let calendar = Calendar.current
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return nil }
        let history = await TodayHistory.load(interval: interval, calendar: calendar, context: context, canReadHealth: canReadHealth)
        guard !Task.isCancelled else { return nil }

        let key = calendar.startOfDay(for: day)
        let local = history.localWorkouts[key, default: []].map {
            LifeJournalWorkout(id: $0.id.uuidString,
                               title: WorkoutActivityType.localizedDisplayName(forStoredTitle: $0.exerciseType) ?? $0.exerciseType,
                               date: $0.date, duration: $0.duration, fromHealth: false)
        }
        let external = history.healthWorkouts[key, default: []].map {
            LifeJournalWorkout(id: $0.id, title: $0.activityType.displayName, date: $0.date, duration: $0.duration, fromHealth: true)
        }
        var result = Self(workouts: (local + external).sorted { $0.date > $1.date },
                          workoutsUnavailable: history.workoutsUnavailable, healthUnavailable: history.healthUnavailable)
        do {
            let start = interval.start
            let end = interval.end
            let logs = try context.fetch(FetchDescriptor<HabitLog>(predicate: #Predicate { $0.date >= start && $0.date < end }))
            let definitions = try context.fetch(FetchDescriptor<HabitDefinition>(predicate: #Predicate { !$0.isArchived && $0.createdAt < end }))
            result.habits = habitRows(definitions: definitions, logs: logs, workouts: result.workouts, day: day)
        } catch {
            result.habitsUnavailable = true
        }
        return result
    }
}

private struct CheckInDayView: View {
    let day: Date
    let canReadHealth: Bool
    let store: CheckInStore
    let showsArchiveLink: Bool
    private let editingRecord: CheckInRecord?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var evidence: CheckInEvidence?
    @State private var answer: CheckInAnswer?
    @State private var saveError = false

    init(day: Date, canReadHealth: Bool, store: CheckInStore, showsArchiveLink: Bool,
         editingRecord: CheckInRecord? = nil) {
        self.day = day
        self.canReadHealth = canReadHealth
        self.store = store
        self.showsArchiveLink = showsArchiveLink
        self.editingRecord = editingRecord
        _answer = State(initialValue: editingRecord?.answer)
    }

    private var record: CheckInRecord? { store.record(on: day) }
    private var showsResult: Bool { record != nil && editingRecord == nil }

    private var navigationTitle: String {
        if showsResult { return "Check-in Record" }
        if editingRecord?.status == .completed { return "Edit Reflection" }
        return "Today's Check-in"
    }

    var body: some View {
        CheckInColumn {
            if showsResult, let record {
                result(record)
            } else {
                entry
            }
        }
        .englishNavigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !showsResult {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(status: .completed) }
                        .accessibilityIdentifier("checkin-save")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(showsResult ? "checkin-result-screen" : "checkin-screen")
        .task(id: day) {
            evidence = nil
            let loaded = await CheckInEvidence.load(day: day, context: context, canReadHealth: canReadHealth)
            guard !Task.isCancelled else { return }
            evidence = loaded
        }
        .alert("Could not save check-in", isPresented: $saveError) {
            Button("OK", role: .cancel) {}
        }
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text(day, format: .dateTime.month(.wide).day().weekday(.wide))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Workouts and Habits").font(.title2.bold())
                    if let checkedAt = evidence?.checkedAt {
                        let time = checkedAt.formatted(date: .omitted, time: .shortened)
                        Text("Checked at \(time)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let evidence {
                evidenceCards(evidence)
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
            Text("How was your day?").font(DS.Typography.sectionTitle)
            StandardCard {
                VStack(spacing: DS.Spacing.xs) {
                    ForEach(CheckInAnswer.allCases, id: \.self) { choice in
                        Button {
                            answer = answer == choice ? nil : choice
                        } label: {
                            HStack(spacing: DS.Spacing.md) {
                                Image(systemName: answer == choice ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(answer == choice ? Color.accentColor : Color.secondary)
                                    .accessibilityHidden(true)
                                Text(choice.title)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("checkin-answer-\(choice.rawValue)")
                        .accessibilityAddTraits(answer == choice ? .isSelected : [])
                    }
                    if record == nil {
                        Divider()
                        Button { save(status: .skipped) } label: {
                            Label("Skip Today", systemImage: "arrow.turn.down.right")
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .font(.subheadline)
                        .foregroundStyle(.tint)
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("checkin-skip")
                    }
                }
            }
            Text("Reflection is optional. Your workout and habit records stay separate.")
                .font(.subheadline).foregroundStyle(.secondary)
        }
    }

    private func evidenceCards(_ evidence: CheckInEvidence) -> some View {
        VStack(spacing: DS.Spacing.md) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Label("Today's Workouts", systemImage: "figure.walk").font(.headline)
                    ForEach(evidence.workouts) { workout in
                        LabeledContent(workout.title) {
                            VStack(alignment: .trailing) {
                                Text(workout.date, format: .dateTime.hour().minute())
                                Text(workout.fromHealth ? String(localized: "Apple Health") : "DUNE").font(.caption)
                            }
                        }
                        Text(CheckInEvidence.formattedDuration(workout.duration))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if evidence.workoutsUnavailable {
                        Text("Some records could not be loaded.").foregroundStyle(.secondary)
                    } else if evidence.healthUnavailable {
                        Text("Health data unavailable").foregroundStyle(.secondary)
                    } else if evidence.workouts.isEmpty {
                        Text("No workout records").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("checkin-workout-records")

            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Label("Life Habits", systemImage: "checklist").font(.headline)
                    ForEach(evidence.habits) { habit in
                        LabeledContent(habit.title, value: habit.status)
                    }
                    if evidence.habitsUnavailable {
                        Text("Some records could not be loaded.").foregroundStyle(.secondary)
                    } else if evidence.habits.isEmpty {
                        Text("No habit records").foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("checkin-habit-records")
        }
    }

    private func result(_ record: CheckInRecord) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            StandardCard {
                VStack(spacing: DS.Spacing.md) {
                    Text(day, format: .dateTime.month(.wide).day().weekday(.wide))
                        .font(.subheadline)
                    Image(systemName: record.status == .completed ? "checkmark.circle.fill" : "arrow.turn.down.right")
                        .font(.system(size: 52))
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                    Text(record.status == .completed ? String(localized: "Check-in completed") : String(localized: "Skipped today"))
                        .font(.title.bold())
                        .accessibilityIdentifier("checkin-result-status")
                    Text(record.answer?.title ?? String(localized: "No reflection"))
                        .font(.headline)
                        .accessibilityIdentifier("checkin-result-answer")
                    Text(record.savedAt, format: .dateTime.month().day().hour().minute())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
            }
            InlineCard {
                NavigationLink {
                    CheckInDayView(day: day, canReadHealth: canReadHealth, store: store,
                                   showsArchiveLink: showsArchiveLink, editingRecord: record)
                } label: {
                    CheckInLinkLabel(title: record.status == .skipped ? "Check in Again" : "Edit Reflection", icon: "square.and.pencil")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("checkin-edit")
            }
            CheckInNextNotificationCard(store: store)
            if case .scheduled(let next) = store.notificationStatus,
               Calendar.current.isDate(next, inSameDayAs: day) {
                Text("Today's reminder may still arrive.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            InlineCard {
                NavigationLink {
                    CheckInSettingsView(store: store)
                } label: {
                    CheckInLinkLabel(title: "Edit Reminder", icon: "bell")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("checkin-result-settings-link")
            }
            if showsArchiveLink {
                InlineCard {
                    NavigationLink {
                        BriefingArchiveView(canReadHealth: canReadHealth, showsCheckInLink: false)
                    } label: {
                        CheckInLinkLabel(title: "Past Briefings", icon: "archivebox")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("checkin-result-archive-link")
                }
            }
        }
    }

    private func save(status: CheckInRecord.Status) {
        do {
            try store.saveRecord(on: day, status: status, answer: answer)
            if editingRecord != nil { dismiss() }
        } catch {
            saveError = true
        }
    }

}
