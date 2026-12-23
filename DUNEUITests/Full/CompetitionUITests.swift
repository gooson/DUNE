@preconcurrency import XCTest
import UIKit

/// Production Activity navigation with isolated score, ranking and authentication responses.
@MainActor
final class CompetitionUITests: SeededUITestBaseCase {
    override var initialTabSelectionArgument: String? { "train" }

    override var additionalLaunchArguments: [String] {
        let dark = name.contains("FiveKFriendsDark")
        let language: String
        let locale: String
        if name.contains("testIronTotalEnglishTitle") {
            language = "en"
            locale = "en_US"
        } else if name.contains("testIronTotalJapaneseTitle") {
            language = "ja"
            locale = "ja_JP"
        } else {
            language = "ko"
            locale = "ko_KR"
        }
        var arguments = [
            "--competition-fixture", "--ui-disable-animations", "-morningBriefingDisabled", "YES",
            "--ui-test-theme", "desertWarm", "--ui-test-style", dark ? "dark" : "light",
            "-AppleLanguages", "(\(language))", "-AppleLocale", locale
        ]
        if !name.contains("testJoin") && !name.contains("testUnavailable") && !name.contains("testCancelConnection")
            && !name.contains("testCompetitionCopyDisconnected") {
            arguments.append("--competition-connected")
        }
        if name.contains("testEmpty") { arguments.append("--competition-empty") }
        if name.contains("testOffline") { arguments.append("--competition-offline") }
        if name.contains("testUnavailable") { arguments.append("--competition-unavailable") }
        if name.contains("testPublicationDisabled") { arguments.append("--competition-publication-disabled") }
        if name.contains("testCancelConnection") { arguments.append("--competition-connecting") }
        if name.contains("testSavedSessionReconnect") || name.contains("testForgetSavedSessionWhileUnavailable") {
            arguments += ["--competition-reconnect", "--competition-session-persist", "--competition-session-reset"]
        }
        if name.contains("testIronTotalConsentPersists") {
            arguments += ["--competition-iron-unjoined", "--competition-session-persist", "--competition-session-reset"]
        }
        if name.contains("testIronTotalRevocationPersists") {
            arguments += ["--competition-session-persist", "--competition-session-reset"]
        }
        if name.contains("testFriendChallengeSharing") { arguments.append("--competition-no-challenge") }
        if name.contains("testFriendsScopeFailure") { arguments.append("--competition-friends-unavailable") }
        return arguments
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)["competition-" + id].firstMatch
    }

    private func openLeague(connected: Bool = true, captureEntry: Bool = false) {
        navigateToActivity()
        let id = "activity-competition-entry"
        let scroll = app.scrollViews["activity-root-scroll"].firstMatch
        XCTAssertTrue(app.revealFullyVisible(id, in: scroll, maxMoves: 18), "League card not reachable in Activity")
        if captureEntry { capture("A01-competition") }
        app.buttons[id].firstMatch.tap()
        waitForElement(connected ? "competition-event-weekly" : "competition-connect")
    }

    @discardableResult
    private func visible(_ id: String) -> XCUIElement {
        let fullID = "competition-" + id
        let target = waitForElement(fullID)
        if !target.isHittable {
            let scroll = app.scrollViews.containing(.any, identifier: fullID).firstMatch
            XCTAssertTrue(app.revealFullyVisible(fullID, in: scroll), "Unreachable control: \(fullID)")
        }
        XCTAssertTrue(target.isHittable, fullID)
        return target
    }

    private func tap(_ id: String) {
        let fullID = "competition-" + id
        let target = app.buttons[fullID].firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 5), "Missing button: " + fullID)
        let isNavigationRow = ["world", "friends", "previous", "score", "enable", "enable-challenge", "my-rank"].contains(id)
            || id.hasPrefix("rank-")
        if isNavigationRow || !target.isHittable {
            let scroll = app.scrollViews.containing(.button, identifier: fullID).firstMatch
            XCTAssertTrue(app.revealFullyVisible(fullID, in: scroll), "Unreachable button: " + fullID)
        }
        XCTAssertTrue(target.isHittable, id)
        XCTAssertTrue(target.isEnabled, id)
        target.tap()
        switch id {
        case "world", "previous":
            waitForElement("competition-scope-world")
        case "friends":
            waitForElement("competition-scope-friends")
        case "settings", "enable", "enable-challenge":
            waitForElement("competition-disconnect")
        case "score":
            waitForElement("competition-score-summary")
        default:
            break
        }
    }

    private func back(to id: String) {
        let rail = app.buttons["BackButton"].firstMatch
        let back = rail.exists && rail.isHittable ? rail : app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5) && back.isHittable)
        back.tap()
        waitForElement("competition-" + id)
    }

    private func capture(_ name: String) {
        VisualAudit.capture(name)
        addScreenshotAttachment(named: name)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = name + "-AX"
        hierarchy.lifetime = .keepAlways
        add(hierarchy)
    }

    func testCompetitionCopyDisconnected() {
        openLeague(connected: false)
        let description = app.staticTexts["Game Center에 연결해 주간 활동, 5K 타임, 누적 중량을 비교해 보세요."]
        XCTAssertTrue(description.waitForExistence(timeout: 5))
        capture("A24-disconnected")
    }

    func testCompetitionCopyFiveKScore() throws {
        try XCTSkipIf(isPad, "Score details are available on iPhone.")
        openLeague()
        tap("event-five-k")
        let score = visible("score")
        XCTAssertTrue(score.label.contains("가장 빠른 5km 기록"))
        XCTAssertTrue(score.label.contains("23:40"))
        capture("A24-five-k-indoor")
        tap("score")
        let subtitle = app.staticTexts["가장 빠른 5km 기록"]
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5))
        let rules = visible("score-rules")
        XCTAssertTrue(rules.label.contains("완료한 실내·실외 달리기에서 연속 5km의 가장 짧은 경과 시간을 비교해요. 정지 시간도 포함해요. 평균 페이스나 총거리로 추산한 기록은 제외해요."))
        capture("A26-five-k-indoor")
        back(to: "friends")
    }

    func testCompetitionCopyFiveKRanking() {
        openLeague()
        tap("event-five-k")
        tap("friends")
        let ruleText = "완료한 실내·실외 달리기에서 연속 5km의 가장 짧은 경과 시간을 비교해요. 정지 시간도 포함해요. 평균 페이스나 총거리로 추산한 기록은 제외해요."
        let rankingRules = app.staticTexts[ruleText]
        XCTAssertTrue(rankingRules.waitForExistence(timeout: 5))
        let rankingScroll = app.scrollViews.containing(.staticText, identifier: ruleText).firstMatch
        XCTAssertTrue(app.revealFullyVisible(ruleText, in: rankingScroll))
        capture("A25-five-k-indoor-rules")
        tap("my-rank")
        visible("rank-detail")
        let detailRules = app.staticTexts[ruleText]
        XCTAssertTrue(detailRules.waitForExistence(timeout: 5))
        let detailScroll = app.scrollViews.containing(.staticText, identifier: ruleText).firstMatch
        XCTAssertTrue(app.revealFullyVisible(ruleText, in: detailScroll))
        capture("A25-five-k-indoor-rank-detail")
        back(to: "my-rank")
    }

    func testCompetitionCopyFiveKPreviousRanking() {
        openLeague()
        tap("event-five-k")
        tap("previous")
        let ruleText = "완료한 실내·실외 달리기에서 연속 5km의 가장 짧은 경과 시간을 비교해요. 정지 시간도 포함해요. 평균 페이스나 총거리로 추산한 기록은 제외해요."
        let rules = app.staticTexts[ruleText]
        XCTAssertTrue(rules.waitForExistence(timeout: 5))
        let scroll = app.scrollViews.containing(.staticText, identifier: ruleText).firstMatch
        XCTAssertTrue(app.revealFullyVisible(ruleText, in: scroll))
        capture("A28-five-k-indoor-previous")
        back(to: "event-five-k")
    }

    func testIronTotalScoreAndSetDetails() throws {
        try XCTSkipIf(isPad, "Local score details are available on iPhone.")
        openLeague()
        tap("event-iron-total")
        let event = visible("event-iron-total")
        XCTAssertTrue(event.isSelected)
        XCTAssertTrue(event.label.contains("누적 중량"))
        let score = visible("score")
        XCTAssertTrue(score.label.contains("5,600 kg"))
        XCTAssertFalse(element("challenge").exists || element("enable-challenge").exists)
        capture("A25-iron-total")
        tap("score")
        waitForElement("competition-score-summary")
        XCTAssertTrue(visible("iron-count").label.contains("10"))
        capture("A28-iron-total-collapsed")

        let contributions = [(total: "2,400 kg", setFormula: "100 kg × 8", setVolume: "800 kg", setCount: 3),
                             (total: "2,000 kg", setFormula: "50 kg × 10", setVolume: "500 kg", setCount: 4),
                             (total: "1,200 kg", setFormula: "50 kg × 8", setVolume: "400 kg", setCount: 3)]
        for (index, contribution) in contributions.enumerated() {
            let row = visible("iron-contribution-\(index)")
            let firstSetID = "iron-set-\(index)-0"
            XCTAssertTrue(row.label.contains(contribution.total))
            XCTAssertFalse(element(firstSetID).exists)
            XCTAssertTrue(row.isEnabled)
            row.tap()
            let firstSet = visible(firstSetID)
            XCTAssertTrue(firstSet.label.contains(contribution.setFormula))
            XCTAssertTrue(firstSet.label.contains(contribution.setVolume))
            waitForElement("competition-iron-set-\(index)-\(contribution.setCount - 1)")
            if index == 0 { capture("A28-iron-total") }
            visible("iron-contribution-\(index)").tap()
            XCTAssertTrue(element(firstSetID).waitForNonExistence(timeout: 5))
        }
        visible("score-rules")
        back(to: "event-iron-total")
        XCTAssertTrue(element("event-iron-total").isSelected)
    }

    func testIronTotalEnglishTitle() throws {
        try XCTSkipIf(isPad, "Local score details are available on iPhone.")
        openLeague()
        tap("event-iron-total")
        let event = visible("event-iron-total")
        XCTAssertTrue(event.isSelected)
        XCTAssertEqual(event.label, "Iron Total")
        XCTAssertTrue(visible("score").label.contains("5,600 kg"))
        capture("A25-iron-total-en")
    }

    func testIronTotalJapaneseTitle() throws {
        try XCTSkipIf(isPad, "Local score details are available on iPhone.")
        openLeague()
        tap("event-iron-total")
        let event = visible("event-iron-total")
        XCTAssertTrue(event.isSelected)
        XCTAssertEqual(event.label, "累計重量")
        XCTAssertTrue(visible("score").label.contains("5,600 kg"))
        capture("A25-iron-total-ja")
    }

    func testIronTotalWorldAndFriends() {
        openLeague()
        tap("event-iron-total")
        tap("world")
        XCTAssertTrue(visible("scope-world").isSelected)
        let worldRank = visible("my-rank")
        XCTAssertTrue(worldRank.label.contains("5,600 kg"))
        XCTAssertTrue(worldRank.label.contains("3위"))
        capture("A26-iron-total-global")
        tap("rank-1")
        let leader = visible("rank-detail")
        XCTAssertTrue(leader.label.contains("누적 중량"))
        XCTAssertTrue(leader.label.contains("8,260 kg"))
        capture("A27-iron-total-leader")
        back(to: "scope-world")
        tap("scope-friends")
        XCTAssertTrue(visible("scope-friends").isSelected)
        let friendsRank = visible("my-rank")
        XCTAssertTrue(friendsRank.label.contains("5,600 kg"))
        XCTAssertTrue(friendsRank.label.contains("2위"))
        capture("A26-iron-total-friends")
        tap("my-rank")
        let myDetails = visible("rank-detail")
        XCTAssertTrue(myDetails.label.contains("누적 중량"))
        XCTAssertTrue(myDetails.label.contains("5,600 kg"))
        capture("A27-iron-total-my-rank")
        back(to: "scope-friends")
        tap("scope-world")
        XCTAssertTrue(visible("scope-world").isSelected)
        XCTAssertTrue(visible("my-rank").label.contains("3위"))
        back(to: "event-iron-total")
        tap("friends")
        XCTAssertTrue(visible("scope-friends").isSelected)
        XCTAssertTrue(visible("my-rank").label.contains("2위"))
        tap("leaderboard-open")
        visible("error")
    }

    func testIronTotalPrevious() {
        openLeague()
        tap("event-iron-total")
        tap("previous")
        XCTAssertTrue(visible("scope-world").isSelected)
        XCTAssertTrue(visible("my-rank").label.contains("10,500 kg"))
        XCTAssertFalse(element("leaderboard-open").exists)
        capture("A26-iron-total-previous")
        tap("scope-friends")
        XCTAssertTrue(visible("scope-friends").isSelected)
        XCTAssertTrue(visible("my-rank").label.contains("10,500 kg"))
        capture("A26-iron-total-previous-friends")
        tap("my-rank")
        XCTAssertTrue(visible("rank-detail").label.contains("10,500 kg"))
        back(to: "scope-friends")
        tap("scope-world")
        XCTAssertTrue(visible("scope-world").isSelected)
        back(to: "event-iron-total")
        XCTAssertTrue(element("event-iron-total").isSelected)
    }

    func testIronTotalConsentPersists() throws {
        try XCTSkipIf(isPad, "Score sharing is configured on iPhone.")
        openLeague()
        tap("event-iron-total")
        waitForElement("competition-enable")
        XCTAssertTrue(visible("score").label.contains("5,600 kg"))
        waitForElement("competition-world")
        waitForElement("competition-friends")
        waitForElement("competition-previous")
        capture("A25-iron-total-unjoined")
        tap("score")
        XCTAssertTrue(visible("iron-count").label.contains("10"))
        back(to: "event-iron-total")
        tap("world")
        XCTAssertTrue(visible("scope-world").isSelected)
        visible("rank-1")
        XCTAssertFalse(element("my-rank").exists)
        capture("A26-iron-total-unjoined")
        back(to: "event-iron-total")
        tap("enable")
        XCTAssertTrue(visible("opt-weekly").isSelected)
        XCTAssertTrue(visible("opt-five-k").isSelected)
        let option = visible("opt-iron-total")
        XCTAssertTrue(option.isSelected)
        XCTAssertTrue(option.label.contains("누적 중량"))
        XCTAssertTrue(option.label.contains("5,600 kg"))
        XCTAssertFalse(element("save").isEnabled)
        capture("A29-iron-total")
        tap("opt-iron-total")
        XCTAssertFalse(option.isSelected)
        XCTAssertFalse(element("agree").exists)
        XCTAssertFalse(element("save").isEnabled)
        tap("opt-iron-total")
        XCTAssertTrue(option.isSelected)
        XCTAssertFalse(element("save").isEnabled)
        XCTAssertTrue(visible("agree").wait(for: \.isEnabled, toEqual: true, timeout: 5))
        tap("agree")
        XCTAssertTrue(element("agree").isSelected)
        XCTAssertTrue(element("save").isEnabled)
        capture("A30-iron-total")
        tap("save")
        waitForElement("competition-event-weekly")
        tap("event-iron-total")
        XCTAssertTrue(visible("score").label.contains("5,600 kg"))
        visible("world")

        relaunchWithoutReseedingConnection()
        openLeague()
        tap("settings")
        XCTAssertTrue(visible("opt-iron-total").isSelected)
        XCTAssertTrue(visible("opt-weekly").isSelected)
        XCTAssertTrue(visible("opt-five-k").isSelected)
        capture("A29-iron-total-persisted")
    }

    func testIronTotalRevocationPersists() throws {
        try XCTSkipIf(isPad, "Score sharing is configured on iPhone.")
        openLeague()
        tap("event-iron-total")
        visible("world")
        tap("settings")
        XCTAssertTrue(visible("opt-iron-total").isSelected)
        XCTAssertTrue(visible("opt-weekly").isSelected)
        XCTAssertTrue(visible("opt-five-k").isSelected)
        tap("opt-iron-total")
        XCTAssertFalse(element("opt-iron-total").isSelected)
        XCTAssertFalse(element("agree").exists)
        XCTAssertTrue(element("save").isEnabled)
        tap("save")
        waitForElement("competition-event-weekly")
        tap("event-iron-total")
        visible("enable")
        XCTAssertTrue(visible("score").label.contains("5,600 kg"))
        XCTAssertFalse(visible("world").label.contains("3위"))
        XCTAssertFalse(visible("friends").label.contains("2위"))
        visible("previous")

        relaunchWithoutReseedingConnection()
        openLeague()
        tap("event-iron-total")
        XCTAssertFalse(visible("world").label.contains("3위"))
        XCTAssertFalse(visible("friends").label.contains("2위"))
        visible("previous")
        tap("settings")
        XCTAssertTrue(visible("opt-weekly").isSelected)
        XCTAssertTrue(visible("opt-five-k").isSelected)
        XCTAssertFalse(visible("opt-iron-total").isSelected)
        XCTAssertFalse(element("save").isEnabled)
        capture("A29-iron-total-revoked")
    }

    func testEmptyIronTotal() throws {
        try XCTSkipIf(isPad, "Local score details are available on iPhone.")
        openLeague()
        tap("event-iron-total")
        let score = visible("score")
        XCTAssertTrue(score.label.contains("누적 중량"))
        XCTAssertTrue(score.label.contains("—"))
        XCTAssertFalse(score.label.contains("5,600 kg"))
        capture("A25-iron-total-empty")
        tap("score")
        waitForElement("competition-score-summary")
        visible("iron-empty")
        XCTAssertFalse(element("iron-contribution-0").exists)
        capture("A28-iron-total-empty")
        back(to: "event-iron-total")
        tap("world")
        visible("ranking-empty")
        XCTAssertFalse(element("my-rank").exists)
        capture("A26-iron-total-empty")
    }

    func testIronTotalIPadReadOnly() throws {
        try XCTSkipIf(!isPad, "Read-only league uses the iPad layout.")
        openLeague()
        tap("event-iron-total")
        XCTAssertTrue(visible("event-iron-total").isSelected)
        visible("read-only")
        XCTAssertFalse(element("score").exists || element("enable").exists)
        capture("A25-iron-total-read-only")
        tap("world")
        XCTAssertTrue(visible("scope-world").isSelected)
        XCTAssertTrue(visible("my-rank").label.contains("5,600 kg"))
        capture("A26-iron-total-read-only")
        tap("my-rank")
        XCTAssertTrue(visible("rank-detail").label.contains("5,600 kg"))
        back(to: "scope-world")
        back(to: "event-iron-total")
        tap("settings")
        visible("disconnect")
        XCTAssertFalse(element("opt-iron-total").exists || element("save").exists)
        capture("A29-iron-total-read-only")
    }

    func testJoinAndStopSharing() {
        openLeague(connected: false)
        capture("A24-disconnected")
        tap("connect")
        if isPad {
            visible("read-only")
            XCTAssertFalse(element("score").exists || element("challenge").exists)
            tap("settings")
            visible("disconnect")
            XCTAssertFalse(element("opt-weekly").exists || element("save").exists)
            capture("A27-settings")
            tap("disconnect")
            visible("connect")
            return
        }
        XCTAssertFalse(visible("opt-weekly").isSelected)
        XCTAssertFalse(visible("opt-five-k").isSelected)
        XCTAssertFalse(element("opt-challenge").exists)
        XCTAssertFalse(waitForElement("competition-save").isEnabled)
        XCTAssertFalse(element("agree").exists)
        capture("A27-consent")
        tap("opt-weekly")
        XCTAssertTrue(element("opt-weekly").isSelected)
        XCTAssertFalse(visible("opt-challenge").isSelected)
        XCTAssertFalse(element("save").isEnabled)
        visible("disclosure")
        tap("agree")
        XCTAssertTrue(element("save").isEnabled)
        tap("opt-five-k")
        XCTAssertFalse(element("agree").isSelected)
        XCTAssertFalse(element("save").isEnabled)
        tap("agree")
        capture("A27-agreed")
        tap("save")
        visible("event-weekly")
        visible("enable-challenge")
        XCTAssertFalse(element("challenge").exists)
        tap("settings")
        XCTAssertTrue(visible("opt-weekly").isSelected)
        XCTAssertTrue(visible("opt-five-k").isSelected)
        capture("A27-settings")
        tap("opt-weekly")
        XCTAssertFalse(element("opt-challenge").exists)
        tap("opt-five-k")
        XCTAssertFalse(element("agree").exists)
        tap("save")
        XCTAssertFalse(visible("opt-weekly").isSelected)
        XCTAssertFalse(visible("opt-five-k").isSelected)
        XCTAssertFalse(element("world").exists)
        tap("later")
        waitForElement("activity-competition-entry")
        openLeague(connected: false)
        tap("connect")
        XCTAssertFalse(visible("opt-weekly").isSelected)
        XCTAssertFalse(visible("opt-five-k").isSelected)
    }

    func testJoinSingleEvent() throws {
        try XCTSkipIf(isPad, "Scores are published on iPhone.")
        openLeague(connected: false)
        tap("connect")
        tap("opt-weekly")
        tap("agree")
        tap("save")
        visible("event-weekly")
        tap("event-five-k")
        XCTAssertFalse(element("world").exists)
        tap("enable")
        XCTAssertTrue(visible("opt-weekly").isSelected)
        XCTAssertFalse(visible("opt-five-k").isSelected)
        tap("opt-five-k")
        XCTAssertFalse(element("save").isEnabled)
        tap("agree")
        tap("save")
        visible("world")
        tap("settings")
        XCTAssertTrue(visible("opt-five-k").isSelected)
        tap("opt-weekly")
        XCTAssertFalse(element("agree").exists)
        tap("save")
        visible("world")
        tap("settings")
        XCTAssertFalse(visible("opt-weekly").isSelected)
        XCTAssertTrue(visible("opt-five-k").isSelected)
    }

    func testPublicationDisabled() throws {
        try XCTSkipIf(isPad, "iPad uses the read-only league.")
        openLeague()
        visible("publication-disabled")
        visible("score")
        XCTAssertFalse(element("challenge").exists || element("enable-challenge").exists || element("save").exists)
        capture("A24-publication-disabled")
        tap("world")
        visible("scope-world")
        tap("rank-1")
        visible("rank-detail")
        back(to: "scope-world")
        back(to: "settings")
        tap("settings")
        visible("publication-disabled")
        XCTAssertFalse(element("opt-weekly").exists || element("save").exists)
        tap("disconnect")
        visible("connect")
    }

    func testCancelConnection() {
        openLeague(connected: false)
        tap("connect")
        visible("cancel")
        capture("A24-connecting")
        tap("cancel")
        visible("connect")
        XCTAssertFalse(element("opt-weekly").exists || element("world").exists)
    }

    func testSavedSessionReconnect() {
        openLeague(connected: false)
        visible("unavailable")
        visible(isPad ? "forget-connection" : "revoke")
        capture("A24-saved-connection-unavailable")
        tap("connect")
        visible("cancel")
        tap("cancel")
        visible("connect")
        visible(isPad ? "forget-connection" : "revoke")
        capture("A24-saved-connection-cancelled")
        tap("connect")
        visible("event-weekly")
        if isPad { visible("read-only") }
        capture("A24-saved-connection-restored")
        tap("settings")
        if isPad {
            XCTAssertFalse(element("opt-weekly").exists || element("save").exists)
        } else {
            XCTAssertTrue(visible("opt-weekly").isSelected)
            XCTAssertTrue(visible("opt-five-k").isSelected)
            XCTAssertTrue(visible("opt-challenge").isSelected)
        }
        capture("A27-saved-connection-restored")
        relaunchWithoutReseedingConnection()
        openLeague()
        if isPad { visible("read-only") }
        tap("settings")
        if !isPad {
            XCTAssertTrue(visible("opt-weekly").isSelected)
            XCTAssertTrue(visible("opt-five-k").isSelected)
            XCTAssertTrue(visible("opt-challenge").isSelected)
        }
        capture("A27-saved-connection-relaunched")
        tap("disconnect")
        visible("connect")
        XCTAssertFalse(element("revoke").exists)
        XCTAssertFalse(element("forget-connection").exists)
        relaunchWithoutReseedingConnection()
        openLeague(connected: false)
        XCTAssertFalse(element("revoke").exists || element("forget-connection").exists)
        XCTAssertFalse(element("event-weekly").exists)
    }

    func testForgetSavedSessionWhileUnavailable() {
        openLeague(connected: false)
        visible("unavailable")
        tap(isPad ? "forget-connection" : "revoke")
        visible("connect")
        XCTAssertFalse(element("revoke").exists || element("forget-connection").exists)
        capture("A24-saved-connection-forgotten")
        relaunchWithoutReseedingConnection()
        openLeague(connected: false)
        XCTAssertFalse(element("revoke").exists || element("forget-connection").exists)
        XCTAssertFalse(element("event-weekly").exists)
    }

    private func relaunchWithoutReseedingConnection() {
        var relaunch = launchConfiguration
        relaunch.resetState = false
        relaunch.additionalArguments.removeAll {
            ["--competition-connected", "--competition-reconnect", "--competition-session-reset"].contains($0)
        }
        launchApp(with: relaunch)
    }

    func testWeeklyStandings() {
        openLeague(captureEntry: true)
        XCTAssertTrue(visible("event-weekly").isSelected)
        capture("A24-hub")
        if !isPad {
            tap("score")
            waitForElement("competition-score-summary")
            capture("A26-score")
            XCTAssertTrue(visible("score-rules").label.contains("700"))
            back(to: "world")
        }
        tap("world")
        XCTAssertTrue(visible("scope-world").isSelected)
        XCTAssertTrue(visible("my-rank").label.contains("440"))
        capture("A25-world")
        tap("scope-friends")
        XCTAssertTrue(element("scope-friends").isSelected)
        waitForElement("competition-rank-4")
        capture("A25-friends")
        tap("scope-world")
        waitForElement("competition-rank-7")
        tap("rank-1")
        XCTAssertTrue(visible("rank-detail").label.contains("580"))
        capture("A25-leader")
        back(to: "my-rank")
        tap("my-rank")
        XCTAssertTrue(visible("rank-detail").label.contains("440"))
    }

    func testFiveKFriendsDark() {
        openLeague()
        tap("event-five-k")
        XCTAssertTrue(element("event-five-k").isSelected)
        XCTAssertFalse(element("challenge").exists)
        capture("A24-five-k-dark")
        if !isPad {
            tap("score")
            waitForElement("competition-score-summary")
            visible("score-rules")
            capture("A26-five-k-dark")
            back(to: "friends")
        }
        tap("friends")
        XCTAssertTrue(visible("scope-friends").isSelected)
        XCTAssertTrue(visible("my-rank").label.contains("23:40"))
        capture("A25-five-k-dark")
        visible("ranking-updated")
        tap("leaderboard-open")
        visible("error")
        back(to: "event-weekly")
        tap("event-weekly")
        XCTAssertTrue(element("event-weekly").isSelected)
    }

    func testFriendsScopeFailureKeepsWorldRanking() {
        openLeague()
        tap("event-five-k")
        tap("world")
        visible("my-rank")
        visible("ranking-updated")
        XCTAssertFalse(element("error").exists)
        capture("A26-five-k-world-friends-unavailable")
        tap("scope-friends")
        visible("error")
        XCTAssertFalse(element("my-rank").exists)
        capture("A26-five-k-friends-unavailable")
        tap("scope-world")
        visible("my-rank")
        XCTAssertFalse(element("error").exists)
    }

    func testPreviousResults() {
        openLeague()
        tap("previous")
        XCTAssertTrue(visible("my-rank").label.contains("410"))
        XCTAssertFalse(element("leaderboard-open").exists)
        capture("A28-previous")
        tap("scope-friends")
        XCTAssertTrue(element("scope-friends").isSelected)
        waitForElement("competition-rank-4")
    }

    func testFriendChallengeSharing() throws {
        try XCTSkipIf(isPad, "Challenge sharing is configured on iPhone.")
        openLeague()
        XCTAssertFalse(element("challenge").exists)
        visible("enable-challenge")
        capture("A24-challenge-opt-in")
        tap("enable-challenge")
        XCTAssertTrue(visible("opt-weekly").isSelected)
        let option = visible("opt-challenge")
        XCTAssertFalse(option.isSelected)
        XCTAssertTrue(option.label.contains("최고 점수"))
        XCTAssertFalse(element("save").isEnabled)
        capture("A27-challenge-off")
        tap("opt-challenge")
        XCTAssertTrue(option.isSelected)
        XCTAssertFalse(element("save").isEnabled)
        tap("agree")
        XCTAssertTrue(element("save").isEnabled)
        tap("save")
        XCTAssertTrue(visible("challenge").wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertFalse(element("enable-challenge").exists)
        tap("settings")
        XCTAssertTrue(visible("opt-challenge").isSelected)
        capture("A27-challenge-on")
        tap("opt-challenge")
        XCTAssertTrue(element("opt-weekly").isSelected)
        XCTAssertFalse(element("agree").exists)
        tap("save")
        visible("enable-challenge")
        XCTAssertFalse(element("challenge").exists)
        tap("enable-challenge")
        XCTAssertFalse(visible("opt-challenge").isSelected)
        XCTAssertTrue(element("opt-weekly").isSelected)
        tap("opt-challenge")
        tap("opt-weekly")
        XCTAssertFalse(element("opt-challenge").exists)
        tap("opt-weekly")
        XCTAssertFalse(visible("opt-challenge").isSelected)
        XCTAssertFalse(element("save").isEnabled)
        tap("opt-challenge")
        tap("agree")
        tap("save")
        let restored = visible("challenge")
        XCTAssertTrue(restored.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        XCTAssertTrue(restored.label.contains("Game Center에서 친구를 초대"))
        XCTAssertFalse(element("enable-challenge").exists || element("error").exists)
    }

    func testSystemActionsAndBadges() {
        openLeague()
        if !isPad {
            tap("challenge")
            visible("error")
            capture("A24-challenge-unavailable")
        }
        tap("refresh")
        XCTAssertTrue(element("error").waitForNonExistence(timeout: 5))
        tap("game-center")
        visible("error")
        tap("badges")
        waitForElement("seasonal-mission-hub")
        back(to: "settings")
        tap("settings")
        tap("disconnect")
        visible("connect")
        XCTAssertFalse(element("world").exists)
    }

    func testEmpty() {
        openLeague()
        if !isPad {
            visible("empty")
            capture("A24-empty")
            let challenge = waitForElement("competition-challenge")
            XCTAssertFalse(challenge.isEnabled)
            XCTAssertTrue(challenge.label.contains("아직 점수가 없어요"))
        }
        tap("world")
        visible("ranking-empty")
        XCTAssertFalse(element("my-rank").exists)
        capture("A25-empty")
    }

    func testOffline() {
        openLeague()
        visible("offline")
        capture("A24-offline")
        if !isPad {
            let challenge = waitForElement("competition-challenge")
            XCTAssertFalse(challenge.isEnabled)
            XCTAssertTrue(challenge.label.contains("점수가 동기화되면"))
        }
        tap("refresh")
        visible("offline")
        tap("world")
        visible("offline")
        XCTAssertFalse(element("ranking-empty").exists)
        XCTAssertFalse(element("my-rank").exists)
    }

    func testUnavailable() {
        openLeague(connected: false)
        tap("connect")
        visible("unavailable")
        XCTAssertFalse(element("opt-weekly").exists || element("world").exists)
        capture("A24-unavailable")
    }
}
