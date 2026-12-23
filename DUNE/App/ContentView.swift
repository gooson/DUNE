import SwiftUI
import SwiftData
import UIKit

enum NotificationPresentationDestination: Hashable {
    case healthTrend(metric: HealthTrendMetric, referenceDate: Date, requestID: Int)
    case personalRecords(requestID: Int)
    case sleepDetail(requestID: Int)
    case postureAssessment(requestID: Int)
    case checkIn(requestID: Int)
    case dailyDigest(requestID: Int)
    case notificationHub(itemID: String?, requestID: Int)
}

enum SeasonalMissionRoute: Hashable {
    case collection(BadgeCollectionScope)
    case mission(SeasonalMissionOccurrence)
}

struct WidgetScoreRoute: Hashable {
    let week: Bool
}

struct WidgetPlanRoute: Hashable {}

struct WidgetPreparePlanRoute: Hashable {
    let id: UUID
    let day: String
}

enum NotificationPresentationPlan: Equatable {
    case push(NotificationPresentationDestination)
    case openWorkoutInActivity(workoutID: String)
    case openCompetition
    case openNotificationHub
    case openSleepDetailInWellness(requestID: Int)
    case openCheckInInToday(requestID: Int)
    case openDailyDigestInToday(requestID: Int)
    case openLifeChecklist
}

enum NotificationPresentationPlanner {
    static func plan(for route: NotificationRoute, requestID: Int) -> NotificationPresentationPlan? {
        switch route.destination {
        case .workoutDetail:
            guard let workoutID = route.workoutID, !workoutID.isEmpty else { return nil }
            return .openWorkoutInActivity(workoutID: workoutID)
        case .activityPersonalRecords:
            if let awards = route.badgeAwards, !awards.isEmpty {
                return .openNotificationHub
            }
            return .push(.personalRecords(requestID: requestID))
        case .competition:
            return .openCompetition
        case .notificationHub:
            return .openNotificationHub
        case .sleepDetail:
            return .openSleepDetailInWellness(requestID: requestID)
        case .postureAssessment:
            return .push(.postureAssessment(requestID: requestID))
        case .checkIn:
            return .openCheckInInToday(requestID: requestID)
        case .dailyDigest:
            return .openDailyDigestInToday(requestID: requestID)
        case .healthTrend:
            guard let metric = route.trendMetric, let date = route.trendReferenceDate else { return nil }
            return .push(.healthTrend(metric: metric, referenceDate: date, requestID: requestID))
        case .lifeChecklist:
            return .openLifeChecklist
        }
    }

    static func rootPath(for plan: NotificationPresentationPlan) -> [NotificationPresentationDestination] {
        switch plan {
        case .push(let destination):
            [destination]
        case .openWorkoutInActivity, .openCompetition, .openNotificationHub, .openSleepDetailInWellness,
             .openDailyDigestInToday, .openLifeChecklist, .openCheckInInToday:
            []
        }
    }
}

// Pure path policy helper shared with tests. NavigationStack still binds directly
// to the tab-scoped @State NavigationPath values below.
struct NotificationPresentationPaths {
    var today = NavigationPath()
    var train = NavigationPath()
    var wellness = NavigationPath()
    var life = NavigationPath()

    mutating func setPath(_ destinations: [NotificationPresentationDestination], for section: AppSection) {
        clearAll(except: section)
        updatePath(makePath(from: destinations), for: section)
    }

    mutating func updatePath(_ path: NavigationPath, for section: AppSection) {
        switch section {
        case .today:
            today = path
        case .train:
            train = path
        case .wellness:
            wellness = path
        case .life:
            life = path
        }
    }

    mutating func openCompetition(in section: AppSection) {
        switch section {
        case .today: today.append(CompetitionDestination.hub)
        case .train: train.append(CompetitionDestination.hub)
        case .wellness: wellness.append(CompetitionDestination.hub)
        case .life: life.append(CompetitionDestination.hub)
        }
    }

    mutating func clearAll(except excluded: AppSection? = nil) {
        if excluded != .today && !today.isEmpty { today = NavigationPath() }
        if excluded != .train && !train.isEmpty { train = NavigationPath() }
        if excluded != .wellness && !wellness.isEmpty { wellness = NavigationPath() }
        if excluded != .life && !life.isEmpty { life = NavigationPath() }
    }

    private func makePath(from destinations: [NotificationPresentationDestination]) -> NavigationPath {
        var path = NavigationPath()
        for destination in destinations {
            path.append(destination)
        }
        return path
    }
}

struct NotificationPresentationState {
    var selectedSection: AppSection
    var notificationOpenWorkoutID: String?
    var paths: NotificationPresentationPaths
    var notificationPresentationRequestID: Int
    var notificationRouteSignal: Int
    var notificationHubSignal: Int
    var lifeChecklistSignal: Int

    mutating func apply(_ request: NotificationNavigationRequest) {
        notificationPresentationRequestID += 1

        guard let plan = NotificationPresentationPlanner.plan(
            for: request.route,
            requestID: notificationPresentationRequestID
        ) else {
            return
        }

        switch plan {
        case .push:
            paths.clearAll(except: selectedSection)
            let destinations = NotificationPresentationPlanner.rootPath(for: plan)
            paths.setPath(destinations, for: selectedSection)
        case .openWorkoutInActivity(let workoutID):
            paths.clearAll()
            selectedSection = .train
            notificationOpenWorkoutID = workoutID
            notificationRouteSignal += 1
        case .openCompetition:
            paths.openCompetition(in: selectedSection)
        case .openNotificationHub:
            paths.setPath([
                .notificationHub(itemID: request.itemID, requestID: notificationPresentationRequestID)
            ], for: .today)
            selectedSection = .today
            notificationHubSignal += 1
        case .openSleepDetailInWellness(let requestID):
            paths.clearAll(except: .wellness)
            selectedSection = .wellness
            paths.setPath([.sleepDetail(requestID: requestID)], for: .wellness)
        case .openCheckInInToday(let requestID):
            paths.setPath([.checkIn(requestID: requestID)], for: .today)
            selectedSection = .today
            notificationHubSignal += 1
        case .openDailyDigestInToday(let requestID):
            paths.setPath([.dailyDigest(requestID: requestID)], for: .today)
            selectedSection = .today
            notificationHubSignal += 1
        case .openLifeChecklist:
            paths.clearAll()
            selectedSection = .life
            lifeChecklistSignal += 1
        }
    }
}

struct ContentView: View {
    private let sharedHealthDataService: SharedHealthDataService?
    private let refreshCoordinator: AppRefreshCoordinating?
    private let scoreRefreshService: ScoreRefreshService?
    private let launchExperienceReady: Bool
    private let canLoadHealthKitData: Bool
    private let hasFailedHealthKitAuthorization: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @AppStorage(AppTheme.storageKey) private var selectedTheme: AppTheme = .desertWarm
    @AppStorage(TabLayout.storageKey) private var storedTabLayout = TabLayout.standard.storedValue
    @State private var settingsSection: AppSection?
    @State private var tabLayoutChange: TabLayoutChange?
    @State private var selectedSection: AppSection
    @State private var todayScrollToTopSignal = 0
    @State private var activityScrollToTopSignal = 0
    @State private var wellnessScrollToTopSignal = 0
    @State private var lifeScrollToTopSignal = 0
    @State private var refreshSignal = 0
    @State private var seasonalMissionModel = SeasonalMissionModel.shared
    @State private var seasonalRefreshSignal = 0
    @State private var badgeUniverseRefreshSignal = 0
    @State private var competitionStrengthRefreshSignal = 0
    @State private var foregroundTask: Task<Void, Never>?
    @State private var notificationOpenWorkoutID: String?
    @State private var isShowingLaunchPostureCapture = PostureCaptureService.shouldAutoOpenCaptureOnLaunch
    @State private var isShowingWatchFormCoach = false
    @State private var todayNavPath = NavigationPath()
    @State private var todayReview = WorkoutReviewFlow(source: .today)
    @State private var isShowingDashboardHealthDataQA = false
    @State private var healthQueryNavigation = HealthQueryNavigation.shared
    @State private var trainNavPath = NavigationPath()
    @State private var wellnessNavPath = NavigationPath()
    @State private var wellnessReview = WorkoutReviewFlow(source: .wellness)
    @State private var lifeNavPath = NavigationPath()
    @State private var lifeHistorySelection: HabitHistorySelection?
    @State private var notificationPresentationRequestID = 0
    @State private var notificationRouteSignal = 0
    @State private var notificationHubSignal = 0
    @State private var lifeChecklistSignal = 0
    @State private var isShowingLifePinEditor = false
    @State private var isRequestingNewLifeHabit = false
    @State private var weightEntrySignal = 0
    @State private var pendingWidgetDestination: WidgetLinkDestination?
    @State private var handledWidgetLinkSignal = 0
    @State private var pendingWidgetReadinessRoute: WidgetScoreRoute?
    @State private var widgetReadinessRequestSignal = 0
    private let shortcutTemplateID: UUID?
    private let shortcutTemplateSignal: Int
    private let widgetLinkDestination: WidgetLinkDestination?
    private let widgetLinkSignal: Int
    #if DEBUG
    @State private var didOpenUITestNotification = false
    @State private var didOpenT06MetricFixture = false
    @State private var didOpenT07AllDataFixture = false
    #endif
    private let notificationInboxManager = NotificationInboxManager.shared

    init(
        sharedHealthDataService: SharedHealthDataService? = nil,
        refreshCoordinator: AppRefreshCoordinating? = nil,
        scoreRefreshService: ScoreRefreshService? = nil,
        launchExperienceReady: Bool = true,
        canLoadHealthKitData: Bool = true,
        shortcutTemplateID: UUID? = nil,
        shortcutTemplateSignal: Int = 0,
        widgetLinkDestination: WidgetLinkDestination? = nil,
        widgetLinkSignal: Int = 0,
        hasFailedHealthKitAuthorization: Bool = false
    ) {
        self.sharedHealthDataService = sharedHealthDataService
        self.refreshCoordinator = refreshCoordinator
        self.scoreRefreshService = scoreRefreshService
        self.launchExperienceReady = launchExperienceReady
        self.canLoadHealthKitData = canLoadHealthKitData
        self.shortcutTemplateID = shortcutTemplateID
        self.shortcutTemplateSignal = shortcutTemplateSignal
        self.widgetLinkDestination = widgetLinkDestination
        self.widgetLinkSignal = widgetLinkSignal
        self.hasFailedHealthKitAuthorization = hasFailedHealthKitAuthorization
        _selectedSection = State(initialValue: Self.initialSectionForUITests())
    }

    @ViewBuilder
    private var dashboardInspector: some View {
        if isShowingDashboardHealthDataQA {
            HealthDataQASheet(
                viewModel: makeHealthDataQAViewModel()
            )
            .inspectorColumnWidth(min: 320, ideal: 420, max: 540)
        }
    }

    @ViewBuilder
    private func dashboardHealthQAPresentation<Content: View>(
        @ViewBuilder content: () -> Content
    ) -> some View {
        // On Duo, the inspector split view can turn a closed column into an
        // empty form sheet when the window returns to compact width.
        if UIDevice.current.userInterfaceIdiom == .phone {
            content()
                .sheet(isPresented: $isShowingDashboardHealthDataQA) {
                    dashboardInspector
                }
        } else {
            // Keep the inspector outside the navigation stack so its insets
            // do not feed back into the dashboard scroll view.
            content()
                .inspector(isPresented: Binding(
                    get: { isShowingDashboardHealthDataQA },
                    set: { if !$0 { isShowingDashboardHealthDataQA = false } }
                )) {
                    dashboardInspector
                }
        }
    }

    private func makeHealthDataQAViewModel() -> HealthDataQAViewModel {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting") && arguments.contains("--ui-health-qa-available-fixture") {
            return HealthDataQAViewModel(service: UITestHealthDataQAService(), isAvailable: true)
        }
        if arguments.contains("--uitesting") && arguments.contains("--ui-health-qa-unavailable-fixture") {
            return HealthDataQAViewModel(
                service: HealthDataQAService(sharedHealthDataService: sharedHealthDataService, queryService: HealthQueryService.shared),
                isAvailable: false
            )
        }
        #endif
        return HealthDataQAViewModel(
            service: HealthDataQAService(sharedHealthDataService: sharedHealthDataService, queryService: HealthQueryService.shared),
            isAvailable: HealthDataQAService.isAvailable
        )
    }

    private func artistTabPlaybackVisible(_ section: AppSection, path: NavigationPath) -> Bool {
        selectedSection == section && path.isEmpty
            && healthQueryNavigation.route == nil && !isShowingLaunchPostureCapture
    }

    private func isReviewSectionActive(_ section: AppSection) -> Bool {
        scenePhase == .active && selectedSection == section && settingsSection != section
            && healthQueryNavigation.route == nil && !isShowingLaunchPostureCapture && !isShowingWatchFormCoach
            && (section != .today || !isShowingDashboardHealthDataQA)
    }

    private var tabLayout: TabLayout {
        TabLayout(storedValue: storedTabLayout)
    }

    private var settingsView: some View {
        SettingsView(
            sharedHealthDataService: sharedHealthDataService,
            canLoadHealthKitData: canLoadHealthKitData,
            hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization
        )
    }

    private var settingsActions: TabSettingsActions {
        TabSettingsActions(
            layout: tabLayout,
            section: selectedSection,
            openSettings: { settingsSection = selectedSection },
            saveLayout: saveTabLayout,
            openHidden: { openSettingsDestination($0) },
            finishTheme: { openSettingsDestination(.today) }
        )
    }

    private func closeSettings() {
        // Root settings has its own presentation binding. The Notification Hub
        // can also present Settings inside that section's existing path.
        if settingsSection != nil {
            settingsSection = nil
        } else {
            switch selectedSection {
            case .today: todayNavPath = NavigationPath()
            case .train: trainNavPath = NavigationPath()
            case .wellness: wellnessNavPath = NavigationPath()
            case .life: lifeNavPath = NavigationPath()
            }
        }
    }

    private func openSettingsDestination(_ section: AppSection) {
        closeSettings()
        tabLayoutChange = nil
        selectedSection = section
    }

    private func saveTabLayout(_ layout: TabLayout) {
        let previous = tabLayout
        let previousSection = selectedSection
        closeSettings()
        let destination = layout.shortcut(for: previousSection)
        selectedSection = destination
        storedTabLayout = layout.storedValue
        let change = TabLayoutChange(previous: previous, applied: layout, section: previousSection, moved: destination != previousSection)
        tabLayoutChange = change
        AccessibilityNotification.Announcement(String(localized: change.message)).post()
    }

    private func undoTabLayoutChange(_ change: TabLayoutChange) {
        guard tabLayout == change.applied else {
            tabLayoutChange = nil
            return
        }
        storedTabLayout = change.previous.storedValue
        selectedSection = change.section
        tabLayoutChange = nil
    }

    @ViewBuilder
    private func sectionRoot(_ section: AppSection) -> some View {
        switch section {
        case .today: todayRoot
        case .train: trainRoot
        case .wellness: wellnessRoot
        case .life: lifeRoot
        }
    }

    private func rootForShortcut(_ shortcut: AppSection) -> AppSection {
        // The pinned native slot can host an explicitly opened hidden section.
        // This preserves the actual section's stack, including widget destinations.
        if shortcut == .today, tabLayout.hidden.contains(selectedSection) {
            return selectedSection
        }
        return shortcut
    }

    @ViewBuilder
    private func tabLayoutNotice(for shortcut: AppSection) -> some View {
        if shortcut == .today, tabLayout.hidden.contains(selectedSection), settingsSection == nil {
            HStack(spacing: DS.Spacing.sm) {
                Text("Hidden Tab").font(.footnote).foregroundStyle(.secondary)
                Spacer(minLength: DS.Spacing.xxs)
                Button("Back to Today") { selectedSection = .today }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("app-hidden-tab-return")
            }
            .padding(.horizontal, DS.Spacing.md)
            .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.md))
            .padding(.horizontal, DS.Spacing.md)
        } else if shortcut == tabLayout.shortcut(for: selectedSection), settingsSection == nil,
                  let change = tabLayoutChange, tabLayout == change.applied {
            HStack(spacing: DS.Spacing.md) {
                Text(change.message)
                    .font(.footnote)
                Spacer(minLength: 0)
                Button("Undo") { undoTabLayoutChange(change) }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings-tab-layout-undo")
                Button { tabLayoutChange = nil } label: {
                    Image(systemName: "xmark")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(Text("Dismiss"))
            }
            .padding(.horizontal, DS.Spacing.md)
            .background(.regularMaterial, in: .rect(cornerRadius: DS.Radius.md))
            .padding(.horizontal, DS.Spacing.md)
        }
    }

    private var todayRoot: some View {
        dashboardHealthQAPresentation {
            NavigationStack(path: $todayNavPath) {
                DashboardView(
                    sharedHealthDataService: sharedHealthDataService,
                    scoreRefreshService: scoreRefreshService,
                    scrollToTopSignal: todayScrollToTopSignal,
                    refreshSignal: refreshSignal,
                    notificationHubSignal: notificationHubSignal,
                    notificationHubIsActive: notificationHubSignal > 0 && !todayNavPath.isEmpty,
                    onOpenNotifications: openNotificationHubManually,
                    onOpenActivity: {
                        trainNavPath = NavigationPath()
                        selectedSection = .train
                    },
                    onOpenWellness: {
                        wellnessNavPath = NavigationPath()
                        selectedSection = .wellness
                    },
                    onLogWeight: {
                        wellnessNavPath = NavigationPath()
                        weightEntrySignal += 1
                        selectedSection = .wellness
                    },
                    onOpenLifeQuickRecord: { canPin in
                        lifeNavPath = NavigationPath()
                        lifeHistorySelection = nil
                        selectedSection = .life
                        isShowingLifePinEditor = canPin
                        isRequestingNewLifeHabit = !canPin
                    },
                    onInspectMetric: { metric in
                        isShowingDashboardHealthDataQA = false
                        todayNavPath.append(metric)
                    },
                    onOpenHealthDataQA: {
                        isShowingDashboardHealthDataQA = true
                    },
                    onConditionViewed: {
                        guard isReviewSectionActive(.today), todayNavPath.count == 1 else { return }
                        todayReview.recordCompletion()
                    },
                    onConditionClosed: {
                        guard isReviewSectionActive(.today), todayNavPath.isEmpty else {
                            todayReview.discardCompletion()
                            return
                        }
                        todayReview.didDismiss()
                    },
                    launchExperienceReady: launchExperienceReady,
                    canLoadHealthKitData: canLoadHealthKitData,
                    hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization
                )
                .modifier(SettingsTabDestination(section: .today, selection: $settingsSection) { settingsView })
                .navigationDestination(for: NotificationPresentationDestination.self) { destination in
                    notificationDestinationView(for: destination)
                }
                .navigationDestination(for: CompetitionDestination.self) { destination in
                    CompetitionDestinationView(destination: destination, canLoadHealthKitData: canLoadHealthKitData)
                }
                .navigationDestination(for: SeasonalMissionRoute.self) { route in
                    seasonalMissionDestination(route)
                }
            }
        }
        .modifier(DetailReviewHost(flow: todayReview, path: todayNavPath, active: isReviewSectionActive(.today)))
        .environment(\.wavePreset, .today)
        .environment(\.waveColor, selectedTheme.tabTodayColor)
        .environment(\.artistTabPlaybackVisible, artistTabPlaybackVisible(.today, path: todayNavPath)
                     && !isShowingDashboardHealthDataQA)
    }

    private var trainRoot: some View {
        NavigationStack(path: $trainNavPath) {
            ActivityView(
                sharedHealthDataService: sharedHealthDataService,
                scoreRefreshService: scoreRefreshService,
                scrollToTopSignal: activityScrollToTopSignal,
                refreshSignal: refreshSignal,
                canLoadHealthKitData: canLoadHealthKitData,
                notificationWorkoutID: notificationOpenWorkoutID,
                notificationRouteSignal: notificationRouteSignal,
                shortcutTemplateID: shortcutTemplateID,
                shortcutTemplateSignal: shortcutTemplateSignal,
                widgetReadinessRequestSignal: widgetReadinessRequestSignal,
                onWidgetReadinessReady: openPendingWidgetReadiness
            )
            .modifier(SettingsTabDestination(section: .train, selection: $settingsSection) { settingsView })
            .navigationDestination(for: NotificationPresentationDestination.self) { destination in
                notificationDestinationView(for: destination)
            }
            .navigationDestination(for: CompetitionDestination.self) { destination in
                CompetitionDestinationView(destination: destination, canLoadHealthKitData: canLoadHealthKitData)
            }
            .navigationDestination(for: SeasonalMissionRoute.self) { route in
                seasonalMissionDestination(route)
            }
        }
        .environment(\.wavePreset, .train)
        .environment(\.waveColor, selectedTheme.tabTrainColor)
        .environment(\.artistTabPlaybackVisible, artistTabPlaybackVisible(.train, path: trainNavPath))
    }

    private var wellnessRoot: some View {
        NavigationStack(path: $wellnessNavPath) {
            WellnessView(
                sharedHealthDataService: sharedHealthDataService,
                scoreRefreshService: scoreRefreshService,
                scrollToTopSignal: wellnessScrollToTopSignal,
                refreshSignal: refreshSignal,
                openWeightEntrySignal: weightEntrySignal,
                onLastNightViewed: {
                    guard isReviewSectionActive(.wellness), wellnessNavPath.count == 1 else { return }
                    wellnessReview.recordCompletion()
                },
                onLastNightClosed: {
                    guard isReviewSectionActive(.wellness), wellnessNavPath.isEmpty else {
                        wellnessReview.discardCompletion()
                        return
                    }
                    wellnessReview.didDismiss()
                },
                loadRecordCoverage: { [sharedHealthDataService] in
                    try await WellnessRecordCoverageLoader.fetch(service: sharedHealthDataService)
                },
                bodyAgeResearch: WellnessRecordCoverageLoader.bodyAgeResearchAccess(
                    service: sharedHealthDataService, container: modelContext.container
                )
            )
            .modifier(SettingsTabDestination(section: .wellness, selection: $settingsSection) { settingsView })
            .navigationDestination(for: NotificationPresentationDestination.self) { destination in
                notificationDestinationView(for: destination)
            }
            .navigationDestination(for: CompetitionDestination.self) { destination in
                CompetitionDestinationView(destination: destination, canLoadHealthKitData: canLoadHealthKitData)
            }
            .navigationDestination(for: SeasonalMissionRoute.self) { route in
                seasonalMissionDestination(route)
            }
        }
        .modifier(DetailReviewHost(flow: wellnessReview, path: wellnessNavPath, active: isReviewSectionActive(.wellness)))
        .environment(\.wavePreset, .wellness)
        .environment(\.waveColor, selectedTheme.tabWellnessColor)
        .environment(\.artistTabPlaybackVisible, artistTabPlaybackVisible(.wellness, path: wellnessNavPath))
    }

    private var lifeRoot: some View {
        NavigationStack(path: $lifeNavPath) {
            LifeView(
                historySelection: $lifeHistorySelection,
                scrollToTopSignal: lifeScrollToTopSignal,
                refreshSignal: refreshSignal,
                checklistSignal: lifeChecklistSignal,
                canLoadHealthKitData: canLoadHealthKitData,
                isShowingPinEditor: $isShowingLifePinEditor,
                isRequestingNewHabit: $isRequestingNewLifeHabit,
                isReviewRootVisible: isReviewSectionActive(.life) && lifeNavPath.isEmpty && lifeHistorySelection == nil
            )
            .modifier(SettingsTabDestination(section: .life, selection: $settingsSection) { settingsView })
            .navigationDestination(for: NotificationPresentationDestination.self) { destination in
                notificationDestinationView(for: destination)
            }
            .navigationDestination(for: CompetitionDestination.self) { destination in
                CompetitionDestinationView(destination: destination, canLoadHealthKitData: canLoadHealthKitData)
            }
            .navigationDestination(for: SeasonalMissionRoute.self) { route in
                seasonalMissionDestination(route)
            }
            .navigationDestination(for: LifeRoute.self) { route in
                switch route {
                case .habitManagement:
                    HabitManagementView()
                }
            }
        }
        // Match Today: keep the inspector host outside the navigation stack
        // so its safe-area changes do not feed back into root scrolling.
        .inspector(isPresented: Binding(
            get: { lifeHistorySelection != nil },
            set: { if !$0 { lifeHistorySelection = nil } }
        )) {
            if let selection = lifeHistorySelection {
                HabitHistorySheet(
                    habitName: selection.habitName,
                    iconCategory: selection.iconCategory,
                    habitType: selection.habitType,
                    entries: selection.entries,
                    onAddPastRecord: selection.onAddPastRecord
                )
                .inspectorColumnWidth(min: 300, ideal: 360, max: 460)
            }
        }
        .environment(\.wavePreset, .life)
        .environment(\.waveColor, selectedTheme.tabLifeColor)
        .environment(\.artistTabPlaybackVisible, artistTabPlaybackVisible(.life, path: lifeNavPath)
                     && lifeHistorySelection == nil)
    }

    var body: some View {
        TabView(selection: tabSelection) {
            ForEach(tabLayout.visible) { shortcut in
                Tab(value: shortcut) {
                    sectionRoot(rootForShortcut(shortcut))
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            tabLayoutNotice(for: shortcut)
                        }
                } label: {
                    Label { Text(verbatim: shortcut.title) } icon: { Image(systemName: shortcut.icon) }
                        .accessibilityIdentifier(shortcut.tabAccessibilityIdentifier)
                }
            }
        }
        .environment(\.tabSettingsActions, settingsActions)
        .environment(\.appTheme, selectedTheme)
        .environment(\.workoutCalendarRefreshSignal, refreshSignal)
        .tint(selectedTheme.accentColor)
        .tabViewStyle(.sidebarAdaptable)
        #if !os(visionOS)
        .safeAreaInset(edge: .top, spacing: 0) {
            if WatchSessionManager.shared.pendingFormCoachRequestAt != nil {
                HStack(spacing: 12) {
                    Label("Form coach requested", systemImage: "figure.strengthtraining.traditional")
                    Spacer()
                    Button("Open Form Coach") {
                        guard !isShowingLaunchPostureCapture, healthQueryNavigation.route == nil else { return }
                        _ = WatchSessionManager.shared.consumeFormCoachRequest()
                        isShowingWatchFormCoach = true
                    }
                    .accessibilityIdentifier("watch-form-coach-open")
                    Button("Later") { _ = WatchSessionManager.shared.consumeFormCoachRequest() }
                }
                .padding(12)
                .background(.regularMaterial)
                .accessibilityIdentifier("watch-form-coach-request-banner")
            }
        }
        .fullScreenCover(isPresented: $isShowingWatchFormCoach) {
            RealtimePostureView()
        }
        #endif
        .onChange(of: healthQueryNavigation.route?.id) { _, newID in
            if newID != nil { isShowingDashboardHealthDataQA = false }
        }
        .sheet(item: $healthQueryNavigation.route) { route in
            NavigationStack {
                HealthQueryView(queryService: HealthQueryServiceRouting.current(), request: route.request)
            }
        }
        .task(id: shortcutTemplateSignal) {
            guard shortcutTemplateSignal > 0, shortcutTemplateID != nil else { return }
            selectedSection = .train
        }
        .task(id: widgetLinkSignal) {
            guard widgetLinkSignal > 0, let widgetLinkDestination else { return }
            if launchExperienceReady {
                await Task.yield()
                await MainActor.run {
                    guard handledWidgetLinkSignal < widgetLinkSignal else { return }
                    handledWidgetLinkSignal = widgetLinkSignal
                    pendingWidgetDestination = nil
                    openWidgetDestination(widgetLinkDestination)
                }
            } else {
                pendingWidgetDestination = widgetLinkDestination
            }
        }
        .background { HabitReminderSyncView(canLoadHealthKitData: canLoadHealthKitData) }
        .task(id: SeasonalMissionRefreshKey(
            ready: launchExperienceReady,
            healthReady: canLoadHealthKitData,
            active: scenePhase == .active,
            signal: refreshSignal,
            localSignal: seasonalRefreshSignal
        )) {
            guard launchExperienceReady, scenePhase == .active else { return }
            await refreshSeasonalMissions()
        }
        .task(id: SeasonalMissionRefreshKey(ready: launchExperienceReady, healthReady: canLoadHealthKitData,
            active: scenePhase == .active, signal: refreshSignal, localSignal: seasonalRefreshSignal + badgeUniverseRefreshSignal)) {
            guard launchExperienceReady, scenePhase == .active else { return }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--uitesting") &&
                !ProcessInfo.processInfo.arguments.contains("--ui-test-badge-universe") { return }
            #endif
            // Coalesce bursts of score persistence, HealthKit and local saves before a full history replay.
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            await BadgeUniverseModel.shared.refresh(context: modelContext, canLoadHealthKitData: canLoadHealthKitData)
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: ModelContext.didSave)) { notification in
            if HabitReminderSyncView.containsWorkoutChanges(notification) { seasonalRefreshSignal += 1 }
            if Self.containsBadgeEvidenceChanges(notification) { badgeUniverseRefreshSignal += 1 }
            if CompetitionStrengthRecordStore.containsWorkoutChanges(notification) { competitionStrengthRefreshSignal += 1 }
        }
        .task(id: competitionStrengthRefreshSignal) {
            let competition = CompetitionModel.shared
            guard competitionStrengthRefreshSignal > 0, scenePhase == .active,
                  competition.hasSavedConsent, competition.canSubmit else { return }
            do { try await Task.sleep(for: .seconds(5)) } catch { return }
            Task { await competition.refreshIfParticipating() }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .badgeUniverseEvidenceDidChange)) { _ in
            badgeUniverseRefreshSignal += 1
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .workoutBadgeCollectionDidChange)) { _ in
            badgeUniverseRefreshSignal += 1
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSPersistentStoreRemoteChange)) { _ in
            seasonalRefreshSignal += 1
            competitionStrengthRefreshSignal += 1
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .seasonalMissionEvidenceDidChange)) { _ in
            seasonalRefreshSignal += 1
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSCalendarDayChanged)) { _ in
            seasonalRefreshSignal += 1
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSSystemTimeZoneDidChange)) { _ in
            seasonalRefreshSignal += 1
        }
        .onChange(of: seasonalMissionModel.isRefreshing) { _, refreshing in
            if !refreshing { publishSeasonalMissionSnapshot() }
        }
        .onChange(of: seasonalMissionModel.interestRegions) { publishSeasonalMissionSnapshot() }
        // Foreground refresh: scenePhase .background → .active (Correction #16/#60)
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .active {
                notificationInboxManager.syncBadge()
                // Fallback: consume any pending navigation request that .onReceive may have missed
                // (e.g. notification posted before the Combine subscription was active).
                // If .onReceive already consumed it, this returns nil harmlessly (dedup via consume).
                if let request = notificationInboxManager.consumePendingNavigationRequest() {
                    AppLogger.notification.info("[ContentView] scenePhase fallback navigation: route=\(request.route.destination.rawValue)")
                    MainActor.assumeIsolated {
                        handleNotificationNavigationRequest(request)
                    }
                }
                Task {
                    await BedtimeReminderScheduler.shared.refreshSchedule()
                    await AppleWatchBedtimeReminderScheduler.shared.refreshSchedule()
                }
            }
            if oldPhase == .background, newPhase == .active {
                foregroundTask?.cancel()
                foregroundTask = Task {
                    _ = await refreshCoordinator?.requestRefresh(source: .foreground)
                }
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: NotificationInboxManager.routeRequestedNotification)) { notification in
            guard let request = NotificationInboxManager.navigationRequest(from: notification) else { return }
            guard notificationInboxManager.consumePendingNavigationRequest(ifMatching: request) else { return }
            MainActor.assumeIsolated {
                handleNotificationNavigationRequest(request)
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .simulatorAdvancedMockDataDidChange)) { _ in
            Task { @MainActor in
                if let refreshCoordinator {
                    await refreshCoordinator.forceRefresh()
                } else {
                    await sharedHealthDataService?.invalidateCache()
                    refreshSignal += 1
                }
            }
        }
        // Listen for refresh signals from coordinator (foreground + HK observer triggers)
        .task {
            guard let coordinator = refreshCoordinator else { return }
            for await _ in await coordinator.makeRefreshStream() {
                await MainActor.run {
                    refreshSignal += 1
                }
            }
        }
        .task(id: launchExperienceReady) {
            guard launchExperienceReady else { return }
            // Yield once so NavigationStack destinations are registered before pushing.
            await Task.yield()
            if let destination = pendingWidgetDestination, handledWidgetLinkSignal < widgetLinkSignal {
                await MainActor.run {
                    handledWidgetLinkSignal = widgetLinkSignal
                    pendingWidgetDestination = nil
                    openWidgetDestination(destination)
                }
            }
            if let request = notificationInboxManager.consumePendingNavigationRequest() {
                AppLogger.notification.info("[ContentView] Cold-start pending navigation: route=\(request.route.destination.rawValue)")
                // SwiftUI's .task(id:) action is nonisolated; after the first suspension
                // we must re-enter MainActor before mutating tab and navigation state.
                await MainActor.run {
                    handleNotificationNavigationRequest(request)
                }
            }
            #if DEBUG
            await MainActor.run {
                openUITestNotificationIfRequested()
                openT06MetricFixtureIfRequested()
                openT07AllDataFixtureIfRequested()
            }
            #endif
        }
        #if !os(visionOS)
        .fullScreenCover(isPresented: $isShowingLaunchPostureCapture) {
            PostureCaptureView()
        }
        #endif
    }

    private static func initialSectionForUITests() -> AppSection {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--posture-open-capture") {
            return .wellness
        }
        guard args.contains("--uitesting"),
              let index = args.firstIndex(of: "--uitest-initial-tab"),
              args.indices.contains(index + 1) else {
            return .today
        }

        return AppSection(rawValue: args[index + 1]) ?? .today
    }

    private var tabSelection: Binding<AppSection> {
        Binding(
            get: { tabLayout.shortcut(for: selectedSection) },
            set: { newValue in
                if selectedSection == newValue {
                    switch newValue {
                    case .today:
                        todayScrollToTopSignal += 1
                    case .train:
                        activityScrollToTopSignal += 1
                    case .wellness:
                        wellnessScrollToTopSignal += 1
                    case .life:
                        lifeScrollToTopSignal += 1
                    }
                }
                selectedSection = newValue
            }
        )
    }

    /// Bound local history to the longest event window plus its late-sync allowance.
    @MainActor
    private func refreshSeasonalMissions() async {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-seasonal-missions") {
            let calendar = Calendar.current
            if let date = calendar.date(from: DateComponents(year: 2027, month: 6, day: 2, hour: 12)),
               let start = calendar.date(byAdding: .hour, value: -1, to: date) {
                let record = ExerciseRecord(date: start, exerciseType: WorkoutActivityType.running.rawValue,
                                            duration: 1_200, distance: 1.2)
                await seasonalMissionModel.refresh(localRecords: [record], canLoadHealthKitData: false, now: date)
                return
            }
        }
        #endif
        let now = Date()
        let calendar = Calendar.current
        guard let start = calendar.date(byAdding: .day, value: -SeasonalMissionRecurrence.evidenceLookbackDays, to: calendar.startOfDay(for: now)) else { return }
        let descriptor = FetchDescriptor<ExerciseRecord>(
            predicate: #Predicate { $0.date >= start && $0.date <= now },
            sortBy: [SortDescriptor(\.date)]
        )
        do {
            let records = try modelContext.fetch(descriptor)
            await seasonalMissionModel.refresh(localRecords: records, canLoadHealthKitData: canLoadHealthKitData, now: now)
        } catch {
            AppLogger.data.error("Could not load Seasonal Mission workouts")
            // HealthKit can still supply eligible records. A local fetch failure is never
            // treated as an award or a fabricated record.
            await seasonalMissionModel.refresh(localRecords: [], canLoadHealthKitData: canLoadHealthKitData, now: now)
        }
    }

    private func publishSeasonalMissionSnapshot() {
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--ui-seasonal-missions") { return }
        #endif
        WatchSessionManager.shared.publishSeasonalMissionSnapshot(
            WatchSeasonalMissionSnapshot.make(from: seasonalMissionModel)
        )
    }

    private static func containsBadgeEvidenceChanges(_ notification: Notification) -> Bool {
        let names = Set([Schema.entityName(for: HourlyScoreSnapshot.self), Schema.entityName(for: BodyCompositionRecord.self),
                         Schema.entityName(for: InBodyMeasurementRecord.self), Schema.entityName(for: HabitLog.self),
                         Schema.entityName(for: PostureAssessmentRecord.self)])
        return [ModelContext.NotificationKey.insertedIdentifiers, .updatedIdentifiers, .deletedIdentifiers].contains { key in
            let identifiers = notification.userInfo?[key.rawValue] as? Set<PersistentIdentifier>
            return identifiers?.contains { names.contains($0.entityName) } == true
        }
    }

    private struct SeasonalMissionRefreshKey: Hashable {
        let ready: Bool
        let healthReady: Bool
        let active: Bool
        let signal: Int
        let localSignal: Int
    }

    @ViewBuilder
    private func seasonalMissionDestination(_ route: SeasonalMissionRoute) -> some View {
        switch route {
        case .collection(let scope):
            SeasonalMissionHubView(model: seasonalMissionModel, initialScope: scope,
                                  canLoadHealthKitData: canLoadHealthKitData)
        case .mission(let occurrence):
            SeasonalMissionDetailView(model: seasonalMissionModel, occurrence: occurrence, returnsToCollection: false)
        }
    }

    @ViewBuilder
    private func notificationDestinationView(for destination: NotificationPresentationDestination) -> some View {
        switch destination {
        case .healthTrend(let metric, let date, _):
            MetricDetailView(metric: metric.notificationMetric(referenceDate: date), trendReferenceDate: date)
        case .personalRecords:
            NotificationPersonalRecordsPushView(
                sharedHealthDataService: sharedHealthDataService
            )
        case .sleepDetail:
            NotificationSleepDetailPushView(sharedHealthDataService: sharedHealthDataService)
        case .postureAssessment:
            PostureHistoryView()
        case .checkIn:
            CheckInScheduleView(canReadHealth: canLoadHealthKitData)
        case .dailyDigest:
            DailyDigestNotificationView(
                sharedHealthDataService: sharedHealthDataService,
                scoreRefreshService: scoreRefreshService,
                canLoadHealthKitData: canLoadHealthKitData,
                hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization
            )
        case .notificationHub(let itemID, let requestID):
            NotificationHubView(
                sharedHealthDataService: sharedHealthDataService,
                canLoadHealthKitData: canLoadHealthKitData,
                hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorization,
                requestedItemID: itemID,
                navigationRequestID: requestID
            )
        }
    }

    private var currentNotificationPresentationPaths: NotificationPresentationPaths {
        NotificationPresentationPaths(
            today: todayNavPath,
            train: trainNavPath,
            wellness: wellnessNavPath,
            life: lifeNavPath
        )
    }

    private var currentNotificationPresentationState: NotificationPresentationState {
        NotificationPresentationState(
            selectedSection: selectedSection,
            notificationOpenWorkoutID: notificationOpenWorkoutID,
            paths: currentNotificationPresentationPaths,
            notificationPresentationRequestID: notificationPresentationRequestID,
            notificationRouteSignal: notificationRouteSignal,
            notificationHubSignal: notificationHubSignal,
            lifeChecklistSignal: lifeChecklistSignal
        )
    }

    @MainActor
    private func applyNotificationPresentationState(_ state: NotificationPresentationState) {
        selectedSection = state.selectedSection
        notificationOpenWorkoutID = state.notificationOpenWorkoutID
        todayNavPath = state.paths.today
        trainNavPath = state.paths.train
        wellnessNavPath = state.paths.wellness
        lifeNavPath = state.paths.life
        notificationPresentationRequestID = state.notificationPresentationRequestID
        notificationRouteSignal = state.notificationRouteSignal
        notificationHubSignal = state.notificationHubSignal
        lifeChecklistSignal = state.lifeChecklistSignal
    }

    @MainActor
    private func handleNotificationNavigationRequest(_ request: NotificationNavigationRequest) {
        if request.route.destination == .competition {
            isShowingDashboardHealthDataQA = false
        }
        var state = currentNotificationPresentationState
        state.apply(request)
        applyNotificationPresentationState(state)
    }

    @MainActor
    private func openWidgetDestination(_ destination: WidgetLinkDestination) {
        pendingWidgetReadinessRoute = nil
        todayNavPath = NavigationPath()
        trainNavPath = NavigationPath()
        wellnessNavPath = NavigationPath()
        lifeNavPath = NavigationPath()
        switch destination {
        case .today:
            selectedSection = .today
        case .plan:
            selectedSection = .train
            trainNavPath.append(WidgetPlanRoute())
        case .preparePlan(let id, let day):
            selectedSection = .train
            trainNavPath.append(WidgetPreparePlanRoute(id: id, day: day))
        case .score(let metric, let week):
            let route = WidgetScoreRoute(week: week)
            switch metric {
            case .condition:
                selectedSection = .today
                todayNavPath.append(route)
            case .readiness:
                selectedSection = .train
                // Let Activity finish its first HealthKit read while it is still
                // the visible stack root. Pushing immediately cancels that task.
                pendingWidgetReadinessRoute = route
                widgetReadinessRequestSignal += 1
            case .wellness:
                selectedSection = .wellness
                wellnessNavPath.append(route)
            }
        }
    }

    @MainActor
    private func openPendingWidgetReadiness() {
        guard let route = pendingWidgetReadinessRoute else { return }
        pendingWidgetReadinessRoute = nil
        trainNavPath.append(route)
    }

    @MainActor
    private func openNotificationHubManually() {
        notificationPresentationRequestID += 1
        var path = NavigationPath()
        path.append(NotificationPresentationDestination.notificationHub(
            itemID: nil,
            requestID: notificationPresentationRequestID
        ))
        todayNavPath = path
        selectedSection = .today
        notificationHubSignal += 1
    }

    #if DEBUG
    /// Opt-in capture route. It uses DashboardView's existing HealthMetric destination,
    /// leaving MetricDetailView and its real data-loading behavior unchanged.
    @MainActor
    private func openT06MetricFixtureIfRequested() {
        guard !didOpenT06MetricFixture else { return }
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"),
              let index = arguments.firstIndex(of: "--ui-t06-metric"),
              arguments.indices.contains(index + 1),
              let fixture = T06MetricCaptureFixture.make(arguments[index + 1]) else { return }
        if [.weight, .bodyFat].contains(fixture.category) && arguments.contains("--ui-t06-reset-peer-criteria") {
            // Keep this opt-in capture independent from previously saved comparison criteria.
            UserDefaults.standard.removeObject(forKey: "bodyPeerReference.ageGroup")
            UserDefaults.standard.removeObject(forKey: "bodyPeerReference.surveySex")
        }
        didOpenT06MetricFixture = true
        selectedSection = .today
        todayNavPath = NavigationPath()
        todayNavPath.append(fixture)
    }

    /// Opt-in baseline route through DashboardView's registered All Data destination.
    @MainActor
    private func openT07AllDataFixtureIfRequested() {
        guard !didOpenT07AllDataFixture else { return }
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"), arguments.contains("--seed-mock"),
              let index = arguments.firstIndex(of: "--ui-t07-all-data"),
              arguments.indices.contains(index + 1),
              let category = HealthMetric.Category(rawValue: arguments[index + 1]) else { return }
        didOpenT07AllDataFixture = true
        selectedSection = .today
        todayNavPath = NavigationPath()
        todayNavPath.append(AllDataDestination(category: category))
    }

    @MainActor
    private func openUITestNotificationIfRequested() {
        guard !didOpenUITestNotification else { return }
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("--uitesting"),
              let index = arguments.firstIndex(of: "--ui-open-notification-title"),
              arguments.indices.contains(index + 1) else { return }
        didOpenUITestNotification = true
        guard let item = notificationInboxManager.items().first(where: { $0.title == arguments[index + 1] }) else { return }
        notificationInboxManager.handleNotificationResponse(
            userInfo: notificationInboxManager.notificationUserInfo(for: item)
        )
    }
    #endif
}

#if DEBUG
/// Capture input only. These readings are synthetic and never represent a user profile.
private enum T06MetricCaptureFixture {
    static func make(_ key: String) -> HealthMetric? {
        let categoryKey = ["exercise-km", "exercise-min", "exercise-m"].contains(key) ? "exercise" : key
        guard let category = HealthMetric.Category(rawValue: categoryKey) else { return nil }
        let value: Double? = switch key {
        case "hrv": 75.2
        case "rhr": 52
        case "heartRate": 72
        case "sleep": 474
        case "exercise-km": 10.2
        case "exercise-m": 1314
        case "exercise", "exercise-min": 42
        case "steps": 8_200
        case "weight": 78.4
        case "bmi": 24.7
        case "bodyFat": 17.8
        case "leanBodyMass": 63.1
        case "spo2": 0.98
        case "respiratoryRate": 15.2
        case "vo2Max": 44.7
        case "heartRateRecovery": 24
        case "wristTemperature": -0.3
        case "breathingDisturbances": 1.2
        default: nil
        }
        guard let value else { return nil }
        let unit = key == "exercise-km" ? "km" : (key == "exercise-m" ? "m" : category.unitLabel)
        return HealthMetric(
            id: "t06-capture-\(key)",
            name: category.displayName,
            value: value,
            unit: unit,
            change: nil,
            date: Date(),
            category: category,
            workoutTypeKey: key == "exercise-km" ? "Running" : (key == "exercise-m" ? "Swimming" : nil)
        )
    }
}
#endif

struct NotificationSleepDetailPushView: View {
    @State private var viewModel: WellnessViewModel

    init(sharedHealthDataService: SharedHealthDataService?) {
        _viewModel = State(initialValue: WellnessViewModel(sharedHealthDataService: sharedHealthDataService))
    }

    var body: some View {
        Group {
            if let prediction = viewModel.sleepPrediction {
                SleepPredictionDetailView(prediction: prediction)
            } else if viewModel.isLoading {
                ProgressView()
                    .detailStatusSurface()
                    .englishNavigationTitle("Tonight's Sleep")
            } else {
                EmptyStateView(
                    icon: "moon.zzz",
                    title: "Sleep Detail Unavailable",
                    message: "Open Wellness to refresh your latest sleep data."
                )
                .detailStatusSurface()
                .englishNavigationTitle("Tonight's Sleep")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notification-sleep-detail-screen")
        .task {
            viewModel.loadData()
        }
    }
}

#Preview {
    ContentView()
}

#if DEBUG
private actor UITestHealthDataQAService: HealthDataQuestionAnswering {
    func ask(_ question: String) async -> HealthDataQAReply {
        HealthDataQAReply(text: "UI test response.", generatedAt: Date(), isFallback: true)
    }

    func resetConversation() async {}
}
#endif

/// Keep the window binding alive across pushes. The path can become empty before
/// the pop finishes, so only the departing detail can start the idle timer.
private struct DetailReviewHost: ViewModifier {
    let flow: WorkoutReviewFlow
    let path: NavigationPath
    let active: Bool

    func body(content: Content) -> some View {
        content
            .workoutReviewHost(flow)
            .onChange(of: path.isEmpty) { _, isEmpty in
                if !isEmpty { flow.cancelPendingRequest() }
            }
            .onChange(of: active) { _, isActive in
                if !isActive { flow.discardCompletion() }
            }
            .onDisappear { flow.discardCompletion() }
    }
}

private struct TabLayoutChange {
    let previous: TabLayout
    let applied: TabLayout
    let section: AppSection
    let moved: Bool

    var message: LocalizedStringResource {
        moved ? "Tab layout saved. You’re on Today." : "Tab layout saved."
    }
}

private struct SettingsTabDestination<Destination: View>: ViewModifier {
    let section: AppSection
    @Binding var selection: AppSection?
    @ViewBuilder var destination: () -> Destination

    func body(content: Content) -> some View {
        content
            .toolbar {
                if section != .today {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            selection = section
                        } label: {
                            Image(systemName: "gearshape")
                                .frame(minWidth: 44, minHeight: 44)
                        }
                        .accessibilityLabel(Text("Settings"))
                        .accessibilityIdentifier("app-tab-toolbar-settings")
                    }
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { selection == section },
                set: { if !$0 && selection == section { selection = nil } }
            ), destination: destination)
    }
}
