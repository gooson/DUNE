import Foundation
import Testing
import UserNotifications
@testable import DUNEWatch

@Suite("Watch workout adjustment notifications")
@MainActor
struct WatchWorkoutAdjustmentNotificationTests {
    private func adjustment(
        from original: WorkoutMenuRoutine,
        to proposed: WorkoutMenuRoutine,
        at date: Date = .now
    ) -> WorkoutPlanAdjustment {
        WorkoutPlanAdjustment(
            id: UUID(), entryID: UUID(), baseRevision: UUID(),
            originalRoutine: original, proposedRoutine: proposed,
            evaluatedAt: date, expiresAt: date.addingTimeInterval(3_600), updatedAt: date
        )
    }

    @Test("Duration proposal shows old and new minutes")
    func durationProposal() {
        let change = adjustment(from: .run60, to: .run40)
        let content = WatchConnectivityManager.workoutAdjustmentNotificationContent(for: change)
        #expect(content.body.contains(WorkoutMenuRoutine.run40.title))
        #expect(content.body.contains("60"))
        #expect(content.body.contains("40"))
        #expect(content.userInfo["workoutPlanAdjustmentID"] as? String == change.id.uuidString)
        #expect(content.sound != nil)
    }

    @Test("Strength proposal shows the total set count before and after")
    func setProposal() {
        let change = adjustment(from: .strength45, to: .lowerBody30)
        let content = WatchConnectivityManager.workoutAdjustmentNotificationContent(for: change)
        #expect(content.body.contains(WorkoutMenuRoutine.lowerBody30.title))
        #expect(content.body.contains("12"))
        #expect(content.body.contains("8"))
    }

    @Test("Routine substitution shows both routine names and durations")
    func substituteProposal() {
        let change = adjustment(from: .run15, to: .walk5)
        let content = WatchConnectivityManager.workoutAdjustmentNotificationContent(for: change)
        #expect(content.body.contains(WorkoutMenuRoutine.run15.title))
        #expect(content.body.contains(WorkoutMenuRoutine.walk5.title))
        #expect(content.body.contains("15"))
        #expect(content.body.contains("5"))
    }

    @Test("Routine substitution phrases rotate with evaluation day and are stable across retries")
    func proposalRotation() {
        let calendar = Calendar.current
        let date = calendar.startOfDay(for: .now)
        let titles = (0..<3).map { offset in
            let evaluatedAt = calendar.date(byAdding: .day, value: offset, to: date)!
            let change = adjustment(from: .run15, to: .walk5, at: evaluatedAt)
            let first = WatchConnectivityManager.workoutAdjustmentNotificationContent(for: change)
            let retry = WatchConnectivityManager.workoutAdjustmentNotificationContent(for: change)
            #expect(first.title == retry.title)
            #expect(first.body == retry.body)
            return first.title
        }
        #expect(Set(titles).count == 3)
    }
}
