import SwiftData
import SwiftUI

struct QuickActionsRow: View {
    struct Action: Identifiable {
        let id: String
        let icon: String
        let label: String
        let color: Color
        var accessibilityValue: String = ""
        var accessibilityHint: String = ""
        var enabled = true
        let run: () -> Void
    }

    let actions: [Action]
    let identifier: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) { buttons }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                FlowLayout(spacing: DS.Spacing.sm) { buttons }
                    .padding(.horizontal, DS.Spacing.xs)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var buttons: some View {
        ForEach(actions) { action in
            Button(action: action.run) {
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: action.icon)
                        .font(.subheadline)
                        .foregroundStyle(action.color)
                        .accessibilityHidden(true)
                    Text(action.label)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: dynamicTypeSize.isAccessibilitySize ? nil : 228)
                }
                .padding(.horizontal, DS.Spacing.md)
                .padding(.vertical, DS.Spacing.sm)
                .background(.ultraThinMaterial, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!action.enabled)
            .accessibilityValue(action.accessibilityValue)
            .accessibilityHint(action.accessibilityHint)
            .accessibilityIdentifier(action.id)
        }
    }
}

/// Today owns the presentation. The selected day and the habit travel together
/// so opening a record never changes either tab's date.
struct TodayLifeQuickActions: View {
    let day: Date
    let showHeading: Bool
    let dashboardActions: [QuickActionsRow.Action]
    let openLife: (Bool) -> Void

    @AppStorage(LifeJournalPins.key) private var storedPins = ""
    @Environment(\.appTheme) private var theme
    @Query(filter: #Predicate<HabitDefinition> { !$0.isArchived }, sort: \HabitDefinition.sortOrder)
    private var habits: [HabitDefinition]
    @Query private var dayLogs: [HabitLog]
    @State private var selection: Selection?
    @Binding private var receipt: LifeQuickRecordReceipt?

    private struct Selection: Identifiable {
        let habit: HabitDefinition
        let day: Date
        var id: UUID { habit.id }
    }

    init(
        day: Date,
        showHeading: Bool = false,
        dashboardActions: [QuickActionsRow.Action] = [],
        receipt: Binding<LifeQuickRecordReceipt?>,
        openLife: @escaping (Bool) -> Void
    ) {
        self.day = Calendar.current.startOfDay(for: day)
        self.showHeading = showHeading
        self.dashboardActions = dashboardActions
        _receipt = receipt
        self.openLife = openLife
        let start = self.day
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? start
        _dayLogs = Query(filter: #Predicate<HabitLog> { $0.date >= start && $0.date < end && !$0.isAutoCompleted })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if showHeading {
                Text("Quick Journal")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
            }
            QuickActionsRow(
                actions: dashboardActions + journalActions,
                identifier: dashboardActions.isEmpty ? "dashboard-quick-journal-actions" : "dashboard-quick-actions"
            )
            if let receipt, receipt.originDay == day,
               let habit = habits.first(where: { $0.id == receipt.habitID }),
               LifeJournalPins.isEligible(habit), receipt.matches(habit, including: dayLogs) {
                receipt.label(for: habit, isToday: true) { open(habit, on: receipt.day) }
            }
        }
        .sheet(item: $selection) { selection in
            TodayHabitRecordEditor(habit: selection.habit, initialDate: selection.day) { date, value, notDone in
                receipt = LifeQuickRecordReceipt(
                    habit: selection.habit, originDay: day, day: date, value: value, explicitNotDone: notDone
                )
            }
        }
    }

    private var journalActions: [QuickActionsRow.Action] {
        let eligible = habits.filter { LifeJournalPins.isEligible($0) }
        let ids = LifeJournalPins.ids(storedPins)
        let pinned = eligible.filter { ids.contains($0.id) }
        guard !pinned.isEmpty else {
            let canPin = !eligible.isEmpty
            return [QuickActionsRow.Action(
                id: canPin ? "dashboard-quick-action-pin-habits" : "dashboard-quick-action-new-habit",
                icon: canPin ? "pin.fill" : "plus",
                label: canPin ? String(localized: "Pin habits") : String(localized: "New Habit"),
                color: theme.accentColor,
                run: { openLife(canPin) }
            )]
        }

        return pinned.map { habit in
            let enabled = Calendar.current.startOfDay(for: habit.createdAt) <= day
            let logs = LifeQuickRecordSheet.manualLogs(for: habit, including: dayLogs, on: day)
            let value = logs.reduce(0) { $0 + $1.value }
            let notDone = logs.contains(where: HabitLogResolution.isExplicitlyNotDone)
            let status = enabled
                ? LifeQuickRecordSheet.valueLabel(for: habit, value: value, explicitNotDone: notDone)
                : String(localized: "Before start")
            let date = day.formatted(.dateTime.month().day())
            return QuickActionsRow.Action(
                id: "dashboard-quick-action-habit-\(habit.id.uuidString)",
                icon: habit.iconCategory.iconName,
                label: habit.name,
                color: habit.iconCategory.themeColor(for: theme),
                accessibilityValue: "\(date), \(status)",
                accessibilityHint: String(localized: "Open record"),
                enabled: enabled,
                run: { open(habit, on: day) }
            )
        }
    }

    private func open(_ habit: HabitDefinition, on date: Date) {
        let calendar = Calendar.current
        guard selection == nil, LifeJournalPins.isEligible(habit),
              date >= calendar.startOfDay(for: habit.createdAt),
              date <= calendar.startOfDay(for: Date()) else { return }
        selection = Selection(habit: habit, day: date)
    }

}

private struct TodayHabitRecordEditor: View {
    let habit: HabitDefinition
    let initialDate: Date
    let onSaved: (Date, Double, Bool) -> Void

    @Environment(\.modelContext) private var context
    @Query private var logs: [HabitLog]
    @State private var viewModel = LifeViewModel()

    init(habit: HabitDefinition, initialDate: Date, onSaved: @escaping (Date, Double, Bool) -> Void) {
        self.habit = habit
        self.initialDate = initialDate
        self.onSaved = onSaved
        let id = habit.id
        _logs = Query(filter: #Predicate<HabitLog> { $0.habitDefinition?.id == id && !$0.isAutoCompleted })
    }

    var body: some View {
        LifeQuickRecordSheet(habit: habit, additionalLogs: logs, initialDate: initialDate, onSave: save)
    }

    private func save(date: Date, value: Double, notDone: Bool) -> Bool {
        guard LifeJournalPins.isEligible(habit),
              let change = viewModel.prepareLogReplacement(
                for: habit, value: value, date: date,
                isPastEntry: !Calendar.current.isDateInToday(date), additionalLogs: logs, explicitNotDone: notDone
              ) else { return false }
        defer { viewModel.didFinishSaving() }
        let replacedIDs = Set(change.existingLogs.map(\.id))
        let remainingLogs = logs.filter { !replacedIDs.contains($0.id) }
        guard LifeHabitLogSync.persist(change, to: habit, in: context) else { return false }
        viewModel.refreshReminderSchedule(for: habit, additionalLogs: remainingLogs)
        onSaved(date, value, notDone)
        return true
    }
}
