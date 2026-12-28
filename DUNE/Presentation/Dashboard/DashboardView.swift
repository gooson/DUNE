import SwiftUI
import SwiftData

struct DashboardView: View {
    @State private var viewModel: DashboardViewModel
    @Environment(\.calendar) private var calendar
    @State private var todayBriefDate = Date.now
    @State private var todayBriefRevision = 0
    @State private var selectedDay: DateComponents?
    @State private var selectedHistory: TodayHistory?
    @State private var historyRevision = 0
    @State private var quickRecordReceipt: LifeQuickRecordReceipt?
    @State private var timelineRevision = 0
    @State private var hasShortViewport = false
    private var watchSession: WatchSessionManager { .shared }
    @State private var showsDatePicker = false
    @State private var isShowingPinnedEditor = false
    @State private var showsAllWorkoutTypes = false
    @State private var templateNudgeToSave: WorkoutTemplateRecommendation?
    @State private var hasAppeared = false
    @State private var isShowingBriefing = false
    @AppStorage("morningBriefingDisabled") private var isBriefingDisabled = false
    @State private var unreadNotificationCount = 0
    @State private var hasUnreadRelease = false
    @Query(sort: \WorkoutTemplate.updatedAt, order: .reverse) private var templates: [WorkoutTemplate]
    @Query(
        {
            var fd = FetchDescriptor<ExerciseRecord>(
                sortBy: [SortDescriptor(\ExerciseRecord.date, order: .reverse)]
            )
            fd.fetchLimit = 20
            return fd
        }()
    ) private var exerciseRecords: [ExerciseRecord]
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.appTheme) private var theme
    @Environment(\.artistTabPlaybackVisible) private var artistTabPlaybackVisible
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    private let library: ExerciseLibraryQuerying = ExerciseLibraryService.shared
    private let inboxManager = NotificationInboxManager.shared
    private let scrollToTopSignal: Int

    @State private var scrollPosition = ScrollPosition()

    private let refreshSignal: Int
    private let notificationHubSignal: Int
    private let notificationHubIsActive: Bool
    private let onOpenNotifications: () -> Void
    private let onOpenActivity: () -> Void
    private let onOpenWellness: () -> Void
    private let onLogWeight: () -> Void
    private let onOpenLifeQuickRecord: (Bool) -> Void
    private let onInspectMetric: (HealthMetric) -> Void
    private let onOpenHealthDataQA: () -> Void
    private let onConditionViewed: () -> Void
    private let onConditionClosed: () -> Void
    private let launchExperienceReady: Bool
    @Environment(\.requestWorkoutHealthAccess) private var requestWorkoutHealthAccess
    private let canLoadHealthKitData: Bool
    private let hasFailedHealthKitAuthorization: Bool
    private let sharedHealthDataService: SharedHealthDataService?
    private let scoreRefreshService: ScoreRefreshService?
    @State private var showSettings = false
    @Environment(\.tabSettingsActions) private var tabSettingsActions
    @State private var cachedWeatherAtmosphere: WeatherAtmosphere = .default
    // Coaching properties are mutated asynchronously by enhanceCoachingTask.
    // Caching in @State breaks the observation tracking during NavigationStack layout,
    // preventing feedback loops. (4th instance — see docs/solutions/performance/2026-03-29)
    @State private var cachedFocusInsight: CoachingInsight?
    @State private var cachedCoachingMessage: String?
    @State private var cachedWeatherSnapshot: WeatherSnapshot?
    @State private var cachedWeatherCardInsight: WeatherCard.InsightInfo?

    init(
        sharedHealthDataService: SharedHealthDataService? = nil,
        scoreRefreshService: ScoreRefreshService? = nil,
        scrollToTopSignal: Int = 0,
        refreshSignal: Int = 0,
        notificationHubSignal: Int = 0,
        notificationHubIsActive: Bool = false,
        onOpenNotifications: @escaping () -> Void = {},
        onOpenActivity: @escaping () -> Void = {},
        onOpenWellness: @escaping () -> Void = {},
        onLogWeight: @escaping () -> Void = {},
        onOpenLifeQuickRecord: @escaping (Bool) -> Void = { _ in },
        onInspectMetric: @escaping (HealthMetric) -> Void = { _ in },
        onOpenHealthDataQA: @escaping () -> Void = {},
        onConditionViewed: @escaping () -> Void = {},
        onConditionClosed: @escaping () -> Void = {},
        launchExperienceReady: Bool = true,
        canLoadHealthKitData: Bool = true,
        hasFailedHealthKitAuthorization: Bool = false
    ) {
        self.sharedHealthDataService = sharedHealthDataService
        self.scoreRefreshService = scoreRefreshService
        _viewModel = State(initialValue: DashboardViewModel(
            sharedHealthDataService: sharedHealthDataService,
            scoreRefreshService: scoreRefreshService
        ))
        self.scrollToTopSignal = scrollToTopSignal
        self.refreshSignal = refreshSignal
        self.notificationHubSignal = notificationHubSignal
        self.notificationHubIsActive = notificationHubIsActive
        self.onOpenNotifications = onOpenNotifications
        self.onOpenActivity = onOpenActivity
        self.onOpenWellness = onOpenWellness
        self.onLogWeight = onLogWeight
        self.onOpenLifeQuickRecord = onOpenLifeQuickRecord
        self.onInspectMetric = onInspectMetric
        self.onOpenHealthDataQA = onOpenHealthDataQA
        self.onConditionViewed = onConditionViewed
        self.onConditionClosed = onConditionClosed
        self.launchExperienceReady = launchExperienceReady
        self.canLoadHealthKitData = canLoadHealthKitData
        self.hasFailedHealthKitAuthorization = hasFailedHealthKitAuthorization
    }

    var body: some View {
        ScrollView {
            VStack(spacing: sizeClass == .regular ? DS.Spacing.xxl : DS.Spacing.xl) {
                if let selectedDay, let day = calendar.date(from: selectedDay) {
                    TodayHistoryView(day: day, canReadHealth: canLoadHealthKitData,
                                     scoreRefreshService: scoreRefreshService, initialHistory: selectedHistory,
                                     quickRecordReceipt: $quickRecordReceipt,
                                     openLifeQuickRecord: onOpenLifeQuickRecord) {
                        self.selectedDay = nil
                        selectedHistory = nil
                    }
                    .id(historyRevision)
                    timelineEntry(on: day)
                } else if !launchExperienceReady {
                    DashboardSkeletonView()
                } else if viewModel.shouldShowSkeleton(
                    canLoadHealthKitData: canLoadHealthKitData,
                    hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization,
                    awaitsHealthKitAuthorization: requestWorkoutHealthAccess == nil
                ) {
                    DashboardSkeletonView()
                } else if !hasDashboardMetrics && !viewModel.isLoading {
                    TodayCompetitionCard()
                    timelineEntry(on: DashboardClock.now(), includesBriefing: true, showsEmptyDashboardState: true)
                    todayQuickActions
                } else {
                    dashboardUpperContent
                    dashboardLowerContent
                }
            }
            .padding(.top, DS.Spacing.sm)
            .padding(sizeClass == .regular ? DS.Spacing.xxl : DS.Spacing.lg)
            .frame(maxWidth: sizeClass == .regular ? DS.Layout.rootContentMaxWidth : .infinity)
            .padding(.top, theme.tabArtworkTopPadding)
            .frame(maxWidth: .infinity)
            .coordinateSpace(name: TabHeroStartLine.coordinateSpace)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dashboard-root-scroll")
        .onScrollGeometryChange(for: Bool.self, of: { $0.containerSize.height <= 700 }) { _, isShort in
            hasShortViewport = isShort
        }
        .scrollPosition($scrollPosition)
        .waveRefreshable {
            await refreshDisplayedDay()
        }
        .onChange(of: canLoadHealthKitData) { _, _ in reloadSelectedHistory() }
        .onChange(of: refreshSignal) { _, _ in
            timelineRevision += 1
            reloadSelectedHistory()
            todayBriefRevision += 1
        }
        .onChange(of: watchSession.latestEndedWorkout) { _, _ in
            timelineRevision += 1
            todayBriefRevision += 1
        }
        .onChange(of: scrollToTopSignal) { _, _ in
            withAnimation(DS.Animation.standard) {
                scrollPosition.scrollTo(edge: .top)
            }
        }
        .environment(\.weatherAtmosphere, cachedWeatherAtmosphere)
        .backgroundPreferenceValue(TabHeroFramePreferenceKey.self) { heroFrame in
            TabWaveBackground()
                .environment(\.artistTabPlaybackVisible, artistTabPlaybackVisible
                    && !showsDatePicker && !isShowingPinnedEditor && !isShowingBriefing && templateNudgeToSave == nil)
                .environment(\.tabHeroStartLineInset, heroFrame.map(TabHeroStartLine.inset(for:)))
        }
        .navigationDestination(for: ConditionScore.self) { score in
            ConditionScoreDetailView(score: score, scoreRefreshService: scoreRefreshService)
                .onAppear {
                    if selectedDay == nil { onConditionViewed() }
                }
                .onDisappear(perform: onConditionClosed)
        }
        .navigationDestination(for: WidgetScoreRoute.self) { route in
            if let score = viewModel.conditionScore {
                ConditionScoreDetailView(
                    score: score,
                    scoreRefreshService: scoreRefreshService,
                    initialPeriod: route.week ? .week : .day
                )
            } else {
                Group {
                    if viewModel.isLoading {
                        ProgressView()
                    } else {
                        ContentUnavailableView("No Data", systemImage: "heart.text.clipboard")
                    }
                }
                .detailStatusSurface()
                .englishNavigationTitle("Condition Score")
            }
        }
        .navigationDestination(for: CumulativeStressScore.self) { stressScore in
            CumulativeStressDetailView(stressScore: stressScore, scoreRefreshService: scoreRefreshService)
        }
        .navigationDestination(for: NightSleepDestination.self) { destination in
            let mirror = viewModel.isMirroredReadOnlyMode || NightSleepFlowFixture.scenario == .mirrored
                ? viewModel.recoveryNight?.mirroredSleep ?? [] : nil
            switch destination {
            case .detail:
                NightSleepDetailView(mirroredSleep: mirror)
            case .recorded(let day):
                NightSleepDetailView(mirroredSleep: mirror, recordedDay: day)
            case .plan:
                NightlyBedtimePlanView(
                    recentSleep: NightSleepFlowFixture.recentSleep ?? mirror ?? viewModel.recentSleepForPlan,
                    isMirrored: mirror != nil
                )
            }
        }
        .navigationDestination(for: HealthMetric.self) { metric in
            MetricDetailView(metric: metric,
                             openTrendComparison: viewModel.healthTrendComparisons[metric.category]?.direction != nil)
        }
        .navigationDestination(for: AllDataDestination.self) { destination in
            AllDataView(category: destination.category)
        }
        .navigationDestination(item: $weatherDetailNavigation) { snapshot in
            WeatherDetailView(snapshot: snapshot)
        }
        .task(id: dashboardLoadTrigger) {
            guard launchExperienceReady else { return }
            await loadDashboard()
        }
        .task {
            reloadUnreadCount()
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            guard scenePhase == .active else { return }
            if !calendar.isDateInToday(todayBriefDate) { todayBriefDate = .now }
            viewModel.refreshTimeContext()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                todayBriefDate = .now
                viewModel.refreshTimeContext()
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSSystemTimeZoneDidChange)) { _ in
            reloadSelectedHistory()
            todayBriefRevision += 1
            viewModel.refreshTimeContext()
        }
        .onAppear {
            reloadUnreadCount()
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: NotificationInboxManager.inboxDidChangeNotification)) { _ in
            reloadUnreadCount()
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: WhatsNewStore.didChangeNotification)) { _ in
            reloadUnreadCount()
        }
        .sheet(isPresented: $showsDatePicker) {
            TodayDatePicker(date: selectedDay.flatMap { calendar.date(from: $0) } ?? .now,
                            canReadHealth: canLoadHealthKitData) { day, history in
                selectedDay = calendar.isDateInToday(day) ? nil : calendar.dateComponents([.era, .year, .month, .day], from: day)
                selectedHistory = selectedDay == nil ? nil : history
                historyRevision += 1
                scrollPosition.scrollTo(edge: .top)
            }
        }
        .sheet(isPresented: $isShowingPinnedEditor) {
            PinnedMetricsEditorView(
                selection: Binding(
                    get: { viewModel.pinnedCategories },
                    set: { viewModel.setPinnedCategories($0) }
                ),
                allowedCategories: viewModel.availablePinnedCategories
            )
        }
        .sheet(isPresented: $isShowingBriefing) {
            if let briefingData = viewModel.briefingData {
                MorningBriefingView(data: briefingData, canReadHealth: canLoadHealthKitData)
            }
        }
        .modifier(DashboardCacheSync(viewModel: viewModel, cachedWeatherAtmosphere: $cachedWeatherAtmosphere, cachedFocusInsight: $cachedFocusInsight, cachedCoachingMessage: $cachedCoachingMessage, cachedWeatherSnapshot: $cachedWeatherSnapshot, cachedWeatherCardInsight: $cachedWeatherCardInsight, isShowingBriefing: $isShowingBriefing))
        .sheet(item: $templateNudgeToSave) { nudge in
            NavigationStack {
                TemplateFormView(
                    prefillName: nudge.title,
                    prefillEntries: TemplateExerciseResolver.resolveExercises(
                        from: nudge,
                        library: library
                    )?.map { TemplateExerciseResolver.defaultEntry(for: $0) } ?? []
                )
            }
        }
        .englishNavigationTitle("Today")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { showsDatePicker = true } label: {
                    Image(systemName: "calendar")
                        .frame(width: 44, height: 44)
                        .background {
                            if selectedDay != nil {
                                Circle()
                                    .strokeBorder(theme.accentColor.opacity(0.65), lineWidth: 1)
                                    .background(theme.accentColor.opacity(0.14), in: Circle())
                            }
                        }
                        .contentShape(Circle())
                }
                .accessibilityLabel("Select date")
                .accessibilityValue(displayedDateAccessibilityValue)
                .accessibilityIdentifier("dashboard-date-picker")
            }
            dashboardToolbarItem
        }
        .navigationDestination(isPresented: $showSettings) {
            SettingsView(
                sharedHealthDataService: sharedHealthDataService,
                canLoadHealthKitData: canLoadHealthKitData,
                hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization
            )
        }
        .onChange(of: viewModel.briefingData != nil) { _, hasData in
            if hasData, selectedDay == nil, !showsDatePicker,
               !notificationHubIsActive,
               !isBriefingDisabled,
               MorningBriefingViewModel.shouldShowBriefing() {
                isShowingBriefing = true
            }
        }
        .onChange(of: notificationHubSignal) { _, newValue in
            guard newValue > 0 else { return }
            isShowingBriefing = false
        }
    }

    private var displayedDateAccessibilityValue: Text {
        if let selectedDay, let date = calendar.date(from: selectedDay) {
            return Text(date, format: .dateTime.year().month(.abbreviated).day())
        }
        return Text("Today")
    }

    private func refreshDisplayedDay() async {
        guard launchExperienceReady else { return }
        if selectedDay != nil {
            reloadSelectedHistory()
        } else {
            todayBriefRevision += 1
            await loadDashboard()
        }
        timelineRevision += 1
    }

    private var hasDashboardMetrics: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--ui-today-insight-empty-dashboard") {
            return false
        }
        #endif
        return !viewModel.sortedMetrics.isEmpty || recoveryNight != nil
    }

    private var showsEnergyOnEmptyDashboardForUITest: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"), !arguments.contains("--ui-today-insight-empty-dashboard") else {
            return false
        }
        return arguments.contains("--ui-today-energy-fixture")
            || arguments.contains("--ui-today-energy-calculated")
            || arguments.contains("--ui-today-energy-missing-sleep")
            || arguments.contains("--ui-today-energy-local-incomplete")
        #else
        return false
        #endif
    }

    private func timelineEntry(on day: Date, includesBriefing: Bool = false, showsEmptyDashboardState: Bool = false) -> some View {
        TodayTimelineEntry(day: day, canReadHealth: canLoadHealthKitData, revision: timelineRevision, templates: templates,
                           sharedHealthService: sharedHealthDataService,
                           includesInsight: includesBriefing,
                           showsEnergy: !showsEmptyDashboardState || showsEnergyOnEmptyDashboardForUITest) { workouts, activityPartial, activityLoading in
            if includesBriefing {
                todayDailyBrief(workouts: workouts, activityPartial: activityPartial, activityLoading: activityLoading)
                TodayBriefingCheckInCard(canReadHealth: canLoadHealthKitData)
            }
            if showsEmptyDashboardState {
                emptyDashboardState
            }
        }
    }

    @ViewBuilder
    private var emptyDashboardState: some View {
        if viewModel.errorMessage != nil {
            errorSection
        } else if viewModel.isMirroredReadOnlyMode {
            CloudSyncWaitingView {
                Task { await loadDashboard() }
            }
        } else if hasFailedHealthKitAuthorization {
            EmptyStateView(
                icon: "heart.text.clipboard",
                title: "Health Access Needed",
                message: "Allow Health access in Settings to see your daily metrics.",
                actionTitle: "Open Settings",
                action: openSettings
            )
        } else {
            EmptyStateView(
                icon: "heart.text.clipboard",
                title: "No Measurements Yet",
                message: "Your health trends will appear after measurements are available.",
                actionTitle: "View Activity",
                action: onOpenActivity
            )
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("dashboard-empty-state")
        }
    }

    private func reloadSelectedHistory() {
        guard selectedDay != nil else { return }
        selectedHistory = nil
        historyRevision += 1
    }

    // MARK: - Transitions

    private static let sectionTransition: AnyTransition =
        .opacity.combined(with: .scale(scale: 0.95, anchor: .top))

    private static let errorBannerTransition: AnyTransition =
        .opacity.combined(with: .move(edge: .top))

    private func todayDailyBrief(workouts: [TodayInsight.Workout], activityPartial: Bool,
                                 activityLoading: Bool = false) -> some View {
        let day = calendar.startOfDay(for: todayBriefDate)
        let ended = watchSession.latestEndedWorkout
        var completion: TodayInsight.Completion? = ended.flatMap { snapshot in
            guard snapshot.phase == .ended, snapshot.isValid,
                  calendar.isDate(snapshot.updatedAt, inSameDayAs: day) else { return nil }
            return .init(start: snapshot.startedAt, end: snapshot.updatedAt)
        }
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--ui-today-insight-fixture"),
           arguments.contains("--ui-today-insight-pending"),
           let start = calendar.date(bySettingHour: 12, minute: 10, second: 0, of: day) {
            completion = .init(start: start, end: start.addingTimeInterval(1_920))
        }
        #endif
        return TodayDailyBriefView(day: day, canReadHealth: canLoadHealthKitData, revision: todayBriefRevision,
                                   workouts: workouts, completion: completion, activityPartial: activityPartial,
                                   activityLoading: activityLoading, retryActivity: { timelineRevision += 1 })
            .id(day)
    }

    // MARK: - Dashboard Content (split for type-checker)

    private var recoveryNight: RecoveryNight? {
        guard let night = viewModel.recoveryNight,
              canLoadHealthKitData || viewModel.isMirroredReadOnlyMode || NightSleepFlowFixture.scenario != nil,
              night.calendar.timeZone == calendar.timeZone,
              night.day <= calendar.startOfDay(for: NightSleepFlowFixture.now ?? todayBriefDate) else { return nil }
        return night
    }

    @ViewBuilder
    private var dashboardUpperContent: some View {
        // Hero
        if let score = viewModel.conditionScore {
            VStack(spacing: DS.Spacing.md) {
                DesertHorizonConditionHeroView(
                    score: score,
                    trendBadges: viewModel.heroBaselineDetails,
                    hourlySparkline: viewModel.conditionSparkline.nonEmptyOrNil,
                    recentScores: viewModel.recentScores,
                    adaptiveMessage: viewModel.adaptiveHeroMessage
                )
                .reportTabHeroFrame()
                if viewModel.hasLimitedConditionHistory {
                    LimitedHealthHistoryNotice()
                }
            }
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 0)
        } else if let status = viewModel.baselineStatus, !status.isReady {
            VStack(spacing: DS.Spacing.md) {
                BaselineProgressView(status: status)
                    .reportTabHeroFrame()
                if viewModel.hasLimitedConditionHistory {
                    LimitedHealthHistoryNotice()
                }
            }
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 0)
        }

        TodayCompetitionCard()

        timelineEntry(on: DashboardClock.now(), includesBriefing: true)

        // Yesterday Recap (morning only)
        if viewModel.shouldShowYesterdayRecap {
            YesterdayRecapCard(
                workoutSummary: viewModel.yesterdayWorkoutSummary,
                sleepMinutes: viewModel.yesterdaySleepMinutes,
                yesterdayScore: viewModel.yesterdayConditionScore,
                todayScore: viewModel.conditionScore?.score
            )
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 1)
        }

        // Daily Progress Rings (hidden at night)
        if viewModel.shouldShowProgressRings {
            VStack(alignment: .leading, spacing: 11) {
                Text("Today's Progress")
                    .font(.headline)
                DailyProgressRingCard(
                    stepsProgress: stepsProgress,
                    stepsValue: stepsValueText,
                    sleepProgress: sleepProgress,
                    sleepValue: sleepValueText,
                    habitProgress: nil,
                    habitValue: nil,
                    stepsAvailable: viewModel.sortedMetrics.contains { $0.category == .steps && !$0.isHistorical },
                    sleepAvailable: viewModel.sortedMetrics.contains { $0.category == .sleep }
                )
            }
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 3)
        }

        // Weather, coaching, and the full morning report use cached async inputs.
        if viewModel.shouldShowTodaysBrief,
           !isBriefingDisabled || cachedWeatherSnapshot != nil || cachedFocusInsight != nil || cachedCoachingMessage != nil {
            TodayBriefCard(
                weatherSnapshot: cachedWeatherSnapshot,
                weatherInsight: cachedWeatherCardInsight,
                focusInsight: cachedFocusInsight,
                coachingMessage: cachedCoachingMessage,
                conditionStatus: viewModel.briefingData?.conditionStatus,
                onOpenBriefing: { isShowingBriefing = true },
                onOpenWeatherDetail: { weatherDetailNavigation = viewModel.weatherSnapshot },
                onRequestLocationPermission: {
                    Task { await viewModel.requestLocationPermission() }
                }
            )
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 4)
        }

        // Recovery & Sleep (sleep deficit + sleep insights)
        RecoverySleepCard(
            sleepDeficit: viewModel.sleepDeficitAnalysis,
            sleepInsights: viewModel.sleepInsightCards,
            sleepMetric: viewModel.sortedMetrics.first(where: { $0.category == .sleep }),
            day: todayBriefDate,
            night: recoveryNight,
            hasShortViewport: hasShortViewport,
            onDismissInsight: { id in
                withAnimation(DS.Animation.standard) {
                    viewModel.dismissInsightCard(id: id)
                }
            }
        )
        .transition(Self.sectionTransition)
        .staggeredAppear(index: 5)

        // Cumulative Stress Score (Phase 3)
        if let stressScore = viewModel.cumulativeStressScore {
            CumulativeStressCard(stressScore: stressScore)
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 6)
        } else {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Cumulative Stress").font(.headline)
                    Text("Stress evidence unavailable")
                        .foregroundStyle(DS.Color.textSecondary)
                        .accessibilityIdentifier("dashboard-stress-evidence-unavailable")
                    LabeledContent("HRV") {
                        switch viewModel.stressEvidenceStatus.hrv {
                        case .none: Text("No record")
                        case .partial: Text("Need More Data")
                        case .sufficient: Text("Recorded")
                        case .unavailable: Text("Unable to load data.")
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("dashboard-stress-source-hrv")
                    LabeledContent("Sleep") {
                        switch viewModel.stressEvidenceStatus.sleep {
                        case .none: Text("No record")
                        case .partial: Text("Need More Data")
                        case .sufficient: Text("Recorded")
                        case .unavailable: Text("Unable to load data.")
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("dashboard-stress-source-sleep")
                    LabeledContent("Training Load") {
                        switch viewModel.stressEvidenceStatus.training {
                        case .none: Text("No record")
                        case .partial: Text("Need More Data")
                        case .sufficient: Text("Recorded")
                        case .unavailable: Text("Unable to load data.")
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("dashboard-stress-source-training")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        // Exercise Intelligence Card (morning/daytime only)
        if viewModel.shouldShowExerciseIntelligence,
           let suggestion = viewModel.workoutSuggestion, !suggestion.isRestDay {
            ExerciseIntelligenceCard(
                suggestion: suggestion,
                conditionScore: viewModel.conditionScore?.score,
                sleepMinutes: viewModel.sortedMetrics.first(where: { $0.category == .sleep })?.value
            )
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 6)
        }

        // Smart Insights (non-sleep insights + template nudge)
        SmartInsightsSection(
            insightCards: viewModel.nonSleepInsightCards,
            templateNudge: viewModel.templateNudgeRecommendation,
            onDismissInsight: { id in
                withAnimation(DS.Animation.standard) {
                    viewModel.dismissInsightCard(id: id)
                }
            },
            onSaveTemplate: {
                templateNudgeToSave = viewModel.templateNudgeRecommendation
            },
            onDismissNudge: {
                withAnimation(DS.Animation.standard) {
                    viewModel.dismissTemplateNudge()
                }
            }
        )
        .transition(Self.sectionTransition)
        .staggeredAppear(index: 7)

        // Daily Digest (evening/night only — Phase 3)
        if let digest = viewModel.dailyDigest, viewModel.shouldShowDailyDigest {
            DailyDigestCard(digest: digest)
                .transition(Self.sectionTransition)
                .staggeredAppear(index: 8)
        }

    }

    private var todayQuickActions: some View {
        TodayLifeQuickActions(
            day: DashboardClock.now(),
            dashboardActions: [
                .init(id: "dashboard-quick-action-weight", icon: "scalemass.fill",
                      label: String(localized: "Log Weight"), color: DS.Color.body, run: onLogWeight),
                .init(id: "dashboard-quick-action-sleep", icon: "bed.double.fill",
                      label: String(localized: "Sleep"), color: DS.Color.sleep, run: {
                          if let sleepMetric = viewModel.sortedMetrics.first(where: { $0.category == .sleep }) {
                              openMetric(sleepMetric)
                          } else {
                              onOpenWellness()
                          }
                      })
            ],
            receipt: $quickRecordReceipt,
            openLife: onOpenLifeQuickRecord
        )
    }

    @ViewBuilder
    private var dashboardLowerContent: some View {
        todayQuickActions
        .staggeredAppear(index: 9)

        SeasonalMissionEntryCard(model: .shared, entryIdentifier: "today-seasonal-missions")

        // Pinned Metrics
        if !viewModel.pinnedCards.isEmpty {
            pinnedSection
                .transition(Self.sectionTransition)
                .staggeredAppear(index: 9)
        }

        // Last updated + error banner
        if let lastUpdated = viewModel.lastUpdated {
            Text("Updated \(lastUpdated, format: .relative(presentation: .named))")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .transition(.opacity)
        }

        if let error = viewModel.errorMessage {
            errorBanner(error)
                .transition(Self.errorBannerTransition)
        }

        // Condition (HRV, RHR)
        if !viewModel.conditionCards.isEmpty {
            cardSection(
                title: "Condition",
                icon: "heart.fill",
                iconColor: DS.Color.vitals,
                accessibilityIdentifier: "dashboard-section-condition",
                cards: viewModel.conditionCards
            )
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 10)
        }

        // Activity (Steps, Exercise)
        if !viewModel.activityCards.isEmpty {
            cardSection(
                title: "Activity",
                icon: "figure.run",
                iconColor: DS.Color.activity,
                accessibilityIdentifier: "dashboard-section-activity",
                cards: viewModel.activityCards
            )
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 11)
        }

        // Body (Weight, BMI, Sleep)
        if !viewModel.bodyCards.isEmpty {
            cardSection(
                title: "Body",
                icon: "bed.double.fill",
                iconColor: DS.Color.body,
                accessibilityIdentifier: "dashboard-section-body",
                cards: viewModel.bodyCards
            )
            .transition(Self.sectionTransition)
            .staggeredAppear(index: 12)
        }

        HealthDataQACard(isAvailable: HealthDataQAService.isAvailable) {
            onOpenHealthDataQA()
        }
        .staggeredAppear(index: 13)
    }

    // MARK: - Sections

    private var pinnedSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "pin.fill")
                    .font(.subheadline)
                    .foregroundStyle(.tint)

                Text("Pinned")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(DS.Color.textSecondary)

                Spacer()

                Button {
                    isShowingPinnedEditor = true
                } label: {
                    Text("Edit")
                        .font(.subheadline.weight(.medium))
                        .accessibilityIdentifier("dashboard-pinned-edit")
                }
            }
            .padding(.horizontal, DS.Spacing.xs)

            cardGrid(cards: viewModel.pinnedCards)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("dashboard-pinned-grid")
        }
    }

    // MARK: - Daily Progress Ring Data (using pre-computed ViewModel values)

    private var stepsProgress: Double { viewModel.todayStepsValue / 10000 }
    private var stepsValueText: String {
        guard viewModel.sortedMetrics.contains(where: { $0.category == .steps && !$0.isHistorical }) else {
            return String(localized: "No Data")
        }
        return Int(viewModel.todayStepsValue).formattedWithSeparator
    }
    private var sleepProgress: Double { viewModel.todaySleepMinutes / 480 }

    private var sleepValueText: String {
        guard viewModel.sortedMetrics.contains(where: { $0.category == .sleep }) else {
            return String(localized: "No Data")
        }
        let minutes = viewModel.todaySleepMinutes
        let h = Int(minutes) / 60
        let m = Int(minutes) % 60
        return m > 0 ? "\(h)h \(m)m" : "\(h)h"
    }

    private var dashboardLoadTrigger: String {
        launchExperienceReady ? "\(refreshSignal)-\(canLoadHealthKitData)" : "blocked"
    }

    private func loadDashboard() async {
        viewModel.recentHighRPEStreak = DashboardViewModel.computeHighRPEStreak(from: exerciseRecords)
        await viewModel.loadData(canLoadHealthKitData: canLoadHealthKitData)
        await viewModel.loadHealthTrendComparisons(canLoadHealthKitData: canLoadHealthKitData)
        viewModel.updateYesterdayWorkoutSummary(from: Array(exerciseRecords))
        guard !viewModel.isLoading else { return }
        if !hasAppeared {
            withAnimation(.easeOut(duration: 0.3)) {
                hasAppeared = true
            }
        }
        reloadUnreadCount()

        // Template nudge (non-blocking, after main data loaded)
        let snapshots = templates.map {
            TemplateSnapshot(exerciseDefinitionIDs: $0.exerciseEntries.map(\.exerciseDefinitionID))
        }
        await viewModel.loadTemplateNudge(existingTemplateSnapshots: snapshots)
    }

    @State private var weatherDetailNavigation: WeatherSnapshot?

    private var notificationBellIcon: some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: "bell")
                .frame(width: 22, height: 22)
                .padding([.top, .trailing], 4)

            if combinedUnreadCount > 0 {
                Text(unreadBadgeLabel)
                    .accessibilityIdentifier("dashboard-notifications-unread-badge")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Color.red, in: Capsule())
                    .accessibilityHidden(true)
            }
        }
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
    }

    private var unreadBadgeLabel: String {
        combinedUnreadCount > 99 ? "99+" : combinedUnreadCount.formatted()
    }

    private var combinedUnreadCount: Int {
        unreadNotificationCount + (hasUnreadRelease ? 1 : 0)
    }

    private func reloadUnreadCount() {
        unreadNotificationCount = inboxManager.unreadCount()
        hasUnreadRelease = WhatsNewInboxRelease.current()?.isUnread ?? false
    }

    @ToolbarContentBuilder
    private var dashboardToolbarItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            HStack(spacing: 12) {
                Button {
                    onOpenNotifications()
                } label: {
                    notificationBellIcon
                }
                .accessibilityLabel("Notifications")
                .accessibilityValue(combinedUnreadCount > 0
                    ? Text("\(combinedUnreadCount) unread notifications")
                    : Text("Inbox is all caught up"))
                .accessibilityIdentifier("dashboard-toolbar-notifications")

                Button {
                    if let tabSettingsActions {
                        tabSettingsActions.openSettings()
                    } else {
                        showSettings = true
                    }
                } label: {
                    Image(systemName: "gearshape")
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("dashboard-toolbar-settings")
            }
        }
    }

    private func cardSection(
        title: LocalizedStringKey,
        icon: String,
        iconColor: Color,
        accessibilityIdentifier: String,
        cards: [VitalCardData]
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(iconColor)
            cardGrid(cards: cards)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(accessibilityIdentifier)
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func openMetric(_ metric: HealthMetric) {
        onInspectMetric(metric)
    }

    private func cardGrid(cards: [VitalCardData]) -> some View {
        let metrics = cards.filter { $0.metric.workoutTypeKey == nil }
        let workouts = cards.filter { $0.metric.workoutTypeKey != nil }.sorted {
            $0.lastUpdated == $1.lastUpdated ? $0.id < $1.id : $0.lastUpdated > $1.lastUpdated
        }
        let columns = dynamicTypeSize >= .xxLarge ? 1 : 2
        let rows = stride(from: 0, to: metrics.count, by: columns).map { index in
            Array(metrics[index..<min(index + columns, metrics.count)])
        }

        return VStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { rowIndex in
                let row = rows[rowIndex]
                if row.count == 1 {
                    ForEach(row) { card in
                        metricCard(card, index: metrics.firstIndex(where: { $0.id == card.id }) ?? 0)
                    }
                } else {
                    ViewThatFits(in: .horizontal) {
                        TodayMetricRow {
                            ForEach(row) { card in
                                metricCard(card, index: metrics.firstIndex(where: { $0.id == card.id }) ?? 0)
                            }
                        }
                        VStack(spacing: 10) {
                            ForEach(row) { card in
                                metricCard(card, index: metrics.firstIndex(where: { $0.id == card.id }) ?? 0)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !workouts.isEmpty {
                Text("Exercise by Type")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(DS.Color.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(Array((showsAllWorkoutTypes ? workouts : Array(workouts.prefix(2))).enumerated()), id: \.element.id) { index, card in
                metricCard(card, index: metrics.count + index, isWorkout: true)
            }
            if workouts.count > 2 {
                Button {
                    withAnimation(reduceMotion ? nil : DS.Animation.standard) {
                        showsAllWorkoutTypes.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(showsAllWorkoutTypes ? LocalizedStringKey("Show fewer exercises") : LocalizedStringKey("Show more exercises"))
                        Image(systemName: showsAllWorkoutTypes ? "chevron.up" : "chevron.down")
                    }
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dashboard-workout-more")
                .accessibilityValue(showsAllWorkoutTypes ? Text("Expanded") : Text("Collapsed"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func metricCard(_ card: VitalCardData, index: Int, isWorkout: Bool = false) -> some View {
        Button {
            openMetric(card.metric)
        } label: {
            TodayMetricCard(data: card, isWorkout: isWorkout,
                            trendComparison: viewModel.healthTrendComparisons[card.category])
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .hoverEffect(.highlight)
        .accessibilityIdentifier(isWorkout ? "dashboard-workout-\(card.id)" : metricCardIdentifier(for: card.metric.category))
        .contextMenu {
            NavigationLink(value: card.metric) {
                Label("View Trend", systemImage: "chart.line.uptrend.xyaxis")
            }
            NavigationLink(value: AllDataDestination(category: card.category)) {
                Label("Show All Data", systemImage: "list.bullet")
            }
        }
        .opacity(hasAppeared ? 1 : 0)
        .offset(y: hasAppeared ? 0 : 8)
        .animation(
            reduceMotion
                ? .none
                : .easeOut(duration: 0.35).delay(Double(min(index, 5)) * 0.05),
            value: hasAppeared
        )
    }

    // MARK: - Error States

    private var errorSection: some View {
        let message: LocalizedStringKey = if let msg = viewModel.errorMessage {
            "\(msg)"
        } else {
            "An unexpected error occurred."
        }
        return EmptyStateView(
            icon: "exclamationmark.triangle",
            title: "Something Went Wrong",
            message: message,
            actionTitle: "Try Again",
            action: { Task { await loadDashboard() } }
        )
    }

    private func errorBanner(_ message: String) -> some View {
        InlineCard {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(DS.Color.caution)

                Text(message)
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
                    .lineLimit(2)

                Spacer()

                Button("Retry") {
                    Task { await loadDashboard() }
                }
                .font(.caption)
                .fontWeight(.medium)
            }
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func metricCardIdentifier(for category: HealthMetric.Category) -> String {
        "dashboard-metric-\(category.rawValue)"
    }
}

// MARK: - Baseline Progress

private struct BaselineProgressView: View {
    let status: BaselineStatus

    private var progressText: String {
        String(
            format: String(localized: "%@/%@ days"),
            locale: Locale.current,
            status.daysCollected.formattedWithSeparator,
            status.daysRequired.formattedWithSeparator
        )
    }

    var body: some View {
        StandardCard {
            VStack(spacing: DS.Spacing.md) {
                Text("Establishing Baseline")
                    .font(.headline)

                ProgressView(value: status.progress)
                    .tint(DS.Color.hrv)

                Text(progressText)
                    .font(.caption)
                    .foregroundStyle(DS.Color.textSecondary)
            }
        }
    }
}

// MARK: - Cache Sync Modifier (extracted to help type-checker)

/// Consolidates @Observable → @State cache synchronization into a single ViewModifier
/// to reduce the modifier chain depth in the main body and help the type-checker.
private struct DashboardCacheSync: ViewModifier {
    let viewModel: DashboardViewModel
    @Binding var cachedWeatherAtmosphere: WeatherAtmosphere
    @Binding var cachedFocusInsight: CoachingInsight?
    @Binding var cachedCoachingMessage: String?
    @Binding var cachedWeatherSnapshot: WeatherSnapshot?
    @Binding var cachedWeatherCardInsight: WeatherCard.InsightInfo?
    @Binding var isShowingBriefing: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: viewModel.weatherAtmosphere) { _, new in cachedWeatherAtmosphere = new }
            .onChange(of: viewModel.focusInsight) { _, new in cachedFocusInsight = new }
            .onChange(of: viewModel.coachingMessage) { _, new in cachedCoachingMessage = new }
            .onChange(of: viewModel.weatherSnapshot) { _, new in cachedWeatherSnapshot = new }
            .onChange(of: viewModel.weatherCardInsight) { _, new in cachedWeatherCardInsight = new }
            .onChange(of: viewModel.briefingData == nil) { _, isNil in if isNil { isShowingBriefing = false } }
    }
}

#Preview {
    DashboardView()
}
