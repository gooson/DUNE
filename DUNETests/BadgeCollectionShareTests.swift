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

    @Test("all sixteen goal definitions resolve to separate bundled artworks")
    func goalArtwork() {
        let definitions = WorkoutBadgeDefinition.allDefinitions(unlockedKeys: [])
        let artworks = definitions.compactMap { WorkoutMedalArtwork.goal($0.id) }
        #expect(definitions.count == 16)
        #expect(artworks.count == 16)
        #expect(Set(artworks.map(\.image)).count == 16)
        for artwork in artworks { #expect(UIImage(named: artwork.image) != nil) }
    }

    @Test("every sport resolves to one of nine bundled families and retains its metric plaque")
    func sportArtwork() {
        let families = Set(WorkoutActivityType.allCases.map(WorkoutMedalArtwork.sport))
        #expect(families.count == 9)
        for family in families { #expect(UIImage(named: family) != nil) }
        let running = WorkoutMedalArtwork.award(.init(activityType: .running,
            kind: .personalRecord(.longestDistance, value: 15_000)))
        #expect(running.image == "WorkoutBadges/WorkoutBadgeSportRunning")
        #expect(running.plaque == "DIST")
        let locked = WorkoutCollectionBadge(id: "milestone-stairClimbing-durationSeconds-tier-1",
            award: nil, definition: nil, earnedAt: nil, isUnlocked: false, workoutID: nil)
        let artwork = WorkoutMedalArtwork.collection(locked)
        #expect(artwork.image == "WorkoutBadges/WorkoutBadgeSportStairs")
        #expect(artwork.plaque == "30 MIN")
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

    @Test("current and first record poster renders both formats with date and QR")
    func recordPosterWithQR() {
        let award = WorkoutBadgeAward(activityType: .running,
            kind: .personalRecord(.longestDistance, value: 4_460))
        var record = WorkoutCollectionBadge(id: "pr-running-longestDistance", award: award,
            definition: nil, earnedAt: badge.earnedAt, isUnlocked: true, workoutID: nil)
        record.currentRecord = .init(value: 15_000, date: Date(), workoutID: "private")
        let collection = BadgeCollectionShare(title: record.collectionTitle, items: [.workout(record)])
        for (format, height) in [(HeroShareFormat.feed, 1350), (.story, 1920)] {
            let image = collection.render(format: format, theme: .oceanCool, scheme: .dark,
                                          showsDate: true, showsQR: true)
            #expect(image?.cgImage?.width == 1080)
            #expect(image?.cgImage?.height == height)
            let noQR = collection.render(format: format, theme: .oceanCool, scheme: .dark,
                                         showsDate: true, showsQR: false)
            #expect(image?.pngData() != noQR?.pngData())
        }
    }

    @Test("date is opt-in")
    func dateChoice() {
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(badge)])
        let hidden = collection.render(format: .feed, theme: .desertWarm, scheme: .light, showsDate: false)
        let shown = collection.render(format: .feed, theme: .desertWarm, scheme: .light, showsDate: true)
        #expect(hidden?.pngData() != shown?.pngData())
    }

    @Test("current and first values and their dates freeze independently")
    func frozenValues() {
        let award = WorkoutBadgeAward(activityType: .running,
            kind: .personalRecord(.longestDistance, value: 4_460))
        var source = WorkoutCollectionBadge(id: "pr-running-longestDistance", award: award,
            definition: nil, earnedAt: badge.earnedAt, isUnlocked: true, workoutID: "private-first-id")
        source.currentRecord = WorkoutBadgeCurrentRecord(value: 15_000,
            date: Date(timeIntervalSince1970: 1_710_000_000), workoutID: "private-current-id")
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(source)])
        let frozen = collection.metrics[0]
        #expect(frozen?.currentValue != nil)
        #expect(frozen?.firstValue != nil)
        #expect(frozen?.currentValue != frozen?.firstValue)
        #expect(frozen?.currentValue == source.currentValueText)
        #expect(frozen?.firstValue == source.firstAwardValueText)
        #expect(frozen?.currentDate == source.currentRecord?.date)
        #expect(frozen?.firstEarnedDate == source.earnedAt)
        source.currentRecord = nil
        #expect(collection.metrics[0]?.currentValue == frozen?.currentValue)
        if case .workout(let shared) = collection.items[0] {
            #expect(shared.workoutID == nil)
            #expect(shared.currentRecord == nil)
            #expect(shared.goalProgress == nil)
            #expect(shared.latestStairWorkout == nil)
        } else { Issue.record("Missing frozen workout badge") }
    }

    @Test("undated and unknown values remain absent")
    func missingEvidence() {
        let undated = WorkoutCollectionBadge(id: "legacy", award: nil, definition: nil,
            earnedAt: nil, isUnlocked: true, workoutID: "private-id")
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(undated)])
        #expect(collection.metrics[0]?.currentValue == nil)
        #expect(collection.metrics[0]?.firstValue == nil)
        #expect(collection.metrics[0]?.currentDate == nil)
        #expect(collection.metrics[0]?.firstEarnedDate == nil)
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

    @Test("current record date remains shareable if the first date is unavailable")
    func currentDateWithoutFirst() {
        let currentDate = Date(timeIntervalSince1970: 1_710_000_000)
        let award = WorkoutBadgeAward(activityType: .running, kind: .personalRecord(.longestDistance, value: nil))
        var legacy = WorkoutCollectionBadge(id: "pr-running-longestDistance", award: award, definition: nil,
            earnedAt: nil, isUnlocked: true, workoutID: nil)
        legacy.currentRecord = .init(value: 15_000, date: currentDate, workoutID: "private-current-id")
        let collection = BadgeCollectionShare(title: "Badges", items: [.workout(legacy)])
        #expect(collection.displayedDate == currentDate)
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
