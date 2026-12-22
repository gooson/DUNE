import SwiftUI
import Testing
@testable import DUNE

@Suite("NotificationPresentationPlanner standalone")
struct NotificationPresentationPlannerStandaloneTests {

    @Test("sleepDetail route produces openSleepDetailInWellness plan")
    func sleepDetailRoute() {
        let route = NotificationRoute.sleepDetail
        let plan = NotificationPresentationPlanner.plan(for: route, requestID: 1)
        guard case .openSleepDetailInWellness(let requestID) = plan else {
            Issue.record("Expected openSleepDetailInWellness, got \(String(describing: plan))")
            return
        }
        #expect(requestID == 1)
    }

    @Test("workoutDetail route with valid workoutID produces openWorkoutInActivity plan")
    func workoutDetailRoute() throws {
        let route = try #require(NotificationRoute.workoutDetail(workoutID: "w-123"))
        let plan = NotificationPresentationPlanner.plan(for: route, requestID: 2)
        guard case .openWorkoutInActivity(let workoutID) = plan else {
            Issue.record("Expected openWorkoutInActivity, got \(String(describing: plan))")
            return
        }
        #expect(workoutID == "w-123")
    }

    @Test("workoutDetail route with empty workoutID returns nil")
    func workoutDetailEmptyID() {
        let route = NotificationRoute.workoutDetail(workoutID: "")
        #expect(route == nil)
    }

    @Test("competition opens the league in the current tab")
    func competitionRoute() {
        #expect(NotificationPresentationPlanner.plan(for: .competition, requestID: 3) == .openCompetition)
    }

    @Test("notificationHub route produces openNotificationHub plan")
    func notificationHubRoute() {
        let route = NotificationRoute.notificationHub
        let plan = NotificationPresentationPlanner.plan(for: route, requestID: 4)
        #expect(plan == .openNotificationHub)
    }

    @Test("daily digest opens its summary in Today")
    func dailyDigestRoute() {
        let plan = NotificationPresentationPlanner.plan(for: .dailyDigest, requestID: 7)
        #expect(plan == .openDailyDigestInToday(requestID: 7))
    }

    @Test("life checklist opens the Life tab")
    func lifeChecklistRoute() {
        let plan = NotificationPresentationPlanner.plan(for: .lifeChecklist, requestID: 8)
        #expect(plan == .openLifeChecklist)
    }

    @Test("activityPersonalRecords route produces push plan with personalRecords destination")
    func activityPersonalRecordsRoute() throws {
        let route = NotificationRoute.activityPersonalRecords
        let plan = try #require(NotificationPresentationPlanner.plan(for: route, requestID: 5))
        let path = NotificationPresentationPlanner.rootPath(for: plan)
        #expect(path.count == 1)
        guard case .personalRecords(let requestID) = path.first else {
            Issue.record("Expected personalRecords destination")
            return
        }
        #expect(requestID == 5)
    }

    @Test("System badge notification opens the inbox reveal for its stored item")
    func badgeAwardsOpenNotificationHub() {
        let award = WorkoutBadgeAward(activityType: .running, kind: .personalRecord(.fastestPace, value: 282))
        let route = NotificationRoute(destination: .activityPersonalRecords, workoutID: nil, badgeAwards: [award])
        #expect(NotificationPresentationPlanner.plan(for: route, requestID: 5) == .openNotificationHub)
    }

    @Test("postureAssessment route pushes assessment on the current tab")
    func postureAssessmentRoute() {
        let plan = NotificationPresentationPlanner.plan(for: .postureAssessment, requestID: 6)
        #expect(plan == .push(.postureAssessment(requestID: 6)))
    }
}

@Suite("NotificationPresentationPaths standalone")
struct NotificationPresentationPathsStandaloneTests {

    @Test("setPath clears other tabs")
    func setPathClearsOtherTabs() {
        var paths = NotificationPresentationPaths()
        paths.today = makePath(count: 1)
        paths.train = makePath(count: 2)

        paths.setPath([.personalRecords(requestID: 1)], for: .wellness)

        #expect(paths.today.isEmpty)
        #expect(paths.train.isEmpty)
        #expect(!paths.wellness.isEmpty)
    }

    @Test("clearAll except preserves specified tab")
    func clearAllExceptPreservesTab() {
        var paths = NotificationPresentationPaths()
        paths.today = makePath(count: 1)
        paths.train = makePath(count: 1)
        paths.wellness = makePath(count: 1)

        paths.clearAll(except: .train)

        #expect(paths.today.isEmpty)
        #expect(!paths.train.isEmpty)
        #expect(paths.wellness.isEmpty)
    }

    private func makePath(count: Int) -> NavigationPath {
        var path = NavigationPath()
        for i in 0..<count {
            path.append(NotificationPresentationDestination.personalRecords(requestID: i))
        }
        return path
    }
}

@Suite("NotificationPresentationState reducer")
struct NotificationPresentationStateReducerTests {

    @Test("competition appends to the current tab and preserves every existing path", arguments: AppSection.allCases)
    func competitionRouteAppliesState(section: AppSection) {
        var state = makeState(selectedSection: section)
        state.paths.today = makePath(count: 1)
        state.paths.train = makePath(count: 2)
        state.paths.wellness = makePath(count: 3)
        state.paths.life = makePath(count: 4)
        var expected = state.paths
        switch section {
        case .today: expected.today.append(CompetitionDestination.hub)
        case .train: expected.train.append(CompetitionDestination.hub)
        case .wellness: expected.wellness.append(CompetitionDestination.hub)
        case .life: expected.life.append(CompetitionDestination.hub)
        }

        state.apply(NotificationNavigationRequest(itemID: "competition", route: .competition))

        #expect(state.selectedSection == section)
        #expect(state.paths.today == expected.today)
        #expect(state.paths.train == expected.train)
        #expect(state.paths.wellness == expected.wellness)
        #expect(state.paths.life == expected.life)
        #expect(state.notificationPresentationRequestID == 1)
    }

    @Test("notificationHub route selects Today, clears paths, and increments hub signal")
    func notificationHubRouteAppliesState() {
        var state = makeState(selectedSection: .train)
        state.paths.today = makePath(count: 1)
        state.paths.train = makePath(count: 2)
        state.paths.wellness = makePath(count: 1)

        state.apply(NotificationNavigationRequest(itemID: "hub-item", route: .notificationHub))

        #expect(state.selectedSection == .today)
        #expect(state.paths.today.count == 1)
        #expect(state.paths.train.isEmpty)
        #expect(state.paths.wellness.isEmpty)
        #expect(state.paths.life.isEmpty)
        #expect(state.notificationHubSignal == 1)
        #expect(state.notificationRouteSignal == 0)
        #expect(state.notificationPresentationRequestID == 1)
    }

    @Test("daily digest replaces Today navigation with its summary")
    func dailyDigestRouteAppliesState() {
        var state = makeState(selectedSection: .life)
        state.paths.life = makePath(count: 1)

        state.apply(NotificationNavigationRequest(itemID: "digest-item", route: .dailyDigest))

        #expect(state.selectedSection == .today)
        #expect(state.paths.today.count == 1)
        #expect(state.paths.life.isEmpty)
    }

    @Test("Check-in reminder opens its schedule in Today")
    func checkInRouteAppliesState() {
        var state = makeState(selectedSection: .life)
        state.paths.life = makePath(count: 1)
        state.apply(NotificationNavigationRequest(itemID: "check-in", route: .checkIn))

        #expect(state.selectedSection == .today)
        #expect(state.paths.today.count == 1)
        #expect(state.paths.life.isEmpty)
        #expect(state.notificationHubSignal == 1)
        #expect(NotificationPresentationPlanner.plan(for: .checkIn, requestID: 4) == .openCheckInInToday(requestID: 4))
    }

    @Test("life checklist selects Life and reveals the checklist")
    func lifeChecklistRouteAppliesState() {
        var state = makeState(selectedSection: .today)
        state.paths.today = makePath(count: 1)

        state.apply(NotificationNavigationRequest(itemID: "life-item", route: .lifeChecklist))

        #expect(state.selectedSection == .life)
        #expect(state.paths.today.isEmpty)
        #expect(state.paths.life.isEmpty)
        #expect(state.lifeChecklistSignal == 1)
    }

    @Test("a second hub request replaces the selected item and increments its signal")
    func notificationHubRepeatedRequest() {
        var state = makeState(selectedSection: .today)

        state.apply(NotificationNavigationRequest(itemID: "first", route: .notificationHub))
        state.apply(NotificationNavigationRequest(itemID: "second", route: .notificationHub))

        #expect(state.notificationHubSignal == 2)
        #expect(state.paths.today.count == 1)
    }

    @Test("workoutDetail route switches to Train and emits route signal")
    func workoutDetailRouteAppliesState() throws {
        var state = makeState(selectedSection: .today)
        state.paths.today = makePath(count: 1)

        let route = try #require(NotificationRoute.workoutDetail(workoutID: "w-123"))
        state.apply(NotificationNavigationRequest(itemID: "workout-item", route: route))

        #expect(state.selectedSection == .train)
        #expect(state.notificationOpenWorkoutID == "w-123")
        #expect(state.paths.today.isEmpty)
        #expect(state.paths.train.isEmpty)
        #expect(state.notificationRouteSignal == 1)
        #expect(state.notificationHubSignal == 0)
        #expect(state.notificationPresentationRequestID == 1)
    }

    @Test("sleepDetail route switches to Wellness and pushes sleep detail")
    func sleepDetailRouteAppliesState() {
        var state = makeState(selectedSection: .life)
        state.paths.life = makePath(count: 1)

        state.apply(NotificationNavigationRequest(itemID: "sleep-item", route: .sleepDetail))

        #expect(state.selectedSection == .wellness)
        #expect(state.paths.today.isEmpty)
        #expect(state.paths.train.isEmpty)
        #expect(!state.paths.wellness.isEmpty)
        #expect(state.paths.life.isEmpty)
        #expect(state.notificationRouteSignal == 0)
        #expect(state.notificationHubSignal == 0)
        #expect(state.notificationPresentationRequestID == 1)
    }

    @Test("activityPersonalRecords route pushes on the current tab and clears other paths")
    func activityPersonalRecordsRouteAppliesState() {
        var state = makeState(selectedSection: .today)
        state.paths.train = makePath(count: 1)
        state.paths.life = makePath(count: 1)

        state.apply(NotificationNavigationRequest(itemID: "pr-item", route: .activityPersonalRecords))

        #expect(state.selectedSection == .today)
        #expect(!state.paths.today.isEmpty)
        #expect(state.paths.train.isEmpty)
        #expect(state.paths.wellness.isEmpty)
        #expect(state.paths.life.isEmpty)
        #expect(state.notificationRouteSignal == 0)
        #expect(state.notificationHubSignal == 0)
        #expect(state.notificationPresentationRequestID == 1)
    }

    @Test("postureAssessment route keeps the current tab and pushes assessment")
    func postureAssessmentRouteAppliesState() {
        var state = makeState(selectedSection: .today)
        state.apply(NotificationNavigationRequest(itemID: "posture-item", route: .postureAssessment))

        #expect(state.selectedSection == .today)
        #expect(!state.paths.today.isEmpty)
        #expect(state.paths.wellness.isEmpty)
    }

    private func makeState(selectedSection: AppSection) -> NotificationPresentationState {
        NotificationPresentationState(
            selectedSection: selectedSection,
            notificationOpenWorkoutID: nil,
            paths: NotificationPresentationPaths(),
            notificationPresentationRequestID: 0,
            notificationRouteSignal: 0,
            notificationHubSignal: 0,
            lifeChecklistSignal: 0
        )
    }

    private func makePath(count: Int) -> NavigationPath {
        var path = NavigationPath()
        for i in 0..<count {
            path.append(NotificationPresentationDestination.personalRecords(requestID: i))
        }
        return path
    }
}
