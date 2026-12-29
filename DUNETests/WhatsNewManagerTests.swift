import Foundation
import Testing
import UIKit
@testable import DUNE

@Suite("WhatsNewManager")
struct WhatsNewManagerTests {
    @Test("The first public release includes features from every app area")
    func firstPublicRelease() throws {
        let manager = WhatsNewManager.shared
        let release = try #require(manager.currentRelease(for: "1.0.0"))

        #expect(release.version == "1.0.0")
        #expect(Set(release.features.map(\.area)) == Set(WhatsNewArea.allCases))
        let ids = Set(release.features.map(\.id))
        #expect(ids.count == release.features.count)
        #expect(ids.isSuperset(of: ["exerciseLogging", "advancedSleepAnalysis", "watchWorkoutLiveActivity",
                                   "cardioRouteSharing", "encryptedRecordBackup", "treadmillIncline"]))
        for feature in release.features {
            #expect(!feature.title.isEmpty)
            #expect(!feature.summary.isEmpty)
            #expect(!feature.symbolName.isEmpty)
            #expect(feature.path?.isEmpty == false)
        }
    }

    @Test("Public catalog lists the current release first and excludes prerelease versions")
    func publicReleases() throws {
        let url = try #require(Bundle.main.url(forResource: "catalog", withExtension: "json"))
        let catalog = try JSONDecoder().decode(WhatsNewCatalogIndex.self, from: Data(contentsOf: url))
        #expect(catalog.releases.map(\.version) == ["1.5.0", "1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.1", "1.0.0"])
        #expect(WhatsNewManager.shared.currentRelease(for: "0.9.0") == nil)
    }

    @Test("Two-component app version resolves to the public release, without matching unrelated patches")
    func matchesPublicVersion() throws {
        let manager = WhatsNewManager.shared
        let release = try #require(manager.currentRelease(for: "1.0"))
        #expect(release.version == "1.0.0")
        #expect(manager.currentRelease(for: "1.0.0") == release)
        #expect(manager.currentRelease(for: "1.0.1")?.version == "1.0.1")
        let current = try #require(manager.currentRelease(for: manager.currentAppVersion()))
        #expect(current.version == "1.5.0")
        #expect(current == manager.latestRelease)
        #expect(manager.currentRelease(for: "1.5") == current)
        #expect(manager.currentRelease(for: "1.5.1") == nil)
        #expect(manager.currentRelease(for: "1.4") == manager.currentRelease(for: "1.4.0"))
        #expect(manager.currentRelease(for: "1.3") == manager.currentRelease(for: "1.3.0"))
        #expect(manager.currentRelease(for: "1.2") == manager.currentRelease(for: "1.2.0"))
        #expect(manager.currentRelease(for: "1.0.2") == nil)
        #expect(manager.currentRelease(for: "1.1.1")?.version == "1.1.0")
        #expect(manager.currentRelease(for: "1.1") == manager.currentRelease(for: "1.1.0"))
        #expect(manager.currentRelease(for: "1.1.2") == nil)
        #expect(manager.currentRelease(for: "1..0") == nil)
    }

    @Test("A feature without a path or screenshot still decodes")
    func decodesLegacyFeature() throws {
        let json = #"{"id":"legacy","titleKey":"Title","summaryKey":"Summary","symbolName":"star","area":"today"}"#
        let feature = try JSONDecoder().decode(WhatsNewFeatureItem.self, from: Data(json.utf8))

        #expect(feature.path == nil)
        #expect(feature.screenshotAsset == nil)
        #expect(feature.media.isEmpty)
        #expect(!feature.isFeatured)
        #expect(!feature.isRecent)
        #expect(feature.platformKey == nil)
        #expect(feature.videoResource == nil)
    }

    @Test("A feature preserves its optional screenshot and route through encoding")
    func roundTripsFeatureDetail() throws {
        let feature = WhatsNewFeatureItem(
            id: "test", titleKey: "Title", summaryKey: "Summary", symbolName: "star", area: .today,
            screenshotAsset: "WhatsNew/1.0.0/test", pathKey: "Tap the bell in Today.",
            media: [WhatsNewMedia(assetName: "WhatsNew/1.0.0/test", captionKey: "Caption", altKey: "Description")],
            isFeatured: true, isRecent: true, platformKey: "iPhone", videoResource: "preview"
        )
        let restored = try JSONDecoder().decode(WhatsNewFeatureItem.self, from: JSONEncoder().encode(feature))

        #expect(restored == feature)
    }

    @Test("Bundled announcement history preserves each release's announced features")
    func bundledHistory() throws {
        let manager = WhatsNewManager.shared
        let current = try #require(manager.currentRelease(for: "1.5.0"))
        let history = manager.previousAnnouncements(before: current)

        #expect(manager.announcement(for: current).features.count == 8)
        #expect(history.map(\.version) == ["1.4.0", "1.3.0", "1.2.0", "1.1.0", "1.0.0"])
        #expect(history.map { $0.features.count } == [11, 7, 17, 32, 21])
        #expect(history.allSatisfy { Set($0.features.map(\.id)).count == $0.features.count })
        let allIDs = Set(([manager.announcement(for: current)] + history).flatMap { $0.features.map(\.id) })
        #expect(allIDs.count == 80)
        #expect(allIDs == Set(current.features.map(\.id)))

        let patch = try #require(manager.currentRelease(for: "1.0.1"))
        let prior = try #require(history.first { $0.version == "1.4.0" })
        #expect(prior.features.map(\.id) ==
                ["mealNutrition", "dailyCheckIn", "briefingArchive", "intakeTrends",
                 "repeatDrinkIntake", "habitQuickPins", "badgeCollectionPosters", "leagueRankingUpdates",
                 "weeklyIronTotal", "allRunningHistory", "adaptiveNotificationDetails"])
        #expect(prior.features.map { $0.media.count } == [3, 2, 2, 2, 3, 2, 2, 2, 2, 2, 3])
        let earlier = try #require(history.first { $0.version == "1.3.0" })
        #expect(earlier.features.map(\.id) ==
                ["badgeUniverse", "workoutMedalSharing", "seasonalMissions", "inbodyImport",
                 "bodyMetricHistory", "exerciseFormCoach", "koreanRunningGuidanceVoice"])
        let merged = try #require(history.first { $0.version == "1.1.0" })
        for feature in patch.features.filter({ $0.isRecent || $0.isFeatured }) {
            let newest = try #require(manager.currentRelease(for: "1.1.0")?.features.first { $0.id == feature.id })
            let actual = try #require(merged.features.first { $0.id == feature.id })
            #expect(actual.titleKey == newest.titleKey)
            #expect(actual.media == newest.media)
        }
        #expect(manager.currentRelease(for: "1.0.1")?.version == "1.0.1")
        #expect(manager.currentRelease(for: "1.1.1")?.version == "1.1.0")
        #expect(manager.aliases(for: merged) == ["1.1.1"])
        #expect(manager.previousAnnouncements(before: merged).map(\.version) == ["1.0.0"])
        let oldest = try #require(history.last)
        #expect(manager.previousAnnouncements(before: oldest).isEmpty)
    }

    @Test("Featured items are included and releases without flags show all features")
    func announcementScopeFallback() {
        let featured = feature("featured", featured: true)
        let recent = feature("recent", recent: true)
        let other = feature("other")
        let oldest = release("1.0.0", [other])
        let middle = release("1.1.0", [featured, recent, other])
        let newest = release("1.2.0", [other, featured, recent])
        let manager = WhatsNewManager(releases: [newest, middle, oldest])

        #expect(manager.announcement(for: newest).features.map(\.id) == ["featured", "recent"])
        #expect(manager.announcement(for: middle).features.map(\.id) == ["featured", "recent"])
        #expect(manager.announcement(for: oldest).features.map(\.id) == ["other"])
        let noFlags = WhatsNewManager(releases: [release("1.1.0", [other]), oldest])
        #expect(noFlags.announcement(for: noFlags.latestRelease!).features.map(\.id) == ["other"])
        #expect(manager.previousAnnouncements(before: release("unknown", [])).isEmpty)
    }

    @Test("Explicit release scope is independent of catalog position and featured decoration")
    func explicitAnnouncementScope() {
        let latest = release("2.0.0", [feature("recent", recent: true), feature("featured", featured: true)])
        let initial = release("1.0.0", [feature("first"), feature("highlight", recent: true)])
        let manager = WhatsNewManager(
            releases: [initial, latest],
            announcementScopes: ["1.0.0": .all, "2.0.0": .recent]
        )

        #expect(manager.announcement(for: latest).features.map(\.id) == ["recent"])
        #expect(manager.announcement(for: initial).features.map(\.id) == ["first", "highlight"])
    }

    @Test("Consolidation hides an older entry only when its newer target is visible")
    func conditionalConsolidation() {
        let source = release("1.0.1", [feature("shared", recent: true), feature("source", recent: true)])
        let target = release("1.1.0", [feature("shared", featured: true), feature("target", recent: true)])
        let newest = release("1.2.0", [feature("current", recent: true)])
        let oldest = release("1.0.0", [feature("first")])
        let manager = WhatsNewManager(
            releases: [newest, target, source, oldest],
            versionAliases: ["1.1.1": "1.1.0"],
            historyConsolidations: ["1.0.1": "1.1.0"]
        )

        #expect(manager.announcement(for: target).features.map(\.id) == ["shared", "target", "source"])
        #expect(manager.previousAnnouncements(before: newest).map(\.version) == ["1.1.0", "1.0.0"])
        #expect(manager.previousAnnouncements(before: source).map(\.version) == ["1.0.0"])
        #expect(manager.currentRelease(for: "1.0.1") == source)
        #expect(manager.aliases(for: target) == ["1.1.1"])

        let missingTarget = WhatsNewManager(releases: [newest, source, oldest], historyConsolidations: ["1.0.1": "1.1.0"])
        #expect(missingTarget.previousAnnouncements(before: newest).map(\.version) == ["1.0.1", "1.0.0"])
    }

    @Test("Consolidated features use target metadata even when target did not flag the feature")
    func consolidatedFeatureUsesNewestMetadata() {
        let sourceFeature = WhatsNewFeatureItem(
            id: "shared", titleKey: "Old title", summaryKey: "Old summary", symbolName: "star", area: .today,
            media: [WhatsNewMedia(assetName: "old", captionKey: "old", altKey: "old")], isRecent: true
        )
        let targetFeature = WhatsNewFeatureItem(
            id: "shared", titleKey: "New title", summaryKey: "New summary", symbolName: "star", area: .today,
            media: [WhatsNewMedia(assetName: "new", captionKey: "new", altKey: "new")]
        )
        let target = release("1.1.0", [feature("target", recent: true), targetFeature])
        let source = release("1.0.1", [sourceFeature])
        let manager = WhatsNewManager(releases: [target, source], historyConsolidations: ["1.0.1": "1.1.0"])
        #expect(manager.announcement(for: target).features.map(\.id) == ["target", "shared"])
        #expect(manager.announcement(for: target).features.last?.titleKey == "New title")
        #expect(manager.announcement(for: target).features.last?.media == targetFeature.media)

        let invalidOrder = WhatsNewManager(releases: [source, target, release("1.0.0", [feature("first")])],
                                          historyConsolidations: ["1.0.1": "1.1.0"])
        #expect(invalidOrder.announcement(for: target).features.map(\.id) == ["target"])
    }

    private func feature(_ id: String, featured: Bool = false, recent: Bool = false) -> WhatsNewFeatureItem {
        WhatsNewFeatureItem(id: id, titleKey: id, summaryKey: id, symbolName: "star", area: .today,
                            isFeatured: featured, isRecent: recent)
    }

    private func release(_ version: String, _ features: [WhatsNewFeatureItem]) -> WhatsNewReleaseData {
        WhatsNewReleaseData(version: version, introKey: version, features: features)
    }

    @MainActor
    @Test("Current highlights ship with localized steps and real bundled resources")
    func bundledAnnouncementMedia() throws {
        let release = try #require(WhatsNewManager.shared.latestRelease)
        let featured = release.features.filter(\.isFeatured)
        #expect(featured.map(\.id) == ["activityRings"])
        let recent = release.features.filter(\.isRecent)
        #expect(recent.map(\.id) ==
                ["activityRings", "recoverySleep", "nextSetCoach", "cardioEnvironment",
                 "periodHistoryShare", "workoutSharePreview", "inBodyReview", "nacreTheme"])
        #expect(recent.map { $0.media.count } == [3, 2, 3, 3, 3, 2, 2, 2])
        #expect(Set(release.features.map(\.id)).count == release.features.count)
        let previous = try #require(WhatsNewManager.shared.currentRelease(for: "1.0.0"))
        let patch = try #require(WhatsNewManager.shared.currentRelease(for: "1.0.1"))
        let release140 = try #require(WhatsNewManager.shared.currentRelease(for: "1.4.0"))
        let lastRelease = try #require(WhatsNewManager.shared.currentRelease(for: "1.3.0"))
        let priorRelease = try #require(WhatsNewManager.shared.currentRelease(for: "1.2.0"))
        let earlierRelease = try #require(WhatsNewManager.shared.currentRelease(for: "1.1.0"))
        #expect(Set(release.features.map(\.id)).isSuperset(of: release140.features.map(\.id)))

        #expect(previous.features.filter(\.isFeatured).map(\.id) == ["redBreathTheme"])
        #expect(previous.features.count == 21)
        #expect(patch.features.count == 28)
        #expect(lastRelease.features.filter(\.isFeatured).map(\.id) == ["badgeUniverse"])
        let releases = [previous, patch, earlierRelease, priorRelease, lastRelease, release140, release]
        for feature in releases.flatMap(\.features) {
            #expect(!feature.media.isEmpty, "Missing visual evidence for \(feature.id)")
            #expect(WhatsNewArtwork.thumbnail(for: feature) != nil, "Missing thumbnail for \(feature.id)")
            #expect(feature.platform?.isEmpty == false, "Missing supported devices for \(feature.id)")
            #expect(feature.path?.isEmpty == false)
            for media in feature.media {
                #expect(WhatsNewArtwork.image(named: media.assetName) != nil, "Missing bundle image \(media.assetName)")
                #expect(!media.captionKey.isEmpty && !media.altKey.isEmpty)
            }
            if let name = feature.videoResource {
                let bundled = Bundle.main.url(forResource: name, withExtension: "mp4", subdirectory: "ArtistEditions")
                    ?? Bundle.main.url(forResource: name, withExtension: "mp4")
                #expect(bundled != nil, "Missing bundle video \(name)")
            }
        }
        #expect(release.features.first { $0.id == "redBreathTheme" }?.videoResource == "redBreath")
    }

    @MainActor
    @Test("Historical thumbnail prefers a portrait HEIC over a wide first image")
    func historicalThumbnailPreservesPortraitSelection() throws {
        let release = try #require(WhatsNewManager.shared.currentRelease(for: "1.1.0"))
        let feature = try #require(release.features.first { $0.id == "todayEnergy" })
        let original = try #require(WhatsNewArtwork.image(named: "WhatsNew/EnergyEstimate"))
        let expected = try #require(WhatsNewArtwork.image(named: "WhatsNew/EnergyTimeline"))
        let thumbnail = try #require(WhatsNewArtwork.thumbnail(for: feature))

        #expect(original.size.width > original.size.height)
        #expect(expected.size.height > expected.size.width)
        #expect(thumbnail.size == expected.size)
    }

}
