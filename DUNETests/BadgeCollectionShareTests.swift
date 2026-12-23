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

    @Test("Duplicate medal artwork is represented once while every earned badge is counted",
          arguments: [0, 1, 8, 96, 97, 915])
    func repeatedArtwork(count: Int) {
        let items = Array(repeating: BadgeShareItem.workout(badge), count: count)
        let collection = BadgeCollectionShare(title: "Badges", items: items)
        let groups = collection.posterGroups()
        #expect(collection.items.count == count)
        #expect(groups.count == (count == 0 ? 0 : 1))
        #expect(groups.reduce(0) { $0 + $1.count } == count)
        #expect(groups.allSatisfy { $0.showsEngraving })
    }

    @Test("A large collection of different exercise achievements merges common sculptures")
    func largeCollectionGrouping() throws {
        let definitions = BadgeUniverseCatalog.shared.definitions.filter {
            !$0.isLegacyDefinition && $0.artworkName == nil && $0.qualifies($0.threshold)
        }
        let strength = definitions.filter { $0.collection == "근력·세부 운동" }
        let other = definitions.filter { $0.collection != "근력·세부 운동" }
        let sample = Array(strength.prefix(815)) + Array(other.prefix(100))
        let items = sample.map { definition in
            let award = BadgeUniverseAward(id: definition.id, badgeID: definition.id, year: nil,
                                           earnedAt: .now, value: definition.threshold, sourceID: "sample")
            return BadgeShareItem.universe(definition, award, nil, false)
        }
        let collection = BadgeCollectionShare(title: "Badges", items: items, isCollection: true)
        let groups = collection.posterGroups()
        #expect(collection.items.count == 915)
        #expect(groups.count < BadgeCollectionShare.grandPosterCapacity)
        #expect(groups.reduce(0) { $0 + $1.count } == 915)
        #expect(groups.contains { $0.count > 1 && !$0.showsEngraving })
        for style in [BadgeGrandPosterStyle.crown, .hall] {
            let image = try #require(collection.render(format: .story, theme: .desertWarm, scheme: .light,
                                                       showsDate: true, showsQR: true, style: style))
            let data = try BadgeShareJPEG(image: image).exportJPEG()
            let decoded = try #require(UIImage(data: data)?.cgImage)
            #expect(decoded.width == 1080)
            #expect(decoded.height == 1920)
            let png = try #require(image.pngData())
            #expect(data.count < png.count)
            print("915-badge \(style) story: JPEG \(data.count) bytes, PNG \(png.count) bytes")
        }
    }

    @Test("More than 96 distinct fixed artworks still export one complete poster")
    func distinctArtworkOverflow() throws {
        let definitions = BadgeUniverseCatalog.shared.definitions.filter {
            !$0.isLegacyDefinition && $0.artworkName != nil && $0.qualifies($0.threshold)
        }
        let items = definitions.map { definition in
            let year = definition.isAnnual ? 2026 : nil
            let award = BadgeUniverseAward(id: definition.awardID(year: year), badgeID: definition.id,
                                           year: year, earnedAt: .now, value: definition.threshold, sourceID: "sample")
            return BadgeShareItem.universe(definition, award, nil, false)
        }
        let album = BadgeCollectionShare(title: "Badges", items: items, isCollection: true)
        let groups = album.posterGroups()
        #expect(groups.count > BadgeCollectionShare.grandPosterCapacity)
        #expect(groups.reduce(0) { $0 + $1.count } == items.count)
        for style in [BadgeGrandPosterStyle.crown, .hall] {
            let image = try #require(album.render(format: .feed, theme: .desertWarm, scheme: .light,
                                                  showsDate: true, showsQR: true, style: style))
            let data = try BadgeShareJPEG(image: image).exportJPEG()
            #expect(UIImage(data: data)?.cgImage?.width == 1080)
            #expect(UIImage(data: data)?.cgImage?.height == 1350)
        }
    }

    @Test("Every supported poster density stays within the artwork area and clears the date, QR and adjacent medals")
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

    @Test("Both grand posters export exact pixels for sparse and large collections", arguments: [1, 8, 32, 96, 915])
    func grandPosterDimensions(count: Int) throws {
        let items = Array(repeating: BadgeShareItem.workout(badge), count: count)
        let album = BadgeCollectionShare(title: "Badges", items: items, isCollection: true)
        for (style, format) in [(BadgeGrandPosterStyle.crown, HeroShareFormat.feed), (.hall, .story)] {
            let image = try #require(album.render(format: format, theme: .oceanCool, scheme: .dark,
                                                  showsDate: true, showsQR: true, style: style))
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

    @Test("All grand poster themes noticeably change the exported atmosphere in both appearances",
          arguments: [BadgeGrandPosterStyle.crown, .hall], [false, true])
    func grandPosterThemeAtmosphere(style: BadgeGrandPosterStyle, dark: Bool) throws {
        let album = BadgeCollectionShare(title: "Badges", items: [.workout(badge)])
        let source = SpecializedShareSource.badges(album)
        let sky = CGRect(x: 60, y: 50, width: 960, height: 300)
        var samples: [[UInt8]] = []

        for theme in AppTheme.allCases {
            let sample = try autoreleasepool {
                let image = try #require(source.render(format: .story, theme: theme,
                                                        scheme: dark ? .dark : .light,
                                                        showsDate: true, showsQR: true, badgeStyle: style))
                let jpeg = try BadgeShareJPEG(image: image).exportJPEG()
                let exported = try #require(UIImage(data: jpeg)?.cgImage)
                #expect(exported.width == 1080)
                #expect(exported.height == 1920)
                let crop = try #require(exported.cropping(to: sky))
                return try skySamples(crop)
            }
            if let desert = samples.first {
                let difference = meanColorDifference(desert, sample)
                #expect(difference >= 8, "\(style) \(theme) dark=\(dark): theme change is too subtle (\(difference))")
                #expect(samples.allSatisfy { meanColorDifference($0, sample) >= 2 },
                        "\(style) \(theme) dark=\(dark): theme atmosphere must remain distinct")
            }
            samples.append(sample)
        }
    }

    private func skySamples(_ image: CGImage) throws -> [UInt8] {
        let width = 48
        let height = 20
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        try #require(drawn)
        return pixels.enumerated().compactMap { $0.offset % 4 == 3 ? nil : $0.element }
    }

    private func meanColorDifference(_ first: [UInt8], _ second: [UInt8]) -> Double {
        let total = zip(first, second).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        return Double(total) / Double(first.count)
    }

    @Test("One social JPEG preserves the complete poster size and reduces the payload")
    func grandPosterJPEGExport() throws {
        let album = BadgeCollectionShare(title: "Badges", items: Array(repeating: .workout(badge), count: 915))
        let image = try #require(album.render(format: .feed, theme: .desertWarm, scheme: .dark,
                                              showsDate: true, showsQR: true, style: .crown))
        let data = try BadgeShareJPEG(image: image).exportJPEG()
        #expect(data.starts(with: [0xff, 0xd8]))
        let decoded = try #require(UIImage(data: data)?.cgImage)
        #expect(decoded.width == 1080)
        #expect(decoded.height == 1350)
        let png = try #require(image.pngData())
        #expect(data.count < png.count)
        print("Badge poster export: JPEG \(data.count) bytes, PNG \(png.count) bytes")
    }
}
