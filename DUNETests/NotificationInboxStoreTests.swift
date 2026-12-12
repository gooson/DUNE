import Foundation
import Testing
@testable import DUNE

@Suite("NotificationInboxStore")
struct NotificationInboxStoreTests {
    @Test("UI reads remain available while persistence is blocked")
    func readsDoNotWaitForPersistence() async {
        let defaults = UserDefaults(suiteName: "InboxBlocked.\(UUID().uuidString)")!
        let persistence = DispatchQueue(label: "test.inbox.persistence.blocked")
        let store = NotificationInboxStore(defaults: defaults, persistenceQueue: persistence)
        persistence.suspend()
        let item = store.append(insight: sampleInsight(workoutID: "blocked"))
        await MainActor.run {
            #expect(store.unreadCount() == 1)
            #expect(store.item(withID: item.id)?.id == item.id)
            _ = store.markRead(id: item.id)
            #expect(store.unreadCount() == 0)
        }
        persistence.resume()
        await withCheckedContinuation { continuation in
            persistence.async { continuation.resume() }
        }
        let reloaded = NotificationInboxStore(defaults: defaults)
        #expect(reloaded.item(withID: item.id)?.isRead == true)
    }

    @Test("Persistence preserves append, deleteAll, and subsequent append ordering")
    func persistenceOrdering() async {
        let defaults = UserDefaults(suiteName: "InboxOrdering.\(UUID().uuidString)")!
        let persistence = DispatchQueue(label: "test.inbox.persistence.ordering")
        let store = NotificationInboxStore(defaults: defaults, persistenceQueue: persistence)
        _ = store.append(insight: sampleInsight(workoutID: "old"))
        store.deleteAll()
        let retained = store.append(insight: sampleInsight(workoutID: "new"))
        await withCheckedContinuation { continuation in
            persistence.async { continuation.resume() }
        }
        let reloaded = NotificationInboxStore(defaults: defaults)
        #expect(reloaded.items().map(\.id) == [retained.id])
    }

    @Test("append stores unread item and keeps latest-first ordering")
    func appendAndSortLatestFirst() {
        let store = makeStore()
        let older = HealthInsight(
            type: .workoutPR,
            title: "Older",
            body: "first",
            severity: .celebration,
            date: Date(timeIntervalSince1970: 10),
            route: .workoutDetail(workoutID: "workout-1")
        )
        let newer = HealthInsight(
            type: .workoutPR,
            title: "Newer",
            body: "second",
            severity: .celebration,
            date: Date(timeIntervalSince1970: 20),
            route: .workoutDetail(workoutID: "workout-2")
        )

        _ = store.append(insight: older)
        _ = store.append(insight: newer)

        let items = store.items()
        #expect(items.count == 2)
        #expect(items[0].title == "Newer")
        #expect(items[1].title == "Older")
        #expect(items.allSatisfy { !$0.isRead })
    }

    @Test("markRead marks only the target item")
    func markRead() {
        let store = makeStore()
        let first = store.append(insight: sampleInsight(workoutID: "a"))
        let second = store.append(insight: sampleInsight(workoutID: "b"))

        _ = store.markRead(id: first.id)

        let itemsByID = Dictionary(uniqueKeysWithValues: store.items().map { ($0.id, $0) })
        #expect(itemsByID[first.id]?.isRead == true)
        #expect(itemsByID[second.id]?.isRead == false)
        #expect(store.unreadCount() == 1)
    }

    @Test("markAllRead marks every unread item")
    func markAllRead() {
        let store = makeStore()
        _ = store.append(insight: sampleInsight(workoutID: "x"))
        _ = store.append(insight: sampleInsight(workoutID: "y"))

        store.markAllRead()

        let items = store.items()
        #expect(items.count == 2)
        #expect(items.allSatisfy { $0.isRead })
        #expect(store.unreadCount() == 0)
    }

    @Test("markUnread restores unread state and clears openedAt")
    func markUnread() {
        let store = makeStore()
        let item = store.append(insight: sampleInsight(workoutID: "x"))

        _ = store.markRead(id: item.id, openedAt: Date(timeIntervalSince1970: 100))
        let unread = store.markUnread(id: item.id)

        #expect(unread?.isRead == false)
        #expect(unread?.openedAt == nil)
        #expect(store.unreadCount() == 1)
    }

    @Test("delete removes only matching item")
    func deleteOne() {
        let store = makeStore()
        let first = store.append(insight: sampleInsight(workoutID: "a"))
        let second = store.append(insight: sampleInsight(workoutID: "b"))

        let removed = store.delete(id: first.id)
        let items = store.items()

        #expect(removed?.id == first.id)
        #expect(items.count == 1)
        #expect(items.first?.id == second.id)
    }

    @Test("deleteAll clears inbox")
    func deleteAll() {
        let store = makeStore()
        _ = store.append(insight: sampleInsight(workoutID: "x"))
        _ = store.append(insight: sampleInsight(workoutID: "y"))

        store.deleteAll()

        #expect(store.items().isEmpty)
        #expect(store.unreadCount() == 0)
    }

    @Test("Badge values survive inbox persistence")
    func badgeAwardsPersistLocally() async {
        let suite = "InboxBadgeAwards.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let persistence = DispatchQueue(label: "test.inbox.badge.persistence")
        let store = NotificationInboxStore(defaults: defaults, persistenceQueue: persistence)
        let awards = [WorkoutBadgeAward(activityType: .running, kind: .personalRecord(.fastestPace, value: 282))]
        let route = NotificationRoute(destination: .activityPersonalRecords, workoutID: nil, badgeAwards: awards)
        let item = store.append(insight: .init(
            type: .workoutPR, title: "Badge", body: "Award", severity: .celebration, route: route
        ))
        await withCheckedContinuation { continuation in
            persistence.async { continuation.resume() }
        }

        let reloaded = NotificationInboxStore(defaults: defaults)
        #expect(reloaded.item(withID: item.id)?.route?.badgeAwards == awards)
    }

    @Test("Personal-record routes encoded before badge metadata still decode")
    func legacyPersonalRecordsRouteDecodes() throws {
        let legacy = Data(#"{"destination":"activityPersonalRecords"}"#.utf8)
        let route = try JSONDecoder().decode(NotificationRoute.self, from: legacy)
        #expect(route == .activityPersonalRecords)
    }

    @Test("Unread inbox history survives an unsupported badge payload")
    func invalidAwardDoesNotDiscardInbox() throws {
        let suite = "InboxInvalidBadgeAwards.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let payload = Data("""
        [
          {"id":"badge","insightType":"workoutPR","title":"Badge","body":"Award","createdAt":0,
           "isRead":false,"route":{"destination":"activityPersonalRecords","badgeAwards":[{}]},
           "source":"localNotification"},
          {"id":"sleep","insightType":"sleepComplete","title":"Sleep","body":"Sleep","createdAt":1,
           "isRead":false,"source":"localNotification"}
        ]
        """.utf8)
        let bundleID = Bundle.main.bundleIdentifier ?? "com.dailve"
        defaults.set(payload, forKey: "\(bundleID).notificationInbox.items")

        let inbox = NotificationInboxStore(defaults: defaults)
        #expect(inbox.unreadCount() == 2)
        #expect(inbox.item(withID: "badge")?.route == .activityPersonalRecords)
        #expect(inbox.item(withID: "sleep")?.insightType == .sleepComplete)
    }

    @Test("An out-of-range milestone has no displayable award")
    func invalidMilestoneValueIsIgnored() throws {
        let malformed = WorkoutBadgeAward(
            activityType: .running,
            kind: .milestone(.init(metric: .stepCount, tier: 1, threshold: 1e100, achievedValue: 1e100))
        )
        let rawAwards = String(decoding: try JSONEncoder().encode([malformed]), as: UTF8.self)
        let payload = Data("""
        {"destination":"activityPersonalRecords","badgeAwards":\(rawAwards)}
        """.utf8)
        let route = try JSONDecoder().decode(NotificationRoute.self, from: payload)
        #expect(route == .activityPersonalRecords)
    }

    private func makeStore() -> NotificationInboxStore {
        let suiteName = "NotificationInboxStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName) ?? .standard
        defaults.removePersistentDomain(forName: suiteName)
        return NotificationInboxStore(defaults: defaults)
    }

    private func sampleInsight(workoutID: String) -> HealthInsight {
        HealthInsight(
            type: .workoutPR,
            title: "PR",
            body: "body",
            severity: .celebration,
            date: Date(),
            route: .workoutDetail(workoutID: workoutID)
        )
    }
}
