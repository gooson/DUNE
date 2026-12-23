import Foundation
import Testing
import UserNotifications
@testable import DUNE

private actor CelebrationSubmissionProbe {
    private(set) var identifiers: [String] = []
    private(set) var attachmentCounts: [Int] = []
    private var failuresRemaining: Int
    init(failures: Int = 1) { failuresRemaining = failures }
    func submit(identifier: String, attachmentCount: Int = 0) throws {
        identifiers.append(identifier)
        attachmentCounts.append(attachmentCount)
        if failuresRemaining > 0 {
            failuresRemaining -= 1
            throw CocoaError(.fileWriteUnknown)
        }
    }
}

@Suite("CelebrationSnapshot")
struct CelebrationSnapshotTests {
    private func snapshot(value: Double = 12_345, kind: CelebrationSnapshot.Kind = .steps,
                          title: String = "Goal reached", metrics: [CelebrationSnapshot.Metric]? = nil) -> CelebrationSnapshot {
        .init(id: "event-1", occurredAt: Date(timeIntervalSince1970: 1_800_000_000), kind: kind,
              title: title, metrics: metrics ?? [.init(label: "Steps", value: value, unit: .steps,
                                                     reference: 10_000, referenceKind: .goal)])
    }

    @Test("Round trips structured payload as Data and JSON-safe Base64")
    func roundTrip() throws {
        let original = snapshot()
        let data = try #require(original.encoded())
        #expect(CelebrationSnapshot.decode(userInfo: [CelebrationSnapshot.userInfoKey: data]) == original)
        #expect(CelebrationSnapshot.decode(userInfo: [CelebrationSnapshot.userInfoKey: data.base64EncodedString()]) == original)
    }

    @Test("Rejects nonfinite, negative and out-of-range numbers", arguments: [Double.nan, .infinity, -.infinity, -1, 200_001])
    func invalidNumbers(value: Double) {
        #expect(snapshot(value: value).encoded() == nil)
    }

    @Test("Unsupported versions and malformed payloads fall back")
    func malformed() throws {
        let data = try #require(snapshot().encoded())
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["version"] = 999
        let newer = try JSONSerialization.data(withJSONObject: object)
        #expect(CelebrationSnapshot.decode(userInfo: [CelebrationSnapshot.userInfoKey: newer]) == nil)
        #expect(CelebrationSnapshot.decode(userInfo: [:]) == nil)
        #expect(CelebrationSnapshot.decode(userInfo: [CelebrationSnapshot.userInfoKey: "not base64"]) == nil)
        #expect(CelebrationSnapshot.decode(userInfo: [CelebrationSnapshot.userInfoKey: Data(repeating: 0, count: 8_193)]) == nil)
    }

    @Test("Bounds text and metric count, requires complete comparison metadata")
    func bounds() {
        #expect(snapshot(title: String(repeating: "x", count: 201)).encoded() == nil)
        let metric = CelebrationSnapshot.Metric(label: "Steps", value: 10_000, unit: .steps)
        #expect(snapshot(metrics: Array(repeating: metric, count: 7)).encoded() == nil)
        #expect(snapshot(metrics: [.init(label: "Steps", value: 10_000, unit: .steps, reference: 10_000)]).encoded() == nil)
        #expect(snapshot(metrics: [.init(label: "Steps", value: 10_000, unit: .steps, reference: 0, referenceKind: .goal)]).encoded() == nil)
        #expect(snapshot(metrics: []).encoded() == nil)
        #expect(snapshot(kind: .badge, metrics: []).encoded() != nil)
    }

    @Test("Goals cannot be represented as completed with a missing or unmet target")
    func goalSemantics() {
        let steps = CelebrationSnapshot.Metric(label: "Steps", value: 10_000, unit: .steps, reference: 10_000, referenceKind: .goal)
        let water = CelebrationSnapshot.Metric(label: "Water", value: 2_100, unit: .milliliters, reference: 2_000, referenceKind: .goal)
        #expect(snapshot(value: 9_999).encoded() == nil)
        #expect(snapshot(kind: .goals, metrics: [steps]).encoded() == nil)
        #expect(snapshot(kind: .goals, metrics: [steps, water]).encoded() != nil)
        #expect(snapshot(kind: .steps, metrics: [water]).encoded() == nil)
    }

    @Test("Inbox preserves legacy routes when optional snapshot is malformed")
    func inboxCompatibility() throws {
        let item = NotificationInboxItem(id: "item", insightType: .workoutPR, title: "PR", body: "Run",
                                         createdAt: Date(), isRead: false, openedAt: nil,
                                         route: .workoutDetail(workoutID: "workout"), source: .localNotification)
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(item)) as? [String: Any])
        object["celebration"] = ["version": 999]
        let decoded = try JSONDecoder().decode(NotificationInboxItem.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(decoded.route == item.route)
        #expect(decoded.celebration == nil)
        object.removeValue(forKey: "celebration")
        let legacy = try JSONDecoder().decode(NotificationInboxItem.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(legacy == item)
    }

    @Test("Non-routed goal notifications carry snapshots without changing read semantics")
    func inboxPayload() throws {
        let defaults = try #require(UserDefaults(suiteName: "CelebrationSnapshotTests.\(UUID().uuidString)"))
        let store = NotificationInboxStore(defaults: defaults)
        let manager = NotificationInboxManager(store: store, badgeUpdater: { _ in })
        let achievement = snapshot()
        let item = manager.recordSentInsight(.init(type: .stepGoal, title: "Goal", body: "Steps", severity: .celebration,
                                                  celebration: achievement))
        #expect(item.celebration == achievement)
        #expect(CelebrationSnapshot.decode(userInfo: manager.notificationUserInfo(for: item)) == achievement)
        #expect(store.unreadCount() == 1)
        _ = manager.openLocally(itemID: item.id)
        #expect(store.unreadCount() == 0)
    }

    @Test("Transient notification submission retries the same ID without duplicating inbox history")
    func submissionRetry() async throws {
        let defaults = try #require(UserDefaults(suiteName: "CelebrationRetryTests.\(UUID().uuidString)"))
        let inbox = NotificationInboxManager(store: NotificationInboxStore(defaults: defaults), badgeUpdater: { _ in })
        let probe = CelebrationSubmissionProbe()
        let service = NotificationServiceImpl(inboxManager: inbox, authorizationCheck: { true },
                                              submit: { try await probe.submit(identifier: $0.identifier, attachmentCount: $0.content.attachments.count) })
        await service.send(.init(type: .stepGoal, title: "Goal", body: "Steps", severity: .celebration,
                                 celebration: snapshot()))
        let identifiers = await probe.identifiers
        #expect(identifiers.count == 2)
        #expect(Set(identifiers).count == 1)
        #expect(await probe.attachmentCounts == [1, 0])
        #expect(inbox.items().count == 1)
    }
    @Test("Two failed daily submissions remove failed history and allow a clean retry")
    func dailySubmissionFailure() async throws {
        let defaults = try #require(UserDefaults(suiteName: "CelebrationFailureTests.\(UUID().uuidString)"))
        let inbox = NotificationInboxManager(store: NotificationInboxStore(defaults: defaults), badgeUpdater: { _ in })
        let probe = CelebrationSubmissionProbe(failures: 2)
        let service = NotificationServiceImpl(inboxManager: inbox, authorizationCheck: { true },
                                              submit: { try await probe.submit(identifier: $0.identifier, attachmentCount: $0.content.attachments.count) })
        let insight = HealthInsight(type: .stepGoal, title: "Goal", body: "Steps", severity: .celebration,
                                    celebration: snapshot())
        #expect(await service.sendDailyGoal(insight) == false)
        let failedIDs = await probe.identifiers
        #expect(failedIDs.count == 2)
        #expect(Set(failedIDs).count == 1)
        #expect(inbox.items().isEmpty)
        #expect(await service.sendDailyGoal(insight))
        let submittedIDs = await probe.identifiers
        #expect(submittedIDs.count == 3)
        #expect(inbox.items().count == 1)
        #expect(inbox.items().first?.id == submittedIDs.last)
    }

}
