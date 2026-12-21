import Testing
import UIKit
@testable import DUNE

@Suite("BadgeCollectionShare")
@MainActor
struct BadgeCollectionShareTests {
    private var badge: WorkoutCollectionBadge {
        WorkoutCollectionBadge(id: "test-award", award: nil, definition: nil,
                               earnedAt: Date(timeIntervalSince1970: 1_700_000_000), isUnlocked: true, workoutID: "private-health-id")
    }

    @Test("app QR is opt-in")
    func qrChoice() {
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(badge)])
        let hidden = collection.render(format: .feed, theme: .desertWarm, scheme: .light, showsDate: false)
        let shown = collection.render(format: .feed, theme: .desertWarm, scheme: .light, showsDate: false, showsQR: true)
        #expect(hidden?.pngData() != shown?.pngData())
    }

    @Test("feed and story exports have exact pixels")
    func dimensions() {
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(badge)])
        for (format, height) in [(HeroShareFormat.feed, 1350), (.story, 1920)] {
            let image = collection.render(format: format, theme: .desertWarm, scheme: .light, showsDate: false)
            #expect(image?.cgImage?.width == 1080)
            #expect(image?.cgImage?.height == height)
        }
    }

    @Test("date is opt-in")
    func dateChoice() {
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(badge)])
        let hidden = collection.render(format: .feed, theme: .desertWarm, scheme: .light, showsDate: false)
        let shown = collection.render(format: .feed, theme: .desertWarm, scheme: .light, showsDate: true)
        #expect(hidden?.pngData() != shown?.pngData())
    }

    @Test("only unlocked badges enter a poster")
    func lockedFilter() {
        let locked = WorkoutCollectionBadge(id: "locked", award: nil, definition: nil,
            earnedAt: nil, isUnlocked: false, workoutID: "private-health-id")
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(locked), .workout(badge)])
        #expect(collection.items.count == 1)
        if case .workout(let shared) = collection.items.first {
            #expect(shared.workoutID == nil)
        } else { Issue.record("Missing earned workout badge") }
    }

    @Test("unknown single award date is never invented")
    func unknownDate() {
        let undated = WorkoutCollectionBadge(id: "legacy", award: nil, definition: nil,
            earnedAt: nil, isUnlocked: true, workoutID: nil)
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(undated)])
        #expect(collection.displayedDate == nil)
    }

    @Test("poster limits are six and nine, with the rest counted")
    func displayLimits() {
        #expect(BadgeCollectionShare.displayLimit(for: .feed) == 6)
        #expect(BadgeCollectionShare.displayLimit(for: .story) == 9)
    }

    @Test("empty collection cannot render")
    func emptyCollection() {
        let collection = BadgeCollectionShare(title: "Badges", items: [])
        #expect(collection.render(format: .feed, theme: .desertWarm, scheme: .light, showsDate: false) == nil)
    }
}
