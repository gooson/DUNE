import Testing
import UIKit
import SwiftUI
@testable import DUNE

@Suite("BadgeCollectionShare")
@MainActor
struct BadgeCollectionShareTests {
    private var badge: WorkoutCollectionBadge {
        WorkoutCollectionBadge(id: "test-award", award: nil, definition: nil,
                               earnedAt: Date(timeIntervalSince1970: 1_700_000_000), isUnlocked: true, workoutID: "private-health-id")
    }

    @Test("Universe badge privacy, exact image dimensions, and actual artwork")
    func universeBadgePrivacyAndRender() throws {
        let definition = try #require(BadgeUniverseCatalog.shared.definitions.first { $0.id == "sleep.score.80" })
        let date = Date(timeIntervalSince1970: 1_750_000_000)
        let award = BadgeUniverseAward(id: definition.id, badgeID: definition.id, year: nil, earnedAt: date,
                                       value: 82, sourceID: "private-health-sample")
        let best = BadgeUniverseEvidence(series: definition.series, date: date.addingTimeInterval(86_400), value: 84, sourceID: "private-best")
        let privateShare = BadgeCollectionShare(title: "Sleep", items: [.universe(definition, award, best, false)])
        let publicShare = BadgeCollectionShare(title: "Sleep", items: [.universe(definition, award, best, true)])
        #expect(privateShare.metrics.first??.firstValue == nil)
        #expect(privateShare.metrics.first??.currentValue == nil)
        #expect(publicShare.metrics.first??.firstValue?.contains("82") == true)
        #expect(publicShare.metrics.first??.currentValue?.contains("84") == true)
        if case .universe(_, let sanitized, let retainedBest, _) = privateShare.items.first {
            #expect(sanitized.sourceID.isEmpty)
            #expect(retainedBest == nil)
        } else { Issue.record("Expected one earned badge") }
        let art = try #require(definition.artworkName)
        #expect(UIImage(named: art) != nil)
        for (format, height) in [(HeroShareFormat.feed, 1350), (.story, 1920)] {
            let hidden = privateShare.render(format: format, theme: .desertWarm, scheme: .light, showsDate: false)
            let visible = publicShare.render(format: format, theme: .desertWarm, scheme: .light, showsDate: true)
            #expect(hidden?.cgImage?.width == 1080)
            #expect(hidden?.cgImage?.height == height)
            #expect(visible?.pngData() != hidden?.pngData())
        }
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

    @Test("A one-badge collection can show the snapshot date while the individual medal keeps its earned date")
    func collectionIdentity() {
        let capturedAt = Date(timeIntervalSince1970: 1_800_000_000)
        let single = BadgeCollectionShare(title: "Badge", items: [.workout(badge)], capturedAt: capturedAt)
        let album = BadgeCollectionShare(title: "Badges", items: [.workout(badge)], capturedAt: capturedAt, isCollection: true)
        #expect(!single.supportsGrandPoster)
        #expect(single.displayedDate == badge.earnedAt)
        #expect(album.supportsGrandPoster)
        #expect(album.displayedDate == capturedAt)
    }

    @Test("Decorated pages use every frozen earned item once, including the last partial page",
          arguments: [0, 1, 8, 32, 96, 97, 192, 193])
    func pageCoverage(count: Int) throws {
        let items = Array(repeating: BadgeShareItem.workout(badge), count: count)
        let collection = BadgeCollectionShare(title: "Badges", items: items)
        #expect(collection.supportsGrandPoster == (count > 1))
        #expect(collection.pageCount(style: .standard) == (count == 0 ? 0 : 1))
        for style in [BadgeGrandPosterStyle.crown, .hall] {
            let pages = collection.pageCount(style: style)
            #expect(pages == (count + 95) / 96)
            var indices = [Int]()
            for page in 0..<pages {
                let range = try #require(collection.pageRange(style: style, page: page))
                #expect(range.count == min(96, count - page * 96))
                indices.append(contentsOf: range)
            }
            #expect(indices == Array(collection.items.indices))
            #expect(collection.render(format: .feed, theme: .desertWarm, scheme: .dark, showsDate: true,
                                      style: style, page: -1) == nil)
            #expect(collection.render(format: .story, theme: .desertWarm, scheme: .dark, showsDate: true,
                                      style: style, page: pages) == nil)
        }
    }

    @Test("Every page density stays within the artwork area and clears the date, QR and adjacent medals")
    func medalPlacement() {
        for format in HeroShareFormat.allCases {
            for style in [BadgeGrandPosterStyle.crown, .hall] {
                for count in 1...96 {
                    let range = 96..<(96 + count)
                    let layout = BadgeGrandPosterLayout(range: range, format: format, style: style)
                    let frames = layout.medals.map(\.frame)
                    let bounds = CGRect(x: 44, y: 130, width: 992, height: layout.height - (format == .story ? 435 : 306))
                    #expect(layout.medals.map(\.id) == Array(range))
                    #expect(frames.allSatisfy { bounds.contains($0) && $0.width >= 45 })
                    let overlaps = frames.indices.contains { i in
                        frames[..<i].contains { $0.intersects(frames[i]) }
                    }
                    #expect(!overlaps, "\(style) \(format) \(count)")
                }
            }
        }
    }

    @Test("Both grand posters export exact pixels for sparse and dense pages", arguments: [1, 8, 32, 96, 97])
    func grandPosterDimensions(count: Int) throws {
        let items = Array(repeating: BadgeShareItem.workout(badge), count: count)
        let album = BadgeCollectionShare(title: "Badges", items: items, isCollection: true)
        let page = count > 96 ? 1 : 0
        for (style, format) in [(BadgeGrandPosterStyle.crown, HeroShareFormat.feed), (.hall, .story)] {
            let image = try #require(album.render(format: format, theme: .oceanCool, scheme: .dark,
                                                  showsDate: true, showsQR: true, style: style, page: page))
            #expect(image.cgImage?.width == 1080)
            #expect(image.cgImage?.height == (format == .feed ? 1350 : 1920))
        }
    }

    @Test("The selected style, theme, appearance, date and QR independently affect the exported pixels")
    func grandPosterOptions() throws {
        let items = Array(repeating: BadgeShareItem.workout(badge), count: 8)
        let album = BadgeCollectionShare(title: "Badges", items: items)
        func render(style: BadgeGrandPosterStyle = .crown, theme: AppTheme = .desertWarm,
                    scheme: ColorScheme = .dark, date: Bool = true, qr: Bool = true) throws -> CGImage {
            try #require(album.render(format: .feed, theme: theme, scheme: scheme,
                                      showsDate: date, showsQR: qr, style: style)?.cgImage)
        }
        func pixels(_ image: CGImage, _ rect: CGRect) throws -> Data {
            let region = try #require(image.cropping(to: rect))
            return try #require(UIImage(cgImage: region).pngData())
        }
        let original = try render()
        let sky = CGRect(x: 780, y: 100, width: 170, height: 120)
        let center = CGRect(x: 420, y: 580, width: 240, height: 160)
        let date = CGRect(x: 330, y: 1250, width: 420, height: 42)
        let qr = CGRect(x: 814, y: 1183, width: 110, height: 110)
        let noDate = try render(date: false)
        let noQR = try render(qr: false)
        #expect(try pixels(original, date) != pixels(noDate, date))
        #expect(try pixels(original, qr) == pixels(noDate, qr))
        #expect(try pixels(original, qr) != pixels(noQR, qr))
        #expect(try pixels(original, date) == pixels(noQR, date))
        #expect(try pixels(original, center) != pixels(render(style: .hall), center))
        #expect(try pixels(original, sky) != pixels(render(theme: .oceanCool), sky))
        #expect(try pixels(original, sky) != pixels(render(scheme: .light), sky))
    }

    @Test("Lazy system share requests export distinct PNGs for every page")
    func grandPosterPageExports() throws {
        let album = BadgeCollectionShare(title: "Badges", items: Array(repeating: .workout(badge), count: 97))
        let pages = try (0..<album.pageCount(style: .crown)).map { page in
            try BadgeSharePNG(collection: album, format: .feed, theme: .desertWarm, appearance: .dark,
                              showsDate: true, showsQR: true, style: .crown, page: page).exportPNG()
        }
        #expect(pages.count == 2)
        #expect(pages[0] != pages[1])
        for data in pages {
            let image = try #require(UIImage(data: data)?.cgImage)
            #expect(image.width == 1080)
            #expect(image.height == 1350)
        }
    }
}
