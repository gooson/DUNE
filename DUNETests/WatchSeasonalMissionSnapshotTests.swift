import Foundation
import Testing
@testable import DUNE

@Suite("Watch seasonal mission snapshot")
struct WatchSeasonalMissionSnapshotTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func snapshot(value: Double?, target: Double?, generatedAt: Date? = nil) -> WatchSeasonalMissionSnapshot {
        WatchSeasonalMissionSnapshot(generatedAt: generatedAt ?? now, event: .init(
            id: "running-day:2027", title: "Global Running Day", requirement: "Run 1 km",
            start: now.addingTimeInterval(-3_600), end: now.addingTimeInterval(3_600),
            status: .active, currentValue: value, targetValue: target, unit: "m",
            suggestedActivityRawValue: "running", canStartWorkout: true, artworkData: nil
        ))
    }

    @Test("Progress is bounded and missing data stays unknown")
    func progressBounds() {
        #expect(snapshot(value: 600, target: 1_000).event?.progress == 0.6)
        #expect(snapshot(value: 1_200, target: 1_000).event?.progress == 1)
        #expect(snapshot(value: -1, target: 1_000).event?.progress == 0)
        #expect(snapshot(value: nil, target: 1_000).event?.progress == nil)
        #expect(snapshot(value: 1, target: 0).event?.progress == nil)
    }

    @Test("Out-of-order watch context cannot replace a newer snapshot")
    func contextOrdering() {
        let current = snapshot(value: 600, target: 1_000)
        #expect(!snapshot(value: 200, target: 1_000, generatedAt: now.addingTimeInterval(-1)).shouldReplace(current))
        #expect(snapshot(value: 900, target: 1_000, generatedAt: now.addingTimeInterval(1)).shouldReplace(current))
        #expect(current.isFresh(at: now))
        #expect(!current.isFresh(at: now.addingTimeInterval(86_401)))
        #expect(!current.isFresh(at: now.addingTimeInterval(-1)))
    }

    @Test("Only a fresh mission within its event window starts a workout")
    func workoutEligibility() {
        let current = snapshot(value: 600, target: 1_000)
        #expect(current.canStartWorkout(at: now))
        #expect(!current.canStartWorkout(at: now.addingTimeInterval(-3_601)))
        #expect(!current.canStartWorkout(at: now.addingTimeInterval(3_600)))
        let stale = snapshot(value: 600, target: 1_000, generatedAt: now.addingTimeInterval(-86_401))
        #expect(!stale.canStartWorkout(at: now))
    }

    @Test("Snapshot round trips without losing state")
    func roundTrip() throws {
        let value = snapshot(value: 600, target: 1_000)
        let data = try JSONEncoder().encode(value)
        #expect(try JSONDecoder().decode(WatchSeasonalMissionSnapshot.self, from: data) == value)
    }
}
