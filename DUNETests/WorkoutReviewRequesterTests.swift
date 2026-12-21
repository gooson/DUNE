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

    @Test("Each automatic source counts distinct usage days independently")
    func distinctDays() throws {
        let suite = "AppReview-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let day = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 1)))
        let policy = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0", calendar: calendar)

        for source in [AppReviewSource.today, .life, .wellness] {
            for offset in 0..<source.threshold {
                let date = try #require(calendar.date(byAdding: .day, value: offset * 2, to: day))
                #expect(policy.recordEngagement(for: source, on: date) == (offset == source.threshold - 1))
                let later = try #require(calendar.date(byAdding: .hour, value: 5, to: date))
                #expect(!policy.recordEngagement(for: source, on: later))
            }
        }
        #expect(policy.isEligible(for: .today))
        #expect(policy.isEligible(for: .life))
        #expect(policy.isEligible(for: .wellness))
        #expect(!policy.isEligible(for: .workout))

        // A threshold-crossing attempt can be cancelled; the next distinct day can retry.
        let nextDay = try #require(calendar.date(byAdding: .day, value: 10, to: day))
        let reopened = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0", calendar: calendar)
        #expect(reopened.recordEngagement(for: .today, on: nextDay))
        #expect(!reopened.recordCompletedSession())
        #expect(!reopened.recordCompletedSession())
        #expect(reopened.recordCompletedSession())
        #expect(reopened.claimRequest(for: .today))
        #expect(!reopened.claimRequest(for: .life))
        #expect(!reopened.claimRequest(for: .wellness))
        #expect(!reopened.claimRequest())

        let upgraded = WorkoutReviewPolicy(defaults: defaults, version: "1.4.0", calendar: calendar)
        #expect(!upgraded.recordEngagement(for: .today, on: nextDay))
        let anotherDay = try #require(calendar.date(byAdding: .day, value: 1, to: nextDay))
        #expect(upgraded.recordEngagement(for: .today, on: anotherDay))
        #expect(upgraded.claimRequest(for: .today))
    }

    @Test("A workout request preserves the existing version claim across all daily sources")
    func workoutClaimSuppressesDailySources() throws {
        let suite = "AppReview-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(3, forKey: "com.raftel.dailve.review.completedSessions")
        defaults.set("1.3.0", forKey: "com.raftel.dailve.review.requestedVersion")
        let policy = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0")
        for source in [AppReviewSource.today, .life, .wellness] {
            for offset in 0..<source.threshold {
                let date = try #require(Calendar.current.date(byAdding: .day, value: -offset, to: .now))
                #expect(!policy.recordEngagement(for: source, on: date))
            }
            #expect(!policy.claimRequest(for: source))
        }
        let upgraded = WorkoutReviewPolicy(defaults: defaults, version: "1.4.0")
        #expect(upgraded.isEligible(for: .workout))
        #expect(upgraded.isEligible(for: .today))
        #expect(upgraded.claimRequest())
        #expect(!upgraded.claimRequest(for: .life))
    }

    @Test("Disabled requester does not persist daily usage and unfinished flows can be discarded")
    func disabledAndDiscardedEngagement() throws {
        let suite = "AppReview-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let policy = WorkoutReviewPolicy(defaults: defaults, version: "1.3.0")
        let disabled = WorkoutReviewRequester(policy: policy, enabled: false)
        #expect(!disabled.recordCompletion(for: .today))
        #expect(defaults.stringArray(forKey: AppReviewSource.today.daysKey) == nil)

        let enabled = WorkoutReviewRequester(policy: policy, enabled: true)
        let flow = WorkoutReviewFlow(requester: enabled, source: .life)
        flow.didDismiss()
        #expect(defaults.stringArray(forKey: AppReviewSource.life.daysKey) == nil)
        flow.recordCompletion()
        flow.recordCompletion()
        flow.discardCompletion()
        flow.didDismiss()
        #expect(defaults.stringArray(forKey: AppReviewSource.life.daysKey)?.count == 1)
        #expect(!policy.isEligible(for: .life))
    }
}
