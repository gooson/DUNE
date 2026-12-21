import Foundation
import Testing
@testable import DUNE

@Suite("Workout review requests")
@MainActor
struct WorkoutReviewRequesterTests {
    @Test("Third completed session is eligible and a request is consumed once per version")
    func thresholdAndVersion() throws {
        let suite = "WorkoutReview-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let policy = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0")
        #expect(!policy.isEligible)
        #expect(!policy.recordCompletedSession())
        #expect(!policy.recordCompletedSession())
        #expect(!policy.claimRequest())
        #expect(policy.recordCompletedSession())
        let reopened = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0")
        #expect(reopened.isEligible)
        #expect(reopened.claimRequest())
        #expect(!policy.claimRequest())
        #expect(!policy.recordCompletedSession())
        let upgrade = WorkoutReviewPolicy(defaults: defaults, version: "1.4.0")
        #expect(upgrade.isEligible)
        #expect(upgrade.claimRequest())
        #expect(!upgrade.claimRequest())
    }

    @Test("Duplicate callbacks and cancelled workouts do not advance the session count")
    func outerSessionDeduplication() throws {
        let suite = "WorkoutReview-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let policy = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0")
        let requester = WorkoutReviewRequester(policy: policy, enabled: true)
        let flow = WorkoutReviewFlow(requester: requester)
        flow.didDismiss() // No successful save.
        flow.recordCompletion()
        flow.recordCompletion()
        flow.recordCompletion()
        #expect(!policy.isEligible)
        flow.didDismiss()
        flow.recordCompletion()
        #expect(!policy.isEligible)
        flow.didDismiss()
        flow.recordCompletion()
        #expect(policy.isEligible)
        // Cancelling a scheduled request does not consume the version's request.
        requester.cancel()
        #expect(policy.isEligible)
    }

    @Test("Disabled review requests never count test workouts")
    func disabled() throws {
        let suite = "WorkoutReview-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let policy = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0")
        let requester = WorkoutReviewRequester(policy: policy, enabled: false)
        #expect(!requester.recordCompletion())
        #expect(!requester.recordCompletion())
        #expect(!requester.recordCompletion())
        #expect(!policy.isEligible)
    }
}
