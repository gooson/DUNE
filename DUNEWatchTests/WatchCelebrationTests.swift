import Testing
import UserNotifications
@testable import DUNEWatch

@Suite("Watch celebration")
struct WatchCelebrationTests {
    private func snapshot() -> CelebrationSnapshot {
        .init(id: "steps-1", occurredAt: Date(timeIntervalSince1970: 1_766_000_000), kind: .steps,
              title: "Step goal", metrics: [.init(label: "Steps", value: 10_642, unit: .steps,
                                                   reference: 10_000, referenceKind: .goal)])
    }

    @Test func categoryRequiresPayload() {
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = "stepGoal"
        content.userInfo = [CelebrationSnapshot.userInfoKey: snapshot().encoded()!.base64EncodedString()]
        #expect(WatchCelebrationCategory.snapshot(from: content) == snapshot())
        content.categoryIdentifier = "sleepAnomaly"
        #expect(WatchCelebrationCategory.snapshot(from: content) == nil)
        content.categoryIdentifier = "workoutPR"
        #expect(WatchCelebrationCategory.snapshot(from: content) == nil)
        content.categoryIdentifier = "stepGoal"
        content.userInfo = [:]
        #expect(WatchCelebrationCategory.snapshot(from: content) == nil)
    }

    @Test func foregroundCelebrationShowsBannerAndPreservesOtherBehavior() {
        let content = UNMutableNotificationContent()
        content.categoryIdentifier = "stepGoal"
        content.userInfo = [CelebrationSnapshot.userInfoKey: snapshot().encoded()!.base64EncodedString()]
        #expect(WatchPlanNotificationDelegate.foregroundOptions(for: content) == [.banner, .sound])
        content.userInfo = [:]
        #expect(WatchPlanNotificationDelegate.foregroundOptions(for: content).isEmpty)
        content.userInfo = ["workoutPlanAdjustmentID": UUID().uuidString]
        #expect(WatchPlanNotificationDelegate.foregroundOptions(for: content) == [.banner, .sound])
    }

    @MainActor @Test func queueConsumesOnlyOnce() {
        let queue = WatchCelebrationNavigation()
        queue.enqueue(snapshot())
        queue.enqueue(snapshot())
        #expect(queue.pending == snapshot())
        #expect(queue.consume() == snapshot())
        #expect(queue.consume() == nil)
    }
}
