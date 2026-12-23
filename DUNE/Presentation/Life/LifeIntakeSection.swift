import SwiftUI
import UIKit

/// The selected-day intake ledger is separate from the existing water habit.
@MainActor
struct LifeIntakeSection: View {
    @Binding var selectedDate: Date

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var store = IntakePhoneStore.shared
    @State private var page: Page?
    @State private var returnTrend: IntakeKind?
    @State private var trendRange = 7
    @State private var trendEnd = Calendar.current.startOfDay(for: Date())
    @State private var waterGoalInput = ""
    @State private var caffeineLimitInput = ""
    @State private var initialWaterGoalInput = ""
    @State private var initialCaffeineLimitInput = ""
    @State private var includedIDs = Set<UUID>()
    @State private var initialIncludedIDs = Set<UUID>()
    @State private var feedback: String?
    @State private var feedbackUndoToken: UUID?
    @State private var feedbackDay: Date?
    @State private var feedbackKind: IntakeKind?
    @State private var errorMessage: String?
    @State private var recordToDelete: IntakeRecord?
    @State private var discardDestination: DiscardDestination?
    private enum DiscardDestination { case close, history }

    // Carry the initial values in the presentation itself, including on the first sheet opening.
    @Observable
    fileprivate final class FormDraft {
        let id: UUID?
        let returnToHistory: Bool
        var kind: IntakeKind
        var waterInput: String
        var caffeineInput: String
        var amountInput: String { kind == .water ? waterInput : caffeineInput }
        var consumedAt: Date
        var useNow: Bool
        var coffeeName: String
        var volumeInput: String
        var includesWater: Bool
        let initial: Snapshot

        struct Snapshot: Equatable {
            let kind: IntakeKind
            let amount: String
            let consumedAt: Date
            let useNow: Bool
            let name: String
            let volume: String
            let includesWater: Bool
        }

        var snapshot: Snapshot {
            Snapshot(kind: kind, amount: amountInput, consumedAt: consumedAt,
                     useNow: useNow, name: kind == .caffeine ? coffeeName : "",
                     volume: kind == .caffeine ? volumeInput : "",
                     includesWater: kind == .caffeine && includesWater)
        }
        var isDirty: Bool { snapshot != initial }

        var serving: CoffeeServing? {
            guard kind == .caffeine, let amount = Int(amountInput) else { return nil }
            let name = coffeeName.trimmingCharacters(in: .whitespacesAndNewlines)
            let volume = Int(volumeInput)
            guard volumeInput.isEmpty || volume != nil else { return nil }
            let cup = CoffeeServing(name: name.isEmpty ? nil : name, caffeineMG: amount,
                                    volumeML: volume, includesWater: includesWater)
            return cup.scaled(halfCups: 2)
        }

        init(id: UUID? = nil, kind: IntakeKind, amount: Int?, consumedAt: Date,
             useNow: Bool, returnToHistory: Bool, coffee: CoffeeDetails? = nil) {
            self.id = id
            self.kind = kind
            let input = amount.map(String.init) ?? ""
            waterInput = kind == .water ? input : ""
            caffeineInput = kind == .caffeine ? input : ""
            self.consumedAt = consumedAt
            self.useNow = useNow
            self.returnToHistory = returnToHistory
            coffeeName = coffee?.name ?? ""
            volumeInput = coffee?.volumeML.map(String.init) ?? ""
            includesWater = coffee?.includesWater ?? false
            initial = Snapshot(kind: kind, amount: input,
                               consumedAt: consumedAt, useNow: useNow,
                               name: coffee?.name ?? "", volume: coffee?.volumeML.map(String.init) ?? "",
                               includesWater: coffee?.includesWater ?? false)
        }
    }

    private enum Page: Identifiable {
        case history
        case trend(IntakeKind)
        case form(FormDraft)
        case goals
        case compare(UUID)

        var id: String { "intake-sheet" }
    }

    private var dayRecords: [IntakeRecord] {
        store.records(on: selectedDate)
    }

    var body: some View {
        if store.isReadUnavailable {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Water and Caffeine")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Text("Could not load intake records.")
                    .foregroundStyle(.secondary)
                Button("Retry") { store.retryRead() }
                    .frame(minHeight: 44)
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
        } else {
            intakeCard
        }
    }

    private var intakeCard: some View {
        let summary = IntakeSummary(records: dayRecords)
        let goals = store.goals(on: selectedDate)
        let history = store.dailyHistory(endingOn: selectedDate, days: 7)
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            metricCards(summary: summary, goals: goals, history: history)
            waterPresets
            if feedbackKind == nil { feedbackView }
            if let candidate = store.candidatePairs(on: selectedDate).first {
                Button {
                    openComparison(candidate)
                } label: {
                    Label("Compare nearby records", systemImage: "square.on.square")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("life-intake-compare")
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.md) { intakeLinks }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) { intakeLinks }
            }
            .font(.subheadline.weight(.semibold))
            .tint(DS.Color.waterAction)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("life-intake-summary")
        .sheet(item: $page) { currentPage in
            NavigationStack {
                sheetContent(currentPage)
                    .navigationTitle(navigationTitle(currentPage))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            if canReturnToHistory(from: currentPage) {
                                Button {
                                    requestLeave(.history, from: currentPage)
                                } label: {
                                    Image(systemName: "chevron.left")
                                }
                                .accessibilityLabel(returnTrend == nil ? Text("Back to intake history") : Text("Back to intake trend"))
                                .accessibilityIdentifier("life-intake-sheet-back")
                            } else {
                                Button {
                                    requestLeave(.close, from: currentPage)
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .accessibilityLabel("Close intake sheet")
                                .accessibilityIdentifier("life-intake-sheet-close")
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            switch currentPage {
                            case .history:
                                Button { openAdd() } label: { Image(systemName: "plus") }
                                    .accessibilityLabel("Add intake")
                                    .accessibilityIdentifier("life-intake-sheet-add")
                            case .trend(let kind):
                                Button { openAdd(kind: kind) } label: { Image(systemName: "plus") }
                                    .accessibilityLabel("Add intake")
                                    .accessibilityIdentifier("life-intake-trend-add")
                            case .form(let draft):
                                Button { save(draft) } label: { Image(systemName: "checkmark") }
                                    .accessibilityLabel(draft.id == nil
                                                        ? String(localized: "Save intake")
                                                        : String(localized: "Save changes"))
                                    .accessibilityIdentifier("life-intake-save")
                                    .disabled(!canSave(draft))
                            default:
                                EmptyView()
                            }
                        }
                    }
            }
            .alert("Delete this intake?", isPresented: Binding(
                get: { recordToDelete != nil },
                set: { if !$0 { recordToDelete = nil } }
            )) {
                Button("Delete intake", role: .destructive) {
                    guard let record = recordToDelete else { return }
                    do {
                        try store.delete(id: record.id)
                        setFeedback(String(localized: "Intake deleted"), kind: record.kind)
                        errorMessage = nil
                        page = returnPage
                    } catch {
                        errorMessage = String(localized: "Could not delete intake.")
                    }
                    recordToDelete = nil
                }
                Button("Cancel", role: .cancel) { recordToDelete = nil }
            } message: {
                Text("You can undo this change.")
            }
            .alert("Discard changes?", isPresented: Binding(
                get: { discardDestination != nil },
                set: { if !$0 { discardDestination = nil } }
            )) {
                Button("Discard changes", role: .destructive) {
                    let destination = discardDestination
                    discardDestination = nil
                    finishLeave(destination)
                }
                .accessibilityIdentifier("life-intake-discard-confirm")
                Button("Keep editing", role: .cancel) { discardDestination = nil }
            } message: {
                Text("Your unsaved intake changes will be lost.")
            }
            .dismissalConfirmationDialog("Discard changes?", shouldPresent: isDirty(currentPage)) {
                Button("Discard changes", role: .destructive) { finishLeave(.close) }
                Button("Keep editing", role: .cancel) {}
            }
            .presentationDetents([.large])
            .presentationSizing(.page)
        }
    }

    private func adaptableRow<Leading: View, Trailing: View>(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            leading().frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
    }

    private func metricCards(summary: IntakeSummary, goals: IntakeGoals,
                             history: [IntakeDailyHistory]) -> some View {
        VStack(spacing: DS.Spacing.sm) {
            metricCard(kind: .caffeine, summary: summary, goals: goals, history: history)
            metricCard(kind: .water, summary: summary, goals: goals, history: history)
        }
    }

    @ViewBuilder
    private var intakeLinks: some View {
        Button("Manual entry") { openAdd() }
            .frame(minHeight: 44)
            .accessibilityIdentifier("life-intake-add")
        Button("View history") { open(.history) }
            .frame(minHeight: 44)
            .accessibilityIdentifier("life-intake-history")
        Button("Goals & limit") { openGoals() }
            .frame(minHeight: 44)
            .accessibilityIdentifier("life-intake-goals")
    }

    private var waterPresets: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(IntakeKind.water.presets, id: \.self) { amount in
                Button { logWater(amount) } label: {
                    Label {
                        Text(verbatim: "\(amount.formatted()) mL")
                    } icon: {
                        Image(systemName: "plus")
                    }
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(DS.Color.waterAction)
                        .frame(maxWidth: .infinity, minHeight: 56)
                        .background(DS.Color.activityWater.opacity(DS.Opacity.overlay),
                                    in: RoundedRectangle(cornerRadius: DS.Radius.lg))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.isDateInToday(selectedDate)
                    ? Text("Log \(amount, specifier: "%lld") mL of water now")
                    : Text("Choose time for \(amount, specifier: "%lld") mL of water"))
                .accessibilityIdentifier("life-intake-water-\(amount)")
            }
        }
    }

    private func metricCard(kind: IntakeKind, summary: IntakeSummary, goals: IntakeGoals,
                            history: [IntakeDailyHistory]) -> some View {
        let color = kind == .water ? DS.Color.waterAction : DS.Color.desertBronze
        return LifeJournalMetricCard(
            color: color, icon: kind == .water ? "drop.fill" : "cup.and.saucer.fill",
            values: history.map { day in
                (kind == .water ? day.summary.water : day.summary.caffeine).map(Double.init)
            },
            open: { openTrend(kind) }, add: { openAdd(kind: kind) },
            identifier: "life-intake-\(kind.rawValue)",
            addIdentifier: "life-intake-\(kind.rawValue)-add",
            addLabel: kind == .water ? Text("Add intake") : Text("Log caffeine")
        ) {
            metricValues(kind: kind, summary: summary, goals: goals)
        } action: {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                if feedbackKind == kind { feedbackView }
                repeatButton(kind)
            }
        }
    }

    private func metricValues(kind: IntakeKind, summary: IntakeSummary, goals: IntakeGoals,
                              prominent: Bool = false) -> some View {
        let amount = kind == .water ? summary.water : summary.caffeine
        let color = kind == .water ? DS.Color.waterAction : DS.Color.desertBronze
        return VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.xs) {
                (kind == .water ? Text("Water intake") : Text("Caffeine"))
                    .font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(color)
            if let amount {
                Text(verbatim: "\(amount.formatted()) \(kind.unit)")
                    .font(.system(prominent ? .largeTitle : .title2, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                (kind == .water ? Text("No water recorded") : Text("No caffeine recorded"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            if kind == .water, let goal = goals.water {
                Text("Goal: \(goal.formatted()) mL")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let progress = summary.waterProgress(goal: goal) {
                    Text(progress, format: .percent.precision(.fractionLength(0)).rounded(rule: .toNearestOrAwayFromZero))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(color)
                }
            } else if kind == .water {
                Text("Water goal not set")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if kind == .caffeine {
                if let last = summary.lastCaffeineAt {
                    Text("Last at \(last.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let limit = goals.caffeine {
                    Text("Personal limit: \(limit.formatted()) mg")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let amount, amount > limit {
                        Text("Above your limit")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DS.Color.caution)
                    }
                } else {
                    Text("Caffeine limit not set")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func repeatButton(_ kind: IntakeKind) -> some View {
        let recent = store.recentRecord(kind: kind)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return Button {
            if let recent { repeatIntake(recent) }
            else { openAdd(kind: kind) }
        } label: {
            layout {
                if let recent {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text(recent.coffee?.name ?? (kind == .water
                             ? String(localized: "Drinking water") : String(localized: "Caffeine")))
                            .font(.subheadline.weight(.semibold))
                        (Calendar.current.isDateInToday(selectedDate) ? Text("Record again") : Text("Confirm time"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if let coffee = recent.coffee, let volume = coffee.volumeML {
                            Text(verbatim: "\(volume.formatted()) mL")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            (coffee.includesWater ? Text("Included in water") : Text("Not included in water"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    Label {
                        Text(verbatim: "\(recent.amount.formatted()) \(kind.unit)")
                            .monospacedDigit()
                    } icon: {
                        Image(systemName: "plus")
                    }
                    .font(.subheadline.weight(.semibold))
                } else {
                    (kind == .water ? Text("Add intake") : Text("Log caffeine"))
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Image(systemName: "plus")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
            .foregroundStyle(kind == .water ? DS.Color.waterAction : DS.Color.desertBronze)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("life-intake-repeat-\(kind.rawValue)")
    }

    private func openTrend(_ kind: IntakeKind) {
        trendRange = 7
        trendEnd = Calendar.current.startOfDay(for: selectedDate)
        returnTrend = nil
        open(.trend(kind))
    }

    private func moveTrendDate(by offset: Int) {
        let calendar = Calendar.current
        guard let next = calendar.date(byAdding: .day, value: offset, to: selectedDate),
              next <= Date(), next >= Self.earliestDate else { return }
        selectedDate = next
    }

    private func keepTrendSelectionVisible() {
        let calendar = Calendar.current
        let selected = calendar.startOfDay(for: selectedDate)
        let first = calendar.date(byAdding: .day, value: 1 - trendRange, to: trendEnd) ?? trendEnd
        if selected > trendEnd {
            trendEnd = selected
        } else if selected < first {
            let last = calendar.date(byAdding: .day, value: trendRange - 1, to: selected) ?? selected
            trendEnd = min(last, calendar.startOfDay(for: Date()))
        }
    }

    private func trendPage(_ kind: IntakeKind) -> some View {
        let history = store.dailyHistory(endingOn: trendEnd, days: trendRange).filter { $0.date >= Self.earliestDate }
        let selected = history.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
        let summary = selected?.summary ?? IntakeSummary(records: dayRecords)
        let goals = selected?.goals ?? store.goals(on: selectedDate)
        let amounts = history.compactMap { kind == .water ? $0.summary.water : $0.summary.caffeine }
        let average = amounts.isEmpty ? nil : Double(amounts.reduce(0, +)) / Double(amounts.count)
        let records = (selected?.records ?? dayRecords).filter {
            $0.kind == kind || (kind == .water && $0.coffee?.includesWater == true)
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                HStack(spacing: DS.Spacing.xs) {
                    ForEach([7, 30, 90], id: \.self) { range in
                        Button {
                            trendRange = range
                            keepTrendSelectionVisible()
                        } label: {
                            Text("\(range, specifier: "%lld") days")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(range == trendRange ? Color.accentColor.opacity(0.18) : .clear,
                                            in: RoundedRectangle(cornerRadius: DS.Radius.md))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(range == trendRange ? .isSelected : [])
                        .accessibilityIdentifier("life-intake-period-\(range)")
                    }
                }

                let chartPanel = trendChartPanel(kind: kind, history: history, summary: summary,
                                                 goals: goals, average: average, recordedCount: amounts.count)
                let historyPanel = trendHistoryPanel(records: records, kind: kind)
                if dynamicTypeSize.isAccessibilitySize {
                    chartPanel
                    historyPanel
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: DS.Spacing.md) {
                            chartPanel.frame(minWidth: 340)
                            historyPanel.frame(minWidth: 260)
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.md) {
                            chartPanel
                            historyPanel
                        }
                    }
                }
            }
            .padding(DS.Spacing.lg)
        }
        .background(DS.Color.surfacePrimary)
        .accessibilityIdentifier("life-intake-trend")
        .onChange(of: selectedDate) { _, _ in keepTrendSelectionVisible() }
    }

    private func trendChartPanel(kind: IntakeKind, history: [IntakeDailyHistory],
                                 summary: IntakeSummary, goals: IntakeGoals,
                                 average: Double?, recordedCount: Int) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    trendDateControls
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(selectedDate, format: .dateTime.year().month().day())
                            .font(.caption)
                        HStack(alignment: .center, spacing: DS.Spacing.md) {
                            metricValues(kind: kind, summary: summary, goals: goals, prominent: true)
                            Spacer(minLength: 0)
                            if !dynamicTypeSize.isAccessibilitySize {
                                Image(systemName: kind == .water ? "drop.fill" : "cup.and.saucer.fill")
                                    .font(.system(size: 47, weight: .semibold))
                                    .foregroundStyle(kind == .water ? DS.Color.waterAction : DS.Color.desertBronze)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("life-intake-trend-selected")
                    LifeIntakeTrendChart(kind: kind, history: history, selectedDate: $selectedDate)
                    if history.contains(where: { kind == .water ? $0.goals.water != nil : $0.goals.caffeine != nil }) {
                        Label {
                            kind == .water ? Text("Daily water goal") : Text("Daily caffeine limit")
                        } icon: {
                            Image(systemName: "line.horizontal.3")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    if history.contains(where: { kind == .water ? $0.summary.water == nil : $0.summary.caffeine == nil }) {
                        HStack(spacing: DS.Spacing.xs) {
                            Circle().strokeBorder(Color.secondary, lineWidth: 1)
                                .frame(width: 6, height: 6)
                                .accessibilityHidden(true)
                            Text("Not recorded")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Divider()
                    adaptableRow {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text("Average on recorded days")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let average {
                                Text(verbatim: "\(average.formatted(.number.precision(.fractionLength(0)))) \(kind.unit)")
                                    .font(.title3.bold())
                            } else {
                                Text("—").font(.title3.bold())
                            }
                        }
                    } trailing: {
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            Text("Recorded days")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(verbatim: "\(recordedCount) / \(history.count)")
                                .font(.title3.bold())
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("life-intake-trend-statistics")
                    PeriodShareFooter(snapshot: intakeShareSnapshot(kind: kind, history: history, average: average),
                                      tint: kind == .water ? DS.Color.waterAction : DS.Color.desertBronze)
                }
            }
            StandardCard(padding: DS.Spacing.md) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    feedbackView
                    repeatButton(kind)
                }
            }
        }
    }

    private func intakeShareSnapshot(kind: IntakeKind, history: [IntakeDailyHistory],
                                     average: Double?) -> PeriodShareSnapshot? {
        guard let first = history.first?.date, let last = history.last?.date,
              let end = Calendar.current.date(byAdding: .day, value: 1, to: last),
              let average, average.isFinite else { return nil }
        let points = history.compactMap { day -> ChartDataPoint? in
            guard let amount = kind == .water ? day.summary.water : day.summary.caffeine else { return nil }
            return ChartDataPoint(date: day.date, value: Double(amount))
        }
        let title = kind == .water ? String(localized: "Water intake") : String(localized: "Caffeine")
        let range = first.formatted(date: .abbreviated, time: .omitted) + " – " +
            last.formatted(date: .abbreviated, time: .omitted)
        let precedingDay = Calendar.current.date(byAdding: .day, value: -1, to: first)
        let preceding = precedingDay.map { store.dailyHistory(endingOn: $0, days: history.count) } ?? []
        let priorAmounts = preceding.filter { $0.date >= Self.earliestDate }.compactMap {
            kind == .water ? $0.summary.water : $0.summary.caffeine
        }
        let comparison: String?
        if !priorAmounts.isEmpty {
            let priorAverage = Double(priorAmounts.reduce(0, +)) / Double(priorAmounts.count)
            comparison = priorAverage > 0 ? PeriodShareSnapshot.averageChangeText((average - priorAverage) / priorAverage * 100) : nil
        } else { comparison = nil }
        return PeriodShareSnapshot(title: title, rangeLabel: range,
            basis: String(localized: "Average on recorded days"),
            primaryLabel: String(localized: "Average on recorded days"),
            primaryValue: average.formatted(.number.precision(.fractionLength(0))),
            unit: kind.unit, start: first, end: end,
            series: [.init(label: title, kind: kind == .water ? .line : .bar, points: points,
                           gapThreshold: kind == .water ? 36 * 3600 : nil)],
            facts: [.init(title: String(localized: "Recorded days"), value: "\(points.count) / \(history.count)")],
            comparison: comparison, preset: .life)
    }

    private var trendDateControls: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
        return layout {
            Button { moveTrendDate(by: -1) } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44)
            }
            .disabled(Calendar.current.startOfDay(for: selectedDate) <= Self.earliestDate)
            .accessibilityLabel("Previous day")
            .accessibilityIdentifier("life-intake-trend-previous")
            DatePicker("Date", selection: $selectedDate, in: Self.earliestDate...Date(), displayedComponents: .date)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("life-intake-trend-date")
            Button { moveTrendDate(by: 1) } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44)
            }
            .disabled(Calendar.current.isDateInToday(selectedDate))
            .accessibilityLabel("Next day")
            .accessibilityIdentifier("life-intake-trend-next")
        }
    }

    private func trendHistoryPanel(records: [IntakeRecord], kind: IntakeKind) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            adaptableRow {
                Text("Intake history").font(.headline)
            } trailing: {
                Button("Goals & limit") { openGoals() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("life-intake-goals")
            }
            if records.isEmpty {
                Text("No intake recorded for this day.")
                    .foregroundStyle(.secondary)
            } else {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        intakeTimeline(records: records, kind: kind)
                        Divider()
                        ForEach(records) { record in
                            recordRow(record, metric: kind) { openEdit(record) }
                            if record.id != records.last?.id { Divider() }
                        }
                    }
                }
            }
            if let candidate = store.candidatePairs(on: selectedDate).first {
                Button {
                    openComparison(candidate)
                } label: {
                    Label("Compare nearby records", systemImage: "square.on.square")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("life-intake-compare")
            }
        }
    }

    private func intakeTimeline(records: [IntakeRecord], kind: IntakeKind) -> some View {
        let color = kind == .water ? DS.Color.waterAction : DS.Color.desertBronze
        let calendar = Calendar.current
        return VStack(spacing: DS.Spacing.xs) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(color.opacity(0.22))
                        .frame(height: 2)
                    ForEach(records) { record in
                        let components = calendar.dateComponents([.hour, .minute], from: record.consumedAt)
                        let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
                        Circle()
                            .fill(record.inclusion == .included ? color : Color.secondary.opacity(0.55))
                            .frame(width: 7, height: 7)
                            .offset(x: max(0, geometry.size.width - 7) * CGFloat(minutes) / 1440)
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 12)
            HStack {
                ForEach([0, 6, 12, 18, 24], id: \.self) { hour in
                    if hour != 0 { Spacer(minLength: 0) }
                    Text(verbatim: String(format: "%02d:00", hour)).font(.caption2)
                }
            }
            .foregroundStyle(.secondary)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func sheetContent(_ page: Page) -> some View {
        switch page {
        case .history:
            historyPage
        case .trend(let kind):
            trendPage(kind)
        case .form(let draft):
            formPage(draft)
        case .goals:
            goalsPage
        case .compare(let candidateID):
            comparisonPage(candidateID: candidateID)
        }
    }

    private func canReturnToHistory(from page: Page) -> Bool {
        if returnTrend != nil, case .goals = page { return true }
        return switch page {
        case .form(let draft): draft.returnToHistory || returnTrend != nil
        case .compare: true
        default: false
        }
    }

    private func isDirty(_ page: Page) -> Bool {
        if case .form(let draft) = page { return draft.isDirty }
        if case .goals = page {
            return waterGoalInput != initialWaterGoalInput ||
                   caffeineLimitInput != initialCaffeineLimitInput
        }
        if case .compare = page { return includedIDs != initialIncludedIDs }
        return false
    }

    private func requestLeave(_ destination: DiscardDestination, from currentPage: Page) {
        if isDirty(currentPage) {
            discardDestination = destination
        } else {
            finishLeave(destination)
        }
    }

    private func finishLeave(_ destination: DiscardDestination?) {
        errorMessage = nil
        switch destination {
        case .close: page = nil; returnTrend = nil
        case .history: page = returnPage
        case nil: break
        }
    }

    private func navigationTitle(_ page: Page) -> LocalizedStringKey {
        switch page {
        case .history: "Intake history"
        case .trend(let kind): kind == .water ? "Water intake" : "Caffeine intake"
        case .form(let draft): draft.id == nil ? "Add intake" : "Edit intake"
        case .goals: "Goals and limit"
        case .compare: "Compare intake"
        }
    }

    private var historyPage: some View {
        Form {
            Section {
                Text(selectedDate, format: .dateTime.year().month().day())
                    .font(.headline)
                if dayRecords.isEmpty {
                    Text("No intake recorded for this day.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(dayRecords, id: \.id) { record in
                        recordRow(record) { openEdit(record) }
                            .swipeActions {
                                Button("Delete", role: .destructive) { recordToDelete = record }
                                Button("Edit") { openEdit(record) }
                            }
                    }
                }
            } footer: {
                if dayRecords.contains(where: { $0.inclusion == .excluded }) {
                    Text("Records excluded from totals remain in history.")
                }
            }

            if !store.candidatePairs(on: selectedDate).isEmpty {
                Section {
                    ForEach(store.candidatePairs(on: selectedDate)) { pair in
                        Button {
                            openComparison(pair)
                        } label: {
                            Label("Compare nearby records", systemImage: "square.on.square")
                        }
                        .accessibilityIdentifier("life-intake-compare-\(pair.id.uuidString)")
                    }
                } header: {
                    Text("Needs a decision")
                }
            }

            feedbackView
        }
        .scrollContentBackground(.hidden)
        .background(DS.Color.surfacePrimary)
        .accessibilityIdentifier("life-intake-history-list")
    }

    private func recordRow(_ record: IntakeRecord, metric: IntakeKind? = nil,
                           action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                        recordTimeAndType(record)
                        Spacer(minLength: 0)
                        recordQuantity(record, metric: metric)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        recordTimeAndType(record)
                        recordQuantity(record, metric: metric)
                    }
                }
                .font(.subheadline.weight(.semibold))
                HStack(spacing: DS.Spacing.xs) {
                    Text(sourceName(record.source))
                    if record.inclusion == .pending {
                        Text("· Pending comparison")
                    } else if record.inclusion == .excluded {
                        Text("· Excluded from total")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("life-intake-record-\(record.id.uuidString)")
    }

    private func recordTimeAndType(_ record: IntakeRecord) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Text(record.consumedAt, format: .dateTime.hour().minute())
                .monospacedDigit()
            Text(record.kind == .water ? String(localized: "Drinking water") :
                 (record.coffee?.name ?? String(localized: "Caffeine")))
        }
    }

    private func sourceName(_ source: IntakeSource) -> String {
        switch source {
        case .phone: String(localized: "iPhone")
        case .tablet: String(localized: "iPad")
        case .watch: String(localized: "Apple Watch")
        }
    }

    private func recordQuantity(_ record: IntakeRecord, metric: IntakeKind? = nil) -> some View {
        let waterVolume = metric == .water && record.kind == .caffeine && record.coffee?.includesWater == true
            ? record.coffee?.volumeML : nil
        return VStack(alignment: .trailing, spacing: 2) {
            HStack(spacing: DS.Spacing.xs) {
                Text((waterVolume ?? record.amount).formatted()).monospacedDigit()
                Text(waterVolume == nil ? record.kind.unit : "mL")
            }
            if let coffee = record.coffee {
                if waterVolume != nil {
                    Text(verbatim: "\(record.amount.formatted()) mg")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let volume = coffee.volumeML {
                    Text(verbatim: "\(volume.formatted()) mL")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if coffee.volumeML != nil {
                    Text(coffee.includesWater ? String(localized: "Included in water") :
                         String(localized: "Not included in water"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // Avoid the floating number pad covering other form controls on iPad.
    private var amountKeyboard: UIKeyboardType {
        UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad
    }

    private func formPage(_ draft: FormDraft) -> some View {
        @Bindable var draft = draft
        return Form {
            Section {
                Picker("Type", selection: $draft.kind) {
                    Text("Drinking water").tag(IntakeKind.water)
                    Text("Caffeine").tag(IntakeKind.caffeine)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("life-intake-kind")
            }
            if draft.kind == .water {
                Section("Water amount") {
                    HStack {
                        TextField("Amount", text: $draft.waterInput)
                            .keyboardType(amountKeyboard)
                            .accessibilityIdentifier("life-intake-amount")
                        Text("mL").foregroundStyle(.secondary)
                    }
                }
            }
            if draft.kind == .caffeine {
                Section {
                    HStack(spacing: DS.Spacing.sm) {
                        Button {
                            adjustCaffeine(draft, by: -5)
                        } label: {
                            Image(systemName: "minus")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Decrease caffeine by 5 mg")
                        .accessibilityIdentifier("life-intake-coffee-step-minus")
                        Spacer(minLength: 0)
                        TextField("—", text: $draft.caffeineInput)
                            .accessibilityLabel("Caffeine amount")
                            .keyboardType(amountKeyboard)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .frame(maxWidth: 105, minHeight: 44)
                            .accessibilityIdentifier("life-intake-amount")
                        Text("mg").foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Button {
                            adjustCaffeine(draft, by: 5)
                        } label: {
                            Image(systemName: "plus")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Increase caffeine by 5 mg")
                        .accessibilityIdentifier("life-intake-coffee-step-plus")
                    }
                    .tint(DS.Color.desertBronze)
                    .listRowBackground(DS.Color.desertBronze.opacity(0.14))
                } header: {
                    Label("Caffeine amount", systemImage: "cup.and.saucer.fill")
                } footer: {
                    if !draft.amountInput.isEmpty, !IntakeRecord.amountRange.contains(Int(draft.amountInput) ?? 0) {
                        Text("Enter an amount from 1 to 9,999.")
                            .foregroundStyle(DS.Color.negative)
                    }
                }
                Section {
                    HStack {
                        TextField("Coffee name (optional)", text: $draft.coffeeName)
                            .textInputAutocapitalization(.words)
                            .accessibilityIdentifier("life-intake-coffee-name")
                        let favorites = store.favorites
                        if !favorites.isEmpty {
                            Menu {
                                ForEach(favorites, id: \.name) { serving in
                                    Button {
                                        draft.coffeeName = serving.name ?? ""
                                        draft.caffeineInput = String(serving.caffeineMG)
                                        draft.volumeInput = serving.volumeML.map(String.init) ?? ""
                                        draft.includesWater = serving.includesWater
                                    } label: {
                                        Text(serving.name ?? String(localized: "Coffee"))
                                    }
                                    .accessibilityIdentifier("life-intake-coffee-favorite-\(serving.caffeineMG)")
                                }
                            } label: {
                                Image(systemName: "chevron.up.chevron.down")
                                    .frame(minWidth: 44, minHeight: 44)
                            }
                            .accessibilityLabel("Favorite coffees")
                            .accessibilityIdentifier("life-intake-coffee-favorites")
                        }
                        Spacer(minLength: 0)
                        Button { saveFavorite(draft) } label: {
                            Image(systemName: draft.serving.map { store.favorites.contains($0) } == true ? "star.fill" : "star")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Save as favorite")
                        .accessibilityIdentifier("life-intake-coffee-favorite-save")
                        .disabled(!canSaveFavorite(draft))
                    }
                    HStack {
                        Label("Drink volume", systemImage: "drop.fill")
                            .foregroundStyle(.secondary)
                            .layoutPriority(1)
                        TextField("Optional", text: $draft.volumeInput)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(amountKeyboard)
                            .onChange(of: draft.volumeInput) { _, value in
                                if value.isEmpty { draft.includesWater = false }
                            }
                            .accessibilityIdentifier("life-intake-coffee-volume")
                        Text("mL").foregroundStyle(.secondary)
                    }
                    Toggle("Include drink volume in water total", isOn: $draft.includesWater)
                        .disabled(draft.volumeInput.isEmpty)
                        .accessibilityIdentifier("life-intake-coffee-include-water")
                } header: {
                    Text("Coffee details")
                } footer: {
                    if draft.coffeeName.count > 30 || draft.coffeeName.utf8.count > 256 {
                        Text("Keep the coffee name within 30 characters.")
                            .foregroundStyle(DS.Color.negative)
                    } else if !draft.volumeInput.isEmpty,
                              !IntakeRecord.amountRange.contains(Int(draft.volumeInput) ?? 0) {
                        Text("Enter a drink volume from 1 to 9,999 mL.")
                            .foregroundStyle(DS.Color.negative)
                    }
                }
            }
            if draft.id != nil {
                DatePicker("Intake time", selection: $draft.consumedAt,
                           in: Self.earliestDate...Date(), displayedComponents: [.date, .hourAndMinute])
                    .accessibilityIdentifier("life-intake-datetime")
            } else {
                Section("Intake time") {
                    Picker("Time", selection: $draft.useNow) {
                        Text("Now").tag(true)
                        Text("Earlier").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("life-intake-time-mode")
                    if draft.useNow {
                        Text("The time when you save this record.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        DatePicker("Date and time", selection: $draft.consumedAt,
                                   in: Self.earliestDate...Date(),
                                   displayedComponents: [.date, .hourAndMinute])
                            .accessibilityIdentifier("life-intake-datetime")
                    }
                }
            }
            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .foregroundStyle(DS.Color.negative)
                        .accessibilityIdentifier("life-intake-error")
                }
            }
            if let id = draft.id, let record = dayRecords.first(where: { $0.id == id }) {
                Section {
                    Button("Delete intake", role: .destructive) {
                        recordToDelete = record
                    }
                    .accessibilityIdentifier("life-intake-delete")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    // The active text field lives in the presented sheet's responder chain.
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                                    to: nil, from: nil, for: nil)
                }
                .accessibilityIdentifier("life-intake-keyboard-done")
            }
        }
        .scrollContentBackground(.hidden)
        .background(DS.Color.surfacePrimary)
    }

    private var goalsPage: some View {
        Form {
            Section {
                HStack {
                    TextField("Water goal", text: $waterGoalInput)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("life-intake-water-goal")
                    Text("mL")
                }
            } header: {
                Text("Daily water goal")
            } footer: {
                Text("Leave blank to remove the goal.")
            }
            Section {
                HStack {
                    TextField("Caffeine limit", text: $caffeineLimitInput)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("life-intake-caffeine-limit")
                    Text("mg")
                }
            } header: {
                Text("Daily caffeine limit")
            } footer: {
                Text("This is your own limit. You can still record intake above it.")
            }
            Section {
                Text("Changes apply from today.")
                    .foregroundStyle(.secondary)
                if let errorMessage {
                    Text(errorMessage)
                        .foregroundStyle(DS.Color.negative)
                        .accessibilityIdentifier("life-intake-error")
                }
                Button("Save settings") { saveGoals() }
                    .fontWeight(.semibold)
                    .accessibilityIdentifier("life-intake-save")
            }
        }
        .scrollContentBackground(.hidden)
        .background(DS.Color.surfacePrimary)
    }

    @ViewBuilder
    private func comparisonPage(candidateID: UUID) -> some View {
        if let pair = store.candidatePairs(on: selectedDate).first(where: { $0.id == candidateID }) {
            Form {
                Section {
                    Text("Compare time, amount, and source. Select each record to include in totals.")
                        .foregroundStyle(.secondary)
                }
                Section("Include in totals") {
                    comparisonRow(pair.original)
                    comparisonRow(pair.candidate)
                }
                Section {
                    Text("Both records remain in history.")
                        .foregroundStyle(.secondary)
                    if let errorMessage {
                        Text(errorMessage)
                            .foregroundStyle(DS.Color.negative)
                    }
                    Button("Apply to totals") {
                        do {
                            try store.resolve(pair, include: includedIDs)
                            setFeedback(String(localized: "Totals updated"))
                            errorMessage = nil
                            page = returnPage
                        } catch {
                            errorMessage = String(localized: "Could not update totals.")
                        }
                    }
                    .accessibilityIdentifier("life-intake-compare-save")
                }
            }
            .scrollContentBackground(.hidden)
            .background(DS.Color.surfacePrimary)
        } else {
            ContentUnavailableView("Comparison unavailable", systemImage: "square.on.square")
        }
    }

    private func comparisonRow(_ record: IntakeRecord) -> some View {
        Toggle(isOn: Binding(
            get: { includedIDs.contains(record.id) },
            set: { included in
                if included { includedIDs.insert(record.id) }
                else { includedIDs.remove(record.id) }
            }
        )) {
            VStack(alignment: .leading) {
                HStack(spacing: 3) {
                    Text(record.kind == .water ? String(localized: "Drinking water") :
                         (record.coffee?.name ?? String(localized: "Caffeine")))
                    Text(record.amount.formatted())
                    Text(record.kind.unit)
                }
                if let coffee = record.coffee, let volume = coffee.volumeML {
                    Text(verbatim: "\(volume.formatted()) mL")
                        .font(.caption)
                    Text(coffee.includesWater ? String(localized: "Included in water") :
                         String(localized: "Not included in water"))
                        .font(.caption)
                }
                Text(record.consumedAt, format: .dateTime.month().day().hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(sourceName(record.source))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("life-intake-include-\(record.id.uuidString)")
    }

    @ViewBuilder
    private var feedbackView: some View {
        if let feedback, let feedbackDay, Calendar.current.isDate(feedbackDay, inSameDayAs: selectedDate) {
            HStack(spacing: DS.Spacing.sm) {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if let feedbackUndoToken, feedbackUndoToken == store.undoToken {
                    Button {
                        do {
                            try store.undoLastChange(token: feedbackUndoToken)
                            setFeedback(String(localized: "Change undone"), kind: feedbackKind)
                            errorMessage = nil
                        } catch {
                            errorMessage = String(localized: "Could not undo change.")
                        }
                    } label: {
                        Text("Undo")
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("life-intake-undo")
                }
            }
        }
        if let errorMessage, page == nil || isTrendOpen {
            Text(errorMessage)
                .font(.caption)
                .foregroundStyle(DS.Color.negative)
                .accessibilityIdentifier("life-intake-error")
        }
    }

    private func setFeedback(_ message: String, kind: IntakeKind? = nil) {
        feedbackKind = kind
        feedback = message
        feedbackDay = selectedDate
        feedbackUndoToken = store.undoToken
    }

    private static var earliestDate: Date {
        Calendar.current.date(from: DateComponents(year: 1900, month: 1, day: 1)) ?? .distantPast
    }

    private var isTrendOpen: Bool {
        if case .trend? = page { return true }
        return false
    }

    private var returnPage: Page {
        if let returnTrend { return .trend(returnTrend) }
        return .history
    }

    private func open(_ page: Page) {
        if case .trend(let kind)? = self.page { returnTrend = kind }
        else if self.page == nil { returnTrend = nil }
        errorMessage = nil
        self.page = page
    }

    private func logWater(_ amount: Int) {
        let now = Date()
        guard Calendar.current.isDate(selectedDate, inSameDayAs: now) else {
            openAdd(amount: amount)
            return
        }
        do {
            let record = try store.save(kind: .water, amount: amount, consumedAt: now)
            setFeedback(record.inclusion == .pending
                        ? String(localized: "Saved for comparison")
                        : String(localized: "Logged \(amount) mL of water"), kind: .water)
            errorMessage = nil
        } catch {
            feedbackKind = .water
            errorMessage = String(localized: "Could not save intake.")
        }
    }

    private func repeatIntake(_ recent: IntakeRecord) {
        guard Calendar.current.isDateInToday(selectedDate) else {
            openAdd(kind: recent.kind, amount: recent.amount, coffee: recent.coffee)
            return
        }
        if recent.kind == .water {
            logWater(recent.amount)
            return
        }
        do {
            let record = try store.save(kind: recent.kind, amount: recent.amount, consumedAt: Date(), coffee: recent.coffee)
            setFeedback(record.inclusion == .pending
                        ? String(localized: "Saved for comparison")
                        : String(localized: "Intake saved"), kind: recent.kind)
            errorMessage = nil
        } catch {
            feedbackKind = recent.kind
            errorMessage = String(localized: "Could not save intake.")
        }
    }

    private func openAdd(kind: IntakeKind = .water, amount: Int? = nil, coffee: CoffeeDetails? = nil) {
        let fromHistory: Bool
        if case .history? = page { fromHistory = true } else { fromHistory = false }
        let calendar = Calendar.current
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: selectedDate) ?? selectedDate
        open(.form(FormDraft(
            kind: kind, amount: amount, consumedAt: min(Date(), noon),
            useNow: calendar.isDateInToday(selectedDate), returnToHistory: fromHistory, coffee: coffee
        )))
    }

    private func openEdit(_ record: IntakeRecord) {
        open(.form(FormDraft(
            id: record.id, kind: record.kind, amount: record.amount,
            consumedAt: record.consumedAt, useNow: false, returnToHistory: true,
            coffee: record.coffee
        )))
    }

    private func openComparison(_ pair: IntakeCandidatePair) {
        includedIDs = [pair.original.id]
        initialIncludedIDs = includedIDs
        open(.compare(pair.id))
    }

    private func openGoals() {
        let goals = store.goals(on: Date())
        waterGoalInput = goals.water.map(String.init) ?? ""
        caffeineLimitInput = goals.caffeine.map(String.init) ?? ""
        initialWaterGoalInput = waterGoalInput
        initialCaffeineLimitInput = caffeineLimitInput
        open(.goals)
    }

    private func save(_ draft: FormDraft) {
        guard let amount = Int(draft.amountInput), IntakeRecord.amountRange.contains(amount) else {
            errorMessage = String(localized: "Enter an amount from 1 to 9,999.")
            return
        }
        let date = draft.useNow ? Date() : draft.consumedAt
        guard date <= Date(), date >= Self.earliestDate else {
            errorMessage = String(localized: "Choose a time that is not in the future.")
            return
        }
        guard draft.kind == .water || draft.serving != nil else { return }
        let coffee = draft.serving?.details
        do {
            _ = try store.save(id: draft.id, kind: draft.kind, amount: amount,
                               consumedAt: date, coffee: coffee)
            selectedDate = Calendar.current.startOfDay(for: date)
            setFeedback(draft.id == nil ? String(localized: "Intake saved") : String(localized: "Intake updated"),
                        kind: draft.kind)
            errorMessage = nil
            if returnTrend != nil { keepTrendSelectionVisible() }
            page = draft.returnToHistory || returnTrend != nil ? returnPage : nil
        } catch {
            errorMessage = String(localized: "Could not save intake.")
        }
    }

    private func canSave(_ draft: FormDraft) -> Bool {
        guard (draft.id == nil || draft.isDirty),
              let amount = Int(draft.amountInput), IntakeRecord.amountRange.contains(amount),
              draft.useNow || (draft.consumedAt >= Self.earliestDate && draft.consumedAt <= Date()) else {
            return false
        }
        return draft.kind == .water || draft.serving != nil
    }

    private func canSaveFavorite(_ draft: FormDraft) -> Bool {
        guard let serving = draft.serving, serving.name != nil else { return false }
        return !store.favorites.contains(serving)
    }

    private func adjustCaffeine(_ draft: FormDraft, by step: Int) {
        let current = min(9_999, max(0, Int(draft.caffeineInput) ?? 0))
        draft.caffeineInput = String(min(9_999, max(1, current + step)))
    }

    private func saveFavorite(_ draft: FormDraft) {
        guard let serving = draft.serving, serving.name != nil else { return }
        do {
            try store.saveFavorite(serving)
            errorMessage = nil
        } catch {
            errorMessage = String(localized: "Could not save favorite.")
        }
    }

    private func saveGoals() {
        func parsed(_ input: String) -> Int? {
            input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Int(input)
        }
        let water = parsed(waterGoalInput)
        let caffeine = parsed(caffeineLimitInput)
        guard (waterGoalInput.isEmpty || water != nil),
              (caffeineLimitInput.isEmpty || caffeine != nil),
              water.map({ 1...9999 ~= $0 }) ?? true,
              caffeine.map({ 1...9999 ~= $0 }) ?? true else {
            errorMessage = String(localized: "Enter a value from 1 to 9,999 or leave it blank.")
            return
        }
        do {
            try store.setGoals(IntakeGoals(water: water, caffeine: caffeine))
            setFeedback(String(localized: "Settings saved"))
            errorMessage = nil
            page = returnTrend != nil ? returnPage : nil
        } catch {
            errorMessage = String(localized: "Could not save settings.")
        }
    }
}
