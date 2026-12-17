import SwiftData
import SwiftUI

struct QuickActionsRow: View {
    struct Action: Identifiable {
        let id: String
        let icon: String
        let label: String
        let color: Color
        var accessibilityValue: String = ""
        var enabled = true
        let run: () -> Void
    }

    let actions: [Action]
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) { buttons }
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DS.Spacing.sm) { buttons }
                        .padding(.horizontal, DS.Spacing.xs)
                }
            }
        }
        .accessibilityIdentifier("dashboard-quick-actions")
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
    @Environment(\.modelContext) private var context
    @Environment(\.appTheme) private var theme
    @Query(filter: #Predicate<HabitDefinition> { !$0.isArchived }, sort: \HabitDefinition.sortOrder)
    private var habits: [HabitDefinition]
    @Query private var dayLogs: [HabitLog]
    @State private var selection: Selection?
    @State private var receipt: LifeQuickRecordReceipt?
    @State private var viewModel = LifeViewModel()

    private struct Selection: Identifiable {
        let habit: HabitDefinition
        let day: Date
        var id: UUID { habit.id }
    }

    init(day: Date, showHeading: Bool = false, dashboardActions: [QuickActionsRow.Action] = [], openLife: @escaping (Bool) -> Void) {
        self.day = Calendar.current.startOfDay(for: day)
        self.showHeading = showHeading
        self.dashboardActions = dashboardActions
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
            QuickActionsRow(actions: dashboardActions + journalActions)
            if let receipt, receipt.originDay == day,
               let habit = habits.first(where: { $0.id == receipt.habitID }),
               LifeJournalPins.isEligible(habit) {
                receipt.label(isToday: true) { open(habit, on: receipt.day) }
            }
        }
        .sheet(item: $selection) { selection in
            LifeQuickRecordSheet(habit: selection.habit, additionalLogs: dayLogs, initialDate: selection.day) { date, value, notDone in
                save(selection.habit, on: date, value: value, notDone: notDone)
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

    private func save(_ habit: HabitDefinition, on date: Date, value: Double, notDone: Bool) -> Bool {
        guard LifeJournalPins.isEligible(habit),
              let change = viewModel.prepareLogReplacement(
                for: habit, value: value, date: date,
                isPastEntry: !Calendar.current.isDateInToday(date), additionalLogs: dayLogs, explicitNotDone: notDone
              ) else { return false }
        defer { viewModel.didFinishSaving() }
        guard LifeHabitLogSync.persist(change, to: habit, in: context) else { return false }
        viewModel.refreshReminderSchedule(for: habit)
        receipt = LifeQuickRecordReceipt(habit: habit, originDay: day, day: date, value: value, explicitNotDone: notDone)
        return true
    }
}
