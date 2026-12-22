import SwiftUI
import SwiftData

private enum LifeScrollAnchor: Hashable {
    case checklist
    case journal
}

enum LifeHabitLogSync {
    @MainActor
    static func apply(
        _ replacement: LifeViewModel.HabitLogReplacement,
        to habit: HabitDefinition,
        in context: ModelContext
    ) {
        delete(replacement.existingLogs, from: habit)
        for log in replacement.existingLogs { context.delete(log) }
        if let log = replacement.newLog {
            insert(log, into: habit)
            context.insert(log)
        }
    }

    @MainActor
    static func persist(
        _ replacement: LifeViewModel.HabitLogReplacement,
        to habit: HabitDefinition,
        in context: ModelContext,
        save: (() throws -> Void)? = nil
    ) -> Bool {
        // Establish a saved baseline before changing this record so rollback
        // only has to discard this operation's inserts, deletes and links.
        if context.hasChanges {
            do { try context.save() } catch { return false }
        }
        apply(replacement, to: habit, in: context)
        do {
            try (save ?? context.save)()
            return true
        } catch {
            context.rollback()
            return false
        }
    }

    static func insert(_ log: HabitLog, into habit: HabitDefinition) {
        if habit.logs == nil {
            habit.logs = []
        }
        log.habitDefinition = habit
        if habit.logs?.contains(where: { $0.id == log.id }) != true {
            habit.logs?.append(log)
        }
    }

    static func delete(_ logs: [HabitLog], from habit: HabitDefinition) {
        guard !logs.isEmpty else { return }

        let ids = Set(logs.map(\.id))
        habit.logs?.removeAll { ids.contains($0.id) }
    }
}

/// The hero records completed days for currently active manual habits. A past
/// target count is unavailable, so its trend deliberately has no denominator.
struct LifeHeroHabitSnapshot {
    let analyticsHabit: HabitSnapshot
    let createdAt: Date
    let isAutoLinked: Bool
}

struct LifeHeroLogSnapshot {
    let analyticsLog: HabitLogSnapshot
    let isAutoCompleted: Bool
}

enum LifeHeroTrend {
    static func points(
        habits: [LifeHeroHabitSnapshot],
        logs: [LifeHeroLogSnapshot],
        referenceDate: Date = Date(),
        dayCount: Int = 7
    ) -> [WeeklyHeroTrendPoint] {
        let calendar = Calendar.current
        let manualHabits = habits.filter { !$0.isAutoLinked }
        let earliestCreation = manualHabits.map { calendar.startOfDay(for: $0.createdAt) }.min()
        let habitsByID = Dictionary(manualHabits.map { ($0.analyticsHabit.id, $0) }, uniquingKeysWith: { _, last in last })
        let eligibleLogs = logs.compactMap { log -> HabitLogSnapshot? in
            guard !log.isAutoCompleted,
                  let habit = habitsByID[log.analyticsLog.habitID],
                  calendar.startOfDay(for: log.analyticsLog.date) >= calendar.startOfDay(for: habit.createdAt),
                  log.analyticsLog.date <= referenceDate
            else { return nil }
            return log.analyticsLog
        }

        let counts = HabitAnalyticsService.dailyCompletionCounts(
            logs: eligibleLogs,
            habits: manualHabits.map(\.analyticsHabit),
            dayCount: dayCount,
            referenceDate: referenceDate
        )
        return counts.map { day in
            let value: Int? = if let earliestCreation, day.date >= earliestCreation {
                day.completionCount
            } else {
                nil
            }
            return WeeklyHeroTrendPoint(date: day.date, value: value)
        }
    }
}

struct LifeView: View {
    @State private var viewModel = LifeViewModel()
    @State private var lifeReview = WorkoutReviewFlow(source: .life)
    @State private var localRefreshSignal = 0
    @Binding private var historySelection: HabitHistorySelection?
    @Binding private var isShowingPinEditor: Bool
    @Binding private var isRequestingNewHabit: Bool
    @State private var isShowingTemplateSheet = false
    @Environment(\.modelContext) private var modelContext
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.artistTabPlaybackVisible) private var artistTabPlaybackVisible
    @Environment(\.scenePhase) private var scenePhase

    private let scrollToTopSignal: Int
    private let refreshSignal: Int
    private let checklistSignal: Int
    private let canLoadHealthKitData: Bool
    private let isReviewRootVisible: Bool

    private var isRegular: Bool { sizeClass == .regular }
    private var canRequestReview: Bool {
        isReviewRootVisible && scenePhase == .active && !isShowingPinEditor
            && !isShowingTemplateSheet && !viewModel.isShowingAddSheet && !viewModel.isShowingEditSheet
    }

    private enum ScrollAnchor: Hashable {
        case top
    }

    init(
        historySelection: Binding<HabitHistorySelection?>,
        scrollToTopSignal: Int = 0,
        refreshSignal: Int = 0,
        checklistSignal: Int = 0,
        canLoadHealthKitData: Bool = true,
        isShowingPinEditor: Binding<Bool> = .constant(false),
        isRequestingNewHabit: Binding<Bool> = .constant(false),
        isReviewRootVisible: Bool = true
    ) {
        self._historySelection = historySelection
        self._isShowingPinEditor = isShowingPinEditor
        self._isRequestingNewHabit = isRequestingNewHabit
        self.scrollToTopSignal = scrollToTopSignal
        self.refreshSignal = refreshSignal
        self.checklistSignal = checklistSignal
        self.canLoadHealthKitData = canLoadHealthKitData
        self.isReviewRootVisible = isReviewRootVisible
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Color.clear
                    .frame(width: 0, height: 0)
                    .id(ScrollAnchor.top)

                VStack(spacing: isRegular ? DS.Spacing.xxl : DS.Spacing.xl) {
                    // Isolated @Query child — prevents parent re-layout (Correction #179)
                    HabitListQueryView(
                        viewModel: viewModel,
                        canLoadHealthKitData: canLoadHealthKitData,
                        refreshSignal: refreshSignal + localRefreshSignal,
                        historySelection: $historySelection,
                        isShowingPinEditor: $isShowingPinEditor,
                        onJournalSaved: lifeReview.recordCompletion,
                        onJournalDismissed: journalDidDismiss
                    )
                }
                .padding(isRegular ? DS.Spacing.xxl : DS.Spacing.lg)
                .frame(maxWidth: isRegular ? DS.Layout.rootContentMaxWidth : .infinity)
                .frame(maxWidth: .infinity)
                .coordinateSpace(name: TabHeroStartLine.coordinateSpace)
            }
            .scrollBounceBehavior(.basedOnSize)
            .waveRefreshable {
                if canLoadHealthKitData {
                    await LifeHealthKitWorkouts.shared.invalidateWorkoutHistory()
                    await LifeHealthKitWorkouts.shared.refresh()
                }
                await MainActor.run { localRefreshSignal += 1 }
            }
            .onChange(of: scrollToTopSignal) { _, _ in
                withAnimation(DS.Animation.standard) {
                    proxy.scrollTo(ScrollAnchor.top, anchor: .top)
                }
            }
            .task(id: checklistSignal) {
                guard checklistSignal > 0 else { return }
                await Task.yield()
                withAnimation(DS.Animation.standard) {
                    proxy.scrollTo(LifeScrollAnchor.checklist, anchor: .top)
                }
            }
            .onChange(of: isShowingPinEditor, initial: true) { _, editing in
                guard editing else { return }
                proxy.scrollTo(LifeScrollAnchor.journal, anchor: .top)
            }
        }
        .onChange(of: isRequestingNewHabit, initial: true) { _, requested in
            guard requested else { return }
            isRequestingNewHabit = false
            viewModel.resetForm()
            viewModel.isShowingAddSheet = true
        }
        .backgroundPreferenceValue(TabHeroFramePreferenceKey.self) { heroFrame in
            TabWaveBackground()
                .environment(\.artistTabPlaybackVisible, artistTabPlaybackVisible
                    && !isShowingTemplateSheet && !viewModel.isShowingAddSheet && !viewModel.isShowingEditSheet)
                .environment(\.tabHeroStartLineInset, heroFrame.map(TabHeroStartLine.inset(for:)))
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        viewModel.resetForm()
                        viewModel.isShowingAddSheet = true
                    } label: {
                        Label("New Habit", systemImage: "plus")
                    }
                    .accessibilityIdentifier("life-toolbar-new-habit")

                    Button {
                        isShowingTemplateSheet = true
                    } label: {
                        Label("From Template", systemImage: "doc.on.doc")
                    }
                    .accessibilityIdentifier("life-toolbar-template")
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add habit")
                .accessibilityIdentifier("life-toolbar-add")
            }
        }
        .sheet(isPresented: $isShowingTemplateSheet) {
            HabitTemplateSheet(
                viewModel: viewModel,
                onSelect: {
                    viewModel.isShowingAddSheet = true
                }
            )
        }
        .sheet(isPresented: $viewModel.isShowingAddSheet, onDismiss: { viewModel.validationError = nil }) {
            HabitFormSheet(
                viewModel: viewModel,
                isEdit: false,
                onSave: {
                    if let habit = viewModel.createValidatedHabit() {
                        modelContext.insert(habit)
                        viewModel.didFinishSaving()
                        viewModel.resetForm()
                        viewModel.isShowingAddSheet = false
                    }
                }
            )
        }
        .sheet(isPresented: $viewModel.isShowingEditSheet, onDismiss: { viewModel.validationError = nil }) {
            if viewModel.editingHabit != nil {
                HabitFormSheet(
                    viewModel: viewModel,
                    isEdit: true,
                    onSave: {
                        if let habit = viewModel.editingHabit, viewModel.applyUpdate(to: habit) {
                            viewModel.didFinishSaving()
                            viewModel.isShowingEditSheet = false
                            viewModel.resetForm()
                        }
                    }
                )
            }
        }
        .workoutReviewHost(lifeReview)
        .onChange(of: canRequestReview) { _, visible in
            if !visible { lifeReview.discardCompletion() }
        }
        .onDisappear { lifeReview.discardCompletion() }
        .englishNavigationTitle("Life")
    }

    private func journalDidDismiss() {
        if canRequestReview {
            lifeReview.didDismiss()
        } else {
            lifeReview.discardCompletion()
        }
    }
}

// MARK: - Navigation Routes

enum LifeRoute: Hashable {
    case habitManagement
}

struct HabitHistorySelection: Identifiable {
    let id: UUID
    let habitName: String
    let iconCategory: HabitIconCategory
    let habitType: HabitType
    let entries: [LifeViewModel.HabitHistoryEntry]
    let onAddPastRecord: () -> Void
}

// MARK: - Isolated @Query Child View
// Extracted to prevent SwiftData @Query observation from triggering parent ScrollView re-layout (Correction #179).

private struct HabitListQueryView: View {
    @Query(
        filter: #Predicate<HabitDefinition> { !$0.isArchived },
        sort: \HabitDefinition.sortOrder
    ) private var habits: [HabitDefinition]
    @Query(sort: \HabitLog.date, order: .reverse) private var habitLogs: [HabitLog]
    @Query(sort: \ExerciseRecord.date, order: .reverse) private var exerciseRecords: [ExerciseRecord]

    @Bindable var viewModel: LifeViewModel
    @Environment(\.scenePhase) private var scenePhase
    let canLoadHealthKitData: Bool
    let refreshSignal: Int

    @Environment(\.modelContext) private var modelContext
    @Environment(\.appTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Correction #68: O(1) lookup instead of O(N) per row
    @State private var habitsByID: [UUID: HabitDefinition] = [:]
    private struct WorkoutRead: Equatable {
        let week: Date
        let generation: Int
    }

    private let healthWorkouts = LifeHealthKitWorkouts.shared
    @State private var historyWeek = LifeAutoAchievementService.weekStart(containing: Date())
    private var todayExerciseExists: Bool { viewModel.hasWorkout(on: Date()) }
    @Binding var historySelection: HabitHistorySelection?
    @Binding var isShowingPinEditor: Bool
    let onJournalSaved: () -> Void
    let onJournalDismissed: () -> Void
    @State private var actionSelection: HabitActionSelection?
    @State private var selectedCategoryFilter: HabitPurpose?
    @State private var showsCompleted = false
    @State private var showsUpcoming = false
    @State private var showsDefaultGoals = true
    private struct JournalSelection: Identifiable {
        var id: UUID { habit.id }
        let habit: HabitDefinition
        let date: Date
        let originDay: Date
        var initialAddition: Double?
    }
    @State private var journalSelection: JournalSelection?
    @State private var journalReceipt: LifeQuickRecordReceipt?
    @State private var pastSelection: PastSelection?
    @State private var undoRecord: UndoRecord?
    @State private var weeklyCompletedDays: [UUID: Int] = [:]
    @State private var weeklyDays: [Date] = []
    @State private var weeklyDates: [UUID: Set<Date>] = [:]
    @AccessibilityFocusState private var todayFocused: Bool
    @State private var weeklyRates: [WeeklyCompletionRate] = []
    @State private var monthlyRates: [MonthlyCompletionRate] = []
    @State private var heatmapData: [DailyCompletionCount] = []
    @State private var weeklyReport: WeeklyHabitReport?
    @State private var heroTrendPoints: [WeeklyHeroTrendPoint] = []
    @State private var currentWeekTrend: [WeeklyHeroTrendPoint] = []
    @State private var showingReport = false
    @State private var comparisonRecordRevision = 0
    @State private var showingHeatmapDetail = false

    private struct PastSelection: Identifiable {
        let id = UUID()
        let habit: HabitDefinition?
    }

    private struct SavedLog {
        let date: Date
        let value: Double
        let completedAt: Date?
        let memo: String?
    }

    private struct UndoRecord {
        let habitID: UUID
        let removed: [SavedLog]
        let insertedIDs: Set<UUID>
        let expectedSignature: Int
        let date: Date
    }

    private struct HabitActionSelection: Identifiable {
        let id: UUID
    }

    private var isRegular: Bool { sizeClass == .regular }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            heroSection
                .reportTabHeroFrame()
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text("Life progress \(viewModel.completedCount) of \(viewModel.totalActiveCount)"))
                .accessibilityIdentifier("life-hero-progress")

            LifeJournalSection(
                habits: habits, logs: habitLogs,
                workoutsByDay: viewModel.journalWorkoutsByDay,
                healthStateForDate: { canLoadHealthKitData ? healthWorkouts.readState(for: $0) : .unavailable },
                isSelectingPins: $isShowingPinEditor,
                receipt: journalReceipt,
                onRecord: { habit, date in
                    journalSelection = JournalSelection(habit: habit, date: date, originDay: date)
                },
                onRepeatDuration: { habit, date, amount in
                    journalSelection = JournalSelection(habit: habit, date: date, originDay: date, initialAddition: amount)
                },
                onOpenReceipt: { receipt in
                    if let habit = habitsByID[receipt.habitID], LifeJournalPins.isEligible(habit) {
                        journalSelection = JournalSelection(habit: habit, date: receipt.day, originDay: receipt.originDay)
                    }
                }
            )
            .id(LifeScrollAnchor.journal)

            habitsSection()
            autoAchievementsSection()
            SeasonalMissionEntryCard(model: .shared, entryIdentifier: "life-seasonal-missions")
            if habits.contains(where: { !$0.isAutoLinked }) {
                analyticsSection
            }
            NavigationLink(value: LifeRoute.habitManagement) {
                CardNavigationHeader {
                    Label("Manage Habits", systemImage: "slider.horizontal.3")
                        .font(.headline)
                }
                .padding(DS.Spacing.lg)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.xl))
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("life-manage-habits")
            ArchivedHabitCountView()

        }
        .sheet(item: $journalSelection, onDismiss: {
            viewModel.validationError = nil
            onJournalDismissed()
        }) { selection in
            LifeQuickRecordSheet(habit: selection.habit, additionalLogs: habitLogs, initialDate: selection.date,
                                 initialAddition: selection.initialAddition) { date, value, notDone in
                let saved = replaceValue(for: selection.habit, value: value, date: date,
                                         isPastEntry: !Calendar.current.isDateInToday(date),
                                         explicitNotDone: notDone, persist: true)
                if saved {
                    journalReceipt = LifeQuickRecordReceipt(
                        habit: selection.habit, originDay: selection.originDay,
                        day: date, value: value, explicitNotDone: notDone
                    )
                    if value > 0 || notDone {
                        onJournalSaved()
                    }
                }
                return saved
            }
        }
        .sheet(item: $pastSelection, onDismiss: { viewModel.validationError = nil }) { selection in
            HabitPastRecordSheet(habits: habits, additionalLogs: habitLogs, selectedHabit: selection.habit) { habit, date, value, notDone in
                replaceValue(for: habit, value: value, date: date, isPastEntry: true, explicitNotDone: notDone)
            }
        }
        .alert("Check your entry", isPresented: Binding(
            get: { viewModel.validationError != nil && pastSelection == nil && journalSelection == nil
                && !viewModel.isShowingAddSheet && !viewModel.isShowingEditSheet },
            set: { if !$0 { viewModel.validationError = nil } }
        )) {
            Button("OK") { viewModel.validationError = nil }
        } message: {
            Text(viewModel.validationError ?? "")
        }
        .task(id: workoutRead) {
            if workoutRead != nil { await healthWorkouts.refresh() }
        }
        .onChange(of: healthWorkouts.revision) { _, _ in
            recalculateWorkouts()
        }
        .onChange(of: habitDefinitionSignature) { _, _ in
            comparisonRecordRevision += 1
            recalculate()
        }
        .onChange(of: habitLogSignature) { _, _ in
            comparisonRecordRevision += 1
            recalculate()
        }
        .onChange(of: autoAchievementInputSignature) { _, _ in
            recalculateWorkouts()
        }
        .onChange(of: refreshSignal) { _, _ in
            recalculateWorkouts()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                recalculateWorkouts()
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
            comparisonRecordRevision += 1
            recalculateWorkouts()
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSSystemTimeZoneDidChange)) { _ in
            comparisonRecordRevision += 1
            recalculateWorkouts()
        }
        .onChange(of: viewModel.isShowingEditSheet) { old, new in
            // Recalculate when edit sheet dismisses (habit properties may have changed)
            if old, !new { recalculate() }
        }
        .onAppear {
            recalculateWorkouts()
        }
    }

    private var workoutRead: WorkoutRead? {
        guard canLoadHealthKitData, scenePhase == .active else { return nil }
        return WorkoutRead(week: historyWeek, generation: healthWorkouts.historyGeneration)
    }

    private var autoAchievementInputSignature: Int {
        var hasher = Hasher()
        hasher.combine(exerciseRecords.count)
        for record in exerciseRecords {
            hasher.combine(record.id)
            hasher.combine(record.date)
            hasher.combine(record.duration)
            hasher.combine(record.healthKitWorkoutID ?? "")
            hasher.combine(record.isFromHealthKit)
            hasher.combine(record.exerciseDefinitionID ?? "")
            hasher.combine(record.exerciseType)
            hasher.combine(record.distance ?? -1)
            hasher.combine(record.hasSetData)
        }
        return hasher.finalize()
    }

    private var habitDefinitionSignature: Int {
        var hasher = Hasher()
        hasher.combine(habits.count)
        for habit in habits {
            hasher.combine(habit.id)
            hasher.combine(habit.createdAt)
            hasher.combine(habit.name)
            hasher.combine(habit.iconCategoryRaw)
            hasher.combine(habit.habitTypeRaw)
            hasher.combine(habit.goalValue)
            hasher.combine(habit.goalUnit ?? "")
            hasher.combine(habit.frequencyTypeRaw)
            hasher.combine(habit.weeklyTargetDays)
            hasher.combine(habit.recurringStartPointRaw)
            hasher.combine(habit.recurringCustomStartDate)
            hasher.combine(habit.recurringStartConfiguredAt)
            hasher.combine(habit.isAutoLinked)
            hasher.combine(habit.autoLinkSourceRaw ?? "")
            hasher.combine(habit.sortOrder)
            hasher.combine(habit.isArchived)
            hasher.combine(habit.reminderHour)
            hasher.combine(habit.reminderMinute)
            hasher.combine(habit.timeOfDayRaw)
        }
        return hasher.finalize()
    }

    private var habitLogSignature: Int {
        var hasher = Hasher()
        hasher.combine(habitLogs.count)
        for log in habitLogs {
            hasher.combine(log.id)
            hasher.combine(log.habitDefinition?.id)
            hasher.combine(log.date)
            hasher.combine(log.value)
            hasher.combine(log.completedAt)
            hasher.combine(log.isAutoCompleted)
            hasher.combine(log.memo ?? "")
        }
        return hasher.finalize()
    }

    // MARK: - Analytics Section

    private var analyticsSection: some View {
        VStack(spacing: DS.Spacing.lg) {
            if heroTrendPoints.contains(where: { ($0.value ?? 0) > 0 }) {
                LifeRhythmCard(points: heroTrendPoints) { showingHeatmapDetail = true }
            } else {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        Text("First record").font(.headline)
                        Text("Not enough data to show trend.").font(.subheadline).foregroundStyle(.secondary)
                        Button("History") { showingHeatmapDetail = true }
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("habit-heatmap")
                    }
                }
            }
            LifeWeeklyReviewCard(points: currentWeekTrend) { showingReport = true }
        }
        .navigationDestination(isPresented: $showingReport) {
            if let report = weeklyReport {
                WeeklyHabitReportView(
                    report: report,
                    comparison: HabitComparisonView(
                        habits: habits.filter { !$0.isAutoLinked },
                        logs: habitLogs,
                        canReadSleep: canLoadHealthKitData,
                        recordRevision: comparisonRecordRevision,
                        measurementRevision: refreshSignal
                    )
                )
            }
        }
        .navigationDestination(isPresented: $showingHeatmapDetail) {
            HabitHeatmapDetailView(data: heatmapData, weeklyRates: weeklyRates, monthlyRates: monthlyRates)
        }
    }

    // MARK: - Category Filter

    private var categoryFilterSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.xs) {
                filterChip(label: String(localized: "All"), isSelected: selectedCategoryFilter == nil) {
                    selectedCategoryFilter = nil
                }

                ForEach(HabitPurpose.allCases) { category in
                    filterChip(
                        label: category.displayName,
                        icon: category.iconName,
                        isSelected: selectedCategoryFilter == category
                    ) {
                        selectedCategoryFilter = selectedCategoryFilter == category ? nil : category
                    }
                }
            }
            .padding(.horizontal, DS.Spacing.xxs)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func filterChip(
        label: String,
        icon: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xxs) {
                if let icon {
                    Image(systemName: icon)
                        .font(.caption2)
                }
                Text(label)
                    .font(.caption)
                    .fontWeight(isSelected ? .semibold : .regular)
            }
            .padding(.horizontal, DS.Spacing.sm)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .background {
                if isSelected {
                    Capsule().fill(DS.Color.tabLife.opacity(DS.Opacity.medium))
                } else {
                    Capsule().fill(.ultraThinMaterial)
                }
            }
            .overlay {
                if isSelected {
                    Capsule()
                        .stroke(DS.Color.tabLife, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? DS.Color.tabLife : .secondary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("life-filter-\(icon == nil ? "all" : (HabitPurpose.allCases.first { $0.iconName == icon }?.rawValue ?? "all"))")
    }

    // MARK: - Filtered & Grouped Progresses

    private func filteredProgresses(_ progresses: [HabitProgress]) -> [HabitProgress] {
        guard let filter = selectedCategoryFilter else { return progresses }
        return progresses.filter { $0.iconCategory.purpose == filter }
    }

    private func groupedProgresses(_ progresses: [HabitProgress]) -> [(timeOfDay: HabitTimeOfDay, items: [HabitProgress])] {
        let grouped = Dictionary(grouping: progresses, by: \.timeOfDay)
        return HabitTimeOfDay.allCases
            .compactMap { timeOfDay in
                guard let items = grouped[timeOfDay], !items.isEmpty else { return nil }
                return (timeOfDay: timeOfDay, items: items)
            }
    }

    // MARK: - Sections

    private func habitsSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            HStack(alignment: .firstTextBaseline) {
                Text("Today's Practice")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityIdentifier("life-section-habits")
                    .accessibilityFocused($todayFocused)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: DS.Spacing.sm)
                Button { pastSelection = PastSelection(habit: nil) } label: {
                    Label("Past Record", systemImage: "clock.arrow.circlepath")
                        .font(.caption.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("life-past-record-button")
                .disabled(habits.allSatisfy { $0.isAutoLinked })
            }
            if let undoRecord {
                HStack {
                    Text("Record updated").font(.caption)
                    Spacer()
                    Button("Undo") { undoLastRecord(undoRecord) }
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier("life-undo-button")
                }
            }
            categoryFilterSection
            let today = filteredProgresses(viewModel.todayHabitProgresses)
            let pending = today.filter { !$0.isCompleted }
            let completed = today.filter(\.isCompleted)
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                if pending.isEmpty {
                    if selectedCategoryFilter != nil && today.isEmpty {
                        Text("No habits match this filter").font(.subheadline).foregroundStyle(.secondary)
                        Button("Show all") { selectedCategoryFilter = nil }
                            .frame(minHeight: 44)
                    } else {
                        Text(today.isEmpty ? "No habits due today" : "All done today")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                timeOfDayRows(pending.sorted { $0.isOverdue && !$1.isOverdue })
                if !completed.isEmpty {
                    DisclosureGroup(isExpanded: $showsCompleted) {
                        habitRows(completed)
                    } label: {
                        Text("Completed \(completed.count)")
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("life-completed-toggle")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("life-habit-group-today")
            let weekly = filteredProgresses(viewModel.weeklyHabitProgresses)
            if !weekly.isEmpty {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    habitGroupHeader("Weekly Habits", count: weekly.count)
                    ForEach(weekly) { progress in
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            if case .weekly(let target) = progress.frequency {
                                Text("\(weeklyCompletedDays[progress.id, default: 0]) of \(target) days")
                                    .font(.headline).foregroundStyle(theme.accentColor)
                            }
                            HStack(spacing: DS.Spacing.sm) {
                                ForEach(weeklyDays, id: \.self) { day in
                                    VStack(spacing: DS.Spacing.xs) {
                                        Text(day, format: .dateTime.weekday(.narrow)).font(.caption2)
                                        Image(systemName: weeklyDates[progress.id, default: []].contains(day) ? "checkmark.circle.fill" : "circle")
                                            .font(.caption)
                                    }
                                    .foregroundStyle(theme.accentColor)
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(Text(day, format: .dateTime.month().day()))
                                    .accessibilityValue(weeklyDates[progress.id, default: []].contains(day) ? Text("Completed") : Text("No record"))
                                }
                            }
                            habitRows([progress])
                        }
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("life-habit-group-weekly")
            }
            let upcoming = filteredProgresses(viewModel.upcomingHabitProgresses)
            if !upcoming.isEmpty {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    DisclosureGroup(isExpanded: $showsUpcoming) {
                        timeOfDayRows(upcoming)
                    } label: {
                        Text("Upcoming Habits").font(.headline).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("life-upcoming-toggle")
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("life-habit-group-upcoming")
            }
        }
        .id(LifeScrollAnchor.checklist)
        .confirmationDialog(
            "More actions",
            isPresented: Binding(
                get: { actionSelection != nil },
                set: { if !$0 { actionSelection = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let progress = selectedActionProgress {
                habitActionItems(for: progress, deferred: true)
            }
            Button("Cancel", role: .cancel) {
                actionSelection = nil
            }
        }
    }

    private func habitGroupHeader(_ title: LocalizedStringKey, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Text(count.formattedWithSeparator)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.top, DS.Spacing.xs)
    }

    private func timeOfDayRows(_ progresses: [HabitProgress]) -> some View {
        let overdue = progresses.filter(\.isOverdue)
        let groups = groupedProgresses(progresses.filter { !$0.isOverdue })
        return VStack(alignment: .leading, spacing: DS.Spacing.md) {
            if !overdue.isEmpty {
                Text("Overdue").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                habitRows(overdue)
            }
            ForEach(groups, id: \.timeOfDay) { group in
                if groups.count > 1 || group.timeOfDay != .anytime {
                    timeOfDayHeader(group.timeOfDay, count: group.items.count)
                }
                habitRows(group.items)
            }
        }
    }

    private func habitRows(_ progresses: [HabitProgress]) -> some View {
        ForEach(progresses) { progress in
            HabitRowView(
                progress: progress,
                onToggle: { toggleCheck(habitId: progress.id) },
                onUpdateValue: { value in updateValue(habitId: progress.id, value: value) },
                trailingAccessory: AnyView(habitActionsButton(for: progress)),
                onValidateValue: { value in
                    guard let habit = habitsByID[progress.id] else { return false }
                    guard viewModel.prepareLogReplacement(for: habit, value: value, additionalLogs: habitLogs) != nil else { return false }
                    viewModel.didFinishSaving()
                    return true
                }
            )
            .contextMenu {
                habitActionItems(for: progress, deferred: true)
            }
        }
    }

    private var selectedActionProgress: HabitProgress? {
        guard let actionSelection else { return nil }
        return viewModel.habitProgresses.first { $0.id == actionSelection.id }
    }

    private func habitActionsButton(for progress: HabitProgress) -> some View {
        Button {
            actionSelection = HabitActionSelection(id: progress.id)
        } label: {
            Label("More actions", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .background(.ultraThinMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(habitActionsIdentifier(for: progress))
    }

    private func habitActionsIdentifier(for progress: HabitProgress) -> String {
        "life-habit-actions-\(progress.name)"
    }

    @ViewBuilder
    private func habitActionItems(for progress: HabitProgress, deferred: Bool) -> some View {
        let habit = habitsByID[progress.id]

        Button {
            performHabitAction(deferred: deferred) {
                if let habit {
                    viewModel.startEditing(habit)
                }
            }
        } label: {
            Label("Edit", systemImage: "pencil")
        }
        .accessibilityIdentifier("life-habit-action-edit")
        .disabled(habit == nil)

        if progress.isCycleBased {
            Button {
                performHabitAction(deferred: deferred) {
                    snoozeCycle(habitId: progress.id, days: 1)
                }
            } label: {
                Label("Snooze 1 Day", systemImage: "clock.arrow.trianglehead.2.counterclockwise.rotate.90")
            }
            .accessibilityIdentifier("life-habit-action-snooze")
            .disabled(!progress.isDue || progress.isCompleted)

            Button {
                performHabitAction(deferred: deferred) {
                    skipCycle(habitId: progress.id)
                }
            } label: {
                Label("Skip Cycle", systemImage: "forward.end")
            }
            .accessibilityIdentifier("life-habit-action-skip")
            .disabled(!progress.isDue || progress.isCompleted)
        }

        if let habit, !habit.isAutoLinked {
            Button {
                performHabitAction(deferred: deferred) {
                    pastSelection = PastSelection(habit: habit)
                }
            } label: {
                Label("Past Record", systemImage: "clock.arrow.circlepath")
            }
            .accessibilityIdentifier("life-habit-action-past-record")
        }

        Button {
            performHabitAction(deferred: deferred) {
                presentHistory(for: progress.id)
            }
        } label: {
            Label("History", systemImage: "clock.badge.checkmark")
        }
        .accessibilityIdentifier("life-habit-action-history")

        Button(role: .destructive) {
            performHabitAction(deferred: deferred) {
                if let habit {
                    withAnimation {
                        habit.isArchived = true
                    }
                }
            }
        } label: {
            Label("Archive", systemImage: "archivebox")
        }
        .accessibilityIdentifier("life-habit-action-archive")
        .disabled(habit == nil)
    }

    // MARK: - Auto Achievements

    private func autoAchievementsSection() -> some View {
        WorkoutAchievementBoard(
            customGoals: viewModel.autoLinkedProgresses,
            metrics: viewModel.autoExerciseProgresses,
            isExpanded: $showsDefaultGoals,
            actionButton: { progress in
                AnyView(habitActionsButton(for: progress)
                    .accessibilityLabel(String(localized: "More actions for \(progress.name)")))
            },
            contextMenu: { progress in AnyView(habitActionItems(for: progress, deferred: true)) }
        )
    }

    // MARK: - Hero

    private var heroSection: some View {
        LifeHabitHeroView(
            completedCount: viewModel.completedCount,
            totalCount: viewModel.totalActiveCount,
            progresses: viewModel.todayHabitProgresses,
            day: Date()
        )
    }

    private func timeOfDayHeader(_ timeOfDay: HabitTimeOfDay, count: Int) -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: timeOfDay.iconName)
                .font(.caption)
                .foregroundStyle(DS.Color.tabLife)
            Text(timeOfDay.displayName)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            Spacer()
            Text("\(count)")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.top, DS.Spacing.xs)
    }

    // MARK: - Actions

    private func allLogs(for habit: HabitDefinition) -> [HabitLog] {
        let merged = (habit.logs ?? []) + habitLogs.filter { $0.habitDefinition?.id == habit.id }
        return Array(Dictionary(merged.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last }).values)
    }

    private func insertLog(_ log: HabitLog, into habit: HabitDefinition) {
        LifeHabitLogSync.insert(log, into: habit)
        modelContext.insert(log)
    }

    private func deleteLogs(_ logs: [HabitLog], from habit: HabitDefinition) {
        guard !logs.isEmpty else { return }

        LifeHabitLogSync.delete(logs, from: habit)

        for log in logs {
            modelContext.delete(log)
        }
    }

    private func toggleCheck(habitId: UUID) {
        guard let habit = habitsByID[habitId],
              let progress = viewModel.habitProgresses.first(where: { $0.id == habitId }),
              !progress.isAutoLinked else { return }
        if progress.isCycleBased && !progress.isCompleted && !progress.canCompleteCycle { return }
        _ = replaceValue(for: habit, value: progress.isCompleted ? 0 : habit.goalValue)
    }

    private func updateValue(habitId: UUID, value: Double) {
        guard let habit = habitsByID[habitId] else { return }
        _ = replaceValue(for: habit, value: value)
    }

    @discardableResult
    private func replaceValue(for habit: HabitDefinition, value: Double, date: Date = Date(), isPastEntry: Bool = false, explicitNotDone: Bool = false, persist: Bool = false) -> Bool {
        guard let replacement = viewModel.prepareLogReplacement(
            for: habit, value: value, date: date, isPastEntry: isPastEntry, additionalLogs: habitLogs, explicitNotDone: explicitNotDone
        ) else { return false }
        let wasCompleted = viewModel.habitProgresses.first { $0.id == habit.id }?.isCompleted ?? false
        let saved = replacement.existingLogs.map {
            SavedLog(date: $0.date, value: $0.value, completedAt: $0.completedAt, memo: $0.memo)
        }
        let removedIDs = Set(replacement.existingLogs.map(\.id))
        let remainingLogs = persist ? allLogs(for: habit).filter { !removedIDs.contains($0.id) } : []
        let didApply = withAnimation(DS.Animation.snappy) {
            if persist { return LifeHabitLogSync.persist(replacement, to: habit, in: modelContext) }
            LifeHabitLogSync.apply(replacement, to: habit, in: modelContext)
            return true
        }
        viewModel.didFinishSaving()
        guard didApply else { return false }
        undoRecord = UndoRecord(habitID: habit.id, removed: saved,
                                insertedIDs: Set(replacement.newLog.map { [$0.id] } ?? []), expectedSignature: logSignature(replacement.newLog.map { [$0] } ?? []), date: Calendar.current.startOfDay(for: date))
        viewModel.refreshReminderSchedule(for: habit, additionalLogs: persist ? remainingLogs : allLogs(for: habit),
                                          todayExerciseExists: todayExerciseExists)
        // After an explicit save, the @Query change drives recomputation with
        // current models instead of retaining references to persisted deletes.
        guard !persist else { return true }
        recalculate()
        let isCompleted = viewModel.habitProgresses.first { $0.id == habit.id }?.isCompleted ?? false
        if !isPastEntry && !showsCompleted && wasCompleted != isCompleted { todayFocused = true }
        return true
    }

    private func logSignature(_ logs: [HabitLog]) -> Int {
        var hasher = Hasher()
        for log in logs.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            hasher.combine(log.id)
            hasher.combine(log.value)
            hasher.combine(log.date)
            hasher.combine(log.completedAt)
            hasher.combine(log.memo)
        }
        return hasher.finalize()
    }

    private func undoLastRecord(_ record: UndoRecord) {
        guard let habit = habitsByID[record.habitID] else { undoRecord = nil; return }
        let current = allLogs(for: habit).filter { !$0.isAutoCompleted && Calendar.current.isDate($0.date, inSameDayAs: record.date) }
        guard logSignature(current) == record.expectedSignature else { undoRecord = nil; return }
        withAnimation(DS.Animation.snappy) {
            deleteLogs(allLogs(for: habit).filter { record.insertedIDs.contains($0.id) }, from: habit)
            for saved in record.removed {
                insertLog(HabitLog(date: saved.date, value: saved.value, completedAt: saved.completedAt, memo: saved.memo), into: habit)
            }
        }
        undoRecord = nil
        viewModel.refreshReminderSchedule(for: habit, additionalLogs: allLogs(for: habit), todayExerciseExists: todayExerciseExists)
        recalculate()
        todayFocused = true
    }

    private func skipCycle(habitId: UUID) {
        guard let habit = habitsByID[habitId] else { return }
        guard habit.frequency.intervalDays != nil else { return }
        guard let snapshot = viewModel.cycleSnapshot(for: habit, additionalLogs: allLogs(for: habit)), snapshot.isDue else { return }

        if let log = viewModel.createCycleActionLog(for: habit, action: .skip) {
            insertLog(log, into: habit)
            undoRecord = UndoRecord(habitID: habit.id, removed: [], insertedIDs: [log.id],
                expectedSignature: logSignature(allLogs(for: habit).filter { !$0.isAutoCompleted && Calendar.current.isDate($0.date, inSameDayAs: log.date) }), date: log.date)
            viewModel.didFinishSaving()
            viewModel.refreshReminderSchedule(for: habit, additionalLogs: allLogs(for: habit), todayExerciseExists: todayExerciseExists)
            recalculate()
        }
    }

    private func snoozeCycle(habitId: UUID, days: Int) {
        guard let habit = habitsByID[habitId] else { return }
        guard habit.frequency.intervalDays != nil else { return }
        guard let snapshot = viewModel.cycleSnapshot(for: habit, additionalLogs: allLogs(for: habit)), snapshot.isDue else { return }
        guard let snoozeDate = viewModel.suggestedSnoozeDate(for: habit, days: days, additionalLogs: allLogs(for: habit)) else { return }
        guard let nextDueDate = snapshot.nextDueDate else { return }
        guard snoozeDate > nextDueDate else { return }

        if let log = viewModel.createCycleActionLog(for: habit, action: .snooze, date: snoozeDate) {
            insertLog(log, into: habit)
            undoRecord = UndoRecord(habitID: habit.id, removed: [], insertedIDs: [log.id],
                expectedSignature: logSignature(allLogs(for: habit).filter { !$0.isAutoCompleted && Calendar.current.isDate($0.date, inSameDayAs: log.date) }), date: log.date)
            viewModel.didFinishSaving()
            viewModel.refreshReminderSchedule(for: habit, additionalLogs: allLogs(for: habit), todayExerciseExists: todayExerciseExists)
            recalculate()
        }
    }

    private func presentHistory(for id: UUID) {
        guard let habit = habitsByID[id] else {
            historySelection = nil
            return
        }
        historySelection = HabitHistorySelection(
            id: id,
            habitName: habit.name,
            iconCategory: habit.iconCategory,
            habitType: habit.habitType,
            entries: viewModel.historyEntries(for: habit, additionalLogs: allLogs(for: habit)),
            onAddPastRecord: {
                historySelection = nil
                Task { @MainActor in
                    await Task.yield()
                    pastSelection = PastSelection(habit: habit)
                }
            }
        )
    }

    private func recalculate() {
        // Correction #68: rebuild O(1) lookup dictionary
        // Correction #104: uniquingKeysWith instead of uniqueKeysWithValues
        habitsByID = Dictionary(habits.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        if let selection = historySelection {
            presentHistory(for: selection.id)
        }
        viewModel.calculateProgresses(
            habits: habits,
            todayExerciseExists: todayExerciseExists,
            additionalLogs: habitLogs
        )
        recalculateAnalytics()
    }

    private func recalculateWorkouts() {
        let now = Date()
        historyWeek = LifeAutoAchievementService.weekStart(containing: now)
        viewModel.calculateAutoExerciseProgresses(
            exerciseRecords: exerciseRecords, healthKitWorkouts: canLoadHealthKitData ? healthWorkouts.workouts : [], referenceDate: now
        )
        recalculate()
    }

    private func recalculateAnalytics() {
        let manualHabits = habits.filter { !$0.isAutoLinked }
        let manualByID = Dictionary(manualHabits.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let eligibleLogs = HabitLogResolution.resolve(habitLogs).filter { log in
            guard !log.isAutoCompleted, let id = log.habitDefinition?.id, let habit = manualByID[id] else { return false }
            return log.date >= Calendar.current.startOfDay(for: habit.createdAt) && log.date <= Date()
        }
        let logSnapshots = eligibleLogs.map { log in
            HabitLogSnapshot(
                habitID: log.habitDefinition?.id ?? UUID(),
                date: log.date,
                value: log.value,
                memo: log.memo
            )
        }
        let habitSnapshots = manualHabits.map { habit in
            HabitSnapshot(
                id: habit.id,
                name: habit.name,
                goalValue: habit.goalValue,
                frequencyTypeRaw: habit.frequencyTypeRaw,
                weeklyTargetDays: habit.weeklyTargetDays
            )
        }

        heroTrendPoints = LifeHeroTrend.points(
            habits: zip(manualHabits, habitSnapshots).map { habit, snapshot in
                LifeHeroHabitSnapshot(
                    analyticsHabit: snapshot,
                    createdAt: habit.createdAt,
                    isAutoLinked: habit.isAutoLinked
                )
            },
            logs: HabitLogResolution.resolve(habitLogs).map { log in
                LifeHeroLogSnapshot(
                    analyticsLog: HabitLogSnapshot(
                        habitID: log.habitDefinition?.id ?? UUID(),
                        date: log.date,
                        value: log.value,
                        memo: log.memo
                    ),
                    isAutoCompleted: log.isAutoCompleted
                )
            },
            dayCount: 28
        )

        var calendar = Calendar.current
        calendar.firstWeekday = 2
        let weekStart = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? calendar.startOfDay(for: Date())
        currentWeekTrend = heroTrendPoints.filter { $0.date >= weekStart }
        weeklyDays = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: weekStart) }
        let weekLogs = Dictionary(grouping: eligibleLogs.filter { $0.date >= weekStart && $0.value > 0 }, by: { $0.habitDefinition?.id })
        weeklyDates = Dictionary(manualHabits.map { habit in
            let totals = Dictionary(grouping: weekLogs[habit.id] ?? [], by: { calendar.startOfDay(for: $0.date) })
            return (habit.id, Set(totals.filter { $0.value.reduce(0) { $0 + $1.value } >= habit.goalValue }.map(\.key)))
        }, uniquingKeysWith: { _, last in last })
        weeklyCompletedDays = weeklyDates.mapValues(\.count)

        weeklyRates = HabitAnalyticsService.weeklyCompletionRates(
            logs: logSnapshots, habits: habitSnapshots
        )
        monthlyRates = HabitAnalyticsService.monthlyCompletionRates(
            logs: logSnapshots, habits: habitSnapshots
        )
        heatmapData = HabitAnalyticsService.dailyCompletionCounts(
            logs: logSnapshots, habits: habitSnapshots
        )
        weeklyReport = HabitAnalyticsService.weeklyReport(
            logs: logSnapshots, habits: habitSnapshots
        )
    }

    private func performHabitAction(deferred: Bool, _ action: @escaping () -> Void) {
        if deferred {
            performDeferredHabitAction(action)
        } else {
            action()
        }
    }

    private func performDeferredHabitAction(_ action: @escaping () -> Void) {
        Task { @MainActor in
            // Let the current menu/dialog dismiss before mutating the host row or opening sheets.
            await Task.yield()
            action()
        }
    }
}

struct HabitHistorySheet: View {
    let habitName: String
    let iconCategory: HabitIconCategory
    let habitType: HabitType
    let entries: [LifeViewModel.HabitHistoryEntry]
    var onAddPastRecord: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header

                if let onAddPastRecord {
                    Button(action: onAddPastRecord) {
                        Label("Past Record", systemImage: "plus")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .accessibilityIdentifier("life-habit-history-past-record")
                }
                Divider()

                if entries.isEmpty {
                    emptyState
                } else {
                    entryList
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityIdentifier("life-habit-history-scroll")
        .background { SheetWaveBackground() }
        .presentationDetents([.medium, .large])
    }

    // MARK: - Header

    private var header: some View {
        HeroCard(tintColor: iconCategory.themeColor) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack(alignment: .top, spacing: DS.Spacing.sm) {
                    Image(systemName: iconCategory.iconName)
                        .font(.title3)
                        .foregroundStyle(colorScheme == .light
                            ? iconCategory.themeColor.mix(with: .black, by: 0.35)
                            : iconCategory.themeColor)
                        .frame(minWidth: 40, minHeight: 40)
                        .background(iconCategory.themeColor.opacity(DS.Opacity.light), in: Circle())
                        .accessibilityHidden(true)
                    if !dynamicTypeSize.isAccessibilitySize {
                        historyTitle
                    }
                    Spacer(minLength: 0)
                    closeButton
                }
                if dynamicTypeSize.isAccessibilitySize {
                    historyTitle
                }
                Text(String(localized: "\(entries.count) records"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("life-habit-history-count")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, DS.Spacing.md)
        .padding(.top, DS.Spacing.sm)
        .padding(.bottom, DS.Spacing.md)
    }

    private var historyTitle: some View {
        Text(habitName)
            .font(DS.Typography.sectionTitle)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("life-habit-history-screen")
    }

    private var closeButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(.title3)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(.secondary)
                .frame(minWidth: 48, minHeight: 48)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("life-habit-history-close")
    }

    // MARK: - Entry List

    // Hoist today's startOfDay outside ForEach to avoid per-row Calendar allocation
    private var todayStartOfDay: Date {
        Calendar.current.startOfDay(for: Date())
    }

    private var entryList: some View {
        let today = todayStartOfDay
        return LazyVStack(spacing: 0) {
            ForEach(entries) { entry in
                entryRow(entry, today: today)

                if entry.id != entries.last?.id {
                    Divider()
                        .padding(.leading, 52)
                }
            }
        }
        .padding(.horizontal, DS.Spacing.md)
    }

    private func entryRow(_ entry: LifeViewModel.HabitHistoryEntry, today: Date) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    HStack(alignment: .top, spacing: DS.Spacing.sm) {
                        entryActionIcon(entry)
                        entryContent(entry)
                    }
                    entryDate(entry, today: today, alignment: .leading)
                        .padding(.leading, 32 + DS.Spacing.sm)
                }
            } else {
                HStack(spacing: DS.Spacing.sm) {
                    entryActionIcon(entry)
                    entryContent(entry)
                    Spacer()
                    entryDate(entry, today: today, alignment: .trailing)
                }
            }
        }
        .padding(.vertical, DS.Spacing.sm)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("life-habit-history-row-\(entry.id.uuidString.prefix(8))")
    }

    private func entryActionIcon(_ entry: LifeViewModel.HabitHistoryEntry) -> some View {
        Image(systemName: entry.isExplicitlyNotDone ? "minus.circle" : iconName(for: entry.action))
            .font(.body)
            .foregroundStyle(entry.isExplicitlyNotDone ? Color.secondary : color(for: entry.action))
            .frame(minWidth: 36, minHeight: 36)
            .background {
                Circle()
                    .fill((entry.isExplicitlyNotDone ? Color.secondary : color(for: entry.action)).opacity(0.12))
            }
    }

    private func entryContent(_ entry: LifeViewModel.HabitHistoryEntry) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let completedAt = entry.completedAt,
               Calendar.current.startOfDay(for: completedAt) > Calendar.current.startOfDay(for: entry.date),
               entry.action == .complete {
                Text("Recorded later")
                    .font(.caption2).foregroundStyle(.secondary)
                    .accessibilityIdentifier("life-habit-history-late-\(entry.id)")
            }
            Text(actionTitle(for: entry))
                .font(.subheadline)
                .fontWeight(.medium)
                .fixedSize(horizontal: false, vertical: true)

            Text(entry.isAutoCompleted ? "Automatic record" : "Manual entry")
                .font(.caption2).foregroundStyle(.secondary)
            if entry.action == .complete && !entry.isExplicitlyNotDone {
                Text(valueDescription(for: entry))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func entryDate(
        _ entry: LifeViewModel.HabitHistoryEntry,
        today: Date,
        alignment: HorizontalAlignment
    ) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(relativeDate(entry.date, today: today))
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: DS.Spacing.md) {
            Spacer()
            Image(systemName: "clock.badge.questionmark")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)
            Text("No History")
                .font(.headline)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("life-habit-history-empty")
            Text("Complete this habit to start building your history")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(DS.Spacing.xl)
        .frame(minHeight: 200)
    }

    // MARK: - Helpers

    private func actionTitle(for entry: LifeViewModel.HabitHistoryEntry) -> String {
        if entry.isExplicitlyNotDone { return String(localized: "Did not do") }
        if entry.action == .complete && entry.value < entry.goalValue { return String(localized: "Recorded") }
        return switch entry.action {
        case .complete: String(localized: "Completed")
        case .skip: String(localized: "Skipped")
        case .snooze: String(localized: "Snoozed")
        }
    }

    private func valueDescription(for entry: LifeViewModel.HabitHistoryEntry) -> String {
        if entry.habitType == .check { return String(localized: "Done") }
        let format = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(0...3))
        let value = entry.value.isFinite ? max(0, entry.value).formatted(format) : "—"
        let goal = entry.goalValue.isFinite ? max(0, entry.goalValue).formatted(format) : "—"
        let unit = entry.goalUnit ?? (entry.habitType == .duration ? String(localized: "min") : "")
        if unit.isEmpty { return String(localized: "\(value)/\(goal)") }
        return String(localized: "\(value)/\(goal) \(unit)")
    }

    private func relativeDate(_ date: Date, today: Date) -> String {
        let calendar = Calendar.current
        let target = calendar.startOfDay(for: date)
        let days = calendar.dateComponents([.day], from: target, to: today).day ?? 0

        switch days {
        case 0: return String(localized: "Today")
        case 1: return String(localized: "Yesterday")
        default: return String(localized: "\(days) days ago")
        }
    }

    private func iconName(for action: HabitCycleAction) -> String {
        switch action {
        case .complete: "checkmark.circle.fill"
        case .skip: "forward.end.fill"
        case .snooze: "clock.arrow.trianglehead.2.counterclockwise.rotate.90"
        }
    }

    private func color(for action: HabitCycleAction) -> Color {
        switch action {
        case .complete: DS.Color.positive
        case .skip: DS.Color.negative
        case .snooze: DS.Color.tabWellness
        }
    }
}

// MARK: - Archived Habit Count (Isolated @Query)
// Separate view to avoid triggering HabitListQueryView re-layout (Correction #179 pattern).

private struct ArchivedHabitCountView: View {
    @Query(
        filter: #Predicate<HabitDefinition> { $0.isArchived }
    ) private var archivedHabits: [HabitDefinition]

    var body: some View {
        if !archivedHabits.isEmpty {
            NavigationLink(value: LifeRoute.habitManagement) {
                HStack(spacing: DS.Spacing.sm) {
                    Image(systemName: "archivebox")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    CardNavigationHeader(minimumHeight: 0) {
                        Text(String(localized: "\(archivedHabits.count) archived habits"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(DS.Spacing.md)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("life-archived-habits-link")
        }
    }
}

#Preview {
    @Previewable @State var historySelection: HabitHistorySelection?
    NavigationStack {
        LifeView(historySelection: $historySelection)
    }
    .modelContainer(for: [HabitDefinition.self, HabitLog.self, ExerciseRecord.self], inMemory: true)
}
