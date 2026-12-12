import Foundation
import Testing
@testable import DUNEWatch

@Suite("Watch rest countdown")
struct WatchRestCountdownTests {
    private let start = Date(timeIntervalSince1970: 1_000)

    @Test("Adjustments move the deadline and recorded total together")
    func adjustsRemainingTimeAndTotal() {
        var timer = WatchRestCountdown(duration: 90, startedAt: start)
        let now = start.addingTimeInterval(5)
        #expect(timer.remaining(at: now) == 85)
        #expect(timer.adjust(.extend, at: now))
        #expect(timer.remaining(at: now) == 115)
        #expect(timer.adjust(.decrease, at: now))
        #expect(timer.remaining(at: now) == 105)
        #expect(timer.adjust(.increase, at: now))
        #expect(timer.totalSeconds == 120)
        #expect(timer.remaining(at: now.addingTimeInterval(3)) == 112)
    }

    @Test("A ten-second extension fits when thirty does not")
    func respectsMaximumTotal() {
        var timer = WatchRestCountdown(duration: 590, startedAt: start)
        #expect(!timer.adjust(.extend, at: start))
        #expect(timer.adjust(.increase, at: start))
        #expect(!timer.adjust(.increase, at: start))
        #expect(timer.totalSeconds == 600)
        #expect(timer.adjust(.decrease, at: start))
        #expect(timer.totalSeconds == 590)
    }

    @Test("Decreasing is available only when more than ten seconds remain")
    func respectsRemainingTimeFloor() {
        var timer = WatchRestCountdown(duration: 60, startedAt: start)
        #expect(!timer.adjust(.decrease, at: start.addingTimeInterval(50)))
        #expect(timer.adjust(.decrease, at: start.addingTimeInterval(49.5)))
        #expect(timer.remaining(at: start.addingTimeInterval(49.5)) == 0.5)
    }

    @Test("An expired timer cannot be restarted by a late input")
    func expiredTimerCannotBeAdjusted() {
        var timer = WatchRestCountdown(duration: 60, startedAt: start)
        let expired = start.addingTimeInterval(60)
        #expect(!timer.adjust(.extend, at: expired))
        #expect(!timer.adjust(.increase, at: expired))
        #expect(!timer.adjust(.decrease, at: expired))
        #expect(timer.totalSeconds == 60)
        #expect(timer.remaining(at: expired) == 0)
    }

    @Test("Invalid and out-of-range durations are normalized")
    func normalizesStartingDuration() {
        #expect(WatchRestCountdown(duration: -.infinity, startedAt: start).totalSeconds == 0)
        #expect(WatchRestCountdown(duration: .nan, startedAt: start).totalSeconds == 0)
        #expect(WatchRestCountdown(duration: -1, startedAt: start).totalSeconds == 0)
        #expect(WatchRestCountdown(duration: 900, startedAt: start).totalSeconds == 600)
    }
}
