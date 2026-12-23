import Foundation
import Testing
@testable import DUNE

@Suite("Adaptive notification copy")
struct AdaptiveNotificationCopyTests {
    @Test("Stable retries and daily rotation across daylight saving time")
    func dailyRotation() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 9)))
        let variants = try (0..<4).map { offset in
            let date = try #require(calendar.date(byAdding: .day, value: offset, to: start))
            let evening = try #require(calendar.date(bySettingHour: 21, minute: 0, second: 0, of: date))
            let copy = AdaptiveNotificationCopy.choose("A", alternatives: ["B", "C", "D"], on: date, calendar: calendar)
            #expect(copy == AdaptiveNotificationCopy.choose("A", alternatives: ["B", "C", "D"], on: evening, calendar: calendar))
            return copy
        }
        #expect(Set(variants).count == 4)
    }

    @Test("Weekly rotation stays stable within the same week")
    func weeklyRotation() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21)))
        let friday = try #require(calendar.date(byAdding: .day, value: 4, to: start))
        let nextWeek = try #require(calendar.date(byAdding: .day, value: 7, to: start))
        let title = AdaptiveNotificationCopy.choose("A", alternatives: ["B", "C"], on: start, cadence: .week, calendar: calendar)
        #expect(title == AdaptiveNotificationCopy.choose("A", alternatives: ["B", "C"], on: friday, cadence: .week, calendar: calendar))
        #expect(title != AdaptiveNotificationCopy.choose("A", alternatives: ["B", "C"], on: nextWeek, cadence: .week, calendar: calendar))
    }
}

@Suite("Adaptive daily digest copy")
struct AdaptiveDailyDigestCopyTests {
    @Test("Confirmed step values drive different copy and a persisted metric")
    func stepFacts() {
        let date = Date()
        let reached = AdaptiveDailyDigestCopy.make(for: date, facts: .init(date: date, steps: 12_430))
        let below = AdaptiveDailyDigestCopy.make(for: date, facts: .init(date: date, steps: 8_000))
        #expect(reached.title != below.title)
        #expect(reached.metric?.value == 12_430.formatted())
        #expect(below.metric?.value == 8_000.formatted())
        #expect(reached.body.contains(12_430.formatted()))
    }

    @Test("Single-point and single-workout snapshots retain the recorded facts")
    func singleValueFacts() {
        let date = Date()
        let condition = AdaptiveDailyDigestCopy.make(for: date, facts: .init(date: date, conditionScore: 72, conditionDelta: 1))
        let workout = AdaptiveDailyDigestCopy.make(for: date, facts: .init(date: date, workoutMinutes: 1, workoutCount: 1))
        #expect(condition.metric?.value == 72.formatted())
        #expect(condition.body.contains(72.formatted()))
        #expect(condition.body.contains(1.formatted()))
        #expect(workout.metric?.value == 1.formatted())
        #expect(workout.body.contains(1.formatted()))
    }

    @Test("Historical and invalid data cannot become a fresh notification")
    func staleAndInvalid() throws {
        let date = Date()
        let yesterday = try #require(Calendar.current.date(byAdding: .day, value: -1, to: date))
        let stale = AdaptiveDailyDigestCopy.make(for: date, facts: .init(date: yesterday, steps: 12_430))
        let invalid = AdaptiveDailyDigestCopy.make(for: date, facts: .init(date: date, steps: -1, sleepMinutes: .nan, conditionScore: 101))
        #expect(stale == AdaptiveDailyDigestCopy.generic(for: date))
        #expect(invalid == stale)
        #expect(stale.metric == nil)
    }

    @Test("Preview metadata survives the system notification and inbox coding")
    func previewRoundtrip() throws {
        let metric = NotificationPreviewMetric(value: "12,430", label: "Steps")
        let payload = NotificationResponsePayload(insightType: HealthInsight.InsightType.dailyDigest.rawValue, previewMetric: metric)
        #expect(NotificationResponsePayload(userInfo: payload.userInfo).previewMetric == metric)
        let item = NotificationInboxItem(id: "test", insightType: .dailyDigest, title: "Title", body: "Body", createdAt: Date(),
                                         isRead: false, openedAt: nil, route: .dailyDigest, source: .localNotification, previewMetric: metric)
        let decoded = try JSONDecoder().decode(NotificationInboxItem.self, from: JSONEncoder().encode(item))
        #expect(NotificationPreviewContent.resolve(for: decoded) == .metric(metric))
        #expect(NotificationPreviewMetric(value: "", label: "Steps").encoded() == nil)
    }
}

@Suite("Notification schedule capacity gate")
@MainActor
struct NotificationScheduleCapacityGateTests {
    @Test("The second allocator waits until the first releases the budget")
    func serializes() async {
        let gate = NotificationScheduleCapacityGate()
        await gate.acquire()
        var acquired = false
        let second = Task { @MainActor in
            await gate.acquire()
            acquired = true
            gate.release()
        }
        await Task.yield()
        #expect(!acquired)
        gate.release()
        await second.value
        #expect(acquired)
    }
}
