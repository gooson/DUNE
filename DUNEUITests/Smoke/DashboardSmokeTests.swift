@preconcurrency import XCTest

/// Smoke tests for the Today (Dashboard) tab.
/// Verifies key UI elements exist and the screen renders without crashing.
@MainActor
final class DashboardSmokeTests: UITestBaseCase {
    // MARK: - Launch

    func testAppLaunchesOnDashboard() throws {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }

    func testDashboardNavigationBarExists() throws {
        navigateToDashboard()

        let title = app.navigationBars["Today"]
        XCTAssertTrue(title.waitForExistence(timeout: 8), "Today navigation bar should exist")
    }

    func testTabBarExists() throws {
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.exists, "Tab bar should exist on iPhone")
    }

    func testAllTabsExist() throws {
        let tabBar = app.tabBars.firstMatch
        for tab in ["Today", "Activity", "Wellness", "Life"] {
            XCTAssertTrue(tabBar.buttons[tab].exists, "Tab '\(tab)' should exist")
        }
    }

    // MARK: - Dashboard Elements

    func testSettingsButtonExists() throws {
        navigateToDashboard()
        XCTAssertTrue(
            elementExists(AXID.dashboardToolbarSettings),
            "Settings toolbar button should exist"
        )
    }

    func testNotificationButtonExists() throws {
        navigateToDashboard()
        XCTAssertTrue(
            elementExists(AXID.dashboardToolbarNotifications),
            "Notification toolbar button should exist"
        )
    }

    func testNavigateToWhatsNew() throws {
        navigateToDashboard()
        XCTAssertFalse(app.buttons["dashboard-toolbar-whatsnew"].exists,
                       "Today should use the notification hub for release news")
        XCTAssertTrue(app.waitAndTap(AXID.dashboardToolbarNotifications), "Notification hub should open from Today")

        let filter = app.segmentedControls[AXID.notificationsFilter].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5), "Notification filters should appear")
        // Picker order is All, Health, News across localizations.
        let news = filter.buttons.element(boundBy: 2)
        XCTAssertTrue(news.waitForExistence(timeout: 5))
        news.tap()

        let release = app.buttons[AXID.notificationsNewsRelease].firstMatch
        XCTAssertTrue(release.waitForExistence(timeout: 5), "The current release should appear in News")
        XCTAssertEqual(app.buttons.matching(identifier: AXID.notificationsNewsRelease).count, 1)
        XCTAssertTrue(release.label.contains("1.4.0") || app.staticTexts["1.4.0"].firstMatch.exists)
        captureStoreEvidence("T11 current release 1.4.0 in News")
        release.tap()

        let screen = app.descendants(matching: .any)[AXID.whatsNewScreen].firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout: 5), "Release detail should open from the News filter")
        XCTAssertTrue(app.staticTexts["1.4.0"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["0.9.0"].firstMatch.exists)
        captureStoreEvidence("S05 public release")

        let featureID = AXID.whatsNewRow("mealNutrition")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(featureID))
        let feature = app.descendants(matching: .any)[featureID].firstMatch
        XCTAssertTrue(feature.waitForExistence(timeout: 5) && feature.isHittable)
        feature.tap()

        let detail = app.descendants(matching: .any)["whatsnew-detail-mealNutrition"].firstMatch
        XCTAssertTrue(detail.waitForExistence(timeout: 5), "The feature shown in the release opens its detail")
        captureStoreEvidence("S06 public release feature")

        let artwork = AXID.whatsNewArtwork("mealNutrition", style: "hero")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded(artwork))
        app.buttons[artwork].firstMatch.tap()
        let done = app.buttons["whatsnew-image-done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Feature artwork opens at full size")
        captureStoreEvidence("S06 public release mealNutrition full resolution")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 5))
        XCTAssertTrue(detail.exists, "Closing the artwork returns to the feature")
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("whatsnew-feature-path", maxSwipes: 8))
        captureStoreEvidence("S06 public release feature path")

        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(screen.waitForExistence(timeout: 5))
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        XCTAssertTrue(["Read", "읽음", "既読"].contains(release.value as? String ?? ""))
    }

    private func captureStoreEvidence(_ name: String) {
        VisualAudit.capture(name)
        if !VisualAudit.isEnabled { addScreenshotAttachment(named: name) }
    }

    func testNavigateToSettings() throws {
        navigateToSettings()
        let title = app.navigationBars["Settings"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Settings navigation title should appear")
    }

    func testNavigateToNotificationHub() throws {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        launchApp(with: configuration)
        navigateToDashboard()
        XCTAssertTrue(app.waitAndTap(AXID.dashboardToolbarNotifications), "Notifications toolbar button should exist")

        let title = app.navigationBars["Notifications"]
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Notifications navigation title should appear")

        let readAllButton = app.descendants(matching: .any)[AXID.notificationsReadAllButton].firstMatch
        XCTAssertTrue(readAllButton.waitForExistence(timeout: 5), "Read All button should exist in notification hub")

        let moreOptions = app.buttons[AXID.notificationsMoreOptionsButton].firstMatch
        XCTAssertTrue(moreOptions.waitForExistence(timeout: 5), "More Options should exist in the notification hub")
        moreOptions.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@",
                                                      AXID.notificationsDeleteAllButton, ["Delete All", "전체 삭제", "すべて削除"]))
            .firstMatch.waitForExistence(timeout: 5),
                      "Delete All should appear in More Options")

        let settingsButton = app.descendants(matching: .any)[AXID.notificationsOpenSettingsButton].firstMatch
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 5), "Notification settings button should exist in notification hub summary")
    }

    func testNotificationHubSummaryAtMaximumAccessibilitySize() throws {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        configuration.additionalArguments += [
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
            "--ui-test-style", "dark",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        launchApp(with: configuration)
        navigateToDashboard()
        XCTAssertTrue(app.waitAndTap(AXID.dashboardToolbarNotifications))

        let list = app.descendants(matching: .any)[AXID.notificationHubScreen].firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5), "The front notification list must exist")
        let settings = app.buttons[AXID.notificationsOpenSettingsButton].firstMatch
        let readAll = app.buttons[AXID.notificationsReadAllButton].firstMatch
        let filter = app.segmentedControls[AXID.notificationsFilter].firstMatch
        for identifier in [AXID.notificationsOpenSettingsButton, AXID.notificationsReadAllButton] {
            let element = app.descendants(matching: .any)[identifier].firstMatch
            XCTAssertTrue(element.waitForExistence(timeout: 5))
            XCTAssertTrue(revealHubElement(element, in: list, whole: true, missingDirection: .towardTop),
                          "\(identifier) should fit and be tappable in the front list")
            XCTAssertGreaterThanOrEqual(element.frame.height, 44, "\(identifier) needs a 44-point hit target")
        }
        XCTAssertTrue(settings.exists && readAll.exists && filter.exists)
        XCTAssertFalse(settings.frame.intersects(readAll.frame), "Settings and Read All must not overlap")
        XCTAssertTrue(revealHubElement(filter, in: list, whole: true, missingDirection: .towardTop),
                      "The native filter should fit and be tappable in the front list")
        XCTAssertEqual(filter.buttons.count, 3, "All, Health, and News should remain available")
        for index in 0..<3 {
            let segment = filter.buttons.element(boundBy: index)
            XCTAssertTrue(segment.waitForExistence(timeout: 5))
            XCTAssertTrue(revealHubElement(segment, in: list, whole: true, missingDirection: .towardTop),
                          "Native filter segment \(index) should fit, be horizontally visible, and be tappable")
        }
        addScreenshotAttachment(named: "Notifications summary and filters maximum accessibility")

        let health = filter.buttons.element(boundBy: 1)
        health.tap()
        XCTAssertTrue(health.isSelected, "Health should become the selected filter")
        let healthTitle = app.staticTexts["Sleep Debt Alert"].firstMatch
        let healthBody = app.staticTexts["You slept 6 h 20 m last night. Prioritize recovery today."].firstMatch
        XCTAssertTrue(healthTitle.waitForExistence(timeout: 5) && healthBody.waitForExistence(timeout: 5))
        XCTAssertTrue(revealHubElement(healthTitle, in: list, whole: true, missingDirection: .towardBottom),
                      "The full health title should be readable")
        addScreenshotAttachment(named: "Notifications health title maximum accessibility dark")
        XCTAssertTrue(revealHubElement(healthBody, in: list, whole: false, missingDirection: .towardBottom),
                      "The health body should have an unobscured readable portion")
        XCTAssertLessThan(healthBody.frame.minX, healthTitle.frame.minX,
                          "The health body should use the full card width below its icon-leading header")
        XCTAssertGreaterThan(healthBody.frame.height, 0, "The health body should render its full text")
        addScreenshotAttachment(named: "Notifications health row maximum accessibility dark")

        XCTAssertTrue(revealHubElement(filter, in: list, whole: true, missingDirection: .towardTop),
                      "News filter should fit before selection")
        let news = filter.buttons.element(boundBy: 2)
        XCTAssertTrue(news.waitForExistence(timeout: 5), "News is the third filter segment")
        XCTAssertTrue(revealHubElement(news, in: list, whole: true, missingDirection: .towardTop))
        news.tap()
        XCTAssertTrue(news.isSelected, "News should become the selected filter")
        let release = app.buttons[AXID.notificationsNewsRelease].firstMatch
        let releaseTitle = app.staticTexts["notifications-news-title"].firstMatch
        let releaseIntro = app.staticTexts["notifications-news-intro"].firstMatch
        XCTAssertTrue(release.waitForExistence(timeout: 5))
        XCTAssertTrue(releaseTitle.waitForExistence(timeout: 5) && releaseIntro.waitForExistence(timeout: 5))
        XCTAssertTrue(revealHubElement(releaseTitle, in: list, whole: true, missingDirection: .towardBottom,
                                       targetedDrag: true),
                      "The full release title should be readable")
        addScreenshotAttachment(named: "Notifications release title maximum accessibility dark")
        XCTAssertTrue(revealHubElement(releaseIntro, in: list, whole: false, missingDirection: .towardBottom,
                                       targetedDrag: true),
                      "The release intro should have an unobscured readable portion")
        XCTAssertLessThanOrEqual(releaseIntro.frame.minX, releaseTitle.frame.minX + 1,
                                 "The release intro should use the full card width below its headline")
        XCTAssertFalse(releaseIntro.label.isEmpty, "The release intro should retain catalog content")
        XCTAssertGreaterThan(releaseIntro.frame.height, 0)
        addScreenshotAttachment(named: "Notifications release row maximum accessibility dark")
    }

    private func hubViewport(_ list: XCUIElement) -> CGRect {
        let frame = list.frame.intersection(app.windows.firstMatch.frame)
        let navigation = app.navigationBars.firstMatch
        let top = max(frame.minY, navigation.exists ? navigation.frame.maxY + 8 : frame.minY)
        let tabBar = app.tabBars.firstMatch
        let bottom = tabBar.exists && tabBar.isHittable && tabBar.frame.minY > frame.midY
            ? min(frame.maxY, tabBar.frame.minY - 8) : frame.maxY
        return CGRect(x: frame.minX, y: top, width: frame.width, height: max(0, bottom - top))
    }

    private enum HubMissingDirection { case towardTop, towardBottom }

    private func revealHubElement(_ element: XCUIElement, in list: XCUIElement, whole: Bool,
                                  missingDirection: HubMissingDirection, targetedDrag: Bool = false) -> Bool {
        for _ in 0..<10 {
            let viewport = hubViewport(list)
            guard viewport.height > 100, list.frame.height > 0 else { return false }
            let movingUp: Bool
            if element.exists {
                let frame = element.frame
                let horizontalFit = frame.minX >= viewport.minX - 2 && frame.maxX <= viewport.maxX + 2
                let verticalFit = whole ? viewport.contains(frame) : frame.intersection(viewport).height >= 24
                if horizontalFit && verticalFit && (!whole || element.isHittable) { return true }
                movingUp = frame.midY >= viewport.midY
            } else {
                switch missingDirection {
                case .towardTop: movingUp = false
                case .towardBottom: movingUp = true
                }
            }
            let startY = movingUp ? viewport.maxY - 24 : viewport.minY + 24
            var distance = viewport.height - 48
            if targetedDrag, element.exists {
                let frame = element.frame
                let required: CGFloat
                if movingUp {
                    required = (whole ? frame.maxY : frame.minY + 24) - viewport.maxY
                } else {
                    required = viewport.minY - (whole ? frame.minY : frame.maxY - 24)
                }
                distance = min(distance, max(64, required + 16))
            }
            let endY = movingUp ? startY - distance : startY + distance
            let start = list.coordinate(withNormalizedOffset: CGVector(
                dx: 0.5, dy: (startY - list.frame.minY) / list.frame.height
            ))
            let end = list.coordinate(withNormalizedOffset: CGVector(
                dx: 0.5, dy: (endY - list.frame.minY) / list.frame.height
            ))
            if targetedDrag {
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
            } else {
                start.press(forDuration: 0.05, thenDragTo: end)
            }
        }
        return false
    }

    func testConditionTrendAndHeroDetailRoute() throws {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        configuration.additionalArguments += [
            "--ui-visual-condition-components-fixture",
            "-morningBriefingDisabled", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        launchApp(with: configuration)
        navigateToDashboard()

        XCTAssertTrue(
            app.descendants(matching: .any)["dashboard-hero-trend"].firstMatch.waitForExistence(timeout: 10),
            "Today condition trend should have a stable accessibility identifier"
        )
        let weeklyChart = app.descendants(matching: .any)["dashboard-weekly-condition-chart"].firstMatch
        XCTAssertTrue(weeklyChart.waitForExistence(timeout: 5), "Daily history should render the seven-day fallback chart")
        XCTAssertTrue(app.staticTexts["7d"].firstMatch.exists, "Fallback trend should show the seven-day period")
        XCTAssertTrue((weeklyChart.value as? String ?? "").contains("Minimum 66, maximum 100, current 100."),
                      "The chart should use the displayed score of 100, not the stale history score of 84")

        let hero = app.buttons[AXID.dashboardHeroCondition].firstMatch
        XCTAssertTrue(hero.waitForExistence(timeout: 5), "Today hero should be one accessible detail link")
        XCTAssertFalse(app.buttons["dashboard-primary-activity"].exists,
                       "Today hero should not contain a cross-tab Activity action")
        hero.tap()

        XCTAssertTrue(elementExists(AXID.conditionScoreDetailScreen, timeout: 8),
                      "Today hero should open condition score detail")
    }

    func testTodayLogWeightOpensWellnessBodyForm() throws {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        configuration.additionalArguments += ["-morningBriefingDisabled", "YES"]
        launchApp(with: configuration)
        navigateToDashboard()

        let logWeight = app.buttons["dashboard-quick-action-weight"].firstMatch
        XCTAssertTrue(app.scrollToElementIfNeeded("dashboard-quick-actions", maxSwipes: 12), "Today quick actions should be reachable")
        XCTAssertTrue(logWeight.waitForExistence(timeout: 5), "Log Weight quick action should appear")
        logWeight.tap()

        XCTAssertTrue(app.navigationBars["Wellness"].waitForExistence(timeout: 8), "Log Weight should open Wellness")
        XCTAssertTrue(
            app.descendants(matching: .any)[AXID.bodyFormScreen].firstMatch.waitForExistence(timeout: 8),
            "Log Weight should present the body measurement form"
        )
    }

    // MARK: - Tab Navigation Round-Trip

    func testTabNavigationRoundTrip() throws {
        for tab in ["Activity", "Wellness", "Life", "Today"] {
            app.navigateToTab(tab)
            XCTAssertTrue(
                app.navigationBars[tab].waitForExistence(timeout: 5),
                "\(tab) root navigation bar should appear after tab switch"
            )
        }
    }
}

@MainActor
final class DashboardLoadingTests: UITestBaseCase {
    override var additionalLaunchArguments: [String] {
        ["--ui-defer-daily-digest-healthkit", "-morningBriefingDisabled", "YES",
         "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testSkeletonUntilFirstQueryCompletes() {
        assertLoadingSkeleton()
        addScreenshotAttachment(named: "Today T03 loading skeleton")

        resumeAuthorization()

        let skeleton = app.otherElements["dashboard-loading-skeleton"].firstMatch
        let finished = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"),
            object: skeleton
        )
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 15), .completed)
        // Existing HealthKit measurements survive an app reset. The unit tests
        // cover deterministic empty responses; this test checks the launch lifecycle.
        if app.otherElements["dashboard-empty-state"].firstMatch.exists {
            XCTAssertTrue(app.staticTexts["No Measurements Yet"].firstMatch.exists)
        }
        addScreenshotAttachment(named: "Today T03 completed first query")
    }

    func testSkeletonTransitionsToMeasurements() {
        var configuration = launchConfiguration
        configuration.shouldSeedMockData = true
        configuration.scenario = .defaultSeeded
        launchApp(with: configuration)
        assertLoadingSkeleton()
        addScreenshotAttachment(named: "Today T03 loading before measurements")

        resumeAuthorization()

        XCTAssertTrue(app.descendants(matching: .any)["dashboard-hero-condition"].firstMatch.waitForExistence(timeout: 15))
        XCTAssertFalse(app.otherElements["dashboard-loading-skeleton"].firstMatch.exists)
        XCTAssertFalse(app.staticTexts["No Measurements Yet"].firstMatch.exists)
        addScreenshotAttachment(named: "Today T03 loaded measurements")
    }

    private func assertLoadingSkeleton() {
        XCTAssertTrue(app.otherElements["dashboard-loading-skeleton"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["No Measurements Yet"].firstMatch.exists)
    }

    private func resumeAuthorization() {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5))
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5))
    }
}

@MainActor
final class TodayDesignMapCaptureTests: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
    override var additionalLaunchArguments: [String] {
        ["-morningBriefingDisabled", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    func testTodayRootRenders() {
        XCTAssertTrue(app.descendants(matching: .any)["dashboard-hero-condition"].firstMatch.waitForExistence(timeout: 15))
    }

    func testRecoverySleepUsesSeededHistory() {
        XCTAssertTrue(app.scrollToHittableElementIfNeeded("dashboard-recovery-sleep-chart", maxSwipes: 12),
                      "Seven-day sleep bars should be reachable with seeded daily sleep history")
        let chart = app.descendants(matching: .any)["dashboard-recovery-sleep-chart"].firstMatch
        XCTAssertTrue(chart.isHittable)
        let scroll = app.scrollViews["dashboard-root-scroll"].firstMatch
        XCTAssertTrue(scroll.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        let tabBar = app.tabBars.firstMatch
        let navigationBar = app.navigationBars.firstMatch
        func visibleViewport() -> CGRect {
            let top = max(scroll.frame.minY, window.minY,
                          navigationBar.exists ? navigationBar.frame.maxY : window.minY) + 4
            let bottom = min(scroll.frame.maxY, window.maxY,
                             tabBar.exists ? tabBar.frame.minY : window.maxY) - 4
            return CGRect(x: max(scroll.frame.minX, window.minX), y: top,
                          width: min(scroll.frame.maxX, window.maxX) - max(scroll.frame.minX, window.minX),
                          height: max(0, bottom - top))
        }
        for _ in 0..<2 where !visibleViewport().contains(chart.frame) {
            let viewport = visibleViewport()
            let movement = chart.frame.maxY > viewport.maxY
                ? chart.frame.maxY - viewport.maxY + 4
                : chart.frame.minY - viewport.minY - 4
            let distance = min(abs(movement), scroll.frame.height * 0.35)
            let start = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(
                CGVector(dx: 0, dy: movement > 0 ? -distance : distance)
            ))
        }
        XCTAssertTrue(visibleViewport().contains(chart.frame),
                      "The full chart should fit between the navigation bar and tab bar")
        XCTAssertTrue(app.descendants(matching: .any)["dashboard-recovery-sleep-card"].firstMatch.exists,
                      "The history chart should remain inside Recovery & Sleep")
        addScreenshotAttachment(named: "Today Recovery Sleep seven day chart")
    }
}

@MainActor
final class LifeDesignMapCaptureTests: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
    override var initialTabSelectionArgument: String? { "life" }

    func testLifeRootRenders() {
        XCTAssertTrue(app.descendants(matching: .any)["life-hero-progress"].firstMatch.waitForExistence(timeout: 15))
    }
}

@MainActor
final class WellnessDesignMapCaptureTests: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
    override var initialTabSelectionArgument: String? { "wellness" }

    func testWellnessRootRenders() {
        XCTAssertTrue(app.descendants(matching: .any)["wellness-hero-score"].firstMatch.waitForExistence(timeout: 15))
    }
}

@MainActor
final class AppStoreCaptureTests: UITestBaseCase {
    override var shouldSeedMockData: Bool { true }
    override var additionalLaunchArguments: [String] {
        ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR", "-morningBriefingDisabled", "YES"]
    }

    func testCaptureStoreTabs() {
        navigateToDashboard()
        captureTab(AXID.dashboardHeroCondition, name: "store-01-today")

        navigateToActivity()
        captureTab(AXID.activityHeroReadiness, name: "store-02-activity")

        navigateToWellness()
        captureTab(AXID.wellnessHeroScore, name: "store-03-wellness")

        navigateToLife()
        captureTab(AXID.lifeHeroProgress, name: "store-04-life")
    }

    private func captureTab(_ hero: String, name: String) {
        let element = app.descendants(matching: .any)[hero].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 15), "\(name) headline should render")
        XCTAssertTrue(element.isHittable, "\(name) headline should be in the active viewport")
        VisualAudit.capture(name)
        if !VisualAudit.isEnabled { addScreenshotAttachment(named: name) }
    }
}
