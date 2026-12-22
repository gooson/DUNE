import SwiftUI

struct LifeJournalWorkout: Identifiable {
    let id: String
    let title: String
    let date: Date
    let duration: TimeInterval
    let fromHealth: Bool
}

enum LifeJournalPins {
    static let key = "life.journal.pinnedHabitIDs"

    static func ids(_ raw: String) -> Set<UUID> {
        Set(raw.split(separator: ",").compactMap { UUID(uuidString: String($0)) })
    }

    static func isEligible(_ habit: HabitDefinition) -> Bool {
        !habit.isArchived && !habit.isAutoLinked && habit.frequency.intervalDays == nil
    }
}

/// Selected-day journal for pinned manual habits and read-only workout sources.
struct LifeJournalSection: View {
    let habits: [HabitDefinition]
    let logs: [HabitLog]
    let workoutsByDay: [Date: [LifeJournalWorkout]]
    let healthStateForDate: (Date) -> LifeHealthKitWorkouts.ReadState
    @Binding var isSelectingPins: Bool
    let receipt: LifeQuickRecordReceipt?
    let onRecord: (HabitDefinition, Date) -> Void
    let onRepeatDuration: (HabitDefinition, Date, Double) -> Void
    let onOpenReceipt: (LifeQuickRecordReceipt) -> Void

    @AppStorage(LifeJournalPins.key) private var pinnedHabitIDs = ""
    @AppStorage(LifeDurationRecentInput.key) private var recentDurationAdditions = Data()
    @State private var selectedDate = Calendar.current.startOfDay(for: Date())
    @State private var draftPinnedIDs = Set<UUID>()

    private var eligibleHabits: [HabitDefinition] {
        habits.filter { LifeJournalPins.isEligible($0) }
    }

    private var pinnedIDs: Set<UUID> {
        LifeJournalPins.ids(pinnedHabitIDs)
    }

    private var pinnedHabits: [HabitDefinition] {
        eligibleHabits.filter { pinnedIDs.contains($0.id) }
    }

    private var durationHabit: HabitDefinition? {
        pinnedHabits.first { $0.habitType == .duration }
    }

    private var otherPinnedHabits: [HabitDefinition] {
        pinnedHabits.filter { $0.id != durationHabit?.id }
    }

    private var latestDate: Date { Calendar.current.startOfDay(for: Date()) }
    private var earliestDate: Date {
        Calendar.current.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? .distantPast
    }

    private var workoutsForSelectedDay: [LifeJournalWorkout] {
        workoutsByDay[Calendar.current.startOfDay(for: selectedDate)] ?? []
    }

    var body: some View {
        let dayLogs = selectedDayLogsByHabit
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                Text("Quick Journal")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("life-journal-heading")
                Spacer(minLength: DS.Spacing.sm)
                Button("Pins") { isSelectingPins = true }
                    .font(.subheadline.weight(.semibold))
                    .padding(.vertical, DS.Spacing.sm)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("life-journal-pins")
            }

            DatePicker("Date", selection: $selectedDate, in: earliestDate...latestDate, displayedComponents: .date)
                .datePickerStyle(.compact)
                .accessibilityIdentifier("life-journal-date")

            LifeIntakeSection(selectedDate: $selectedDate) {
                durationCard
            }
            LifeMealSection(selectedDate: $selectedDate)

            if pinnedHabits.isEmpty {
                Text("Pin a habit to record it here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("life-journal-no-pins")
            } else if !otherPinnedHabits.isEmpty {
                VStack(spacing: 0) {
                    ForEach(otherPinnedHabits, id: \.id) { habit in
                        quickRow(for: habit, logs: dayLogs[habit.id] ?? [])
                        if habit.id != otherPinnedHabits.last?.id { Divider() }
                    }
                }
                .padding(.horizontal, DS.Spacing.lg)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
            }

            if let receipt, Calendar.current.isDate(selectedDate, inSameDayAs: receipt.originDay),
               let habit = eligibleHabits.first(where: { $0.id == receipt.habitID }),
               receipt.matches(habit, including: logs) {
                receipt.label(for: habit) { onOpenReceipt(receipt) }
            }
            automaticRecords
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $isSelectingPins) {
            pinSelector.onAppear { draftPinnedIDs = pinnedIDs }
        }
    }

    @ViewBuilder
    private var durationCard: some View {
        if let habit = durationHabit {
            let values = durationValues(for: habit)
            let isBeforeStart = selectedDate < Calendar.current.startOfDay(for: habit.createdAt)
            let record = { if !isBeforeStart { onRecord(habit, selectedDate) } }
            let recentAmount = LifeDurationRecentInput.amount(for: habit.id, in: recentDurationAdditions)
            LifeJournalMetricCard(
                color: habit.iconCategory.themeColor, icon: habit.iconCategory.iconName,
                values: values, open: record, add: record,
                identifier: "life-journal-quick-\(habit.id.uuidString)",
                addIdentifier: "life-intake-duration-add",
                addLabel: Text("Add amount")
            ) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(habit.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(habit.iconCategory.themeColor)
                    status(for: habit, logs: selectedDayLogsByHabit[habit.id] ?? [], isBeforeStart: isBeforeStart)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                }
            } action: {
                Button {
                    if let recentAmount {
                        onRepeatDuration(habit, selectedDate, recentAmount)
                    } else {
                        record()
                    }
                } label: {
                    HStack {
                        Label(recentAmount == nil ? "Add amount" : "Confirm amount to add", systemImage: "clock")
                        Spacer(minLength: DS.Spacing.xs)
                        if let recentAmount {
                            Text(verbatim: "+ \(recentAmount.formatted(.number.precision(.fractionLength(0...2)))) \(String(localized: "min"))")
                                .monospacedDigit()
                                .foregroundStyle(habit.iconCategory.themeColor)
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("life-intake-duration-edit")
            }
            .disabled(isBeforeStart)
        } else {
            LifeJournalMetricCard(
                color: DS.Color.vitals, icon: "clock",
                values: [], open: { isSelectingPins = true }, add: { isSelectingPins = true },
                identifier: "life-intake-duration-pin", addIdentifier: "life-intake-duration-add",
                addLabel: Text("Pins")
            ) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Duration")
                        .font(.subheadline.weight(.semibold))
                    Text("—")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            } action: {
                Button("Pin a habit") { isSelectingPins = true }
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .accessibilityIdentifier("life-intake-duration-edit")
            }
        }
    }

    private func durationValues(for habit: HabitDefinition) -> [Double?] {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: selectedDate)
        let firstDay = calendar.date(byAdding: .day, value: -6, to: day) ?? day
        let start = calendar.startOfDay(for: habit.createdAt)
        let matches = (logs.filter { $0.habitDefinition?.id == habit.id } + (habit.logs ?? [])).filter {
            !$0.isAutoCompleted && $0.date >= max(start, firstDay) &&
            calendar.startOfDay(for: $0.date) <= day
        }
        let unique = Dictionary(matches.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let resolved = HabitLogResolution.resolve(Array(unique.values), habitID: habit.id)
        let grouped = Dictionary(grouping: resolved) { calendar.startOfDay(for: $0.date) }
        return (0..<7).map { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: firstDay),
                  let entries = grouped[date] else { return nil }
            if entries.contains(where: HabitLogResolution.isExplicitlyNotDone) { return 0 }
            let values = entries.map(\.value).filter { $0.isFinite && $0 > 0 }
            return values.isEmpty ? nil : values.reduce(0, +)
        }
    }

    private func quickRow(for habit: HabitDefinition, logs: [HabitLog]) -> some View {
        let isBeforeStart = selectedDate < Calendar.current.startOfDay(for: habit.createdAt)
        return Button {
            onRecord(habit, selectedDate)
        } label: {
            HStack(alignment: .center, spacing: DS.Spacing.md) {
                Image(systemName: habit.iconCategory.iconName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(habit.iconCategory.themeColor)
                    .frame(width: 32, height: 32)
                    .background(habit.iconCategory.themeColor.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                    .accessibilityHidden(true)
                Text(habit.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                status(for: habit, logs: logs, isBeforeStart: isBeforeStart)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, DS.Spacing.md)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isBeforeStart)
        .accessibilityIdentifier("life-journal-quick-\(habit.id.uuidString)")
    }

    @ViewBuilder
    private func status(for habit: HabitDefinition, logs: [HabitLog], isBeforeStart: Bool) -> some View {
        if isBeforeStart {
            Text("Before start")
        } else {
            if logs.contains(where: HabitLogResolution.isExplicitlyNotDone) {
                Text("Did not do")
            } else if logs.contains(where: { $0.value > 0 }) {
                if habit.habitType == .check {
                    Text("Done")
                } else {
                    let total = logs.reduce(0) { $0 + $1.value }
                    HStack(spacing: DS.Spacing.xs) {
                        Text(total, format: .number.precision(.fractionLength(0...2)))
                        if habit.habitType == .duration {
                            Text("min")
                        } else if let unit = habit.goalUnit, !unit.isEmpty {
                            Text(unit)
                        }
                    }
                }
            } else {
                Text("Not recorded")
            }
        }
    }

    private var selectedDayLogsByHabit: [UUID: [HabitLog]] {
        let calendar = Calendar.current
        let pinned = pinnedHabits
        guard !pinned.isEmpty else { return [:] }
        let activeIDs = Set(pinned.map(\.id))
        var grouped: [UUID: [HabitLog]] = [:]
        for log in logs where !log.isAutoCompleted && calendar.isDate(log.date, inSameDayAs: selectedDate) {
            guard let habitID = log.habitDefinition?.id, activeIDs.contains(habitID) else { continue }
            grouped[habitID, default: []].append(log)
        }
        for habit in pinned {
            let related = (habit.logs ?? []).filter {
                !$0.isAutoCompleted && calendar.isDate($0.date, inSameDayAs: selectedDate)
            }
            grouped[habit.id, default: []].append(contentsOf: related)
        }
        return Dictionary(uniqueKeysWithValues: grouped.map { habitID, dayLogs in
            let unique = Dictionary(dayLogs.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
            let resolved = HabitLogResolution.resolve(Array(unique.values), habitID: habitID)
                .filter { !HabitLogResolution.isZeroTombstone($0) }
            return (habitID, resolved)
        })
    }

    private var automaticRecords: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Automatic records")
                .font(.headline)
            if !workoutsForSelectedDay.isEmpty {
                ForEach(workoutsForSelectedDay) { workout in
                    HStack(alignment: .top, spacing: DS.Spacing.md) {
                        Image(systemName: "figure.run")
                            .foregroundStyle(DS.Color.activity)
                            .frame(width: 32, height: 32)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text(workout.title)
                                .font(.subheadline.weight(.medium))
                                .fixedSize(horizontal: false, vertical: true)
                            ViewThatFits(in: .horizontal) {
                                workoutMetadata(workout)
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(workout.date, format: .dateTime.hour().minute())
                                    Text(durationText(workout.duration))
                                    Text(workout.fromHealth ? "Apple Health" : "DUNE")
                                }
                            }
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(DS.Spacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("life-journal-workout-\(workout.id)")
                }
            }
            let healthState = healthStateForDate(selectedDate)
            if workoutsForSelectedDay.isEmpty || healthState != .loaded {
                Group {
                    switch healthState {
                    case .checking:
                        Text("Checking Apple Health workouts…")
                    case .unavailable:
                        Text("Apple Health workouts unavailable")
                    case .outsideHistory:
                        Text("Apple Health history not loaded for this date")
                    case .loaded:
                        Text("No workouts recorded for this date.")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("life-journal-no-workout")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("life-journal-auto")
    }

    private func workoutMetadata(_ workout: LifeJournalWorkout) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Text(workout.date, format: .dateTime.hour().minute())
            Text(durationText(workout.duration))
            Text(workout.fromHealth ? "Apple Health" : "DUNE")
        }
    }

    private func durationText(_ duration: TimeInterval) -> String {
        guard duration.isFinite, duration >= 0 else { return "—" }
        return Measurement(value: duration / 60, unit: UnitDuration.minutes)
            .formatted()
    }

    private var pinSelector: some View {
        NavigationStack {
            List {
                if eligibleHabits.isEmpty {
                    Text("No manual habits available to pin.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(eligibleHabits, id: \.id) { habit in
                        Toggle(habit.name, isOn: Binding(
                            get: { draftPinnedIDs.contains(habit.id) },
                            set: { isPinned in
                                if isPinned { draftPinnedIDs.insert(habit.id) }
                                else { draftPinnedIDs.remove(habit.id) }
                            }
                        ))
                        .accessibilityIdentifier("life-journal-pin-\(habit.id.uuidString)")
                    }
                }
            }
            .englishNavigationTitle("Pinned Habits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { isSelectingPins = false }
                        .accessibilityIdentifier("life-journal-pins-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        pinnedHabitIDs = draftPinnedIDs.map(\.uuidString).sorted().joined(separator: ",")
                        isSelectingPins = false
                    }
                    .accessibilityIdentifier("life-journal-pins-save")
                }
            }
        }
    }
}
