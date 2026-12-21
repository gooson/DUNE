import SwiftUI
import SwiftData

enum ActivityRecordChangeFingerprint {
    static func make(from records: [ExerciseRecord]) -> Int {
        var hasher = Hasher()

        for record in records {
            hasher.combine(record.id)
            hasher.combine(record.date)
            hasher.combine(record.exerciseType)
            hasher.combine(record.duration)
            hasher.combine(record.calories)
            hasher.combine(record.distance)
            hasher.combine(record.stepCount)
            hasher.combine(record.averagePaceSecondsPerKm)
            hasher.combine(record.averageCadenceStepsPerMinute)
            hasher.combine(record.elevationGainMeters)
            hasher.combine(record.floorsAscended)
            hasher.combine(record.cardioMachineLevelAverage)
            hasher.combine(record.cardioMachineLevelMax)
            hasher.combine(record.isFromHealthKit)
            hasher.combine(record.healthKitWorkoutID)
            hasher.combine(record.exerciseDefinitionID)
            hasher.combine(record.primaryMusclesRaw)
            hasher.combine(record.secondaryMusclesRaw)
            hasher.combine(record.equipmentRaw)
            hasher.combine(record.estimatedCalories)
            hasher.combine(record.calorieSourceRaw)
            hasher.combine(record.rpe)
            hasher.combine(record.autoIntensityRaw)
            hasher.combine(record.cardioFitnessVO2Max)
            hasher.combine(record.createdAt)

            for set in record.completedSets {
                hasher.combine(set.id)
                hasher.combine(set.setNumber)
                hasher.combine(set.setTypeRaw)
                hasher.combine(set.weight)
                hasher.combine(set.reps)
                hasher.combine(set.duration)
                hasher.combine(set.distance)
                hasher.combine(set.intensity)
                hasher.combine(set.isCompleted)
                hasher.combine(set.restDuration)
            }
        }

        return hasher.finalize()
    }
}

struct NotificationActivityDestination: Identifiable, Hashable {
    let destination: ActivityDetailDestination
    let requestID: Int

    var id: String {
        switch destination {
        case .muscleMap:
            "muscle-map-\(requestID)"
        case .personalRecords:
            "personal-records-\(requestID)-\(destination.hashValue)"
        case .competition, .competitionScore, .competitionRanking, .competitionSettings, .competitionRankDetail:
            "competition-\(requestID)-\(destination.hashValue)"
        case .consistency:
            "consistency-\(requestID)"
        case .exerciseMix:
            "exercise-mix-\(requestID)"
        case .trainingReadiness:
            "training-readiness-\(requestID)"
        case .workoutLoadDetail:
            "workout-load-detail-\(requestID)"
        case .weeklyStats:
            "weekly-stats-\(requestID)"
        case .injuryRisk:
            "injury-risk-\(requestID)"
        case .weeklyReport:
            "weekly-report-\(requestID)"
        }
    }
}

/// Activity tab — Hero-first layout.
/// Layout: readiness/recovery → workout choice → recent records/achievements → cumulative analysis.
struct ActivityView: View {
    private struct ExerciseStartConfiguration: Identifiable {
        let id = UUID()
        let exercise: ExerciseDefinition
        var templateEntry: TemplateEntry? = nil
        var routine: WorkoutMenuRoutine? = nil
        var planEntryID: UUID? = nil
    }

    private enum PendingQuickStartAction {
        case exercise(ExerciseDefinition)
        case template(WorkoutTemplate)
    }

    @Environment(\.requestWorkoutHealthAccess) private var requestWorkoutHealthAccess
    @State private var viewModel: ActivityViewModel
    @State private var weeklyPlanStore = WeeklyWorkoutPlanStore.shared
    @State private var completionCoordinator = WorkoutPlanCompletionCoordinator.shared
    @State private var showingExercisePicker = false
    @State private var showingAllRecentWorkouts = false
    @State private var showsReadinessHistory = false
    @State private var showingAIWorkoutBuilder = false
    @State private var showingWorkoutMenu = false
    @State private var saveRecommendationAsTemplate: WorkoutTemplateRecommendation?
    @State private var exerciseStartConfiguration: ExerciseStartConfiguration?
    @State private var pendingQuickStartAction: PendingQuickStartAction?
    @State private var templateConfig: TemplateWorkoutConfig?
    @State private var workoutReview = WorkoutReviewFlow()
    @State private var templatePlanLink = WorkoutTemplatePlanLink()
    @State private var templateLaunchError: String?
    @State private var selectedMuscle: MuscleGroup?
    @State private var showingPRInfo = false
    @State private var showingConsistencyInfo = false
    @State private var showingExerciseMixInfo = false
    @State private var handledNotificationRouteSignal: Int?
    @State private var activeNotificationRouteSignal: Int?
    @State private var notificationWorkoutDestinationID: String?
    @State private var notificationWorkoutLookup: [String: WorkoutSummary] = [:]
    @State private var notificationActivityDestination: NotificationActivityDestination?
    @State private var missingNotificationWorkoutID: String?
    @State private var syncToastMessage: String?
    @State private var syncToastDismissTask: Task<Void, Never>?
    @State private var hasCompletedWidgetReadinessLoad = false
    @State private var handledWidgetReadinessRequestSignal = 0
    @Environment(\.modelContext) private var modelContext

    private let library: ExerciseLibraryQuerying = ExerciseLibraryService.shared

    @Query(sort: \ExerciseRecord.date, order: .reverse) private var recentRecords: [ExerciseRecord]
    @Query(sort: \WorkoutTemplate.name) private var widgetPlanTemplates: [WorkoutTemplate]
    @Query(sort: \CustomExercise.createdAt, order: .reverse) private var customExercises: [CustomExercise]
    @Query(sort: \ExerciseDefaultRecord.lastUsedDate, order: .reverse) private var exerciseDefaults: [ExerciseDefaultRecord]
    @Query(filter: #Predicate<InjuryRecord> { $0.endDate == nil },
           sort: \InjuryRecord.startDate, order: .reverse) private var activeInjuryRecords: [InjuryRecord]

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appTheme) private var theme
    @Environment(\.artistTabPlaybackVisible) private var artistTabPlaybackVisible
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var cachedInjuryConflicts: [InjuryConflict] = []
    private let conflictUseCase = CheckInjuryConflictUseCase()
    private let scrollToTopSignal: Int
    private let notificationWorkoutID: String?
    private let notificationRouteSignal: Int
    private let shortcutTemplateID: UUID?
    private let shortcutTemplateSignal: Int
    private let notificationPersonalRecordsSignal: Int
    private let widgetReadinessRequestSignal: Int
    private let onWidgetReadinessReady: (@MainActor () -> Void)?

    private enum ScrollAnchor: Hashable {
        case top
    }

    private struct RecordsUpdateKey: Equatable {
        let count: Int
        let fingerprint: Int
    }

    private var isRegular: Bool { sizeClass == .regular }

    private var contentMaxWidth: CGFloat {
        guard isRegular else { return .infinity }
        return ActivityTabletGrid.isEnabled ? ActivityTabletGrid.contentMaxWidth : DS.Layout.rootContentMaxWidth
    }

    private struct LoadTrigger: Equatable {
        let refreshSignal: Int
        let canReadHealth: Bool
    }

    private let refreshSignal: Int
    private let canLoadHealthKitData: Bool
    private let scoreRefreshService: ScoreRefreshService?

    private var recordsUpdateKey: RecordsUpdateKey {
        RecordsUpdateKey(
            count: recentRecords.count,
            fingerprint: recentRecordsFingerprint
        )
    }

    private var recentRecordsFingerprint: Int {
        ActivityRecordChangeFingerprint.make(from: recentRecords)
    }

    private var activeInjurySnapshot: [InjuryInfo] {
        activeInjuryRecords.map { $0.toInjuryInfo() }
    }

    private var scheduledRoutineFingerprint: [String] {
        weeklyPlanStore.plan.items(on: .now).compactMap { entry in
            guard !entry.isCompleted, let routine = entry.routine else { return nil }
            return "\(entry.id.uuidString):\(entry.revision.uuidString):\(routine.rawValue)"
        }
    }

    init(
        sharedHealthDataService: SharedHealthDataService? = nil,
        scoreRefreshService: ScoreRefreshService? = nil,
        scrollToTopSignal: Int = 0,
        refreshSignal: Int = 0,
        canLoadHealthKitData: Bool = true,
        notificationWorkoutID: String? = nil,
        notificationRouteSignal: Int = 0,
        shortcutTemplateID: UUID? = nil,
        shortcutTemplateSignal: Int = 0,
        notificationPersonalRecordsSignal: Int = 0,
        widgetReadinessRequestSignal: Int = 0,
        onWidgetReadinessReady: (@MainActor () -> Void)? = nil
    ) {
        _viewModel = State(initialValue: ActivityViewModel(sharedHealthDataService: sharedHealthDataService, scoreRefreshService: scoreRefreshService))
        self.scrollToTopSignal = scrollToTopSignal
        self.refreshSignal = refreshSignal
        self.canLoadHealthKitData = canLoadHealthKitData
        self.scoreRefreshService = scoreRefreshService
        self.notificationWorkoutID = notificationWorkoutID
        self.notificationRouteSignal = notificationRouteSignal
        self.shortcutTemplateID = shortcutTemplateID
        self.shortcutTemplateSignal = shortcutTemplateSignal
        self.notificationPersonalRecordsSignal = notificationPersonalRecordsSignal
        self.widgetReadinessRequestSignal = widgetReadinessRequestSignal
        self.onWidgetReadinessReady = onWidgetReadinessReady
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Color.clear
                    .frame(width: 0, height: 0)
                    .id(ScrollAnchor.top)

                VStack(spacing: DS.Spacing.lg) {
                    if viewModel.isLoading && viewModel.weeklyExerciseMinutes.isEmpty {
                        // Keep the first screen and workout entry available while health data loads.
                        themeReadinessPreview
                        ProgressView()
                            .frame(maxWidth: .infinity, minHeight: 100)
                    } else {
                        themeReadinessPreview
                        DailyWorkoutLoadCard(snapshot: viewModel.dailyWorkoutLoad)
                        activityFlowContent
                    }
                }
                .padding()
                .frame(maxWidth: contentMaxWidth)
                .frame(maxWidth: .infinity)
                .coordinateSpace(name: TabHeroStartLine.coordinateSpace)
            }
            .accessibilityIdentifier("activity-root-scroll")
            .waveRefreshable {
                await viewModel.loadActivityData(canReadHealth: canLoadHealthKitData)
            }
            .onChange(of: scrollToTopSignal) { _, _ in
                withAnimation(DS.Animation.standard) {
                    proxy.scrollTo(ScrollAnchor.top, anchor: .top)
                }
            }
        }
        .backgroundPreferenceValue(TabHeroFramePreferenceKey.self) { heroFrame in
            TabWaveBackground()
                .environment(\.artistTabPlaybackVisible, artistTabPlaybackVisible
                    && !showingExercisePicker && !showingAIWorkoutBuilder
                    && saveRecommendationAsTemplate == nil && selectedMuscle == nil
                    && !showingPRInfo && !showingConsistencyInfo && !showingExerciseMixInfo
                    && exerciseStartConfiguration == nil && templateConfig == nil)
                .environment(\.tabHeroStartLineInset, heroFrame.map(TabHeroStartLine.inset(for:)))
        }
        .overlay(alignment: .top) {
            if let syncToastMessage {
                ActivitySyncToast(message: syncToastMessage) {
                    Task { await viewModel.loadActivityData(canReadHealth: canLoadHealthKitData) }
                }
                .padding(.horizontal, DS.Spacing.md)
                .padding(.top, DS.Spacing.sm)
                .transition(
                    .asymmetric(
                        insertion: .move(edge: .top).combined(with: .opacity),
                        removal: .opacity.combined(with: .scale(scale: 0.9, anchor: .top))
                    )
                )
                .animation(DS.Animation.snappy, value: syncToastMessage)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showingWorkoutMenu = true } label: {
                    Label("Workout Menu", systemImage: "figure.run")
                }
                .accessibilityIdentifier("activity-workout-menu")
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingExercisePicker = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityIdentifier("activity-toolbar-add")
            }
        }
        .sheet(isPresented: $showingExercisePicker, onDismiss: runPendingQuickStartAction) {
            ExercisePickerView(
                library: library,
                recentExerciseIDs: recentExerciseIDs,
                preferredExerciseIDs: preferredExerciseIDs,
                popularExerciseIDs: popularExerciseIDs,
                mode: .quickStart,
                onStartTemplate: startTemplateFromPicker
            ) { exercise in
                startExerciseFromPicker(exercise)
            }
        }
        .sheet(isPresented: $showingAIWorkoutBuilder) {
            TemplateFormView()
        }
        .sheet(item: $saveRecommendationAsTemplate) { recommendation in
            NavigationStack {
                TemplateFormView(
                    prefillName: recommendation.title,
                    prefillEntries: TemplateExerciseResolver.resolveExercises(
                        from: recommendation,
                        library: library
                    )?.map { TemplateExerciseResolver.defaultEntry(for: $0) } ?? []
                )
            }
        }
        .sheet(item: $selectedMuscle) { muscle in
            MuscleDetailPopover(
                muscle: muscle,
                fatigueState: viewModel.fatigueStates.first { $0.muscle == muscle },
                library: library
            )
        }
        .navigationDestination(for: HealthMetric.self) { metric in
            MetricDetailView(metric: metric)
        }
        .navigationDestination(for: AllDataDestination.self) { destination in
            AllDataView(category: destination.category)
        }
        .navigationDestination(for: TrainingVolumeDestination.self) { destination in
            switch destination {
            case .overview:
                TrainingVolumeDetailView()
            case .exerciseType(let typeKey, let displayName, let categoryRawValue, let equipmentRawValue):
                ExerciseTypeDetailView(
                    typeKey: typeKey,
                    displayName: displayName,
                    categoryRawValue: categoryRawValue,
                    equipmentRawValue: equipmentRawValue
                )
            }
        }
        .navigationDestination(for: ActivityDetailDestination.self) { destination in
            activityDetailView(for: destination)
        }
        .navigationDestination(for: WidgetScoreRoute.self) { route in
            TrainingReadinessDetailView(
                readiness: viewModel.trainingReadiness,
                scoreRefreshService: scoreRefreshService,
                initialPeriod: route.week ? .week : .day,
                fatigueStates: viewModel.readinessFatigueStates
            )
        }
        .navigationDestination(for: WidgetPlanRoute.self) { _ in
            WeeklyWorkoutPlanView(readiness: viewModel.trainingReadiness, onStartTemplate: startFromTemplate,
                                  onStartRoutine: { routine, id in startMenuRoutine(routine, entryID: id) },
                                  onStartPlannedTemplate: { template, id in startMenuTemplate(template, entryID: id) })
        }
        .navigationDestination(for: WidgetPreparePlanRoute.self) { route in
            widgetPreparation(for: route)
        }
        .navigationDestination(item: $notificationActivityDestination) { destination in
            activityDetailView(for: destination.destination)
        }
        .navigationDestination(item: $notificationWorkoutDestinationID) { workoutID in
            if let workout = notificationWorkoutLookup[workoutID] {
                HealthKitWorkoutDetailView(workout: workout)
            } else {
                NotificationTargetNotFoundView(workoutID: workoutID)
            }
        }
        .navigationDestination(item: $missingNotificationWorkoutID) { workoutID in
            NotificationTargetNotFoundView(workoutID: workoutID)
        }
        .sheet(isPresented: $showingPRInfo) {
            PersonalRecordsInfoSheet()
        }
        .sheet(isPresented: $showingConsistencyInfo) {
            ConsistencyInfoSheet()
        }
        .sheet(isPresented: $showingExerciseMixInfo) {
            ExerciseMixInfoSheet()
        }
        .workoutReviewHost(workoutReview)
        .sheet(item: $exerciseStartConfiguration, onDismiss: workoutReview.didDismiss) { configuration in
            ExerciseStartView(
                exercise: configuration.exercise,
                templateEntry: configuration.templateEntry,
                stairProgram: configuration.routine?.stairProgram,
                onRecordSaved: { recordID in
                    workoutReview.recordCompletion()
                    guard let entryID = configuration.planEntryID else { return }
                    completionCoordinator.submit(entryID: entryID, recordIDs: [recordID])
                }
            )
                .interactiveDismissDisabled()
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        }
        .fullScreenCover(item: $templateConfig, onDismiss: {
            clearTemplatePlanLink()
            workoutReview.didDismiss()
        }) { config in
            TemplateWorkoutContainerView(config: config) { recordID, isLast in
                if isLast { workoutReview.recordCompletion() }
                if let completion = templatePlanLink.saved(configID: config.id, recordID: recordID, isLast: isLast) {
                    completionCoordinator.submit(entryID: completion.entryID, recordIDs: completion.recordIDs)
                }
            }
        }
        // SwiftData sync churn should update derived state without restarting HealthKit queries.
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
            Task {
                await viewModel.loadActivityData(records: recentRecords, canReadHealth: canLoadHealthKitData)
            }
        }
        .task(id: LoadTrigger(refreshSignal: refreshSignal, canReadHealth: canLoadHealthKitData)) {
            hasCompletedWidgetReadinessLoad = false
            await viewModel.loadActivityData(records: recentRecords, canReadHealth: canLoadHealthKitData)
            guard !Task.isCancelled else { return }
            if !viewModel.isLoading {
                hasCompletedWidgetReadinessLoad = true
                deliverWidgetReadinessIfReady()
            }
            recomputeInjuryConflicts()
            recomputeInjuryRisk()
            await viewModel.generateWeeklyReport()
        }
        .onChange(of: widgetReadinessRequestSignal) { _, _ in
            deliverWidgetReadinessIfReady()
        }
        .onChange(of: viewModel.isLoading) { _, isLoading in
            guard !isLoading else { return }
            hasCompletedWidgetReadinessLoad = true
            deliverWidgetReadinessIfReady()
        }
        .onChange(of: viewModel.trainingReadiness, initial: true) { _, readiness in
            evaluatePlannedWorkoutRecommendations(readiness)
        }
        .onChange(of: scheduledRoutineFingerprint) { _, _ in
            evaluatePlannedWorkoutRecommendations(viewModel.trainingReadiness)
        }
        .task(id: notificationRouteSignal) {
            await handleExternalNotificationRoute()
        }
        .task(id: shortcutTemplateSignal) {
            guard shortcutTemplateSignal > 0, let shortcutTemplateID else { return }
            let templates = (try? modelContext.fetch(FetchDescriptor<WorkoutTemplate>())) ?? []
            guard let template = templates.first(where: { $0.id == shortcutTemplateID }),
                  !template.exerciseEntries.isEmpty else { return }
            startFromTemplate(template)
        }
        .task(id: notificationPersonalRecordsSignal) {
            await handleExternalPersonalRecordsRoute()
        }
        // Coalesce frequent SwiftData sync updates into a cancellable/debounced derived-state refresh.
        .task(id: recordsUpdateKey) {
            WorkoutTypeCorrectionStore.shared.backfillTitles(from: recentRecords)
            await viewModel.refreshSuggestionFromRecords(recentRecords)
            recomputeInjuryConflicts()
            recomputeInjuryRisk()
            await viewModel.generateWeeklyReport()
        }
        .onChange(of: activeInjurySnapshot) { _, _ in
            recomputeInjuryConflicts()
            recomputeInjuryRisk()
        }
        .onChange(of: viewModel.errorMessage) { _, newMessage in
            guard let newMessage, !newMessage.isEmpty else {
                dismissSyncToast()
                return
            }
            presentSyncToast(message: newMessage)
        }
        .onDisappear {
            syncToastDismissTask?.cancel()
            syncToastDismissTask = nil
        }
        .onAppear { completionCoordinator.retry() }
        .navigationDestination(isPresented: $showingAllRecentWorkouts) {
            ExerciseView()
        }
        .navigationDestination(isPresented: $showingWorkoutMenu) {
            WorkoutMenuView(
                recentWorkouts: viewModel.recentWorkouts,
                recentRecords: recentRecords,
                readiness: viewModel.trainingReadiness,
                onStartRoutine: startMenuRoutine,
                onStartTemplate: startMenuTemplate
            )
        }
        .alert("Plan Update Pending", isPresented: Binding(
            get: { completionCoordinator.errorMessage != nil },
            set: { if !$0 { completionCoordinator.errorMessage = nil } }
        )) {
            Button("Retry Plan Update") { completionCoordinator.retry() }
            Button("Close", role: .cancel) {}
        } message: {
            Text(completionCoordinator.errorMessage ?? "")
        }
        .alert("Template Unavailable", isPresented: Binding(
            get: { templateLaunchError != nil },
            set: { if !$0 { templateLaunchError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(templateLaunchError ?? "")
        }
        .englishNavigationTitle("Activity")
    }

    private func sectionHeaderLink<Destination: Hashable>(
        _ destination: Destination,
        identifier: String,
        label: AnyView
    ) -> AnyView {
        AnyView(
            NavigationLink(value: destination) {
                CardNavigationHeader { label }
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier(identifier)
        )
    }

    private var readinessMissingRecords: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            if requestWorkoutHealthAccess != nil {
                Text("Connect Apple Health to use heart and sleep records.")
                    .font(.headline)
                Text("You can choose which activity, sleep, body, and vital records DUNE can access.")
            } else if let progress = viewModel.readinessRecordProgress {
                if progress.needsHeartRateBaseline {
                    Text("Heart rate records are needed for each baseline.")
                        .font(.headline)
                    readinessBaselineProgress("HRV", days: progress.hrvDays)
                    readinessBaselineProgress("Resting Heart Rate", days: progress.restingHeartRateDays)
                }
                if progress.hrvDays >= CalculateTrainingReadinessUseCase.minimumBaselineDays,
                   !progress.hasRecentHRV {
                    Text("A recent HRV record is needed.")
                }
                if progress.restingHeartRateDays >= CalculateTrainingReadinessUseCase.minimumBaselineDays,
                   !progress.hasRecentRestingHeartRate {
                    Text("A recent resting heart rate record is needed.")
                }
                if !progress.hasRecentSleep {
                    Text("One sleep record from the last seven days is needed.")
                }
                if !progress.hasWorkout {
                    Text("A workout record is needed to estimate muscle recovery.")
                }
                if progress.hrvDays == 0, progress.restingHeartRateDays == 0, !progress.hasRecentSleep {
                    Text("Check DUNE’s access in the Health app if you already have records.")
                        .font(.footnote)
                }
            } else {
                Text("Could not check readiness records. Pull to refresh.")
                    .font(.headline)
            }
        }
        .font(.subheadline)
        .foregroundStyle(readinessInk.opacity(0.82))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("activity-readiness-evidence-state")
    }

    private func readinessBaselineProgress(_ label: LocalizedStringKey, days: Int) -> some View {
        let target = CalculateTrainingReadinessUseCase.minimumBaselineDays
        let available = min(days, target)
        return ProgressView(value: Double(available), total: Double(target)) {
            Text(label)
        } currentValueLabel: {
            Text("\(available.formattedWithSeparator) / \(target.formattedWithSeparator) days")
        }
        .tint(readinessInk.opacity(0.76))
    }

    private var readinessEdition: ArtistThemeEdition? { ArtistThemeEdition.forTheme(theme) }

    private var themeReadinessPreview: some View {
        VStack(alignment: .leading, spacing: 18) {
            NavigationLink(value: ActivityDetailDestination.trainingReadiness) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack {
                        CardNavigationHeader(
                            showsChevron: viewModel.trainingReadiness != nil,
                            minimumHeight: 44,
                            chevronColor: readinessInk
                        ) {
                            Text(verbatim: "READINESS")
                                .font(.caption.weight(.semibold))
                                .tracking(1.5)
                                .accessibilityIdentifier("activity-hero-heading")
                                .foregroundStyle(readinessInk)
                        }
                        if viewModel.trainingReadiness?.isCalibrating == true {
                            Text("Calibrating")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(readinessInk.opacity(0.74))
                        }
                    }

                    if let readiness = viewModel.trainingReadiness {
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(readiness.score.formattedWithSeparator)
                                    .font(.largeTitle.weight(.semibold))
                                    .foregroundStyle(readinessInk)
                                    .accessibilityIdentifier("activity-hero-score-external")
                                themeReadinessCopy(readiness)
                            }
                        } else if theme == .forestGreen, readinessEdition == nil {
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                ViewThatFits(in: .horizontal) {
                                    HStack(spacing: DS.Spacing.md) {
                                        themeReadinessRing(readiness)
                                        themeReadinessStatus(readiness)
                                    }
                                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                        themeReadinessRing(readiness)
                                        themeReadinessStatus(readiness)
                                    }
                                }
                                themeReadinessNarrative(readiness)
                            }
                        } else {
                            HStack(alignment: .center, spacing: 18) {
                                themeReadinessRing(readiness)
                                themeReadinessCopy(readiness)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                    } else if viewModel.isLoading {
                        ProgressView()
                            .accessibilityLabel("Loading")
                    } else {
                        readinessMissingRecords
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("activity-hero-readiness")
            .accessibilityHint("View Readiness Details")
            .buttonStyle(CardNavigationButtonStyle())
            .disabled(viewModel.trainingReadiness == nil)

            if viewModel.trainingReadiness == nil, !viewModel.isLoading, let requestWorkoutHealthAccess {
                AppleHealthConnectionButton(request: requestWorkoutHealthAccess)
                    .tint(readinessInk)
            }

            if let readiness = viewModel.trainingReadiness {
                ReadinessHeroEvidenceView(
                    hrv: readiness.isCalibrating ? nil : readiness.components.hrvScore,
                    sleep: viewModel.readinessSleepAvailable ? readiness.components.sleepScore : nil,
                    recovery: viewModel.readinessRecoveryAvailable ? readiness.components.fatigueScore : nil,
                    measurementDates: readiness.measurementDates
                )

                Button {
                    showsReadinessHistory.toggle()
                } label: {
                    HStack {
                        Text("Readiness History and Evidence")
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: DS.Spacing.sm)
                        Image(systemName: showsReadinessHistory ? "chevron.up" : "chevron.down")
                            .font(.caption.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(readinessInk)
                .accessibilityValue(showsReadinessHistory ? String(localized: "Expanded") : String(localized: "Collapsed"))
                .accessibilityIdentifier("activity-hero-history-disclosure")

                if showsReadinessHistory {
                    WeeklyHeroTrendView(
                        points: viewModel.readinessHistory,
                        title: "Recorded Readiness",
                        upperBound: 100,
                        tint: readinessEdition?.highlight ?? theme.accentColor,
                        accessibilityIdentifier: "activity-hero-trend"
                    )
                }

            }
            if let readiness = viewModel.trainingReadiness {
                HeroShareFooter(snapshot: HeroShareSnapshot.readiness(
                    readiness,
                    sleepAvailable: viewModel.readinessSleepAvailable,
                    recoveryAvailable: viewModel.readinessRecoveryAvailable
                ), tint: readinessInk)
            }
        }
        .padding(20)
        .padding(.bottom, theme == .oceanCool && readinessEdition == nil ? 44 : 0)
        .forestHeroArtwork(
            .train,
            cornerRadius: 23,
            borderColor: theme.accentColor.opacity(0.25),
            prefersFooter: showsReadinessHistory
        )
        .background {
            if let readinessEdition {
                ArtistCardSurface(edition: readinessEdition, cornerRadius: 23, isScoreSurface: true)
            } else if theme == .desertWarm {
                DesertCardSurface(cornerRadius: 23)
            } else {
                RoundedRectangle(cornerRadius: 23)
                    .fill(theme.directionPreviewBackground)
                    .overlay(alignment: .bottomTrailing) {
                        if theme == .oceanCool {
                            OceanHeroShoreline(preset: .train)
                                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 23, bottomTrailingRadius: 23))
                        }
                    }
                    .overlay {
                        if theme != .forestGreen {
                            RoundedRectangle(cornerRadius: 23)
                                .strokeBorder(theme.accentColor.opacity(0.25), lineWidth: 1)
                        }
                    }
            }
        }
        .reportTabHeroFrame()
        .staggeredAppear(index: 0)
    }

    private func themeReadinessRing(_ readiness: TrainingReadiness) -> some View {
        CompactConditionRing(
            score: readiness.score,
            ringColor: readinessEdition?.highlight ?? theme.accentColor,
            highlightColor: readinessEdition?.heroInk ?? theme.duskColor,
            tipColor: readiness.status.color,
            trackColor: readinessInk.opacity(0.6),
            textColor: readinessInk,
            accessibilityLabel: "Training readiness \(readiness.score), \(readiness.status.label)",
            accessibilityIdentifier: "activity-hero-ring"
        )
    }

    private var readinessInk: Color {
        readinessEdition?.heroInk ?? (theme == .desertWarm ? DesertPalette.ink : theme.directionPreviewTextColor)
    }

    private func themeReadinessCopy(_ readiness: TrainingReadiness) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            themeReadinessStatus(readiness)
            themeReadinessNarrative(readiness)
        }
    }

    private func themeReadinessStatus(_ readiness: TrainingReadiness) -> some View {
        Text(readiness.status.label)
            .font(.title3.weight(.semibold))
            .foregroundStyle(readinessInk)
    }

    private func themeReadinessNarrative(_ readiness: TrainingReadiness) -> some View {
        Text(readiness.narrativeMessage)
            .font(.subheadline)
            .foregroundStyle(theme == .desertWarm && readinessEdition == nil ? DesertPalette.muted : readinessInk.opacity(0.80))
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var activityFlowContent: some View {
        flowPair {
            VStack(spacing: DS.Spacing.lg) {
                recoveryMapSection()
                riskSection
            }
        } trailing: {
            suggestedWorkoutSection()
        }
        if !cachedInjuryConflicts.isEmpty {
            InjuryWarningBanner(conflicts: cachedInjuryConflicts)
        }
        recentWorkoutsSection
        flowPair { personalRecordsSection } trailing: { achievementSection }
        SeasonalMissionEntryCard(model: .shared, entryIdentifier: "activity-seasonal-missions")
        competitionSection
        flowPair { weeklyStatsSection() } trailing: { reportSection }
        flowPair { consistencySection } trailing: { trainingVolumeSection() }
        exerciseMixSection
    }

    @ViewBuilder
    private func flowPair<Leading: View, Trailing: View>(
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        if isRegular && !ActivityTabletGrid.isEnabled && !dynamicTypeSize.isAccessibilitySize {
            HStack(alignment: .top, spacing: DS.Spacing.md) {
                leading().frame(maxWidth: .infinity, alignment: .topLeading)
                trailing().frame(maxWidth: .infinity, alignment: .topLeading)
            }
        } else {
            leading()
            trailing()
        }
    }

    private var riskSection: some View {
        SectionGroup(title: "Training Burden Check", icon: "shield.checkered",
                     iconColor: DS.Color.activity,
                     sectionIdentifier: "activity-section-injuryrisk",
                     headerLink: viewModel.injuryRiskAssessment == nil ? nil : {
                         sectionHeaderLink(ActivityDetailDestination.injuryRisk, identifier: "activity-injuryrisk-detail-link", label: $0)
                     }) {
            if viewModel.injuryRiskAssessment != nil {
                NavigationLink(value: ActivityDetailDestination.injuryRisk) {
                    InjuryRiskCard(
                        assessment: viewModel.injuryRiskAssessment,
                        weeklyStats: viewModel.weeklyStats,
                        streak: viewModel.workoutStreak,
                        fatigueStates: viewModel.fatigueStates,
                        sleepAvailable: viewModel.sleepDailyData.contains { $0.minutes.isFinite && $0.minutes > 0 },
                        readinessAvailable: viewModel.trainingReadiness != nil
                    )
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier("activity-injuryrisk-detail-content")
            } else {
                InjuryRiskCard(assessment: nil)
            }
        }
    }

    private var reportSection: some View {
        SectionGroup(title: "Weekly Report", icon: "doc.text",
                     iconColor: DS.Color.activity,
                     sectionIdentifier: "activity-section-weeklyreport",
                     headerLink: viewModel.weeklyReport == nil ? nil : {
                         sectionHeaderLink(ActivityDetailDestination.weeklyReport, identifier: "activity-weeklyreport-detail-link", label: $0)
                     }) {
            if viewModel.weeklyReport != nil {
                NavigationLink(value: ActivityDetailDestination.weeklyReport) {
                    WorkoutReportCard(report: viewModel.weeklyReport)
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityIdentifier("activity-weeklyreport-detail-content")
            } else {
                WorkoutReportCard(report: nil)
            }
        }
    }

    private var recentWorkoutsSection: some View {
        SectionGroup(title: "Recent Workouts", icon: "clock.arrow.circlepath", iconColor: DS.Color.activity,
                     sectionIdentifier: "activity-section-recent",
                     headerLink: { label in
            AnyView(Button { showingAllRecentWorkouts = true } label: {
                CardNavigationHeader { label }
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("activity-recent-seeall"))
        }) {
            ExerciseListSection(
                workouts: viewModel.recentWorkouts,
                exerciseRecords: recentRecords,
                tombstonedIDs: DeletedWorkoutTombstoneStore.shared.tombstonedIDs,
                showsSeeAllButton: false,
                rewardEvents: viewModel.workoutRewardHistory
            )
        }
    }

    private var personalRecordsSection: some View {
        SectionGroup(title: "Personal Records", icon: "trophy.fill",
                     iconColor: DS.Color.activity,
                     infoAction: { showingPRInfo = true },
                     infoIdentifier: "activity-pr-info",
                     headerLink: { sectionHeaderLink(ActivityDetailDestination.personalRecords(), identifier: "activity-section-pr", label: $0) }) {
            NavigationLink(value: ActivityDetailDestination.personalRecords()) {
                PersonalRecordsSection(
                    records: viewModel.personalRecords,
                    notice: viewModel.personalRecordNotice,
                    rewardSummary: viewModel.workoutRewardSummary
                )
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("activity-section-pr-content")
        }
    }

    private var achievementSection: some View {
        SectionGroup(title: "Achievement History", icon: "medal.fill", iconColor: DS.Color.activity,
                     headerLink: { sectionHeaderLink(ActivityDetailDestination.personalRecords(), identifier: "activity-section-achievement", label: $0) }) {
            NavigationLink(value: ActivityDetailDestination.personalRecords()) {
                AchievementHistoryPreview(events: viewModel.workoutRewardHistory)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("activity-section-achievement-content")
        }
    }

    private var competitionSection: some View {
        StandardCard(padding: 0) {
            NavigationLink(value: ActivityDetailDestination.competition) {
                CompetitionEntryCard()
                    .padding(DS.Spacing.lg)
                    .contentShape(Rectangle())
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("activity-competition-entry")
        }
    }

    private var consistencySection: some View {
        SectionGroup(title: "Workout Consistency", icon: "flame.fill",
                     iconColor: DS.Color.activity,
                     infoAction: { showingConsistencyInfo = true },
                     infoIdentifier: "activity-consistency-info",
                     headerLink: { sectionHeaderLink(ActivityDetailDestination.consistency, identifier: "activity-section-consistency", label: $0) }) {
            NavigationLink(value: ActivityDetailDestination.consistency) {
                ConsistencyCard(streak: viewModel.workoutStreak)
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("activity-section-consistency-content")
        }
    }

    private var exerciseMixSection: some View {
        SectionGroup(title: "Exercise Mix", icon: "chart.bar.xaxis",
                     iconColor: DS.Color.activity,
                     infoAction: { showingExerciseMixInfo = true },
                     infoIdentifier: "activity-exercise-mix-info",
                     headerLink: { sectionHeaderLink(ActivityDetailDestination.exerciseMix, identifier: "activity-section-exercisemix", label: $0) }) {
            NavigationLink(value: ActivityDetailDestination.exerciseMix) {
                ExerciseFrequencySection(summary: viewModel.exerciseMix)
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("activity-section-exercisemix-content")
        }
    }

    // MARK: - Extracted Sections

    @ViewBuilder
    private func widgetPreparation(for route: WidgetPreparePlanRoute) -> some View {
        if let template = scheduledTemplate(for: route) {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    Text(template.name)
                        .font(.title2.bold())
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(template.exerciseEntries) { entry in
                        HStack(alignment: .firstTextBaseline) {
                            Text(entry.exerciseName)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(verbatim: "\(entry.defaultSets.formatted()) \(String(localized: "Sets"))")
                                .foregroundStyle(.secondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Button("Start Workout") {
                        guard let current = scheduledTemplate(for: route),
                              let entry = scheduledEntry(for: route) else { return }
                        startMenuTemplate(current, entryID: entry.id)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("widget-workout-start")
                }
                .frame(maxWidth: DS.Layout.rootContentMaxWidth, alignment: .leading)
                .padding(DS.Spacing.lg)
            }
            .background { DetailWaveBackground() }
            .englishNavigationTitle("Start Workout")
            .accessibilityIdentifier("widget-workout-preparation")
        } else {
            WeeklyWorkoutPlanView(readiness: viewModel.trainingReadiness, onStartTemplate: startFromTemplate,
                                  onStartRoutine: { routine, id in startMenuRoutine(routine, entryID: id) },
                                  onStartPlannedTemplate: { template, id in startMenuTemplate(template, entryID: id) })
        }
    }

    private func scheduledTemplate(for route: WidgetPreparePlanRoute) -> WorkoutTemplate? {
        guard scheduledEntry(for: route) != nil else { return nil }
        return widgetPlanTemplates.first { $0.id == route.id && !$0.exerciseEntries.isEmpty }
    }

    private func scheduledEntry(for route: WidgetPreparePlanRoute) -> WeeklyWorkoutPlan.Entry? {
        guard route.day == WeeklyWorkoutPlan.dayKey(Date(), calendar: .current) else { return nil }
        return weeklyPlanStore.plan.items(on: .now).first {
            $0.templateID == route.id && !$0.isCompleted
        }
    }

    @MainActor
    private func deliverWidgetReadinessIfReady() {
        guard hasCompletedWidgetReadinessLoad,
              widgetReadinessRequestSignal > handledWidgetReadinessRequestSignal else { return }
        handledWidgetReadinessRequestSignal = widgetReadinessRequestSignal
        onWidgetReadinessReady?()
    }

    private func startFromTemplate(_ template: WorkoutTemplate) {
        clearTemplatePlanLink()
        templateConfig = nil
        let entries = template.exerciseEntries
        guard !entries.isEmpty else { return }

        if entries.count == 1 {
            if let definition = resolveExercise(from: entries[0]) {
                exerciseStartConfiguration = ExerciseStartConfiguration(exercise: definition, templateEntry: entries[0])
            } else {
                templateLaunchError = String(localized: "This template exercise is unavailable. Check the template before starting.")
            }
            return
        }

        let exercises = entries.compactMap { resolveExercise(from: $0) }
        guard exercises.count == entries.count else {
            templateLaunchError = String(localized: "Some template exercises are unavailable. Check the template before starting.")
            return
        }

        templateConfig = TemplateWorkoutConfig(
            templateName: template.name,
            exercises: exercises,
            templateEntries: entries
        )
    }

    private func startMenuTemplate(_ template: WorkoutTemplate, entryID: UUID?) {
        let activeEntryID = weeklyPlanStore.plan.activeTemplateEntryID(entryID, expectedTemplateID: template.id)
        let entries = template.exerciseEntries
        guard !entries.isEmpty else { return }
        if entries.count == 1 {
            guard let definition = resolveExercise(from: entries[0]) else {
                templateLaunchError = String(localized: "This template exercise is unavailable. Check the template before starting.")
                return
            }
            exerciseStartConfiguration = ExerciseStartConfiguration(exercise: definition,
                                                                   templateEntry: entries[0], planEntryID: activeEntryID)
            return
        }
        // Multi-exercise templates continue through the established template container.
        startFromTemplate(template)
        if let activeEntryID, let templateConfig {
            templatePlanLink.register(configID: templateConfig.id, entryID: activeEntryID)
        }
    }

    private func startMenuRoutine(_ routine: WorkoutMenuRoutine, entryID: UUID?) {
        let activeEntryID = weeklyPlanStore.plan.activeRoutineEntryID(entryID, expectedRoutine: routine)
        let definitions = routine.exerciseIDs.compactMap { library.exercise(byID: $0) }
        guard definitions.count == routine.exerciseIDs.count, !definitions.isEmpty else {
            AppLogger.exercise.warning("[WorkoutMenu] Routine exercises unavailable for \(routine.rawValue)")
            templateLaunchError = String(localized: "Some workout exercises are unavailable. Choose another workout.")
            return
        }
        if definitions.count == 1 {
            exerciseStartConfiguration = ExerciseStartConfiguration(
                exercise: definitions[0], routine: routine, planEntryID: activeEntryID
            )
            return
        }
        let entries = definitions.map { exercise in
            TemplateEntry(
                exerciseDefinitionID: exercise.id,
                exerciseName: exercise.name,
                defaultSets: routine.setsPerExercise ?? WorkoutDefaults.setCount,
                equipment: exercise.equipment.rawValue,
                inputTypeRaw: exercise.inputType.rawValue,
                cardioSecondaryUnitRaw: exercise.cardioSecondaryUnit?.rawValue
            )
        }
        let config = TemplateWorkoutConfig(
            templateName: routine.title,
            exercises: definitions,
            templateEntries: entries
        )
        if let activeEntryID { templatePlanLink.register(configID: config.id, entryID: activeEntryID) }
        templateConfig = config
    }

    private func evaluatePlannedWorkoutRecommendations(_ readiness: TrainingReadiness?) {
        guard let readiness, let measured = readiness.measurementDates else { return }
        let evaluatedAt = max(measured.hrv, measured.restingHeartRate, measured.sleep)
        let entries = weeklyPlanStore.plan.items(on: .now)
        for entry in entries where !entry.isCompleted {
            guard let routine = entry.routine else { continue }
            guard let proposal = readiness.suggestedRoutine(for: routine) else { continue }
            do {
                try weeklyPlanStore.updateRecommendation(
                    for: entry.id, proposed: proposal, evaluatedAt: evaluatedAt
                )
            } catch {
                AppLogger.exercise.warning("[WorkoutMenu] Could not evaluate scheduled workout")
            }
        }
    }

    private func startRecommendation(_ recommendation: WorkoutTemplateRecommendation) {
        clearTemplatePlanLink()
        templateConfig = nil
        guard let exercises = TemplateExerciseResolver.resolveExercises(
            from: recommendation,
            library: library
        ) else {
            AppLogger.exercise.warning("[Recommendation] Failed to resolve sequence for \(recommendation.id)")
            return
        }
        guard !exercises.isEmpty else { return }

        if exercises.count == 1 {
            exerciseStartConfiguration = ExerciseStartConfiguration(exercise: exercises[0])
            return
        }

        templateConfig = TemplateWorkoutConfig(
            templateName: recommendation.title,
            exercises: exercises,
            templateEntries: exercises.map { TemplateExerciseResolver.defaultEntry(for: $0) }
        )
    }

    private func clearTemplatePlanLink() {
        templatePlanLink.forgetAll()
    }

    private func resolveExercise(from entry: TemplateEntry) -> ExerciseDefinition? {
        TemplateExerciseResolver.resolveExercise(for: entry, library: library, customExercises: customExercises)
    }

    private func startExerciseFromPicker(_ exercise: ExerciseDefinition) {
        pendingQuickStartAction = .exercise(exercise)
        showingExercisePicker = false
    }

    private func startTemplateFromPicker(_ template: WorkoutTemplate) {
        pendingQuickStartAction = .template(template)
        showingExercisePicker = false
    }

    private func runPendingQuickStartAction() {
        guard let pendingQuickStartAction else { return }
        self.pendingQuickStartAction = nil

        switch pendingQuickStartAction {
        case .exercise(let exercise):
            exerciseStartConfiguration = ExerciseStartConfiguration(exercise: exercise)
        case .template(let template):
            startFromTemplate(template)
        }
    }

    private func recoveryMapSection(fillHeight: Bool = false) -> some View {
        SectionGroup(title: "Muscle Map", icon: "figure.stand", iconColor: DS.Color.activity,
                     headerLink: { sectionHeaderLink(ActivityDetailDestination.muscleMap, identifier: "activity-musclemap-detail-link", label: $0) },
                     fillHeight: fillHeight) {
            MuscleRecoveryMapView(
                fatigueStates: viewModel.fatigueStates,
                onMuscleSelected: { muscle in selectedMuscle = muscle }
            )


        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("activity-section-musclemap")
    }

    private func weeklyStatsSection(fillHeight: Bool = false) -> some View {
        SectionGroup(title: "Weekly Training", icon: "chart.bar.fill", iconColor: DS.Color.activity,
                     headerLink: { sectionHeaderLink(ActivityDetailDestination.weeklyStats, identifier: "activity-section-weeklystats", label: $0) },
                     fillHeight: fillHeight) {
            NavigationLink(value: ActivityDetailDestination.weeklyStats) {
                WeeklyStatsGrid(stats: viewModel.weeklyStats)
            }
            .buttonStyle(CardNavigationButtonStyle())
            .accessibilityIdentifier("activity-section-weeklystats-content")
        }
    }

    private func suggestedWorkoutSection(fillHeight: Bool = false, useHistory: Bool = true) -> some View {
        SectionGroup(title: "Suggested Workout", icon: "sparkles", iconColor: DS.Color.activity, sectionIdentifier: "activity-section-suggested", fillHeight: fillHeight) {
            SuggestedWorkoutSection(
                suggestion: viewModel.workoutSuggestion,
                recommendationContext: viewModel.recommendationContext,
                availableEquipment: viewModel.recommendationAvailableEquipment,
                library: library,
                recentExerciseIDs: useHistory ? recentExerciseIDs : [],
                popularExerciseIDs: useHistory ? popularExerciseIDs : [],
                onStartExercise: { exercise in
                    exerciseStartConfiguration = ExerciseStartConfiguration(exercise: exercise)
                },
                onStartRecommendation: startRecommendation,
                onSaveRecommendationAsTemplate: { recommendation in
                    saveRecommendationAsTemplate = recommendation
                },
                onStartTemplate: startFromTemplate,
                onOpenAIWorkoutBuilder: { showingAIWorkoutBuilder = true },
                onContextChanged: { context in
                    viewModel.setRecommendationContext(context)
                },
                isEquipmentAvailable: { equipment in
                    viewModel.isEquipmentAvailable(equipment)
                },
                onSetEquipmentAvailability: { equipment, isAvailable in
                    viewModel.setEquipmentAvailability(equipment, isAvailable: isAvailable)
                },
                isExerciseExcluded: { exerciseID in
                    viewModel.isExerciseExcludedFromRecommendation(exerciseID)
                },
                onSetExerciseExcluded: { excluded, exerciseID in
                    viewModel.setExerciseExcludedFromRecommendation(excluded, exerciseID: exerciseID)
                },
                templateRecommendations: viewModel.templateRecommendations,
                onBrowseAll: { showingExercisePicker = true }
            )
        }
    }

    private func trainingVolumeSection(fillHeight: Bool = false) -> some View {
        SectionGroup(title: "Training Load", icon: "chart.line.uptrend.xyaxis", iconColor: DS.Color.activity,
                     headerLink: { sectionHeaderLink(TrainingVolumeDestination.overview, identifier: "activity-section-volume", label: $0) },
                     fillHeight: fillHeight) {
            TrainingVolumeSummaryCard(
                trainingLoadData: viewModel.trainingLoadData,
                lastWorkoutMinutes: viewModel.lastWorkoutMinutes,
                lastWorkoutCalories: viewModel.lastWorkoutCalories,
                recentWorkoutDate: viewModel.recentWorkouts.map(\.date).max()
            )
        }
    }

    @ViewBuilder
    private func activityDetailView(for destination: ActivityDetailDestination) -> some View {
        switch destination {
        case .muscleMap:
            MuscleMapDetailView(
                fatigueStates: viewModel.fatigueStates,
                evidence: viewModel.muscleMapEvidence
            )
        case .personalRecords(let preselectedKind):
            PersonalRecordsDetailView(
                records: viewModel.personalRecords,
                notice: viewModel.personalRecordNotice,
                rewardSummary: viewModel.workoutRewardSummary,
                rewardHistory: viewModel.workoutRewardHistory,
                unlockedBadgeKeys: viewModel.unlockedBadgeKeys,
                preselectedKind: preselectedKind,
                recentWorkouts: viewModel.recentWorkouts
            )
        case .competition:
            CompetitionHubView()
        case .competitionScore(let event):
            competitionDestination(event: event) {
                CompetitionScoreView(model: .shared, event: event)
            }
        case .competitionRanking(let event, let scope, let previous):
            competitionDestination(event: event) {
                CompetitionRankingView(model: .shared, event: event, scope: scope, previous: previous)
            }
        case .competitionSettings:
            CompetitionSettingsView()
        case .competitionRankDetail(let route):
            if let entry = route.resolve(in: .shared) {
                CompetitionRankDetail(entry: entry, event: route.event, scope: route.scope, week: route.week)
            } else {
                ContentUnavailableView("Destination Unavailable", systemImage: "person.crop.circle.badge.xmark")
            }
        case .consistency:
            ConsistencyDetailView()
        case .exerciseMix:
            ExerciseMixDetailView(summary: viewModel.exerciseMix)
        case .trainingReadiness:
            TrainingReadinessDetailView(
                readiness: viewModel.trainingReadiness,
                scoreRefreshService: scoreRefreshService,
                fatigueStates: viewModel.readinessFatigueStates
            )
        case .workoutLoadDetail:
            DailyWorkoutLoadDetailView(snapshot: viewModel.dailyWorkoutLoad)
        case .weeklyStats:
            WeeklyStatsDetailView()
        case .injuryRisk:
            InjuryRiskDetailView(assessment: viewModel.injuryRiskAssessment)
        case .weeklyReport:
            WorkoutReportDetailView(report: viewModel.weeklyReport)
        }
    }

    @ViewBuilder
    private func competitionDestination<Content: View>(
        event: CompetitionEvent,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let model = CompetitionModel.shared
        if model.connection == .connected,
           !model.canSubmit || !model.publicationAvailable || model.enabledEvents.contains(event) {
            content()
        } else {
            ContentUnavailableView("Game Center Disconnected", systemImage: "person.crop.circle.badge.xmark")
        }
    }

    // MARK: - Helpers

    private func recomputeInjuryRisk() {
        let infos = activeInjuryRecords.filter(\.isActive).map { $0.toInjuryInfo() }
        viewModel.recomputeInjuryRisk(activeInjuries: infos)
    }

    private func recomputeInjuryConflicts() {
        guard !activeInjuryRecords.isEmpty else {
            cachedInjuryConflicts = []
            return
        }
        let suggestedMuscles = viewModel.workoutSuggestion?.focusMuscles ?? []
        guard !suggestedMuscles.isEmpty else {
            cachedInjuryConflicts = []
            return
        }
        let infos = activeInjuryRecords.filter(\.isActive).map { $0.toInjuryInfo() }
        let result = conflictUseCase.execute(input: .init(
            exerciseMuscles: suggestedMuscles,
            activeInjuries: infos
        ))
        cachedInjuryConflicts = result.conflicts
    }

    private func presentSyncToast(message: String) {
        syncToastDismissTask?.cancel()

        withAnimation(DS.Animation.standard) {
            syncToastMessage = message
        }

        syncToastDismissTask = Task {
            do {
                try await Task.sleep(nanoseconds: 3_500_000_000)
            } catch is CancellationError {
                return
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(DS.Animation.standard) {
                    syncToastMessage = nil
                }
            }
        }
    }

    private func dismissSyncToast() {
        syncToastDismissTask?.cancel()
        syncToastDismissTask = nil

        if syncToastMessage != nil {
            withAnimation(DS.Animation.standard) {
                syncToastMessage = nil
            }
        }
    }

    private func handleExternalNotificationRoute() async {
        let routeSignal = notificationRouteSignal
        guard !Task.isCancelled, routeSignal > 0 else { return }
        activeNotificationRouteSignal = routeSignal
        guard handledNotificationRouteSignal != routeSignal,
              let targetWorkoutID = notificationWorkoutID,
              !targetWorkoutID.isEmpty else { return }

        if let current = viewModel.recentWorkouts.first(where: { $0.id == targetWorkoutID }) {
            notificationWorkoutLookup[targetWorkoutID] = current
            handledNotificationRouteSignal = routeSignal
            notificationWorkoutDestinationID = targetWorkoutID
            return
        }

#if DEBUG
        let scenario = UITestSeedScenario.current()
        if let mocked = TestDataSeeder.mockWorkoutSummary(for: scenario, workoutID: targetWorkoutID) {
            notificationWorkoutLookup[targetWorkoutID] = mocked
            handledNotificationRouteSignal = routeSignal
            notificationWorkoutDestinationID = targetWorkoutID
            return
        }
#endif

        // Retry once after forcing a refresh to absorb timing gaps on cold launch.
        await viewModel.loadActivityData(canReadHealth: canLoadHealthKitData)
        guard !Task.isCancelled,
              activeNotificationRouteSignal == routeSignal,
              handledNotificationRouteSignal != routeSignal else { return }

        if let refreshed = viewModel.recentWorkouts.first(where: { $0.id == targetWorkoutID }) {
            notificationWorkoutLookup[targetWorkoutID] = refreshed
            handledNotificationRouteSignal = routeSignal
            notificationWorkoutDestinationID = targetWorkoutID
            return
        }

#if DEBUG
        if let mocked = TestDataSeeder.mockWorkoutSummary(
            for: UITestSeedScenario.current(),
            workoutID: targetWorkoutID
        ) {
            notificationWorkoutLookup[targetWorkoutID] = mocked
            handledNotificationRouteSignal = routeSignal
            notificationWorkoutDestinationID = targetWorkoutID
            return
        }
#endif

        handledNotificationRouteSignal = routeSignal
        missingNotificationWorkoutID = targetWorkoutID
    }

    private func handleExternalPersonalRecordsRoute() async {
        guard notificationPersonalRecordsSignal > 0 else { return }

        notificationActivityDestination = NotificationActivityDestination(
            destination: .personalRecords(),
            requestID: notificationPersonalRecordsSignal
        )
    }

    private var recentExerciseIDs: [String] {
        var seen = Set<String>()
        return recentRecords.compactMap { record in
            guard let id = record.exerciseDefinitionID, !seen.contains(id) else { return nil }
            seen.insert(id)
            return id
        }
    }

    private var popularExerciseIDs: [String] {
        let limit = 10
        let usages: [QuickStartPopularityService.Usage] = recentRecords.compactMap { record in
            guard let id = record.exerciseDefinitionID else { return nil }
            return .init(exerciseDefinitionID: id, date: record.date)
        }
        let ranked = QuickStartPopularityService.popularExerciseIDs(
            from: usages,
            limit: limit,
            canonicalize: QuickStartCanonicalService.canonicalExerciseID(for:)
        )
        if ranked.count >= limit { return ranked }

        // Fill remaining slots from library when usage history is insufficient
        let existing = Set(ranked)
        let fallback = library.allExercises()
            .lazy
            .map(\.id)
            .filter { !existing.contains($0) }
            .prefix(limit - ranked.count)
        return ranked + fallback
    }

    private var preferredExerciseIDs: [String] {
        var seen = Set<String>()
        return exerciseDefaults.compactMap { record in
            guard record.isPreferred else { return nil }
            let representativeID = library.representativeExercise(byID: record.exerciseDefinitionID)?.id
                ?? record.exerciseDefinitionID
            guard !representativeID.isEmpty else { return nil }
            let canonicalID = QuickStartCanonicalService.canonicalExerciseID(for: representativeID)
            guard seen.insert(canonicalID).inserted else { return nil }
            return representativeID
        }
    }
}

private struct AchievementHistoryPreview: View {
    let events: [WorkoutRewardEvent]

    @Environment(\.horizontalSizeClass) private var sizeClass

    private var isRegularLayout: Bool { sizeClass == .regular }
    private var previewLimit: Int { 3 }
    private var minimumCardHeight: CGFloat? { isRegularLayout ? 136 : nil }

    private var previewEvents: [WorkoutRewardEvent] {
        Array(events.prefix(previewLimit))
    }

    var body: some View {
        StandardCard {
            Group {
                if previewEvents.isEmpty {
                    emptyState
                } else {
                    populatedState
                }
            }
            .frame(maxWidth: .infinity, minHeight: minimumCardHeight, alignment: .leading)
        }
    }

    private var emptyState: some View {
        HStack(alignment: .top, spacing: isRegularLayout ? DS.Spacing.sm : DS.Spacing.xs) {
            Image(systemName: "medal.fill")
                .font(isRegularLayout ? .body : .caption)
                .foregroundStyle(.tertiary)
                .frame(width: isRegularLayout ? 20 : 16, alignment: .center)

            Text(String(localized: "No achievements yet. Complete workouts to unlock milestones, badges, and levels."))
                .font(isRegularLayout ? .subheadline : .caption)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, isRegularLayout ? DS.Spacing.sm : 0)
    }

    private var populatedState: some View {
        VStack(alignment: .leading, spacing: isRegularLayout ? DS.Spacing.md : DS.Spacing.sm) {
            ForEach(previewEvents) { event in
                historyRow(for: event)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func historyRow(for event: WorkoutRewardEvent) -> some View {
        HStack(alignment: .top, spacing: isRegularLayout ? DS.Spacing.sm : DS.Spacing.xs) {
            Image(systemName: iconName(for: event.kind))
                .font(isRegularLayout ? .caption : .caption2)
                .foregroundStyle(color(for: event.kind))
                .frame(width: isRegularLayout ? 20 : 16, alignment: .center)

            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(isRegularLayout ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                    .foregroundStyle(DS.Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(eventDetailText(event))
                    .font(isRegularLayout ? .caption : .caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            Text(event.date, style: .date)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .multilineTextAlignment(.trailing)
        }
    }

    private func iconName(for kind: WorkoutRewardEventKind) -> String {
        switch kind {
        case .milestone: "flag.checkered.circle.fill"
        case .personalRecord: "trophy.fill"
        case .badgeUnlocked: "medal.fill"
        case .levelUp: "star.circle.fill"
        }
    }

    private func color(for kind: WorkoutRewardEventKind) -> Color {
        switch kind {
        case .milestone: DS.Color.activity
        case .personalRecord: .orange
        case .badgeUnlocked: .yellow
        case .levelUp: .mint
        }
    }

    private func eventDetailText(_ event: WorkoutRewardEvent) -> String {
        guard let activityType = WorkoutActivityType(rawValue: event.activityTypeRawValue) else {
            return event.detail
        }
        if event.kind == .levelUp {
            return event.detail
        }
        return String.localizedStringWithFormat(
            String(localized: "%1$@: %2$@"),
            activityType.displayName,
            event.detail
        )
    }
}

private struct ActivitySyncToast: View {
    let message: String
    let onRetry: () -> Void

    var body: some View {
        InlineCard {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(DS.Color.caution)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .lineLimit(2)

                Spacer(minLength: DS.Spacing.xs)

                Button("Retry") {
                    onRetry()
                }
                .font(.caption.weight(.semibold))
            }
        }
        .accessibilityIdentifier("activity-sync-toast")
    }
}

#Preview {
    ActivityView()
        .modelContainer(for: [ExerciseRecord.self, WorkoutSet.self, InjuryRecord.self], inMemory: true)
}
