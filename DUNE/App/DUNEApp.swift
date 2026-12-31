import SwiftUI
import SwiftData
import HealthKit
import UserNotifications
import AppIntents

@main
enum DUNEAppEntryPoint {
    @MainActor
    static func main() {
        let process = ProcessInfo.processInfo
        if usesUnitTestHost(environment: process.environment, arguments: process.arguments) {
            DUNEUnitTestHostApp.main()
        } else {
            DUNEApp.main()
        }
    }

    static func isUITestLaunch(arguments: [String]) -> Bool {
        arguments.contains("--uitesting") || arguments.contains("--healthkit-permission-uitest")
    }

    static func usesUnitTestHost(environment: [String: String], arguments: [String]) -> Bool {
        environment["XCTestConfigurationFilePath"] != nil && !isUITestLaunch(arguments: arguments)
    }
}

// Hosted presentation tests need a real UIWindowScene. Starting DUNEApp would
// also open its persistent store and activate external services before XCTest connects.
private struct DUNEUnitTestHostApp: App {
    var body: some Scene {
        WindowGroup(id: AppWindowRouter.primaryWindowID) { Color.clear }
    }
}

struct DUNEApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppTheme.storageKey) private var selectedTheme: AppTheme = .desertWarm
    @AppStorage(AppIconStyle.storageKey) private var selectedIconStyle: AppIconStyle = .defaultStyle
    @AppStorage(CloudSyncPreferenceStore.consentKey) private var hasShownConsent = false
    @AppStorage(CloudSyncPreferenceStore.storageKey) private var storedCloudSyncEnabled: Bool?
    @AppStorage("hasRequestedHealthKitAuthorization") private var hasRequestedHealthKitAuthorization = false
    @AppStorage("hasRequestedNotificationAuthorization") private var hasRequestedNotificationAuthorization = false
    @State private var showConsentSheet = false
    @State private var isShowingLaunchSplash = !DUNEApp.isRunningXCTest
    @State private var isResolvingLaunchSplash = false
    @State private var hasCompletedPostSplashSetup = false
    @State private var hasSeededMockData = false
    @State private var isLaunchExperienceReady = DUNEApp.shouldBypassLaunchExperienceForTests || DUNEApp.shouldSeedMockData
    @State private var isAdvancingLaunchExperience = false
    @State private var isRequestingWorkoutHealthAccess = false
    @State private var hasPendingHealthKitRequest = false
    @State private var isRefreshingHealthAccess = false
    @State private var hasFailedHealthKitAuthorizationThisLaunch = false
#if DEBUG
    @State private var isUITestAuthorizationDeferred = DUNEApp.isRunningUITests
        && ProcessInfo.processInfo.arguments.contains("--ui-defer-daily-digest-healthkit")
    @State private var hasUITestBackgroundedWhileAuthorizationDeferred = false
#endif
    @State private var hasAttemptedNotificationAuthorizationThisLaunch = false
    @State private var isRequestingNotificationAuthorization = false
    @State private var hasStartedRuntimeServices = false
    @State private var automaticWhatsNewPresentation: AutomaticWhatsNewPresentation?
    @State private var hasForcedConsentPresentation = false
    @State private var hasForcedAutomaticWhatsNewPresentation = false

    @State private var storeOpening: PersistentStoreOpening<AppRuntime>
    private var appRuntime: AppRuntime? { storeOpening.value }
    @State private var shortcutTemplateID: UUID?
    @State private var shortcutTemplateSignal = 0
    @State private var widgetLinkDestination: WidgetLinkDestination?
    @State private var widgetLinkSignal = 0
    private let notificationService: any NotificationService
    private let notificationCenterDelegate: AppNotificationCenterDelegate
    private let workoutGenerationMetricMonitor: WorkoutGenerationMetricMonitor?
    private let whatsNewManager = WhatsNewManager.shared
    private let whatsNewStore = WhatsNewStore.shared
    private static let minimumLaunchSplashDuration: Duration = .seconds(1)
    private static let launchSplashResolveDuration: Duration = .milliseconds(700)

    private struct AutomaticWhatsNewPresentation: Identifiable, Equatable {
        let build: String
        let release: WhatsNewReleaseData

        var id: String { "\(release.version)/\(build)" }
    }

    private struct AppRuntime {
        let revision = UUID()
        let cloudSyncEnabled: Bool
        let modelContainer: ModelContainer
        let sharedHealthDataService: SharedHealthDataService
        let refreshCoordinator: AppRefreshCoordinating
        let observerManager: HealthKitObserverManager?
        let scoreRefreshService: ScoreRefreshService
    }

    private static var isRunningXCTest: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || isRunningUITests
    }

    private static var shouldShowLaunchBrandForUITests: Bool {
#if DEBUG
        isRunningUITests && ProcessInfo.processInfo.arguments.contains("--ui-test-launch-brand")
#else
        false
#endif
    }

    private static var isRunningUITests: Bool {
        DUNEAppEntryPoint.isUITestLaunch(arguments: ProcessInfo.processInfo.arguments)
    }

#if DEBUG
    private static var uiAnimationsDisabled: Bool {
        isRunningUITests && ProcessInfo.processInfo.arguments.contains("--ui-disable-animations")
    }
#endif

    private static var isRunningLaunchPermissionUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("--healthkit-permission-uitest")
    }

    private static var isForceCloudSyncConsentUITest: Bool {
#if DEBUG
        TestDataSeeder.shouldForceCloudSyncConsent()
#else
        false
#endif
    }

    private static var shouldForceAutomaticWhatsNewForUITests: Bool {
        isRunningUITests && ProcessInfo.processInfo.arguments.contains("--force-automatic-whatsnew")
    }

    private static var shouldBypassLaunchExperienceForTests: Bool {
        isRunningXCTest && !isRunningLaunchPermissionUITest
    }

    private struct UITestLaunchConfiguration {
        let shouldResetState: Bool
        let shouldSeedMockData: Bool
        let scenario: UITestSeedScenario

        static func current(isRunningUITests: Bool, isRunningXCTest: Bool) -> Self {
            guard isRunningUITests else {
                return Self(
                    shouldResetState: false,
                    shouldSeedMockData: false,
                    scenario: .empty
                )
            }

            let arguments = ProcessInfo.processInfo.arguments
            let shouldSeedMockData = isRunningXCTest && arguments.contains("--seed-mock")
            let shouldResetState = arguments.contains("--ui-reset")

            let scenario = DUNEApp.launchArgumentValue(for: "--ui-scenario")
                .flatMap(UITestSeedScenario.init(rawValue:))
                ?? (shouldSeedMockData ? .defaultSeeded : .empty)

            return Self(
                shouldResetState: shouldResetState,
                shouldSeedMockData: shouldSeedMockData,
                scenario: scenario
            )
        }
    }

    nonisolated private static func launchArgumentValue(for key: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: key), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    private static var forcedUITestTheme: AppTheme? {
        guard isRunningUITests else { return nil }
        guard let rawValue = launchArgumentValue(for: "--ui-test-theme") else { return nil }
        return AppTheme(rawValue: rawValue)
    }

    private static var forcedUITestColorScheme: ColorScheme? {
        guard isRunningUITests else { return nil }
        guard let style = launchArgumentValue(for: "--ui-test-style")?.lowercased() else { return nil }
        switch style {
        case "light":
            return .light
        case "dark":
            return .dark
        default:
            return nil
        }
    }

    private static let uiTestLaunchConfiguration = UITestLaunchConfiguration.current(
        isRunningUITests: isRunningUITests,
        isRunningXCTest: isRunningXCTest
    )

    private static let shouldSeedMockData = uiTestLaunchConfiguration.shouldSeedMockData
    private static let shouldUseMirroredSnapshotServiceForUITests = uiTestLaunchConfiguration.shouldSeedMockData

    private static let shouldResetUITestState = uiTestLaunchConfiguration.shouldResetState

    private static var shouldUseInBodyHistoryFixture: Bool {
#if DEBUG
        isRunningXCTest && isRunningUITests && ProcessInfo.processInfo.arguments.contains("--uitest-inbody-history-fixture")
#else
        false
#endif
    }

    private static func makeModelContainer(configuration: ModelConfiguration) throws -> ModelContainer {
        // SwiftData automatic lightweight migration handles all schema upgrades.
        // No explicit SchemaMigrationPlan is used — see AppSchemaVersions.swift.
        let container = try ModelContainer(for: AppSchema.currentSchema, configurations: configuration)
        HealthStoreBackupPolicy.refresh(container)
        return container
    }

    static func makeSharedHealthDataService(
        modelContainer: ModelContainer,
        healthKitAvailable: Bool,
        useSeededMirror: Bool,
        liveService: @autoclosure () -> any SharedHealthDataService,
        isCloudSyncEnabled: @escaping @Sendable () -> Bool = {
            CloudSyncPreferenceStore.isEnabled()
        }
    ) -> any SharedHealthDataService {
        if useSeededMirror || !healthKitAvailable {
            return CloudMirroredSharedHealthDataService(modelContainer: modelContainer)
        }
        return MirroringSharedHealthDataService(
            baseService: liveService(),
            mirrorStore: HealthSnapshotMirrorStore(modelContainer: modelContainer, isCloudSyncEnabled: isCloudSyncEnabled),
            enrich: { await WellnessRecordCoverageLoader.withBodyAgeSupplement($0, container: modelContainer) }
        )
    }

    private static func openRuntime(notificationService: any NotificationService) -> PersistentStoreOpening<AppRuntime> {
        PersistentStoreOpening {
            // The history fixture can also be rendered on a physical device without resetting
            // the installed app's preferences or opening its persistent health record store.
            let config = ModelConfiguration(isStoredInMemoryOnly: Self.shouldResetUITestState || Self.shouldUseInBodyHistoryFixture,
                                            cloudKitDatabase: .none)
            let container = try makeModelContainer(configuration: config)
#if DEBUG
            if Self.shouldUseInBodyHistoryFixture {
                try TestDataSeeder.seedInBodyHistory(into: container.mainContext)
            }
#endif
            return makeAppRuntime(notificationService: notificationService, modelContainer: container)
        }
    }

    private static func makeAppRuntime(
        notificationService: any NotificationService,
        modelContainer: ModelContainer,
        cloudSyncEnabled: Bool? = nil
    ) -> AppRuntime {
        CompetitionStrengthRecordStore.shared.configure(container: modelContainer)
        let resolvedCloudSyncEnabled = cloudSyncEnabled ?? (Self.isRunningXCTest
            ? false
            : CloudSyncPreferenceStore.resolvedValue())

        let healthKitAvailable = HKHealthStore.isHealthDataAvailable()
        let sharedHealthDataService = Self.makeSharedHealthDataService(
            modelContainer: modelContainer,
            healthKitAvailable: healthKitAvailable,
            useSeededMirror: Self.shouldUseMirroredSnapshotServiceForUITests,
            liveService: SharedHealthDataServiceImpl(healthKitManager: .shared)
        )

        let refreshCoordinator = AppRefreshCoordinatorImpl(sharedHealthDataService: sharedHealthDataService)

        let observerManager: HealthKitObserverManager?
        if healthKitAvailable {
            let hkStore = HKHealthStore()
            let evaluator = BackgroundNotificationEvaluator(
                store: hkStore,
                notificationService: notificationService,
                recordTrendInbox: { NotificationInboxManager.shared.recordSentInsight($0) }
            )
            observerManager = HealthKitObserverManager(
                store: hkStore,
                coordinator: refreshCoordinator,
                notificationEvaluator: evaluator,
                refreshExerciseReminders: {
                    await LifeHealthKitWorkouts.shared.refreshReminders(in: modelContainer.mainContext)
                },
                refreshCompetition: {
                    await CompetitionModel.shared.refreshIfParticipating()
                },
                refreshDailyDigest: {
                    await DailyDigestScheduler.shared.refreshAfterHealthUpdate()
                }
            )
        } else {
            observerManager = nil
        }

        // Devices displaying mirrored metrics must not export derived scores back to the source.
        let scoreRefreshService = ScoreRefreshService(
            modelContainer: modelContainer,
            canWriteSnapshots: healthKitAvailable || Self.shouldUseMirroredSnapshotServiceForUITests
        )

        // Background launches may never create an active scene. Restore observers before
        // returning the runtime; foreground authorization revalidation remains separate.
        if LaunchExperiencePlanner.shouldRestoreHealthKitObservers(
            isHealthDataAvailable: healthKitAvailable,
            hasRequestedAuthorization: UserDefaults.standard.bool(forKey: "hasRequestedHealthKitAuthorization"),
            isRunningTests: Self.isRunningXCTest
        ) {
            observerManager?.startObserving()
        }

        return AppRuntime(
            cloudSyncEnabled: resolvedCloudSyncEnabled,
            modelContainer: modelContainer,
            sharedHealthDataService: sharedHealthDataService,
            refreshCoordinator: refreshCoordinator,
            observerManager: observerManager,
            scoreRefreshService: scoreRefreshService
        )
    }

    init() {
        if !Self.isRunningXCTest {
            WatchWorkoutMirrorManager.shared.startObserving()
        }
        workoutGenerationMetricMonitor = Self.isRunningXCTest ? nil : WorkoutGenerationMetricMonitor()
#if DEBUG
        if Self.shouldResetUITestState {
            TestDataSeeder.resetUserDefaults()
            InsightCardDismissStore.shared.resetForUITesting()
            WorkoutSessionDraft.clear()
        }
#endif

#if DEBUG
        if Self.shouldResetUITestState {
            UserDefaults.standard.removeObject(forKey: AppIconStyle.storageKey)
        }
        if let index = ProcessInfo.processInfo.arguments.firstIndex(of: "--ui-test-icon"),
           ProcessInfo.processInfo.arguments.indices.contains(index + 1),
           let style = AppIconStyle(rawValue: ProcessInfo.processInfo.arguments[index + 1]) {
            UserDefaults.standard.set(style.rawValue, forKey: AppIconStyle.storageKey)
            _selectedIconStyle = AppStorage(wrappedValue: style, AppIconStyle.storageKey)
        }
#endif
        let persistedThemeRawValue = UserDefaults.standard.string(forKey: AppTheme.storageKey)
        if let normalizedTheme = AppTheme.resolvedTheme(fromPersistedRawValue: persistedThemeRawValue) {
            if persistedThemeRawValue != normalizedTheme.rawValue {
                UserDefaults.standard.set(normalizedTheme.rawValue, forKey: AppTheme.storageKey)
            }
            _selectedTheme = AppStorage(wrappedValue: normalizedTheme, AppTheme.storageKey)
        }

        if let forcedTheme = Self.forcedUITestTheme {
            UserDefaults.standard.set(forcedTheme.rawValue, forKey: AppTheme.storageKey)
            _selectedTheme = AppStorage(wrappedValue: forcedTheme, AppTheme.storageKey)
        }

        let notifService = NotificationServiceImpl()
        self.notificationService = notifService
        self.notificationCenterDelegate = AppNotificationCenterDelegate()
        UNUserNotificationCenter.current().delegate = notificationCenterDelegate
        Self.registerCelebrationNotificationCategories()
        let opening = Self.openRuntime(notificationService: notifService)
        _storeOpening = State(initialValue: opening)
        if let runtime = opening.value { Self.configureConsumers(runtime) }
    }

    /// The companion Watch shares these categories for its custom long looks.
    private static func registerCelebrationNotificationCategories() {
        let action = UNNotificationAction(
            identifier: CelebrationSnapshot.openActionIdentifier,
            title: String(localized: "View"),
            options: .foreground
        )
        let types: [HealthInsight.InsightType] = [.stepGoal, .waterGoal, .workoutPR]
        let categories = types.map {
            UNNotificationCategory(identifier: $0.rawValue, actions: [action], intentIdentifiers: [])
        }
        Task {
            let center = UNUserNotificationCenter.current()
            let identifiers = Set(categories.map(\.identifier))
            let existing = await center.notificationCategories().filter { !identifiers.contains($0.identifier) }
            center.setNotificationCategories(Set(existing).union(categories))
        }
    }

    private func retryStoreOpen() {
        let opening = Self.openRuntime(notificationService: notificationService)
        if let runtime = opening.value { Self.configureConsumers(runtime) }
        storeOpening = opening
    }

    private static func configureConsumers(_ runtime: AppRuntime) {
        DUNEAppIntentStore.shared.configure(container: runtime.modelContainer)
        HealthQueryIntentState.shared.clear()
        HealthQueryService.shared.configure(
            container: runtime.modelContainer,
            sharedHealthDataService: runtime.sharedHealthDataService,
            protectedDataProvider: { UIApplication.shared.isProtectedDataAvailable }
        )
        DUNEAppShortcuts.updateAppShortcutParameters()
    }

    var body: some Scene {
        Self.makeWindowGroup(content: storeOpening.content(retry: retryStoreOpen) { runtime in
            primarySceneContent
                .workoutBackupWarnings()
                .modifier(NearbyWorkoutSyncModifier(healthService: runtime.sharedHealthDataService))
                .modifier(LifeCloudSyncModifier())
                .modifier(WorkoutPlanWidgetPublisher())
                .onReceive(NotificationCenter.default.mainThreadPublisher(for: NearbyWorkoutCache.didChange)) { _ in
                    Task { await runtime.refreshCoordinator.forceRefresh() }
                }
                .onReceive(NotificationCenter.default.mainThreadPublisher(for: BackupFileWorkflow.didRestoreRecords)) { event in
                    guard let restored = event.object as? ModelContainer, restored === runtime.modelContainer else { return }
                    Task { await runtime.refreshCoordinator.forceRefresh() }
                }
                .modelContainer(runtime.modelContainer)
        })
        Self.makeInsightsWindowGroup(content: storeOpening.content(retry: retryStoreOpen) { runtime in
            workoutInsightsContent.modelContainer(runtime.modelContainer)
        })
    }

    // SwiftUI may evaluate its lazy scene builder on AsyncRenderer. Build the
    // content on MainActor, then let the nonisolated builder return that value.
    nonisolated private static func makeWindowGroup<Content: View>(content: Content) -> WindowGroup<Content> {
        WindowGroup(id: AppWindowRouter.primaryWindowID) { content }
    }

    nonisolated private static func makeInsightsWindowGroup<Content: View>(content: Content) -> WindowGroup<Content> {
        WindowGroup("Workout Insights", id: AppWindowRouter.insightsWindowID) { content }
    }

    @ViewBuilder
    private var primarySceneContent: some View {
        Group {
#if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--healthkit-workout-fixture-permission") {
            WorkoutFixturePermissionView()
        } else {
            regularPrimarySceneContent
        }
#else
        regularPrimarySceneContent
#endif
        }
        .onOpenURL { url in
            guard let destination = WidgetLinkDestination(url: url) else { return }
            widgetLinkDestination = destination
            widgetLinkSignal += 1
        }
    }

    @ViewBuilder
    private var regularPrimarySceneContent: some View {
#if DEBUG
        if Self.isRunningUITests && ProcessInfo.processInfo.arguments.contains("--ui-legacy-insights-content") {
            workoutInsightsContent
        } else {
            windowContent
        }
#else
        windowContent
#endif
    }

    @ViewBuilder
    private var workoutInsightsContent: some View {
        if UIDevice.current.userInterfaceIdiom == .phone {
            // Keep the legacy scene identifier restorable, but recover into the
            // main UI on phones. The persisted workout draft remains resumable;
            // unsupported scene activation/destruction cannot strand this scene.
            windowContent
                .overlay(alignment: .topLeading) {
#if DEBUG
                    if Self.isRunningUITests {
                        Color.clear.frame(width: 1, height: 1)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Recovered workout window")
                            .accessibilityIdentifier("legacy-insights-recovered")
                    }
#endif
                }
        } else {
            WorkoutInsightsWindowView(
                isReady: isLaunchExperienceReady && canLoadHealthKitData
                    && (!Self.shouldSeedMockData || hasSeededMockData)
            )
            .environment(\.appTheme, selectedTheme)
#if DEBUG
            .environment(\.waveAnimationEnabled, !Self.uiAnimationsDisabled)
#endif
            .tint(selectedTheme.accentColor)
            .preferredColorScheme(Self.forcedUITestColorScheme)
            .task {
#if DEBUG
                seedMockDataIfNeeded()
#endif
            }
        }
    }

    private var windowContent: some View {
        Group {
            if Self.shouldShowLaunchBrandForUITests {
                LaunchSplashView(style: selectedIconStyle, theme: selectedTheme, isResolving: false)
            } else if Self.shouldSeedMockData {
                // UI test with mock data — seed and skip splash
                seedableAppContent
            } else {
                ZStack {
                    if !isShowingLaunchSplash || isResolvingLaunchSplash {
                        appContent
                            .transition(.opacity)
                    }

                    if isShowingLaunchSplash {
                        LaunchSplashView(style: selectedIconStyle, theme: selectedTheme, isResolving: isResolvingLaunchSplash)
                            .allowsHitTesting(!isResolvingLaunchSplash)
                    }
                }
                .task(id: isShowingLaunchSplash) {
                    if isShowingLaunchSplash {
                        await dismissLaunchSplashAfterMinimumDuration()
                    } else {
                        runPostSplashSetupIfNeeded()
                    }
                }
            }
        }
#if DEBUG
        .environment(\.waveAnimationEnabled, !Self.uiAnimationsDisabled)
#endif
        .transaction { transaction in
#if DEBUG
            if Self.uiAnimationsDisabled {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
#endif
        }
        .tint(selectedTheme.accentColor)
        .preferredColorScheme(Self.forcedUITestColorScheme)
        .onAppear { WidgetDataWriter.writeTheme(selectedTheme) }
        .task(id: selectedIconStyle) {
            await AppIconService.shared.synchronize(selectedIconStyle)
        }
#if DEBUG
        .task { await WatchWorkoutActivityPreview.startIfRequested() }
#endif
        .onChange(of: selectedTheme) { _, theme in
            WidgetDataWriter.writeTheme(theme)
            WatchSessionManager.shared.syncWorkoutSettingsToWatch()
        }
        .background { AppWindowSceneReader(kind: .primary) }
        .handlesExternalEvents(preferring: ["OpenWorkoutTemplateIntent"], allowing: ["OpenWorkoutTemplateIntent"])
        .onAppIntentExecution(OpenWorkoutTemplateIntent.self) { intent in
            do {
                try DUNEAppIntentStore.shared.validateWorkoutTemplate(id: intent.target.id)
            } catch {
                return
            }
            shortcutTemplateID = intent.target.id
            shortcutTemplateSignal += 1
        }
        .onChange(of: showConsentSheet) { oldValue, newValue in
            guard oldValue, !newValue else { return }
            Task { await advanceLaunchExperienceFlowIfNeeded() }
        }
        .onChange(of: storedCloudSyncEnabled) {
            Task { await refreshAppRuntimeIfNeeded() }
        }
        .onChange(of: scenePhase) { _, newPhase in
#if DEBUG
            if isUITestAuthorizationDeferred {
                if newPhase == .background {
                    hasUITestBackgroundedWhileAuthorizationDeferred = true
                } else if newPhase == .active && hasUITestBackgroundedWhileAuthorizationDeferred {
                    isUITestAuthorizationDeferred = false
                }
            }
#endif
            if newPhase == .background {
                if let appRuntime { HealthStoreBackupPolicy.refresh(appRuntime.modelContainer) }
                // Read permission can change in Settings while the app is away.
                LifeHealthKitWorkouts.shared.invalidateWorkoutHistory(discardCached: true)
            }
            guard newPhase == .active else { return }
            Task {
                await AppIconService.shared.synchronize(selectedIconStyle)
                await refreshAppRuntimeIfNeeded()
                await refreshLimitedReadAccessIfNeeded()
                await requestDeferredNotificationAuthorizationIfNeeded()
                await recheckNightlyHRVIfReady()
                if hasStartedRuntimeServices, canLoadHealthKitData {
                    await CompetitionModel.shared.restoreConnection()
                }
                await CompetitionModel.shared.refreshReminders()
                if !Self.isRunningXCTest, hasStartedRuntimeServices {
                    await NotificationInboxManager.shared.reconcileDeliveredDigests()
                    await DailyDigestScheduler.shared.refreshAfterHealthUpdate()
                }
                if !Self.isRunningXCTest || CheckInStore.isUITestFixture {
                    await CheckInStore.shared.refreshSchedule()
                }
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: NSUbiquitousKeyValueStore.didChangeExternallyNotification)) { notification in
            let shouldHandle = shouldHandleCloudSyncNotification(notification)
            guard shouldHandle else { return }
            Task { @MainActor in
                await refreshAppRuntimeIfNeeded()
            }
        }
        .onReceive(NotificationCenter.default.mainThreadPublisher(for: .NSPersistentStoreRemoteChange)) { _ in
            Task { @MainActor in
                guard let appRuntime else { return }
                await PersistentStoreRemoteChangeRefresh.request(using: appRuntime.refreshCoordinator)
            }
        }
    }

    @ViewBuilder private var appContent: some View {
        if let appRuntime { loadedAppContent(appRuntime) }
    }

    private func loadedAppContent(_ appRuntime: AppRuntime) -> some View {
        ContentView(
            sharedHealthDataService: appRuntime.sharedHealthDataService,
            refreshCoordinator: appRuntime.refreshCoordinator,
            scoreRefreshService: appRuntime.scoreRefreshService,
            launchExperienceReady: isLaunchExperienceReady,
            canLoadHealthKitData: canLoadHealthKitData,
            shortcutTemplateID: shortcutTemplateID,
            shortcutTemplateSignal: shortcutTemplateSignal,
            widgetLinkDestination: widgetLinkDestination,
            widgetLinkSignal: widgetLinkSignal,
            hasFailedHealthKitAuthorization: hasFailedHealthKitAuthorizationThisLaunch
        )
        .environment(\.requestWorkoutHealthAccess, workoutHealthAccessRequest(for: appRuntime))
        .id(appRuntime.revision)
        .sheet(isPresented: $showConsentSheet) {
            CloudSyncConsentView(isPresented: $showConsentSheet)
        }
        .sheet(item: $automaticWhatsNewPresentation, onDismiss: handleAutomaticWhatsNewDismissed) { presentation in
            NavigationStack {
                WhatsNewView(
                    release: presentation.release,
                    mode: .automatic
                ) {
                    whatsNewStore.markOpened(version: presentation.release.version, build: presentation.build)
                }
            }
        }
        .task {
            guard Self.isForceCloudSyncConsentUITest else { return }
            guard !hasForcedConsentPresentation else { return }
            guard !showConsentSheet else { return }
            hasForcedConsentPresentation = true
            showConsentSheet = true
        }
        .task {
            guard Self.shouldForceAutomaticWhatsNewForUITests else { return }
            await forceAutomaticWhatsNewForUITestsIfNeeded()
        }
    }

    #if DEBUG
    @ViewBuilder
    private var seedableAppContent: some View {
        if hasSeededMockData {
            appContent
        } else {
            Color.clear
                .task {
                    seedMockDataIfNeeded()
                }
        }
    }

    @MainActor
    private func seedMockDataIfNeeded() {
        guard let appRuntime else { return }
        guard Self.shouldSeedMockData, !hasSeededMockData else { return }
        // A restored auxiliary scene can appear before the main scene.
        // Both scenes share this synchronous, once-per-launch fixture gate.
        TestDataSeeder.seed(
            into: appRuntime.modelContainer.mainContext,
            scenario: Self.uiTestLaunchConfiguration.scenario
        )
        // Seeding resets preferences; restore the explicit visual-test theme afterwards.
        if let forcedTheme = Self.forcedUITestTheme {
            selectedTheme = forcedTheme
        }
        hasSeededMockData = true
        AppLogger.data.info("UI test fixtures ready")
    }
    #else
    // Stub to keep the `else if` branch compiling in Release builds.
    // shouldSeedMockData is always false outside XCTest, so this is unreachable.
    private var seedableAppContent: some View { appContent }
    #endif

    @MainActor
    private func runPostSplashSetupIfNeeded() {
        guard !hasCompletedPostSplashSetup else { return }
        hasCompletedPostSplashSetup = true
        Task { await advanceLaunchExperienceFlowIfNeeded() }
    }

    private func shouldHandleCloudSyncNotification(_ notification: Notification) -> Bool {
        guard let changedKeys = notification.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] else {
            return true
        }
        return changedKeys.contains(CloudSyncPreferenceStore.storageKey)
            || changedKeys.contains(where: QuickStartFavoriteSync.isPreferenceKey)
            || changedKeys.contains(where: ExerciseLibraryBackup.isLibraryKey)
    }

    @MainActor
    private func refreshAppRuntimeIfNeeded() async {
        guard let appRuntime else { return }
        guard !Self.isRunningXCTest else { return }

        let resolvedValue = CloudSyncPreferenceStore.resolvedValue()
        if resolvedValue {
            QuickStartFavoriteSync.synchronize(in: appRuntime.modelContainer.mainContext)
            ExerciseLibraryBackup.synchronize(in: appRuntime.modelContainer.mainContext)
        }
        let action = CloudSyncPreferenceStore.runtimeRefreshAction(
            currentValue: appRuntime.cloudSyncEnabled,
            resolvedValue: resolvedValue
        )

        guard case let .rebuild(resolvedValue: nextValue) = action else {
            return
        }

        let previousObserverManager = appRuntime.observerManager
        if let previousObserverManager {
            previousObserverManager.stopObserving()
        }

        let updated = Self.makeAppRuntime(
            notificationService: notificationService,
            modelContainer: appRuntime.modelContainer,
            cloudSyncEnabled: nextValue
        )
        storeOpening = .ready(updated)
        Self.configureConsumers(updated)

        if isLaunchExperienceReady {
            hasStartedRuntimeServices = false
            startRuntimeServicesIfNeeded()
            Task {
                await updated.refreshCoordinator.forceRefresh()
            }
        }
    }

    private func workoutHealthAccessRequest(for runtime: AppRuntime) -> WorkoutHealthAccessAction? {
#if DEBUG
        if Self.isRunningUITests,
           ProcessInfo.processInfo.arguments.contains("--ui-workout-health-offer") {
            guard !hasRequestedHealthKitAuthorization else { return nil }
            return WorkoutHealthAccessAction(runtimeID: runtime.revision, scenePhase: scenePhase) {
                hasRequestedHealthKitAuthorization = true
                return .completed(canSaveWorkouts: !ProcessInfo.processInfo.arguments.contains("--ui-deny-workout-write"))
            }
        }
#endif
        guard HKHealthStore.isHealthDataAvailable(), isLaunchExperienceReady,
              !Self.shouldBypassLaunchExperienceForTests,
              !hasRequestedHealthKitAuthorization || hasPendingHealthKitRequest else {
            return nil
        }
        return WorkoutHealthAccessAction(runtimeID: runtime.revision, scenePhase: scenePhase) {
            await requestWorkoutHealthAccess()
        }
    }

    private var shouldRequestNotificationAuthorizationAutomatically: Bool {
        LaunchExperiencePlanner.shouldRequestAuthorization(
            for: LaunchAuthorizationRequestState(
                isEligible: true,
                hasCompletedRequest: hasRequestedNotificationAuthorization,
                hasAttemptedThisLaunch: hasAttemptedNotificationAuthorizationThisLaunch,
                shouldBypassLaunchExperience: Self.shouldBypassLaunchExperienceForTests
            )
        )
    }

    private var shouldPresentAutomaticWhatsNew: Bool {
        // Release news is discoverable in the inbox; the legacy sheet remains for explicit UI fixtures.
        false
    }

    private var canLoadHealthKitData: Bool {
        let authorizationCompleted = Self.shouldBypassLaunchExperienceForTests
            || (hasRequestedHealthKitAuthorization && !isRefreshingHealthAccess)
#if DEBUG
        return authorizationCompleted && !isUITestAuthorizationDeferred
#else
        return authorizationCompleted
#endif
    }

    private var nextLaunchExperienceStep: LaunchExperienceStep {
        LaunchExperiencePlanner.nextStep(
            for: LaunchExperienceState(
                shouldBypassLaunchExperience: Self.shouldBypassLaunchExperienceForTests,
                hasShownCloudSyncConsent: hasShownConsent,
                shouldPresentWhatsNew: shouldPresentAutomaticWhatsNew
            )
        )
    }

    private var isShowingAutomaticWhatsNew: Bool {
        automaticWhatsNewPresentation != nil
    }

    @MainActor
    private func advanceLaunchExperienceFlowIfNeeded() async {
        guard hasCompletedPostSplashSetup else { return }
        guard !isAdvancingLaunchExperience else { return }
        guard !showConsentSheet, !isShowingAutomaticWhatsNew else { return }

        isAdvancingLaunchExperience = true
        defer { isAdvancingLaunchExperience = false }

        while hasCompletedPostSplashSetup, !showConsentSheet, !isShowingAutomaticWhatsNew {
            switch nextLaunchExperienceStep {
            case .cloudSyncConsent:
                showConsentSheet = true
                return
            case .whatsNew:
                await presentAutomaticWhatsNewIfNeeded()
                return
            case .ready:
                await finishLaunchExperienceIfNeeded()
                return
            }
        }
    }

    @MainActor
    private func presentAutomaticWhatsNewIfNeeded() async {
        let version = whatsNewManager.currentAppVersion()
        let build = whatsNewManager.currentBuildNumber()

        guard !build.isEmpty,
              let currentRelease = whatsNewManager.currentRelease(for: version),
              whatsNewStore.shouldShowBadge(version: currentRelease.version, build: build) else {
            await finishLaunchExperienceIfNeeded()
            return
        }

        automaticWhatsNewPresentation = AutomaticWhatsNewPresentation(
            build: build,
            release: currentRelease
        )
    }

    @MainActor
    private func handleAutomaticWhatsNewDismissed() {
        Task { await advanceLaunchExperienceFlowIfNeeded() }
    }

    @MainActor
    private func forceAutomaticWhatsNewForUITestsIfNeeded() async {
        guard !hasForcedAutomaticWhatsNewPresentation else { return }
        guard automaticWhatsNewPresentation == nil else { return }

        let version = whatsNewManager.currentAppVersion()
        guard let release = whatsNewManager.currentRelease(for: version) ?? whatsNewManager.latestRelease else { return }

        let build = whatsNewManager.currentBuildNumber()
        hasForcedAutomaticWhatsNewPresentation = true
        automaticWhatsNewPresentation = AutomaticWhatsNewPresentation(build: build, release: release)
    }

    @MainActor
    private func finishLaunchExperienceIfNeeded() async {
        guard !isLaunchExperienceReady else { return }

        await updatePendingHealthKitRequest()
        isLaunchExperienceReady = true
        startRuntimeServicesIfNeeded()
        Task { await requestDeferredNotificationAuthorizationIfNeeded() }
    }

    @MainActor
    private func startRuntimeServicesIfNeeded() {
        guard let appRuntime else { return }
        guard !hasStartedRuntimeServices else { return }
        guard !Self.shouldBypassLaunchExperienceForTests else { return }

        hasStartedRuntimeServices = true
        let modelContainer = appRuntime.modelContainer

        // Migrate legacy variant exercise IDs to canonical base IDs (idempotent)
        ExerciseVariantMigration.migrateIfNeeded(in: modelContainer.mainContext)

        // Backfill MET-estimated calories for Watch strength records saved with nil calories
        CalorieBackfillMigration.migrateIfNeeded(in: modelContainer.mainContext)

        // Clear the preceding process's Watch context before sending any new application context.
        WatchSessionManager.shared.publishCompetitionSnapshot(.init(generatedAt: .now, record: nil))
        WatchSessionManager.shared.registerModelContainer(modelContainer)
        WatchSessionManager.shared.syncWorkoutTemplatesToWatch(using: modelContainer)
        WatchSessionManager.shared.syncExerciseLibraryToWatch(using: modelContainer)
        wireWatchWorkoutReceiver(modelContainer: modelContainer)
        WatchSessionManager.shared.activate()

        CompetitionModel.shared.onSummaryChange = { rank, updatedAt in
            let now = Date()
            let record: WatchCompetitionSnapshot.Record?
            if let rank, let updatedAt, CompetitionWeek.containing(updatedAt).end > now {
                record = .init(score: rank.score, rank: rank.rank, updatedAt: updatedAt,
                               weekEnd: CompetitionWeek.containing(updatedAt).end)
            } else {
                record = nil
            }
            WatchSessionManager.shared.publishCompetitionSnapshot(.init(generatedAt: now, record: record))
        }
        if canLoadHealthKitData {
            Task { await CompetitionModel.shared.restoreConnection() }
        }

        // Request bulk sync of recent Watch workouts that may not have synced via CloudKit
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000) // wait for Watch session
            WatchSessionManager.shared.requestWorkoutBulkSync()
        }
        if hasRequestedHealthKitAuthorization {
            appRuntime.observerManager?.startObserving()
            Task { await recheckNightlyHRVIfReady() }
        }
        appRuntime.scoreRefreshService.startListening(to: appRuntime.refreshCoordinator)
        Task {
            await BedtimeReminderScheduler.shared.refreshSchedule()
            await AppleWatchBedtimeReminderScheduler.shared.refreshSchedule()
            await PostureReminderScheduler.shared.refreshSchedule()
            await NotificationInboxManager.shared.reconcileDeliveredDigests()
            await DailyDigestScheduler.shared.refreshSchedule()
            await CheckInStore.shared.refreshSchedule()
        }
        scheduleWorkoutTitleBackfill()
        backfillHealthKitWorkoutIDs()
    }

    @MainActor
    private func recheckNightlyHRVIfReady() async {
        guard !Self.shouldBypassLaunchExperienceForTests, hasRequestedHealthKitAuthorization,
              isLaunchExperienceReady, scenePhase == .active else { return }
        await appRuntime?.observerManager?.recheckNightlyHRV()
    }

    @MainActor
    private func updatePendingHealthKitRequest() async {
        guard hasRequestedHealthKitAuthorization, !Self.shouldBypassLaunchExperienceForTests,
              !isRequestingWorkoutHealthAccess, !isRefreshingHealthAccess,
              let needsRequest = try? await HealthKitManager.shared.needsAuthorizationRequest(),
              !isRequestingWorkoutHealthAccess, !isRefreshingHealthAccess else { return }
        hasPendingHealthKitRequest = needsRequest
    }

    @MainActor
    private func refreshLimitedReadAccessIfNeeded() async {
        guard let appRuntime, hasRequestedHealthKitAuthorization,
              !Self.shouldBypassLaunchExperienceForTests, !isRefreshingHealthAccess else { return }
        if isLaunchExperienceReady { await updatePendingHealthKitRequest() }
        guard !isRefreshingHealthAccess else { return }
        let windowChanged = await HealthKitManager.shared.refreshLimitedReadAccessWindow()
        if windowChanged {
            LifeHealthKitWorkouts.shared.invalidateWorkoutHistory(discardCached: true)
        }
        let hadPendingWidgetChange = await HealthKitManager.shared.widgetAccessChangePending() != nil
        await invalidateWidgetHistoryIfNeeded()
        let hadPendingConditionChange = await HealthKitManager.shared.conditionAccessChangePending()
        let conditionChanged = await invalidateConditionHistoryIfNeeded()
        guard !hadPendingConditionChange || conditionChanged else { return }
        if windowChanged || conditionChanged || hadPendingWidgetChange {
            await appRuntime.refreshCoordinator.forceRefresh()
        }
    }

    @MainActor
    private func invalidateWidgetHistoryIfNeeded() async {
        if let change = await HealthKitManager.shared.widgetAccessChangePending() {
            if WidgetDataWriter.invalidateHealthScores(change.metrics) {
                await HealthKitManager.shared.acknowledgeWidgetAccessChange(change.id)
            }
        } else if await HealthKitManager.shared.conditionAccessChangePending() {
            // Migrate a pending condition flag persisted before widget invalidation tokens existed.
            WidgetDataWriter.invalidateHealthScores()
        } else {
            WidgetDataWriter.retryPendingHealthInvalidation()
        }
    }

    @MainActor
    private func invalidateConditionHistoryIfNeeded() async -> Bool {
        guard let appRuntime else { return false }
        guard await HealthKitManager.shared.conditionAccessChangePending() else { return false }
        // The day detail chart reads the seven-day scroll buffer; older
        // archival snapshots remain outside the invalidation window.
        guard await appRuntime.scoreRefreshService.invalidateVisibleConditionHistory() else { return false }
        await HealthKitManager.shared.acknowledgeConditionAccessChange()
        return true
    }

    @MainActor
    private func requestWorkoutHealthAccess() async -> WorkoutHealthAccessResult {
        guard appRuntime != nil, isLaunchExperienceReady, scenePhase == .active,
              !isRequestingWorkoutHealthAccess, !isRefreshingHealthAccess else { return .failed }

        isRequestingWorkoutHealthAccess = true
        defer { isRequestingWorkoutHealthAccess = false }
        do {
            let canSaveWorkouts = try await HealthKitManager.shared.requestWorkoutContextAuthorization()
            isRefreshingHealthAccess = true
            hasRequestedHealthKitAuthorization = true
            hasPendingHealthKitRequest = false
            hasFailedHealthKitAuthorizationThisLaunch = false
            Task { await finalizeHealthAccessRefresh() }
            return .completed(canSaveWorkouts: canSaveWorkouts)
        } catch {
            hasFailedHealthKitAuthorizationThisLaunch = true
            AppLogger.healthKit.error("Contextual HealthKit authorization failed: \(error.localizedDescription)")
            return .failed
        }
    }

    @MainActor
    private func finalizeHealthAccessRefresh() async {
        defer { isRefreshingHealthAccess = false }
        _ = await HealthKitManager.shared.refreshLimitedReadAccessWindow()
        await invalidateWidgetHistoryIfNeeded()
        let hadPendingConditionChange = await HealthKitManager.shared.conditionAccessChangePending()
        let clearedConditionHistory = await invalidateConditionHistoryIfNeeded()
        guard let appRuntime else { return }
        await appRuntime.refreshCoordinator.invalidateCacheOnly()
        appRuntime.observerManager?.startObserving()
        isRefreshingHealthAccess = false
        // Readiness and Today reload when the access gate opens. Keep the original
        // coordinator refresh conditional on condition history invalidation.
        if !hadPendingConditionChange || clearedConditionHistory {
            await appRuntime.refreshCoordinator.forceRefresh()
        }
    }

    @MainActor
    private func requestDeferredNotificationAuthorizationIfNeeded() async {
        guard appRuntime != nil, isLaunchExperienceReady, scenePhase == .active,
              shouldRequestNotificationAuthorizationAutomatically,
              !isRequestingNotificationAuthorization else { return }

        isRequestingNotificationAuthorization = true
        defer { isRequestingNotificationAuthorization = false }

        try? await Task.sleep(for: .milliseconds(400))
        guard scenePhase == .active, !Task.isCancelled, !isRequestingWorkoutHealthAccess else { return }

        hasAttemptedNotificationAuthorizationThisLaunch = true
        do {
            let granted = try await notificationService.requestAuthorization()
            hasRequestedNotificationAuthorization = true
            if granted {
                NotificationCenter.default.post(name: .habitReminderAuthorizationGranted, object: nil)
                await BedtimeReminderScheduler.shared.refreshSchedule(force: true)
                await AppleWatchBedtimeReminderScheduler.shared.refreshSchedule(force: true)
                await PostureReminderScheduler.shared.refreshSchedule()
                await DailyDigestScheduler.shared.refreshSchedule()
                await CheckInStore.shared.refreshSchedule()
            }
        } catch {
            AppLogger.notification.error("Deferred notification authorization failed: \(error.localizedDescription)")
        }
    }

    @MainActor
    /// Wire Watch workout completion → ExerciseRecord creation on iPhone.
    private func wireWatchWorkoutReceiver(modelContainer: ModelContainer) {
        WatchSessionManager.shared.onWorkoutReceived = { update, includesEffortEdit in
            Self.persistWatchCompletion(update, includesEffortEdit: includesEffortEdit,
                                        context: ModelContext(modelContainer), tombstones: .shared)
        }
    }

    @MainActor
    private static func applyWatchCardioHistory(_ update: WatchWorkoutUpdate, to record: ExerciseRecord) {
        if let segments = update.cardio?.environmentSegments,
           record.cardioMachineLevelChangesData == nil,
           record.exerciseDefinitionID == update.exerciseID,
           update.recordID == nil || update.recordID == record.id {
            record.environmentSegments = segments
        }
        let machineID = WorkoutActivityType.stairClimbing.rawValue
        let recordType = record.exerciseDefinitionID ?? record.exerciseType
        guard update.exerciseID == machineID,
              recordType == machineID || recordType == "stair-climber" || recordType == WorkoutActivityType.stairClimbing.typeName,
              let cardio = update.cardio else { return }
        if record.stairFloorEstimate == nil {
            record.stairFloorEstimate = StairMachineFloorCount.validEstimate(cardio.stairFloorEstimate)
        }
        if StairMachineFloorCount.validMeasurement(record.floorsAscended) == nil,
           let measured = StairMachineFloorCount.validMeasurement(cardio.floors) {
            record.floorsAscended = measured
        }
        if record.cardioMachineLevelChangesData == nil,
           StairMachineFloorCount.estimate(levelChanges: cardio.levelChanges, duration: record.duration) != nil {
            record.cardioMachineLevelChangesData = try? JSONEncoder().encode(cardio.levelChanges)
        }
        if let correction = cardio.stairFloorCorrection, correction.isNewer(than: record.stairFloorCorrection) {
            record.stairFloorCorrection = correction
        }
    }

    @MainActor
    static func persistWatchCompletion(_ update: WatchWorkoutUpdate, includesEffortEdit: Bool,
                                       context: ModelContext, tombstones: DeletedWorkoutTombstoneStore) -> Bool {
        let library = ExerciseLibraryService.shared
        if let id = update.recordID, tombstones.isRecordDeleted(id) { return true }
        if let hkID = update.healthKitWorkoutID, tombstones.isDeleted(healthKitWorkoutID: hkID) { return true }
        do {
            if let recordID = update.recordID {
                var query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.id == recordID })
                query.fetchLimit = 1
                if let existing = try context.fetch(query).first {
                    if includesEffortEdit {
                        existing.rpe = update.rpe
                        existing.effortSourceRaw = update.effortSourceRaw
                    }
                    applyWatchCardioHistory(update, to: existing)
                    try PendingWorkoutReflection.promote(to: existing, in: context)
                    if context.hasChanges { try context.save() }
                    return true
                }
            }
            if let hkID = update.healthKitWorkoutID {
                var query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate { $0.healthKitWorkoutID == hkID })
                query.fetchLimit = 1
                if let existing = try context.fetch(query).first {
                    applyWatchCardioHistory(update, to: existing)
                    if context.hasChanges {
                        try context.save()
                    }
                    // One HealthKit workout can contain several independent strength records.
                    // A draft created from its archive identifies the missing sibling exactly.
                    guard let recordID = update.recordID else { return true }
                    var draft = FetchDescriptor<PendingWorkoutReflection>(predicate: #Predicate {
                        $0.id == recordID && $0.healthKitWorkoutID == hkID
                    })
                    draft.fetchLimit = 1
                    if try context.fetch(draft).isEmpty { return true }
                }
            }
            // Legacy senders have neither stable identifier. Match their original start instant.
            if update.recordID == nil && update.healthKitWorkoutID == nil {
                let date = update.startTime
                let name = update.exerciseName
                var query = FetchDescriptor<ExerciseRecord>(predicate: #Predicate {
                    $0.date == date && $0.exerciseType == name
                })
                query.fetchLimit = 1
                if try !context.fetch(query).isEmpty { return true }
            }
        } catch {
            AppLogger.data.error("Watch workout lookup failed: \(error.localizedDescription)")
            return false
        }

        let definition = library.exercise(byID: update.exerciseID)
        let duration = (update.endTime ?? Date()).timeIntervalSince(update.startTime)

        let wcCalorieSource: CalorieSource
        if let raw = update.calorieSourceRaw, let source = CalorieSource(rawValue: raw) {
            wcCalorieSource = source
        } else {
            if let raw = update.calorieSourceRaw {
                AppLogger.data.warning("[WatchSync] Unknown calorieSource: \(raw, privacy: .public)")
            }
            wcCalorieSource = .manual
        }
        let validCalories = update.calories.flatMap { (0.0...10_000.0).contains($0) ? $0 : nil }
        let record = ExerciseRecord(
            date: update.startTime,
            exerciseType: update.exerciseName,
            duration: max(0, duration),
            calories: wcCalorieSource == .healthKit ? validCalories : nil,
            distance: update.cardio?.distance, stepCount: update.cardio?.steps,
            averagePaceSecondsPerKm: update.cardio?.pace,
            elevationGainMeters: update.cardio?.elevationGainMeters.flatMap { (0..<20_000).contains($0) ? $0 : nil },
            floorsAscended: update.cardio?.floors,
            cardioMachineLevelAverage: update.cardio?.averageLevel, cardioMachineLevelMax: update.cardio?.maximumLevel,
            cardioMachineLevelChanges: update.cardio?.levelChanges ?? [],
            treadmillIncline: update.cardio?.treadmillIncline, isFromHealthKit: update.cardio != nil,
            healthKitWorkoutID: update.healthKitWorkoutID.flatMap { UUID(uuidString: $0) != nil ? $0 : nil },
            exerciseDefinitionID: update.exerciseID,
            primaryMuscles: definition?.primaryMuscles ?? [],
            secondaryMuscles: definition?.secondaryMuscles ?? [],
            equipment: definition?.equipment,
            estimatedCalories: wcCalorieSource == .met ? validCalories : nil,
            calorieSource: wcCalorieSource,
            rpe: update.rpe,
            plannedSetCount: update.plannedSetCount,
            effortSourceRaw: update.effortSourceRaw
        )

        if let id = update.recordID { record.id = id }
        applyWatchCardioHistory(update, to: record)
        var workoutSets: [WorkoutSet] = []
        for setData in update.completedSets where setData.isCompleted {
            let set = WorkoutSet(
                setNumber: setData.setNumber,
                setType: setData.setTypeRaw.flatMap(SetType.init(rawValue:)) ?? .working,
                weight: setData.weight,
                reps: setData.reps,
                duration: setData.duration,
                distance: setData.distance, intensity: setData.intensity,
                isCompleted: true,
                restDuration: setData.restDuration,
                rpe: setData.rpe,
                plannedReps: setData.plannedReps,
                rpeSourceRaw: setData.rpeSourceRaw
            )
            if let id = setData.id { set.id = id }
            set.exerciseRecord = record
            workoutSets.append(set)
        }
        record.sets = workoutSets

        // Match the local save path when WC delivery wins the CloudKit race.
        let historyCutoff = record.date.addingTimeInterval(-30 * 24 * 60 * 60)
        let recordDate = record.date
        let exerciseID = update.exerciseID
        let historyDescriptor = FetchDescriptor<ExerciseRecord>(
            predicate: #Predicate<ExerciseRecord> {
                $0.exerciseDefinitionID == exerciseID
                    && $0.date >= historyCutoff && $0.date < recordDate
            }
        )
        do {
            let history = try context.fetch(historyDescriptor)
            record.refreshAutoIntensity(
                exerciseType: definition?.inputType ?? .setsRepsWeight,
                history: history
            )
        } catch {
            AppLogger.data.error("[WatchSync] Could not load intensity history: \(error.localizedDescription)")
            record.refreshAutoIntensity(
                exerciseType: definition?.inputType ?? .setsRepsWeight,
                history: []
            )
        }

        context.insert(record)
        if let cardio = update.cardio {
            record.autoIntensityRaw = cardio.autoIntensity
            if let place = cardio.place {
                context.insert(WorkoutLocationRecord(localRecordID: record.id, healthKitWorkoutID: record.healthKitWorkoutID,
                    payload: WorkoutLocationPayload(isIndoor: cardio.isIndoor, place: place)))
            }
        }
        do {
            try PendingWorkoutReflection.promote(to: record, in: context)
            try context.save()
            AppLogger.data.debug("[WatchSync] Saved ExerciseRecord from Watch: \(update.exerciseName) with \(workoutSets.count) sets")
            return true
        } catch {
            AppLogger.data.error("[WatchSync] Failed to save Watch workout: \(error.localizedDescription)")
            return false
        }
    }

    private func scheduleWorkoutTitleBackfill() {
        guard let appRuntime else { return }
        let container = appRuntime.modelContainer
        Task(priority: .utility) {
            do {
                let context = ModelContext(container)
                let records = try context.fetch(FetchDescriptor<ExerciseRecord>())
                WorkoutTypeCorrectionStore.shared.backfillTitles(from: records)
            } catch {
                AppLogger.data.error("Workout title backfill failed: \(error.localizedDescription)")
            }
        }
    }

    /// Backfill healthKitWorkoutID for ExerciseRecords missing an HK link.
    /// Matches by custom metadata key (com.dune.workout.exerciseName) + date proximity.
    private func backfillHealthKitWorkoutIDs() {
        guard let appRuntime else { return }
        let container = appRuntime.modelContainer
        let manager = HealthKitManager.shared
        Task(priority: .utility) {
            guard manager.isAvailable else { return }

            let context = ModelContext(container)

            // Fetch records from the last 30 days with no healthKitWorkoutID
            let thirtyDaysAgo = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
            var descriptor = FetchDescriptor<ExerciseRecord>(
                predicate: #Predicate<ExerciseRecord> {
                    $0.healthKitWorkoutID == nil && $0.date >= thirtyDaysAgo
                }
            )
            descriptor.fetchLimit = 200

            let unlinked: [ExerciseRecord]
            do {
                unlinked = try context.fetch(descriptor)
            } catch {
                AppLogger.data.error("[HKBackfill] Failed to fetch unlinked records: \(error.localizedDescription)")
                return
            }
            guard !unlinked.isEmpty else { return }

            // Query HKWorkouts from the same window
            let predicate = HKQuery.predicateForSamples(
                withStart: thirtyDaysAgo,
                end: Date().addingTimeInterval(86400),
                options: .strictStartDate
            )
            let queryDescriptor = HKSampleQueryDescriptor(
                predicates: [.workout(predicate)],
                sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)]
            )

            let hkWorkouts: [HKWorkout]
            do {
                hkWorkouts = try await manager.execute(queryDescriptor)
            } catch {
                AppLogger.data.error("[HKBackfill] Failed to query HealthKit workouts: \(error.localizedDescription)")
                return
            }

            // Build lookup: filter to app-family workouts only
            let appBundleID = Bundle.main.bundleIdentifier ?? ""
            let appWorkouts = hkWorkouts.filter {
                WorkoutSourceClassifier.isFromAppFamily(
                    sourceBundleIdentifier: $0.sourceRevision.source.bundleIdentifier,
                    appBundleIdentifier: appBundleID
                )
            }

            var linkedCount = 0
            for record in unlinked {
                // Find HKWorkout matching by exercise name metadata + date proximity (±5 min)
                let match = appWorkouts.first { workout in
                    let metadataName = workout.metadata?[HealthKitWorkoutTitle.metadataKey] as? String
                    let nameMatch = metadataName == record.exerciseType
                    let timeDistance = abs(workout.startDate.timeIntervalSince(record.date))
                    return nameMatch && timeDistance < 300
                }
                if let match {
                    let uuid = match.uuid.uuidString
                    // Skip if this HKWorkout was previously deleted by the user
                    guard !DeletedWorkoutTombstoneStore.shared.isDeleted(healthKitWorkoutID: uuid) else {
                        continue
                    }
                    record.healthKitWorkoutID = uuid
                    linkedCount += 1
                    AppLogger.data.debug("[HKBackfill] Linked \(record.exerciseType) → \(uuid)")
                }
            }

            if linkedCount > 0 {
                do {
                    try context.save()
                    AppLogger.data.info("[HKBackfill] Linked \(linkedCount) records to HealthKit workouts")
                } catch {
                    AppLogger.data.error("[HKBackfill] Failed to save backfilled records: \(error.localizedDescription)")
                }
            }
        }
    }

    @MainActor
    private func dismissLaunchSplashAfterMinimumDuration() async {
        do {
            try await Task.sleep(for: Self.minimumLaunchSplashDuration)
        } catch is CancellationError {
            // Keep splash state unchanged when the task is cancelled.
            return
        } catch {
            return
        }

        guard !Task.isCancelled, isShowingLaunchSplash else { return }

        isResolvingLaunchSplash = true

        do {
            try await Task.sleep(for: Self.launchSplashResolveDuration)
        } catch is CancellationError {
            if isShowingLaunchSplash {
                isResolvingLaunchSplash = false
            }
            return
        } catch {
            if isShowingLaunchSplash {
                isResolvingLaunchSplash = false
            }
            return
        }

        guard !Task.isCancelled, isShowingLaunchSplash else { return }
        isShowingLaunchSplash = false
        isResolvingLaunchSplash = false
    }
}

private struct WorkoutInsightsWindowView: View {
    let isReady: Bool
    @Environment(\.openWindow) private var openWindow
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var windowSession: UISceneSession?
    @State private var windowError: String?

    var body: some View {
        NavigationStack {
            Group {
                if isReady {
                    WeeklyStatsDetailView()
                } else {
                    Text("Finish setup in the main window to view your workout insights.")
                        .padding()
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Spacer()
                    Button("Close") {
                        AppWindowRouter.shared.closeInsights(
                            windowSession, openWindow: openWindow, dismissWindow: dismissWindow
                        ) {
                            windowError = $0
                        }
                    }
                    .accessibilityIdentifier("workout-insights-close")
                }
                .padding(DS.Spacing.md)
                .background(.bar)
            }
        }
        .background {
            AppWindowSceneReader(kind: .insights) { windowSession = $0 }
        }
        .alert("Error", isPresented: Binding(
            get: { windowError != nil },
            set: { if !$0 { windowError = nil } }
        )) {
            Button("OK", role: .cancel) { windowError = nil }
        } message: {
            Text(windowError ?? "")
        }
    }
}

private struct LaunchSplashView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let style: AppIconStyle
    let theme: AppTheme
    let isResolving: Bool

    private var backgroundDissolveAnimation: SwiftUI.Animation {
        if reduceMotion {
            return .easeOut(duration: 0.15)
        }
        return .easeOut(duration: 0.28)
    }

    private var logoDissolveAnimation: SwiftUI.Animation {
        if reduceMotion {
            return .easeOut(duration: 0.2)
        }
        return .timingCurve(0.22, 0.61, 0.36, 1.0, duration: 0.45).delay(0.18)
    }

    var body: some View {
        AppLaunchBrandView.backgroundColor
            .opacity(isResolving ? 0 : 1)
            .animation(backgroundDissolveAnimation, value: isResolving)
            .overlay {
                AppLaunchBrandView(style: style, theme: theme)
                    .opacity(isResolving ? 0 : 1)
                    .scaleEffect(isResolving ? 0.985 : 1)
                    .animation(logoDissolveAnimation, value: isResolving)
            }
            .ignoresSafeArea()
    }
}

#if DEBUG && targetEnvironment(simulator)
/// Requests only the native permission needed to run the isolated simulator workout fixture.
private struct WorkoutFixturePermissionView: View {
    @State private var granted = false
    @State private var errorMessage: String?
    @Environment(\.scenePhase) private var phase
    private let store = HKHealthStore()

    var body: some View {
        VStack {
            Text(verbatim: granted ? "Workout write permission granted" : "Workout write permission required")
                .accessibilityIdentifier(granted ? "fixture-workout-granted" : "fixture-workout-required")
            if !granted {
                Button(action: {
                    Task {
                        do {
                            try await store.requestAuthorization(toShare: [.workoutType()], read: [.workoutType()])
                            refresh()
                        } catch { errorMessage = error.localizedDescription }
                    }
                }) { Text(verbatim: "Request workout access") }
                .accessibilityIdentifier("fixture-request-workout-access")
            }
            if let errorMessage { Text(verbatim: errorMessage) }
        }
        .onAppear { refresh() }
        .onChange(of: phase) { _, phase in if phase == .active { refresh() } }
    }

    private func refresh() {
        granted = store.authorizationStatus(for: .workoutType()) == .sharingAuthorized
    }
}
#endif
