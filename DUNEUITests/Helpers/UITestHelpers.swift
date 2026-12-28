@preconcurrency import XCTest

/// A theme change can trigger an OS confirmation after the app already appears ready.
@MainActor
func dismissIconConfirmation() {
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    let alert = springboard.alerts.firstMatch
    if alert.waitForExistence(timeout: 3), alert.buttons.count == 1 {
        alert.buttons.firstMatch.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 3))
    }
}

/// Temporary opt-in evidence collection. Attachments require human visual review;
/// their presence does not imply that clipping or layout checks have passed.
enum VisualAudit {
    static var isEnabled: Bool {
        ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT"] == "1"
    }

    static var crimsonWakeArguments: [String] {
        isEnabled ? ["--ui-test-theme", "crimsonWake", "--ui-test-style", "dark"] : []
    }

    @MainActor
    static func capture(_ action: String, file: String = #fileID, line: UInt = #line) {
        guard isEnabled else { return }
        // Navigation and keyboard transitions can outlive XCTest's idle signal.
        // Capture the settled destination rather than a slide animation frame.
        Thread.sleep(forTimeInterval: 0.8)
        let hostOnly = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_HOST_ONLY"] == "1"
        let acknowledgement = FileManager.default.temporaryDirectory
            .appendingPathComponent("dune-visual-audit-\(UUID().uuidString).ack")
        var hierarchyText = XCUIApplication().debugDescription
        let hierarchyURL = acknowledgement.appendingPathExtension("txt")
        let refreshURL = acknowledgement.appendingPathExtension("refresh")
        let readyURL = acknowledgement.appendingPathExtension("ready")
        defer {
            try? FileManager.default.removeItem(at: refreshURL)
            try? FileManager.default.removeItem(at: readyURL)
        }
        if hostOnly {
            do {
                try hierarchyText.write(to: hierarchyURL, atomically: true, encoding: .utf8)
            } catch {
                XCTFail("Could not preserve visual audit hierarchy: \(error)")
                return
            }
        }
        let requiresMotion = action.hasPrefix("FOLD:") || action.hasPrefix("ORIENT:")
        let deadline = Date().addingTimeInterval(requiresMotion ? 120 : 30)
        let handshake = hostOnly ? " DEADLINE=\(deadline.timeIntervalSince1970) ACK=\(acknowledgement.path)" : ""
        print("DUNE_VISUAL_AUDIT_READY \(action) [\(file):\(line)]\(handshake)")
        fflush(stdout)
        if hostOnly {
            // Hold the current viewport until the host has captured both displays.
            // This is an opt-in diagnostic handshake, not a functional-test delay.
            var refreshedForFold = false
            while !FileManager.default.fileExists(atPath: acknowledgement.path), Date() < deadline {
                if requiresMotion, !refreshedForFold,
                   FileManager.default.fileExists(atPath: refreshURL.path) {
                    try? FileManager.default.removeItem(at: refreshURL)
                    hierarchyText = XCUIApplication().debugDescription
                    do {
                        try hierarchyText.write(to: hierarchyURL, atomically: true, encoding: .utf8)
                        guard FileManager.default.createFile(atPath: readyURL.path, contents: nil) else {
                            XCTFail("Could not acknowledge fold hierarchy refresh: \(action)")
                            return
                        }
                    } catch {
                        XCTFail("Could not refresh fold hierarchy: \(error)")
                        return
                    }
                    refreshedForFold = true
                }
                Thread.sleep(forTimeInterval: 0.05)
            }
            guard FileManager.default.fileExists(atPath: acknowledgement.path) else {
                XCTFail("Host did not acknowledge visual capture: \(action)")
                return
            }
            try? FileManager.default.removeItem(at: acknowledgement)
            try? FileManager.default.removeItem(at: hierarchyURL)
        }
        XCTContext.runActivity(named: "Visual audit: \(action) [\(file):\(line)]") { activity in
            let screens = hostOnly ? [] : XCUIScreen.screens
            let requestedIndex = ProcessInfo.processInfo.environment["DUNE_VISUAL_AUDIT_SCREEN_INDEX"].flatMap(Int.init)
            // On a folded Duo, XCTest lists the inactive inner display but cannot capture it.
            let viewport = XCUIApplication().windows.firstMatch.frame.size
            let duoPanel: Int? = switch (min(viewport.width, viewport.height), max(viewport.width, viewport.height)) {
            case (466, 678): 0
            case (669, 951): 1
            default: nil
            }
            let activeIndex = requestedIndex ?? (screens.count == 2 ? duoPanel : nil)
            let validIndex = activeIndex.flatMap { screens.indices.contains($0) ? $0 : nil }
            for (index, screen) in screens.enumerated() where validIndex == nil || validIndex == index {
                let screenshot = screen.screenshot()
                let image = screenshot.image
                let pixelWidth = image.cgImage?.width ?? Int(image.size.width * image.scale)
                let pixelHeight = image.cgImage?.height ?? Int(image.size.height * image.scale)
                let screenMetadata = "screen-\(index)-\(pixelWidth)x\(pixelHeight)"
                print("DUNE_VISUAL_AUDIT \(screenMetadata) \(action) [\(file):\(line)]")
                let attachment = XCTAttachment(data: screenshot.pngRepresentation,
                                               uniformTypeIdentifier: "public.png")
                attachment.name = "\(screenMetadata)-\(action)"
                attachment.lifetime = .keepAlways
                activity.add(attachment)
            }
            let hierarchy = XCTAttachment(string: hierarchyText)
            hierarchy.name = "hierarchy-\(action)-\(file)-\(line)"
            hierarchy.lifetime = .keepAlways
            activity.add(hierarchy)
        }
    }

    @MainActor
    static func unavailable(_ reason: String) -> Error {
        if isEnabled {
            capture("unavailable: \(reason)")
            return NSError(domain: "DUNEVisualAudit", code: 1,
                           userInfo: [NSLocalizedDescriptionKey: "Visual audit coverage unavailable: \(reason)"])
        }
        return XCTSkip(reason)
    }
}

extension XCUIElement {
    func auditTap(file: String = #fileID, line: UInt = #line) {
        guard VisualAudit.isEnabled else {
            tap()
            return
        }
        let target = identifier.isEmpty ? label : identifier
        tap()
        VisualAudit.capture("tap \(target)", file: file, line: line)
    }
}

// Preserve existing coordinate fallbacks while capturing their evidence too.
extension XCUICoordinate {
    func auditTap(file: String = #fileID, line: UInt = #line) {
        tap()
        VisualAudit.capture("coordinate tap", file: file, line: line)
    }
}

// MARK: - Accessibility Identifier Constants (3-tier: {tab}-{section}-{element})

enum ScrollDirection {
    case up
    case down
}

enum AXID {
    // MARK: - Dashboard Tab (active: hero, settings, pinned-edit)
    static let dashboardHeroCondition = "dashboard-hero-condition"
    static let dashboardToolbarNotifications = "dashboard-toolbar-notifications"
    static let dashboardNotificationsUnreadBadge = "dashboard-notifications-unread-badge"
    static let dashboardToolbarSettings = "dashboard-toolbar-settings"
    static let dashboardMorningBriefingScreen = "dashboard-morning-briefing-screen"
    static let dashboardMorningBriefingDismiss = "dashboard-morning-briefing-dismiss"
    static let dashboardPinnedEdit = "dashboard-pinned-edit"
    static let notificationsReadAllButton = "notifications-read-all-button"
    static let notificationsDeleteAllButton = "notifications-delete-all-button"
    static let notificationsMoreOptionsButton = "notifications-more-options-button"
    static let notificationsFilter = "notifications-filter"
    static let notificationsNewsRelease = "notifications-news-release"
    static let notificationsOpenSettingsButton = "notifications-open-settings-button"
    static let dashboardPinnedGrid = "dashboard-pinned-grid"
    static let dashboardWeatherCard = "dashboard-weather-card"
    static let dashboardCoachingCard = "dashboard-coaching-card"
    static let dashboardSectionCondition = "dashboard-section-condition"
    static let dashboardSectionActivity = "dashboard-section-activity"
    static let dashboardSectionBody = "dashboard-section-body"
    static func dashboardMetricCard(_ category: String) -> String { "dashboard-metric-\(category)" }
    static func notificationWorkoutRow(_ workoutID: String) -> String { "notification-row-workout-\(workoutID)" }

    // MARK: - Activity Tab (active: hero, toolbar-add)
    static let activityHeroReadiness = "activity-hero-readiness"
    static let activityRootScroll = "activity-root-scroll"
    static let activityToolbarAdd = "activity-toolbar-add"
    static let activityQuickStartSearch = "activity-exercise-search"
    static let waveRefreshIndicator = "wave-refresh-indicator"
    static let waveRefreshTestTrigger = "wave-refresh-test-trigger"
    static let activitySectionMuscleMap = "activity-section-musclemap"
    static let activityMuscleMapDetailLink = "activity-musclemap-detail-link"
    static let activitySectionWeeklyStats = "activity-section-weeklystats"
    static let activitySectionVolume = "activity-section-volume"
    static let activitySectionPR = "activity-section-pr"
    static let activitySectionAchievement = "activity-section-achievement"
    static let activitySectionConsistency = "activity-section-consistency"
    static let activitySectionExerciseMix = "activity-section-exercisemix"
    static let activitySectionRecent = "activity-section-recent"
    static let activityRecentSeeAll = "activity-recent-seeall"
    static let activityRecommendedRoutineCard = "activity-recommended-routine-card"
    static let activityAIWorkoutBuilder = "activity-ai-workout-builder"
    static let activityTrainingReadinessDetailScreen = "activity-training-readiness-detail-screen"
    static let trainingReadinessPeriodPicker = "training-readiness-period-picker"
    static let trainingReadinessSubscoreHRV = "training-readiness-subscore-hrv"
    static let trainingReadinessSubscoreRHR = "training-readiness-subscore-rhr"
    static let trainingReadinessSubscoreSleep = "training-readiness-subscore-sleep"
    static let activityMuscleMapDetailScreen = "activity-musclemap-detail-screen"
    static let muscleMapDetailVolumeSection = "musclemap-detail-volume-section"
    static let muscleMapDetailRecoverySection = "musclemap-detail-recovery-section"
    static let activityMuscleMap3DScreen = "activity-musclemap-3d-screen"
    static let activityWeeklyStatsDetailScreen = "activity-weeklystats-detail-screen"
    static let activityWeeklyStatsSummaryGrid = "activity-weeklystats-summary-grid"
    static let activityWeeklyStatsBreakdown = "activity-weeklystats-breakdown"
    static let activityTrainingVolumeDetailScreen = "activity-training-volume-detail-screen"
    static let activityTrainingVolumePeriodPicker = "activity-training-volume-period-picker"
    static let activityTrainingVolumeOverview = "activity-training-volume-overview"
    static let activityTrainingVolumeTypeList = "activity-training-volume-type-list"
    static let activityPersonalRecordsDetailScreen = "activity-personal-records-detail-screen"
    static let activityPersonalRecordsTimelineChart = "activity-personal-records-timeline-chart"
    static let activityPersonalRecordsRewardProgress = "activity-personal-records-reward-progress"
    static let activityPersonalRecordsAchievementHistory = "activity-personal-records-achievement-history"
    static let activityPersonalRecordsCurrentBest = "activity-personal-records-current-best"
    static let activityPersonalRecordsPeriodPicker = "activity-personal-records-period-picker"
    static let workoutCompletionPRSection = "workout-completion-pr-section"
    static let activityConsistencyDetailScreen = "activity-consistency-detail-screen"
    static let activityConsistencyCalendar = "activity-consistency-calendar"
    static let activityConsistencyHistory = "activity-consistency-history"
    static let activityConsistencyEmptyState = "activity-consistency-empty-state"
    static let activityExerciseMixDetailScreen = "activity-exercise-mix-detail-screen"
    static func activityTrainingVolumeRow(_ typeKey: String) -> String { "activity-training-volume-row-\(typeKey)" }
    static let activityExerciseTypeDetailScreen = "activity-exercise-type-detail-screen"
    static let activityExerciseTypePeriodPicker = "activity-exercise-type-period-picker"
    static let activityExerciseTypeTrendChart = "activity-exercise-type-trend-chart"
    static let activityExerciseTypeRecentSessions = "activity-exercise-type-recent-sessions"

    // MARK: - Wellness Tab (active: hero, toolbar-add, add-menu items)
    static let wellnessHeroScore = "wellness-hero-score"
    static let wellnessToolbarAdd = "wellness-toolbar-add"
    static let wellnessCardHRV = "wellness-card-hrv"
    static let wellnessCardWeight = "wellness-card-weight"
    static let wellnessMenuBodyRecord = "wellness-menu-body-record"
    static let wellnessMenuInjury = "wellness-menu-injury"
    static let wellnessLinkBodyHistory = "wellness-link-bodyhistory"
    static let wellnessLinkInjuryHistory = "wellness-link-injuryhistory"
    static let wellnessScoreDetailScreen = "wellness-score-detail-screen"
    static let bodyHistoryDetailScreen = "body-history-detail-screen"
    static func bodyHistoryManualRow(_ index: Int) -> String { "body-history-row-manual-\(index)" }
    static let bodyHistoryEditAction = "body-history-edit-action"
    static let bodyFormScreen = "body-form-screen"
    static let injuryHistoryScreen = "injury-history-screen"
    static let injuryHistoryStats = "injury-history-stats"
    static func injuryHistoryRow(_ index: Int) -> String { "injury-history-row-\(index)" }
    static let injuryStatisticsScreen = "injury-statistics-screen"
    static let injuryDetailScreen = "injury-detail-screen"
    static let injuryDetailEdit = "injury-detail-edit"
    static let injuryDetailMarkRecovered = "injury-detail-mark-recovered"
    static let injuryFormScreen = "injury-form-screen"

    // MARK: - Life Tab (active: hero, toolbar-add, habits section, actions, history)
    static let lifeHeroProgress = "life-hero-progress"
    static let lifeToolbarAdd = "life-toolbar-add"
    static let lifeToolbarNewHabit = "life-toolbar-new-habit"
    static let lifeToolbarTemplate = "life-toolbar-template"
    static let lifeSectionHabits = "life-section-habits"
    static let lifeHabitToggle = "life-habit-toggle"
    static func lifeHabitRow(_ habitName: String) -> String { "life-habit-row-\(habitName)" }
    static func lifeHabitActions(_ habitName: String) -> String { "life-habit-actions-\(habitName)" }
    static let lifeHabitActionEdit = "life-habit-action-edit"
    static let lifeHabitActionSnooze = "life-habit-action-snooze"
    static let lifeHabitActionSkip = "life-habit-action-skip"
    static let lifeHabitActionHistory = "life-habit-action-history"
    static let lifeHabitActionArchive = "life-habit-action-archive"
    static let lifeHabitHistoryScreen = "life-habit-history-screen"
    static let lifeHabitHistoryEmpty = "life-habit-history-empty"
    static let lifeHabitHistoryClose = "life-habit-history-close"
    static func lifeHabitHistoryRow(_ index: Int) -> String { "life-habit-history-row-\(index)" }
    static let lifeArchivedHabitsLink = "life-archived-habits-link"
    static let habitManagementScreen = "habit-management-screen"
    static let habitManagementFilter = "habit-management-filter"
    static func habitManagementRow(_ habitName: String) -> String { "habit-management-row-\(habitName)" }
    static func habitManagementRestore(_ habitName: String) -> String { "habit-management-restore-\(habitName)" }

    // MARK: - Settings hub and active rows
    static let settingsHubHome = "settings-hub-home"
    static let settingsHubWorkout = "settings-hub-workout"
    static let settingsHubAlerts = "settings-hub-alerts"
    static let settingsHubPrivacy = "settings-hub-privacy"
    static let settingsHubAbout = "settings-hub-about"
    static let settingsHubMockData = "settings-hub-mockData"
    static let settingsHubSearch = "settings-hub-search"
    static let settingsSearchField = "settings-search-field"
    static func settingsSearchResult(_ id: String) -> String { "settings-search-result-\(id)" }
    static let settingsDetailBack = "settings-detail-back"
    static let settingsThemeGallery = "settings-theme-gallery"
    static let settingsThemeApply = "settings-theme-apply"
    static let settingsPreviewLight = "settings-preview-light"
    static let settingsPreviewDark = "settings-preview-dark"
    static let settingsRowAppIcon = "settings-row-app-icon"
    static let settingsLinkLiveActivity = "settings-link-liveActivity"
    static let settingsLinkBedtime = "settings-link-bedtime"
    static let settingsRowExerciseDefaults = "settings-row-exercisedefaults"
    static let settingsRowPreferredExercises = "settings-row-preferredexercises"
    static let settingsRowRestTime = "settings-row-resttime"
    static let settingsRowBedtimeReminder = "settings-row-bedtime-reminder"
    static let settingsRowBedtimeReminderLeadTime = "settings-row-bedtime-reminder-leadtime"
    static let settingsRowAppleWatchBedtimeReminder = "settings-row-applewatch-bedtime-reminder"
    static let settingsRowAppleWatchBedtimeReminderLeadTime = "settings-row-applewatch-bedtime-reminder-leadtime"
    static let settingsRowPostureReminder = "settings-row-posture-reminder"
    static let settingsSectionAppearance = "settings-section-appearance"
    static let settingsRowICloudSync = "settings-row-icloud-sync"
    static let settingsRowLocationAccess = "settings-row-location-access"
    static let settingsRowWhatsNew = "settings-row-whatsnew"
    static let settingsRowVersion = "settings-row-version"
    static let settingsButtonSeedAdvancedMockData = "settings-button-seed-advanced-mock-data"
    static let settingsButtonResetMockData = "settings-button-reset-mock-data"
    static let exerciseDefaultsScreen = "exercise-defaults-screen"
    static let exerciseDefaultsConfiguredSection = "exercise-defaults-configured-section"
    static let exerciseDefaultsAllSection = "exercise-defaults-all-section"
    static func exerciseDefaultsRow(_ exerciseID: String) -> String { "exercise-defaults-row-\(exerciseID)" }
    static let exerciseDefaultEditScreen = "exercise-default-edit-screen"
    static let exerciseDefaultEditWeight = "exercise-default-edit-weight"
    static let exerciseDefaultEditReps = "exercise-default-edit-reps"
    static let exerciseDefaultEditManualOverride = "exercise-default-edit-manual-override"
    static let exerciseDefaultEditPreferred = "exercise-default-edit-preferred"
    static let exerciseDefaultEditSave = "exercise-default-edit-save"
    static let exerciseDefaultEditClear = "exercise-default-edit-clear"
    static let preferredExercisesScreen = "preferred-exercises-screen"
    static let preferredExercisesPreferredSection = "preferred-exercises-preferred-section"
    static func preferredExerciseToggle(_ exerciseID: String) -> String { "preferred-exercise-toggle-\(exerciseID)" }

    // MARK: - What's New
    static let whatsNewScreen = "whatsnew-screen"
    static func whatsNewRow(_ feature: String) -> String { "whatsnew-row-\(feature)" }
    static func whatsNewArtwork(_ feature: String, style: String) -> String {
        "whatsnew-artwork-\(feature)-\(style)"
    }

    // MARK: - Today Detail Surfaces
    static let conditionScoreDetailScreen = "condition-score-detail-screen"
    static func metricDetailScreen(_ category: String) -> String { "metric-detail-screen-\(category)" }
    static let metricDetailShowAllData = "metric-detail-show-all-data"
    // Sleep detail sections
    static let sleepSectionQuality = "sleep-section-quality"
    static let sleepSectionPatterns = "sleep-section-patterns"
    static let sleepSectionNocturnal = "sleep-section-nocturnal"
    static let sleepSectionExternal = "sleep-section-external"
    static func allDataScreen(_ category: String) -> String { "all-data-screen-\(category)" }
    static let allDataEmptyState = "all-data-empty-state"
    static let weatherDetailScreen = "weather-detail-screen"
    static let notificationHubScreen = "notification-hub-screen"
    static let notificationsEmptyState = "notifications-empty-state"
    static let pinnedMetricsEditorScreen = "pinned-metrics-editor-screen"
    static let pinnedMetricsEditorCancel = "pinned-metrics-editor-cancel"
    static let pinnedMetricsEditorDone = "pinned-metrics-editor-done"
    static let cloudSyncConsentView = "cloud-sync-consent-view"
    static let cloudSyncConsentEnable = "cloud-sync-consent-enable-button"
    static let cloudSyncConsentLocalOnly = "cloud-sync-consent-local-button"

    // MARK: - Body Form
    static let bodyFormSave = "body-form-save"
    static let bodyFormCancel = "body-form-cancel"
    static let bodyFormDate = "body-form-date"
    static let bodyFormWeight = "body-form-weight"
    static let bodyFormFat = "body-form-fat"
    static let bodyFormMuscle = "body-form-muscle"

    // MARK: - Injury Form
    static let injuryFormSave = "injury-form-save"
    static let injuryFormCancel = "injury-form-cancel"
    static let injuryFormBodyPart = "injury-form-bodypart"
    static let injuryFormSide = "injury-form-side"
    static let injuryFormStartDate = "injury-form-startdate"
    static let injuryFormEndDate = "injury-form-enddate"
    static let injuryFormRecoveredToggle = "injury-form-recovered-toggle"
    static let injuryFormMemo = "injury-form-memo"
    static func injuryFormSeverity(_ name: String) -> String { "injury-form-severity-\(name)" }

    // MARK: - Habit Form
    static let habitFormSave = "habit-form-save"
    static let habitFormCancel = "habit-form-cancel"
    static let habitFormName = "habit-form-name"
    static let habitFormType = "habit-form-type"
    static func habitFormTypeOption(_ type: String) -> String { "habit-form-type-\(type)" }
    static let habitFormGoalValue = "habit-form-goalvalue"
    static let habitFormGoalUnit = "habit-form-goalunit"
    static let habitFormFrequency = "habit-form-frequency"
    static let habitFormFrequencyDaily = "habit-form-frequency-daily"
    static let habitFormFrequencyWeekly = "habit-form-frequency-weekly"
    static let habitFormReminderTime = "habit-form-reminder-time"

    // MARK: - Exercise (Activity sub-view)
    static let exerciseToolbarTemplates = "exercise-toolbar-templates"
    static let exerciseToolbarCategories = "exercise-toolbar-categories"
    static let exerciseToolbarAdd = "exercise-toolbar-add"
    static let exerciseMenuSingle = "exercise-menu-single"
    static let exerciseMenuCompound = "exercise-menu-compound"
    static let exerciseViewScreen = "exercise-view-screen"
    static func exerciseRow(_ exerciseID: String) -> String { "exercise-row-\(exerciseID)" }
    static let exerciseSessionViewHistory = "exercise-session-view-history"
    static let exerciseHistoryScreen = "exercise-history-screen"
    static let exerciseStartScreen = "exercise-start-screen"
    static let exerciseStartButton = "exercise-start-button"
    static let exerciseDetailScreen = "exercise-detail-screen"
    static let exerciseDetailClose = "exercise-detail-close"
    static let exerciseDetailStart = "exercise-detail-start"
    static let createCustomExerciseScreen = "create-custom-exercise-screen"
    static let createCustomExerciseName = "create-custom-exercise-name"
    static let createCustomExerciseCreate = "create-custom-exercise-create"
    static func createCustomExerciseMuscle(_ muscle: String) -> String { "create-custom-exercise-muscle-\(muscle)" }
    static let templateWorkoutTransitionScreen = "template-workout-transition-screen"
    static let templateWorkoutTransitionStart = "template-workout-transition-start"

    // MARK: - Exercise Picker
    static let pickerSearchField = "picker-search-field"
    static let pickerRootList = "picker-root-list"
    static let pickerCancelButton = "picker-cancel-button"
    static let pickerCreateCustomButton = "picker-create-custom-button"
    static let pickerAllExercisesButton = "picker-all-exercises-button"
    static let pickerHideAllButton = "picker-hide-all-button"
    static let pickerClearFilters = "picker-clear-filters"
    static let pickerSectionRecent = "picker-section-recent"
    static let pickerSectionPreferred = "picker-section-preferred"
    static let pickerSectionPopular = "picker-section-popular"
    static let pickerSectionTemplates = "picker-section-templates"
    static let pickerSectionAll = "picker-section-all"
    static let pickerFilterCategoryScroll = "picker-filter-category-scroll"
    static let pickerFilterMuscleScroll = "picker-filter-muscle-scroll"
    static let pickerFilterEquipmentScroll = "picker-filter-equipment-scroll"
    static func pickerExerciseRow(_ exerciseID: String) -> String { "picker-row-\(exerciseID)" }
    static func pickerExerciseDetailButton(_ exerciseID: String) -> String { "picker-detail-\(exerciseID)" }
    static func pickerTemplateRow(_ slug: String) -> String { "picker-template-\(slug)" }
    static func pickerFilterCategory(_ slug: String) -> String { "picker-filter-category-\(slug)" }
    static func pickerFilterUserCategory(_ slug: String) -> String { "picker-filter-user-category-\(slug)" }
    static func pickerFilterMuscle(_ slug: String) -> String { "picker-filter-muscle-\(slug)" }
    static func pickerFilterEquipment(_ slug: String) -> String { "picker-filter-equipment-\(slug)" }

    // MARK: - Workout Session
    static let workoutSessionScreen = "workout-session-screen"
    static let workoutSessionOverview = "workout-session-overview"
    static let workoutSessionDone = "workout-session-done"
    static let workoutSessionCompleteSet = "workout-session-complete-set"
    static let workoutSessionPlannedReps = "workout-session-planned-reps"
    static let workoutSessionRecommendationReason = "workout-session-recommendation-reason"
    static let workoutSessionApplyRecommendation = "workout-session-apply-recommendation"
    static let workoutSessionSkipRest = "workout-session-skip-rest"
    static let workoutSessionLastSetSheet = "workout-session-last-set-sheet"
    static let workoutSessionAddSet = "workout-session-add-set"
    static let workoutSessionFinish = "workout-session-finish"
    static func workoutSessionField(_ name: String) -> String { "workout-session-field-\(name)" }
    static func setRowField(_ setNumber: Int, _ field: String) -> String { "set-row-field-\(setNumber)-\(field)" }
    static func setRowComplete(_ setNumber: Int) -> String { "set-row-complete-\(setNumber)" }
    static let workoutCompletionSheet = "workout-completion-sheet"
    static let workoutCompletionDone = "workout-completion-done"

    // MARK: - Templates / Compound
    static let workoutTemplateListScreen = "workout-template-list-screen"
    static let workoutTemplateListAdd = "workout-template-list-add"
    static func workoutTemplateRow(_ name: String) -> String {
        let slug = name
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return "workout-template-row-\(slug)"
    }
    static func workoutTemplateEdit(_ name: String) -> String {
        let slug = name
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return "workout-template-edit-\(slug)"
    }
    static let templateFormScreen = "template-form-screen"
    static let templateFormName = "template-form-name"
    static let templateFormAIPrompt = "template-form-ai-prompt"
    static let templateFormAIGenerate = "template-form-ai-generate"
    static let templateFormAddExercise = "template-form-add-exercise"
    static let templateFormSave = "template-form-save"
    static let templateFormCancel = "template-form-cancel"
    static let templateWorkoutContainerScreen = "template-workout-container-screen"
    static let templateWorkoutContainerClose = "template-workout-container-close"
    static let templateWorkoutContainerEnd = "template-workout-container-end"
    static let compoundWorkoutSetupScreen = "compound-workout-setup-screen"
    static let compoundWorkoutSetupSelectionCount = "compound-workout-setup-selection-count"
    static let compoundWorkoutSetupAddExercise = "compound-workout-setup-add-exercise"
    static func compoundWorkoutSetupRow(_ exerciseID: String) -> String { "compound-workout-setup-row-\(exerciseID)" }
    static let compoundWorkoutSetupStart = "compound-workout-setup-start"
    static let compoundWorkoutScreen = "compound-workout-screen"
    static let compoundWorkoutFinish = "compound-workout-finish"

    // MARK: - Cardio
    static let cardioStartScreen = "cardio-start-screen"
    static let cardioStartIndoor = "cardio-start-indoor"
    static let cardioStartOutdoor = "cardio-start-outdoor"
    static let cardioSessionScreen = "cardio-session-screen"
    static let cardioSessionEnd = "cardio-session-end"
    static let cardioSessionConfirmEnd = "cardio-session-confirm-end"
    static let cardioSessionSummaryScreen = "cardio-session-summary-screen"
    static let cardioSessionSummarySave = "cardio-session-summary-save"

    // MARK: - Notification / HealthKit Detail
    static let healthkitWorkoutDetailScreen = "healthkit-workout-detail-screen"
    static let healthkitWorkoutEditTitle = "healthkit-workout-edit-title"
    static let healthkitWorkoutTitleEditorScreen = "healthkit-workout-title-editor-screen"
    static let healthkitWorkoutTitleField = "healthkit-workout-title-field"
    static let healthkitWorkoutTitleCancel = "healthkit-workout-title-cancel"
    static let healthkitWorkoutTitleSave = "healthkit-workout-title-save"
    static let notificationTargetNotFoundScreen = "notification-target-not-found-screen"

    // MARK: - User Categories
    static let userCategoryManagementScreen = "user-category-management-screen"
    static let userCategoryAdd = "user-category-add"
    static let userCategoryEditScreen = "user-category-edit-screen"
    static let userCategoryName = "user-category-name"
    static let userCategorySave = "user-category-save"

    // MARK: - Chart Detail
    static let detailChartSurface = "detail-chart-surface"
    static let detailChartVisibleRange = "detail-chart-visible-range"
    static let chartSelectionOverlay = "chart-selection-overlay"
    static let chartSelectionProbe = "chart-selection-probe"
    static let weeklyStatsChartDailyVolume = "weeklystats-chart-daily-volume"
    static let weeklyStatsChartVisibleRange = "weeklystats-chart-visible-range"
    static let trainingVolumeChartDailyVolume = "training-volume-chart-daily-volume"
    static let trainingVolumeChartDailyVolumeSelectionProbe = "training-volume-chart-daily-volume-selection-probe"
    static let trainingVolumeDailyVolumeVisibleRange = "training-volume-daily-volume-visible-range"
    static let weeklyStatsPeriodPicker = "weeklystats-period-picker"
    static let trainingVolumeChartTrainingLoad = "training-volume-chart-training-load"
    static let trainingVolumeChartTrainingLoadSelectionProbe = "training-volume-chart-training-load-selection-probe"
    static let trainingVolumeChartVisibleRange = "training-volume-chart-visible-range"
    static let trainingReadinessChartTrend = "trainingreadiness-chart-trend"

    // MARK: - Sidebar (iPad)
    static let sidebarNavList = "sidebar-nav-list"
    static func sidebarNavItem(_ section: String) -> String { "sidebar-nav-\(section)" }
}

// MARK: - System Permission Alert Handling

extension XCTestCase {
    /// Registers an interruption monitor that auto-accepts system permission alerts
    /// (Location, HealthKit, Notifications, etc.).
    /// Call during setup before `app.launch()`.
    nonisolated func addSystemPermissionMonitor() {
        _ = addUIInterruptionMonitor(withDescription: "System Permission Alert") { alert in
            MainActor.assumeIsolated {
                // Location: "Allow While Using App" (preferred) or "Allow Once"
                let allowWhileUsing = alert.buttons["Allow While Using App"]
                if allowWhileUsing.exists {
                    allowWhileUsing.auditTap()
                    return true
                }

                let allowOnce = alert.buttons["Allow Once"]
                if allowOnce.exists {
                    allowOnce.auditTap()
                    return true
                }

                // Generic "Allow" (HealthKit, Notifications with allow, etc.)
                let allow = alert.buttons["Allow"]
                if allow.exists {
                    allow.auditTap()
                    return true
                }

                // "OK" button
                let ok = alert.buttons["OK"]
                if ok.exists {
                    ok.auditTap()
                    return true
                }

                // Notifications: "Don't Allow" (we don't need push for UI tests)
                let dontAllow = alert.buttons["Don't Allow"]
                if dontAllow.exists {
                    dontAllow.auditTap()
                    return true
                }

                return false
            }
        }
    }
}

// MARK: - XCUIApplication Helpers

extension XCUIApplication {
    private func tabIconID(for tabTitle: String) -> String? {
        switch tabTitle {
        case "Today":
            "heart.text.clipboard"
        case "Activity":
            "flame"
        case "Wellness":
            "leaf.fill"
        case "Life":
            "checklist"
        default:
            nil
        }
    }

    private func tabAccessibilityID(for tabTitle: String) -> String? {
        switch tabTitle {
        case "Today":
            "tab-today"
        case "Activity":
            "tab-activity"
        case "Wellness":
            "tab-wellness"
        case "Life":
            "tab-life"
        default:
            nil
        }
    }

    @discardableResult
    func waitAndTap(_ identifier: String, timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        let buttonPredicate = NSPredicate(format: "identifier == %@", identifier)
        let buttonCandidates = [
            buttons[identifier].firstMatch,
            descendants(matching: .button).matching(buttonPredicate).firstMatch
        ]

        for button in buttonCandidates {
            let remainingTime = max(0, deadline.timeIntervalSinceNow)
            if button.exists || button.waitForExistence(timeout: remainingTime) {
                button.auditTap()
                return true
            }
        }

        let element = descendants(matching: .any)[identifier].firstMatch
        let remainingTime = max(0, deadline.timeIntervalSinceNow)
        guard element.exists || element.waitForExistence(timeout: remainingTime) else { return false }
        element.auditTap()
        return true
    }

    @discardableResult
    func openLifeNewHabitForm(timeout: TimeInterval = 5) -> Bool {
        guard waitAndTap(AXID.lifeToolbarAdd, timeout: timeout) else { return false }
        guard waitAndTap(AXID.lifeToolbarNewHabit, timeout: timeout) else { return false }
        return textFields[AXID.habitFormName].firstMatch.waitForExistence(timeout: timeout)
    }

    @discardableResult
    func waitAndTapExerciseSecondaryAction(_ identifier: String, timeout: TimeInterval = 8) -> Bool {
        let action = descendants(matching: .any)[identifier].firstMatch
        if action.exists && action.isHittable {
            action.auditTap()
            return true
        }
        let menu = buttons["exercise-toolbar-secondary"].firstMatch
        guard menu.waitForExistence(timeout: timeout) && menu.isHittable else { return false }
        menu.auditTap()
        guard action.waitForExistence(timeout: timeout) && action.isHittable else { return false }
        action.auditTap()
        return true
    }

    /// Reveals secondary toolbar actions moved into the system overflow menu.
    @discardableResult
    func waitAndTapToolbarAction(_ identifier: String, timeout: TimeInterval = 5) -> Bool {
        let target = descendants(matching: .any)[identifier].firstMatch
        if target.exists && target.isHittable {
            target.auditTap()
            return true
        }

        let overflowPredicate = NSPredicate(
            format: "identifier IN %@ OR label IN %@",
            ["ellipsis", "ellipsis.circle", "More", "more"],
            ["More", "More Actions", "더 보기", "その他"]
        )
        let overflowQueries = [
            toolbars.buttons.matching(overflowPredicate),
            navigationBars.buttons.matching(overflowPredicate),
            buttons.matching(overflowPredicate)
        ]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            (target.exists && target.isHittable)
                || overflowQueries.contains { $0.allElementsBoundByIndex.contains { $0.isHittable } }
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: timeout) == .completed else { return false }

        if target.exists && target.isHittable {
            target.auditTap()
            return true
        }
        guard let overflow = overflowQueries.lazy
            .flatMap({ $0.allElementsBoundByIndex })
            .first(where: { $0.isHittable }) else { return false }
        overflow.auditTap()

        guard target.waitForExistence(timeout: timeout), target.isHittable else { return false }
        target.auditTap()
        return true
    }

    func hasPrimaryNavigation(timeout: TimeInterval = 8) -> Bool {
        let tabIDs = ["tab-today", "tab-activity", "tab-wellness", "tab-life"]
        let tabPredicate = NSPredicate(format: "identifier IN %@", tabIDs)
        let initialTab: String? = {
            guard let argumentIndex = launchArguments.firstIndex(of: "--uitest-initial-tab"),
                  launchArguments.indices.contains(argumentIndex + 1) else { return nil }
            return launchArguments[argumentIndex + 1]
        }()

        let navigationReady = NSPredicate { _, _ in
            if self.tabBars.firstMatch.exists
                || self.descendants(matching: .any).matching(tabPredicate).firstMatch.exists
                || self.descendants(matching: .any)[AXID.sidebarNavList].firstMatch.exists {
                return true
            }

            // Duo's vertical system tabs may not expose a TabBar or the tab IDs.
            // Accept the default Today destination or an explicitly requested
            // destination only after its content and toolbar have rendered.
            switch initialTab {
            case nil, "today":
                return self.descendants(matching: .any)[AXID.dashboardHeroCondition].firstMatch.exists
                    && self.buttons[AXID.dashboardToolbarSettings].firstMatch.exists
            case "life":
                return self.descendants(matching: .any)[AXID.lifeHeroProgress].firstMatch.exists
                    && self.buttons[AXID.lifeToolbarAdd].firstMatch.exists
            case "train":
                return self.descendants(matching: .any)[AXID.activityRootScroll].firstMatch.exists
                    && self.buttons[AXID.activityToolbarAdd].firstMatch.exists
            case "wellness":
                return self.descendants(matching: .any)[AXID.wellnessHeroScore].firstMatch.exists
                    && self.buttons[AXID.wellnessToolbarAdd].firstMatch.exists
            default:
                return false
            }
        }
        let expectation = XCTNSPredicateExpectation(predicate: navigationReady, object: self)
        return XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed
    }

    /// Navigate to a tab by its visible title (iPhone)
    func navigateToTab(_ tabTitle: String) {
        let titledTabButton = tabBars.buttons[tabTitle].firstMatch
        if titledTabButton.exists || titledTabButton.waitForExistence(timeout: 1) {
            titledTabButton.auditTap()
            return
        }

        if let tabID = tabAccessibilityID(for: tabTitle) {
            let identifiedTab = descendants(matching: .any)[tabID].firstMatch
            if identifiedTab.waitForExistence(timeout: 3) {
                identifiedTab.auditTap()
                return
            }

            let tabBarButton = tabBars.buttons[tabID].firstMatch
            if tabBarButton.exists || tabBarButton.waitForExistence(timeout: 1) {
                tabBarButton.auditTap()
                return
            }

            let floatingTabButton = buttons[tabID].firstMatch
            if floatingTabButton.exists || floatingTabButton.waitForExistence(timeout: 1) {
                floatingTabButton.auditTap()
                return
            }
        }

        let titledTabBarButton = tabBars.buttons[tabTitle].firstMatch
        if titledTabBarButton.waitForExistence(timeout: 3) {
            titledTabBarButton.auditTap()
            return
        }

        let titledFloatingButton = buttons[tabTitle].firstMatch
        if titledFloatingButton.waitForExistence(timeout: 3) {
            titledFloatingButton.auditTap()
            return
        }

        if let iconID = tabIconID(for: tabTitle) {
            let iconPredicate = NSPredicate(format: "identifier == %@", iconID)
            let iconTab = buttons.matching(iconPredicate).firstMatch
            if iconTab.exists || iconTab.waitForExistence(timeout: 1) {
                iconTab.auditTap()
                return
            }
        }
    }

    /// Navigate via sidebar selection (iPad)
    @discardableResult
    func navigateViaSidebar(_ sectionId: String, maxSwipes: Int = 6) -> Bool {
        scrollToElementIfNeeded(sectionId, maxSwipes: maxSwipes)

        let item = descendants(matching: .any)[sectionId].firstMatch
        if item.waitForExistence(timeout: 3) {
            item.auditTap()
            return true
        }

        return false
    }

    /// Whether the app is running on iPad (has sidebar instead of tab bar)
    var isIPadLayout: Bool {
        !tabBars.firstMatch.exists
    }

    @discardableResult
    func scrollToElementIfNeeded(
        _ identifier: String,
        maxSwipes: Int = 8,
        direction: ScrollDirection = .up,
        timeoutPerCheck: TimeInterval = 1
    ) -> Bool {
        let element = descendants(matching: .any)[identifier].firstMatch
        for _ in 0..<maxSwipes {
            if element.waitForExistence(timeout: timeoutPerCheck) { return true }
            let scrollContainer = preferredScrollContainer()
            switch direction {
            case .up:
                scrollContainer.swipeUp()
            case .down:
                scrollContainer.swipeDown()
            }
        }
        return element.exists
    }

    @discardableResult
    func scrollToHittableElementIfNeeded(
        _ identifier: String,
        maxSwipes: Int = 8,
        direction: ScrollDirection = .up,
        timeoutPerCheck: TimeInterval = 1
    ) -> Bool {
        let element = descendants(matching: .any)[identifier].firstMatch

        if !element.waitForExistence(timeout: timeoutPerCheck) {
            _ = scrollToElementIfNeeded(
                identifier,
                maxSwipes: maxSwipes,
                direction: direction,
                timeoutPerCheck: timeoutPerCheck
            )
        }

        for _ in 0..<maxSwipes {
            if element.exists && element.isHittable { return true }
            let scrollContainer = preferredScrollContainer()
            switch direction {
            case .up:
                scrollContainer.swipeUp()
            case .down:
                scrollContainer.swipeDown()
            }
        }

        return element.exists && element.isHittable
    }

    @discardableResult
    func scrollToPickerElementIfNeeded(
        _ identifier: String,
        maxSwipes: Int = 6,
        direction: ScrollDirection = .up,
        timeoutPerCheck: TimeInterval = 0.25
    ) -> Bool {
        let element = descendants(matching: .any)[identifier].firstMatch
        let pickerList = descendants(matching: .any)[AXID.pickerRootList].firstMatch

        guard pickerList.waitForExistence(timeout: 5) else {
            return element.exists
        }

        for _ in 0..<maxSwipes {
            if element.exists || element.waitForExistence(timeout: timeoutPerCheck) {
                return true
            }

            switch direction {
            case .up:
                pickerList.swipeUp()
            case .down:
                pickerList.swipeDown()
            }
        }

        return element.exists
    }

    @discardableResult
    func scrollToHittablePickerElementIfNeeded(
        _ identifier: String,
        maxSwipes: Int = 6,
        direction: ScrollDirection = .up,
        timeoutPerCheck: TimeInterval = 0.25
    ) -> Bool {
        let element = descendants(matching: .any)[identifier].firstMatch

        guard scrollToPickerElementIfNeeded(
            identifier,
            maxSwipes: maxSwipes,
            direction: direction,
            timeoutPerCheck: timeoutPerCheck
        ) else {
            return false
        }

        let pickerList = descendants(matching: .any)[AXID.pickerRootList].firstMatch
        guard pickerList.waitForExistence(timeout: 5) else {
            return element.exists && element.isHittable
        }

        for _ in 0..<maxSwipes where !(element.exists && element.isHittable) {
            switch direction {
            case .up:
                pickerList.swipeUp()
            case .down:
                pickerList.swipeDown()
            }
        }

        return element.exists && element.isHittable
    }

    @discardableResult
    func scrollToLifeHabit(
        named habitName: String,
        maxSwipes: Int = 8,
        timeoutPerCheck: TimeInterval = 1
    ) -> Bool {
        _ = scrollToElementIfNeeded(
            AXID.lifeSectionHabits,
            maxSwipes: Swift.max(2, maxSwipes / 2),
            timeoutPerCheck: timeoutPerCheck
        )

        let habitRow = descendants(matching: .any)[AXID.lifeHabitRow(habitName)].firstMatch
        let habitLabel = staticTexts[habitName].firstMatch
        let actionsButton = descendants(matching: .any)[AXID.lifeHabitActions(habitName)].firstMatch
        let scrollContainer = tables.firstMatch.exists ? tables.firstMatch : scrollViews.firstMatch

        for _ in 0..<maxSwipes {
            if habitRow.waitForExistence(timeout: timeoutPerCheck)
                || habitLabel.waitForExistence(timeout: timeoutPerCheck)
                || actionsButton.waitForExistence(timeout: timeoutPerCheck) {
                return true
            }

            if scrollContainer.exists {
                scrollContainer.swipeUp()
            } else {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: timeoutPerCheck))
            }
        }

        return habitRow.exists || habitLabel.exists || actionsButton.exists
    }

    @discardableResult
    func scrollToLifeHabitActionsButton(
        named habitName: String,
        maxSwipes: Int = 8,
        timeoutPerCheck: TimeInterval = 1
    ) -> Bool {
        let actionsButton = descendants(matching: .any)[AXID.lifeHabitActions(habitName)].firstMatch
        let _ = scrollToLifeHabit(named: habitName, maxSwipes: maxSwipes, timeoutPerCheck: timeoutPerCheck)
        let scrollContainer = tables.firstMatch.exists ? tables.firstMatch : scrollViews.firstMatch

        for _ in 0..<maxSwipes {
            if actionsButton.waitForExistence(timeout: timeoutPerCheck), actionsButton.isHittable {
                return true
            }

            if scrollContainer.exists {
                scrollContainer.swipeUp()
            } else {
                RunLoop.current.run(until: Date(timeIntervalSinceNow: timeoutPerCheck))
            }
        }

        return actionsButton.exists && actionsButton.isHittable
    }

    @discardableResult
    func openLifeHabitActions(
        named habitName: String,
        maxSwipes: Int = 8,
        timeoutPerCheck: TimeInterval = 1
    ) -> Bool {
        let actionsButton = descendants(matching: .any)[AXID.lifeHabitActions(habitName)].firstMatch
        if scrollToLifeHabitActionsButton(
            named: habitName,
            maxSwipes: maxSwipes,
            timeoutPerCheck: timeoutPerCheck
        ) {
            actionsButton.auditTap()
            return true
        }

        _ = scrollToLifeHabit(named: habitName, maxSwipes: maxSwipes, timeoutPerCheck: timeoutPerCheck)

        let row = descendants(matching: .any)[AXID.lifeHabitRow(habitName)].firstMatch
        if row.waitForExistence(timeout: timeoutPerCheck) {
            row.press(forDuration: 1.2)
            return true
        }

        let label = staticTexts[habitName].firstMatch
        if label.waitForExistence(timeout: timeoutPerCheck) {
            label.press(forDuration: 1.2)
            return true
        }

        return false
    }

    @discardableResult
    func scrollToElementInPrimaryFormIfNeeded(
        _ identifier: String,
        maxSwipes: Int = 6,
        timeoutPerCheck: TimeInterval = 1
    ) -> Bool {
        let element = descendants(matching: .any)[identifier].firstMatch
        if element.waitForExistence(timeout: timeoutPerCheck) {
            return true
        }

        let formCandidates = collectionViews.allElementsBoundByIndex
            + tables.allElementsBoundByIndex
            + scrollViews.allElementsBoundByIndex
        guard let formContainer = formCandidates.first(where: { $0.exists && $0.isHittable }) else {
            return false
        }
        for _ in 0..<maxSwipes where !element.waitForExistence(timeout: timeoutPerCheck) {
            formContainer.swipeUp()
        }

        return element.exists
    }

    @discardableResult
    func scrollToInjuryEndDateIfNeeded(
        maxSwipes: Int = 6,
        timeoutPerCheck: TimeInterval = 1
    ) -> Bool {
        let identifiedElement = descendants(matching: .any)[AXID.injuryFormEndDate].firstMatch
        let labeledElement = staticTexts["End Date"].firstMatch
        if identifiedElement.waitForExistence(timeout: timeoutPerCheck)
            || labeledElement.waitForExistence(timeout: timeoutPerCheck) {
            return true
        }

        let formContainer = tables.firstMatch.exists ? tables.firstMatch : scrollViews.firstMatch
        for _ in 0..<maxSwipes {
            formContainer.swipeUp()
            if identifiedElement.waitForExistence(timeout: timeoutPerCheck)
                || labeledElement.waitForExistence(timeout: timeoutPerCheck) {
                return true
            }
        }

        return identifiedElement.exists || labeledElement.exists
    }

    @discardableResult
    func setSwitch(
        _ identifier: String,
        to isOn: Bool,
        fallbackLabel: String? = nil,
        timeout: TimeInterval = 5
    ) -> Bool {
        dismissKeyboardIfPresent()

        let switchControl = switches[identifier].firstMatch
        let genericControl = descendants(matching: .any)[identifier].firstMatch
        let toggle: XCUIElement

        if switchControl.waitForExistence(timeout: timeout) {
            toggle = switchControl
        } else if genericControl.waitForExistence(timeout: timeout) {
            toggle = genericControl
        } else {
            return false
        }

        if switchState(of: toggle) == isOn { return true }

        let tapTargets: [XCUIElement] = [
            toggle,
            fallbackLabel.map { staticTexts[$0].firstMatch },
            fallbackLabel.map { buttons[$0].firstMatch }
        ].compactMap { $0 }

        for target in tapTargets where target.exists {
            target.auditTap()
            if waitForSwitchState(of: toggle, expected: isOn, timeout: 1.5) {
                return true
            }
        }

        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).auditTap()
        return waitForSwitchState(of: toggle, expected: isOn, timeout: 1.5)
    }

    @discardableResult
    func dismissKeyboardIfPresent(timeout: TimeInterval = 1) -> Bool {
        let keyboard = keyboards.firstMatch
        guard keyboard.waitForExistence(timeout: timeout) else { return false }

        for _ in 0..<3 {
            let keyboardButtons = [
                "Done",
                "Return",
                "Search",
                "search",
                "Go",
                "Next"
            ].map { keyboard.buttons[$0] }

            // Dismissed keyboard keys can remain in AX below the window.
            if let button = keyboardButtons.first(where: { $0.exists && $0.isHittable }) {
                button.auditTap()
            } else if let toolbarDone = toolbars.buttons.matching(NSPredicate(format: "label == 'Done'")).allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
                toolbarDone.auditTap()
            } else if navigationBars.firstMatch.exists {
                navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).auditTap()
            } else {
                coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).auditTap()
            }

            if !keyboard.waitForExistence(timeout: 0.5) {
                return true
            }
        }

        return !keyboard.exists
    }

    @discardableResult
    func dismissModalIfPresent(
        cancelIdentifiers: [String] = [],
        timeout: TimeInterval = 2
    ) -> Bool {
        for identifier in cancelIdentifiers {
            let button = descendants(matching: .any)[identifier].firstMatch
            if button.waitForExistence(timeout: timeout) {
                button.auditTap()
                return true
            }
        }

        for label in ["Cancel", "Done", "Close"] {
            let button = buttons[label].firstMatch
            if button.waitForExistence(timeout: 1) {
                button.auditTap()
                return true
            }
        }

        let visibleSheet = sheets.firstMatch
        if visibleSheet.waitForExistence(timeout: 1) {
            visibleSheet.swipeDown()
            return true
        }

        return false
    }

    func pullToRefresh(
        in container: XCUIElement? = nil,
        from triggerElement: XCUIElement? = nil,
        attemptCount: Int = 2
    ) {
        let scrollContainer = container ?? preferredScrollContainer()

        for attempt in 0..<attemptCount {
            let start: XCUICoordinate
            let end: XCUICoordinate

            if let triggerElement {
                let startY = attempt == 0 ? 0.30 : 0.20
                let dragDistance = attempt == 0 ? 260.0 : 320.0
                start = triggerElement.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                end = start.withOffset(CGVector(dx: 0, dy: dragDistance))
            } else {
                let startY = attempt == 0 ? 0.18 : 0.12
                let endY = attempt == 0 ? 0.86 : 0.92
                start = scrollContainer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: startY))
                end = scrollContainer.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: endY))
            }

            start.press(forDuration: 0.05, thenDragTo: end)
        }
    }

    @discardableResult
    func fillTextInput(
        _ identifier: String,
        with value: String,
        clearExisting: Bool = true,
        timeout: TimeInterval = 5
    ) -> Bool {
        let textField = textFields[identifier].firstMatch
        if textField.waitForExistence(timeout: timeout) {
            return clearAndType(in: textField, value: value, clearExisting: clearExisting)
        }

        let textView = textViews[identifier].firstMatch
        if textView.waitForExistence(timeout: timeout) {
            return clearAndType(in: textView, value: value, clearExisting: clearExisting)
        }

        return false
    }

    private func clearAndType(in element: XCUIElement, value: String, clearExisting: Bool) -> Bool {
        element.auditTap()
        if !waitForKeyboardFocus(in: element) {
            element.auditTap()
            guard waitForKeyboardFocus(in: element) else { return false }
        }

        if clearExisting {
            let existingValue = (element.value as? String) ?? ""
            if !existingValue.isEmpty, !existingValue.hasPrefix("Optional(") {
                let clearInput = buttons["\(element.identifier)-clear"].firstMatch
                if clearInput.exists && clearInput.isHittable {
                    clearInput.auditTap()
                } else {
                    element.typeKey("a", modifierFlags: .command)
                    element.typeText(XCUIKeyboardKey.delete.rawValue)
                }
                // Never append a replacement when selection failed. Numeric fields
                // can expose a localized placeholder as value after being cleared.
                let clearedValue = (element.value as? String) ?? ""
                guard clearedValue.isEmpty || clearedValue == element.placeholderValue else { return false }
            }
        }

        element.typeText(value)
        let expectedValue = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", value), object: element
        )
        return XCTWaiter.wait(for: [expectedValue], timeout: 3) == .completed
    }

    private func waitForKeyboardFocus(in element: XCUIElement) -> Bool {
        let focused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hasKeyboardFocus == true"),
            object: element
        )
        // SwiftUI can display an insertion caret and keyboard without reporting
        // hasKeyboardFocus on the exposed accessibility element.
        return XCTWaiter.wait(for: [focused], timeout: 2) == .completed
            || keyboards.firstMatch.exists
    }

    private func switchState(of element: XCUIElement) -> Bool? {
        switch element.value {
        case let number as NSNumber:
            return number.boolValue
        case let string as String:
            switch string.lowercased() {
            case "1", "on", "true":
                return true
            case "0", "off", "false":
                return false
            default:
                return nil
            }
        default:
            return nil
        }
    }

    private func waitForSwitchState(
        of element: XCUIElement,
        expected: Bool,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            if switchState(of: element) == expected {
                return true
            }

            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        }

        return switchState(of: element) == expected
    }

    private func preferredScrollContainer() -> XCUIElement {
        let prioritizedContainers = [
            descendants(matching: .any)[AXID.pickerRootList].firstMatch,
            descendants(matching: .any)[AXID.activityRootScroll].firstMatch
        ]

        for container in prioritizedContainers where container.exists && container.isHittable {
            return container
        }

        for container in prioritizedContainers where container.exists && !container.frame.isEmpty {
            return container
        }

        let containerQueries = [
            tables,
            scrollViews,
            collectionViews
        ]

        for query in containerQueries {
            if let hittableContainer = query.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) {
                return hittableContainer
            }
        }

        for query in containerQueries {
            if let visibleContainer = query.allElementsBoundByIndex.first(where: { $0.exists && !$0.frame.isEmpty }) {
                return visibleContainer
            }
        }

        return self
    }
}

extension XCUIApplication {
    private enum RevealGoal { case full, top, bottom }

    /// Reveals a compact element completely within the visible scroll viewport.
    func revealFullyVisible(
        _ identifier: String, in scroll: XCUIElement, maxMoves: Int = 12, avoidingKeyboard: Bool = false
    ) -> Bool {
        reveal(identifier, in: scroll, goal: .full, maxMoves: maxMoves, avoidingKeyboard: avoidingKeyboard)
    }

    /// For a long paragraph, proves both edges are reachable even when the Text exceeds the viewport.
    func revealTextBody(_ identifier: String, in scroll: XCUIElement, maxMoves: Int = 12) -> Bool {
        let target = descendants(matching: .any)[identifier].firstMatch
        guard target.waitForExistence(timeout: 5), !target.label.isEmpty else { return false }
        guard reveal(identifier, in: scroll, goal: .top, maxMoves: maxMoves) else { return false }
        if target.isHittable && visibleViewport(of: scroll).contains(target.frame) { return true }
        VisualAudit.capture("\(identifier) top")
        guard reveal(identifier, in: scroll, goal: .bottom, maxMoves: maxMoves) else { return false }
        VisualAudit.capture("\(identifier) bottom")
        return true
    }

    private func visibleViewport(of scroll: XCUIElement, avoidingKeyboard: Bool = false) -> CGRect {
        var viewport = scroll.frame.intersection(windows.firstMatch.frame)
        let navigationBar = navigationBars.firstMatch
        if navigationBar.exists && navigationBar.isHittable && navigationBar.frame.intersects(viewport) {
            let top = max(viewport.minY, navigationBar.frame.maxY)
            viewport = CGRect(x: viewport.minX, y: top,
                              width: viewport.width, height: max(0, viewport.maxY - top))
        }
        let tabBar = tabBars.firstMatch
        if tabBar.exists && tabBar.isHittable && tabBar.frame.intersects(viewport) {
            let bottom = min(viewport.maxY, tabBar.frame.minY)
            viewport = CGRect(x: viewport.minX, y: viewport.minY,
                              width: viewport.width, height: max(0, bottom - viewport.minY))
        }
        if avoidingKeyboard {
            let keyboard = keyboards.firstMatch
            if keyboard.exists {
                let keyboardFrame = keyboard.frame
                if keyboardFrame.intersects(viewport) {
                    viewport.size.height = max(0, keyboardFrame.minY - viewport.minY)
                }
            }
        }
        return viewport
    }

    private func reveal(_ identifier: String, in scroll: XCUIElement,
                        goal: RevealGoal, maxMoves: Int, avoidingKeyboard: Bool = false) -> Bool {
        guard scroll.waitForExistence(timeout: 5) else { return false }
        let target = descendants(matching: .any)[identifier].firstMatch
        func reached(_ viewport: CGRect) -> Bool {
            guard target.exists else { return false }
            let frame = target.frame
            guard frame.width > 0 && frame.height > 0 &&
                    frame.minX.isFinite && frame.maxX.isFinite &&
                    frame.minY.isFinite && frame.maxY.isFinite &&
                    viewport.minX <= frame.minX && frame.maxX <= viewport.maxX else { return false }
            switch goal {
            case .full: return viewport.contains(frame) && target.isHittable
            case .top: return viewport.minY <= frame.minY && frame.minY <= viewport.maxY
            case .bottom: return viewport.minY <= frame.maxY && frame.maxY <= viewport.maxY
            }
        }
        for _ in 0..<maxMoves {
            let scrollFrame = scroll.frame
            let viewport = visibleViewport(of: scroll, avoidingKeyboard: avoidingKeyboard)
            guard viewport.width > 0 && viewport.height > 0 &&
                    scrollFrame.width > 0 && scrollFrame.height > 0 else { return false }
            if reached(viewport) { return true }

            let targetY: CGFloat
            if target.exists {
                switch goal {
                case .full: targetY = target.frame.midY
                case .top: targetY = target.frame.minY
                case .bottom: targetY = target.frame.maxY
                }
            } else {
                targetY = viewport.maxY + viewport.height
            }
            let delta = targetY - viewport.midY
            let distance = min(max(abs(delta), viewport.height * 0.2), viewport.height * 0.65)
            let startY = viewport.minY + viewport.height * (delta < 0 ? 0.25 : 0.75)
            let endY = startY + (delta < 0 ? distance : -distance)
            let x = (viewport.midX - scrollFrame.minX) / scrollFrame.width
            let start = scroll.coordinate(withNormalizedOffset: CGVector(
                dx: x, dy: (startY - scrollFrame.minY) / scrollFrame.height
            ))
            let end = scroll.coordinate(withNormalizedOffset: CGVector(
                dx: x, dy: (endY - scrollFrame.minY) / scrollFrame.height
            ))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        return reached(visibleViewport(of: scroll, avoidingKeyboard: avoidingKeyboard))
    }
}
