import OSLog
import SwiftData
import SwiftUI

struct HabitComparisonView: View {
    let habits: [HabitDefinition]
    let logs: [HabitLog]
    let canReadSleep: Bool
    let recordRevision: Int
    let measurementRevision: Int

    @State private var habitID: UUID?
    @State private var metricChoice: HabitComparison.Metric?
    @State private var options: RecordedOptions?
    @Environment(\.calendar) private var calendar

    private struct RecordedOptions {
        let revision: Int
        let habitIDs: Set<UUID>
    }

    var body: some View {
        let availableHabits = habits.filter { options?.habitIDs.contains($0.id) == true }
        let selectedHabit = availableHabits.first { $0.id == habitID } ?? availableHabits.first
        let sleepAvailable = HabitComparisonRecords.sleepIsAvailable(canReadSleep: canReadSleep)
        let metric = sleepAvailable ? (metricChoice ?? .sleep) : .condition
        List {
            if let selectedHabit {
                Section {
                    Picker("Habit", selection: Binding(
                        get: { selectedHabit.id },
                        set: { habitID = $0 }
                    )) {
                        ForEach(availableHabits, id: \.id) { habit in
                            Text(habit.name)
                                .accessibilityIdentifier("life-comparison-habit-option-\(habit.id.uuidString)")
                                .tag(habit.id)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("life-comparison-habit")
                } header: {
                    Text("Habit")
                } footer: {
                    Text("Choose a habit that you can mark as done or did not do.")
                }
                Section {
                    ForEach(HabitComparison.Metric.allCases) { option in
                        Button {
                            metricChoice = option
                        } label: {
                            HStack {
                                Text(option.title)
                                Spacer(minLength: DS.Spacing.sm)
                                if metric == option {
                                    Image(systemName: "checkmark").accessibilityHidden(true)
                                }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(option == .sleep && !sleepAvailable)
                        .accessibilityAddTraits(metric == option ? .isSelected : [])
                        .accessibilityIdentifier("life-comparison-metric-\(option.rawValue)")
                    }
                } header: {
                    Text("Comparison metric")
                } footer: {
                    if !sleepAvailable {
                        Text("Sleep measurements aren’t available right now.")
                    }
                }
                Section {
                    NavigationLink {
                        HabitComparisonResultView(
                            habit: selectedHabit, logs: logs, metric: metric, canReadSleep: canReadSleep,
                            recordRevision: recordRevision, measurementRevision: measurementRevision
                        )
                    } label: {
                        Text("View comparison").frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("life-comparison-view-result")
                } header: {
                    Text("Last 60 days")
                } footer: {
                    Text("The comparison needs at least 5 days with a measurement in each group.")
                }
            } else if options == nil {
                ProgressView()
            } else {
                Text("Record a check-off habit to compare it with the next day’s sleep or condition.")
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background { DetailWaveBackground() }
        .accessibilityIdentifier("life-comparison-settings")
        .englishNavigationTitle("Habit Comparison")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: recordRevision) { loadOptions() }
    }

    private func loadOptions() {
        guard options?.revision != recordRevision,
              let window = HabitComparison.Window(referenceDate: Date(), calendar: calendar) else { return }
        let today = calendar.startOfDay(for: window.referenceDate)
        let recentLogs = logs.filter { $0.date >= window.firstHabitDay && $0.date < today }
        let byHabit = Dictionary(grouping: recentLogs) { $0.habitDefinition?.id }
        let recorded = habits.filter { habit in
            habit.habitType == .check && habit.frequency.intervalDays == nil
                && !HabitLogResolution.comparisonDays(for: habit, queryLogs: byHabit[habit.id] ?? [], window: window).isEmpty
        }
        options = RecordedOptions(revision: recordRevision, habitIDs: Set(recorded.map(\.id)))
    }
}

private struct HabitComparisonResultView: View {
    let habit: HabitDefinition
    let logs: [HabitLog]
    let metric: HabitComparison.Metric
    let canReadSleep: Bool
    let recordRevision: Int
    let measurementRevision: Int

    @Environment(\.modelContext) private var context
    @Environment(\.calendar) private var calendar
    @Environment(\.appTheme) private var theme
    @State private var state: LoadState = .loading
    @State private var attempt = 0

    private struct LoadRequest: Equatable {
        let recordRevision: Int
        let measurementRevision: Int
        let attempt: Int
        let canReadSleep: Bool
    }

    private enum LoadState {
        case loading
        case failed
        case loaded(HabitComparison.Result)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(metric.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                    Text(habit.name)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("life-comparison-result-habit")
                }
                switch state {
                case .loading:
                    ProgressView("Loading comparison…")
                case .failed:
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("The measurements couldn’t be loaded.")
                            Button("Try Again") { attempt += 1 }
                                .frame(minHeight: 44)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                case .loaded(let result):
                    resultContent(result)
                }
            }
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .padding(DS.Spacing.lg)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Comparison")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: LoadRequest(
            recordRevision: recordRevision, measurementRevision: measurementRevision,
            attempt: attempt, canReadSleep: canReadSleep
        )) { await load() }
    }

    private func load() async {
        state = .loading
        guard let window = HabitComparison.Window(referenceDate: Date(), calendar: calendar) else {
            state = .failed
            return
        }
        do {
            let measurements = try await HabitComparisonRecords.measurements(
                for: metric, window: window, container: context.container, canReadSleep: canReadSleep
            )
            try Task.checkCancellation()
            let days = HabitLogResolution.comparisonDays(for: habit, queryLogs: logs, window: window)
            state = .loaded(window.compare(habits: days, measurements: measurements, metric: metric))
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            AppLogger.data.error("[HabitComparison] Could not load measurements: \(error.localizedDescription, privacy: .private)")
            state = .failed
        }
    }

    @ViewBuilder
    private func resultContent(_ result: HabitComparison.Result) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                if result.summary == nil {
                    Text("More paired days needed")
                        .font(.headline).accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("life-comparison-insufficient")
                }
                group(.done, count: result.doneCount, average: result.summary?.doneAverage)
                Divider()
                group(.notDone, count: result.notDoneCount, average: result.summary?.notDoneAverage)
                if result.summary == nil {
                    Text("The comparison needs at least 5 days with a measurement in each group.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        if let summary = result.summary {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Average difference").font(.headline)
                    Text(metric.formatted(abs(summary.difference)))
                        .font(DS.Typography.cardScore)
                        .monospacedDigit()
                        .accessibilityIdentifier("life-comparison-difference")
                    Text(differenceDescription(summary.difference))
                        .font(.subheadline)
                    Text("Observed together in the last 60 days.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            NavigationLink {
                HabitComparisonEvidenceView(habit: habit, metric: metric, pairs: result.pairs)
            } label: {
                CardNavigationHeader(minimumHeight: 44) {
                    Label("View compared dates", systemImage: "calendar")
                }
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("life-comparison-view-dates")
        }
    }

    private func group(_ habitState: HabitComparison.HabitState, count: Int, average: Double?) -> some View {
        let identifier = habitState == .done ? "done" : "not-done"
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            let title: LocalizedStringKey = habitState == .done ? "Days you did the habit" : "Days you didn’t do the habit"
            Text(title).font(.subheadline.weight(.semibold))
            Text("\(count) paired days")
                .monospacedDigit()
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("life-comparison-count-\(identifier)")
            if let average {
                Text(metric.formatted(average))
                    .font(.title3.bold()).monospacedDigit()
                    .accessibilityLabel("Average \(metric.formatted(average))")
                    .accessibilityIdentifier("life-comparison-average-\(identifier)")
                ProgressView(value: average, total: metric.maximum)
                    .tint(theme.accentColor)
                    .accessibilityHidden(true)
            }
        }
    }

    private func differenceDescription(_ difference: Double) -> LocalizedStringKey {
        let scale: Double = metric == .sleep ? 1 : 10
        let rounded = (difference * scale).rounded()
        if rounded > 0 { return "Higher after doing the habit" }
        if rounded < 0 { return "Lower after doing the habit" }
        return "About the same in both groups"
    }
}

private struct HabitComparisonEvidenceView: View {
    let habit: HabitDefinition
    let metric: HabitComparison.Metric
    let pairs: [HabitComparison.Pair]

    var body: some View {
        List {
            Section {
                ForEach(pairs) { pair in
                    NavigationLink {
                        HabitComparisonPairView(habit: habit, metric: metric, pair: pair)
                    } label: {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text(pair.outcomeDay, format: .dateTime.year().month(.abbreviated).day())
                                .font(.headline)
                            Text(metric.formatted(pair.measurement.value))
                            Text("Habit on \(pair.habit.day.formatted(.dateTime.month(.abbreviated).day()))")
                                .font(.footnote).foregroundStyle(.secondary)
                            Text(pair.habit.state.title)
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, DS.Spacing.xs)
                    }
                    .accessibilityIdentifier("life-comparison-pair")
                }
            } header: {
                Text(metric.dateTitle)
            } footer: {
                Text("Each date pairs a measurement with a confirmed habit record from the day before.")
            }
        }
        .scrollContentBackground(.hidden)
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Compared Dates")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct HabitComparisonPairView: View {
    let habit: HabitDefinition
    let metric: HabitComparison.Metric
    let pair: HabitComparison.Pair

    @Environment(\.calendar) private var calendar

    var body: some View {
        List {
            Section("Habit record") {
                Text(pair.habit.day, format: .dateTime.year().month(.wide).day())
                    .accessibilityIdentifier("life-comparison-habit-date")
                Text(habit.name)
                Text(pair.habit.state.title)
            }
            Section {
                Text(pair.outcomeDay, format: .dateTime.year().month(.wide).day())
                    .accessibilityIdentifier("life-comparison-outcome-date")
                Text(metric.formatted(pair.measurement.value))
                    .accessibilityIdentifier("life-comparison-outcome-value")
                if calendar.isDate(pair.measurement.date, inSameDayAs: pair.outcomeDay) {
                    Text(pair.measurement.date, format: .dateTime.hour().minute())
                } else {
                    Text(pair.measurement.date, format: .dateTime.month(.abbreviated).day().hour().minute())
                }
                Text(metric.sourceTitle).foregroundStyle(.secondary)
            } header: {
                Text(metric.title)
            }
        }
        .scrollContentBackground(.hidden)
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Compared Records")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private extension HabitComparison.Metric {
    var title: LocalizedStringKey {
        switch self {
        case .sleep: "Next-day sleep"
        case .condition: "Next-day condition"
        }
    }

    var dateTitle: LocalizedStringKey {
        switch self {
        case .sleep: "Wake date"
        case .condition: "Measurement date"
        }
    }

    var sourceTitle: LocalizedStringKey {
        switch self {
        case .sleep: "Apple Health"
        case .condition: "Hourly snapshot"
        }
    }

    func formatted(_ value: Double) -> String {
        switch self {
        case .sleep:
            Duration.seconds(value.rounded() * 60)
                .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        case .condition:
            String(localized: "\(value.formatted(.number.precision(.fractionLength(0...1)))) pts")
        }
    }
}

private extension HabitComparison.HabitState {
    var title: LocalizedStringKey {
        switch self {
        case .done: "Done"
        case .notDone: "Did not do"
        }
    }
}
