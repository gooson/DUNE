import Foundation
import Testing
import UIKit
@testable import DUNE

@Suite("WhatsNewManager")
struct WhatsNewManagerTests {
    @Test("The first public release includes features from every app area")
    func firstPublicRelease() throws {
        let manager = WhatsNewManager.shared
        let release = try #require(manager.latestRelease)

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

    @Test("Public catalog has one release and excludes prerelease versions")
    func singlePublicRelease() throws {
        let url = try #require(Bundle.main.url(forResource: "catalog", withExtension: "json"))
        let catalog = try JSONDecoder().decode(WhatsNewCatalogIndex.self, from: Data(contentsOf: url))
        #expect(catalog.releases.map(\.version) == ["1.0.0"])
        #expect(WhatsNewManager.shared.currentRelease(for: "0.9.0") == nil)
    }

    @Test("Two-component app version resolves to the public release, without matching unrelated patches")
    func matchesPublicVersion() throws {
        let manager = WhatsNewManager.shared
        let version = manager.currentAppVersion()
        let release = try #require(manager.currentRelease(for: version))

        #expect(release.version == "1.0.0")
        #expect(manager.currentRelease(for: "1.0") == release)
        #expect(manager.currentRelease(for: "1.0.0") == release)
        #expect(manager.currentRelease(for: "1.0.1") == nil)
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

    @MainActor
    @Test("Current highlights ship with localized steps and real bundled resources")
    func bundledAnnouncementMedia() throws {
        let release = try #require(WhatsNewManager.shared.latestRelease)
        let featured = release.features.filter(\.isFeatured)
        #expect(featured.map(\.id) == ["redBreathTheme"])
        #expect(release.features.filter(\.isRecent).map(\.id) ==
                ["redBreathTheme", "stairFloorEstimate", "watchRestAdjustment", "dayTimeline"])

        // The original text-only entries stay available until replacement captures are reviewed.
        let originalTextOnlyIDs: Set<String> = [
            "siriHealthQueries", "notifications", "widgets", "exerciseLogging", "trainingReadiness",
            "muscleMap", "personalRecordsRevamp", "treadmillIncline", "advancedSleepAnalysis", "sleepDebt",
            "postureAssessment", "habits", "watchWorkoutLiveActivity", "encryptedRecordBackup", "artistThemes"
        ]
        let requiredHighlightIDs: Set<String> = [
            "redBreathTheme", "stairFloorEstimate", "watchRestAdjustment", "dayTimeline", "conditionScore",
            "cardioRouteSharing"
        ]
        #expect(Set(release.features.filter { !$0.media.isEmpty }.map(\.id)).isSuperset(of: requiredHighlightIDs))

        for feature in release.features {
            if !originalTextOnlyIDs.contains(feature.id) {
                #expect(!feature.media.isEmpty, "Missing visual evidence for \(feature.id)")
                #expect(feature.platform?.isEmpty == false, "Missing supported devices for \(feature.id)")
            }
            for media in feature.media {
                #expect(UIImage(named: media.assetName) != nil, "Missing bundle image \(media.assetName)")
                #expect(!media.captionKey.isEmpty && !media.altKey.isEmpty)
            }
            if let name = feature.videoResource {
                let bundled = Bundle.main.url(forResource: name, withExtension: "mp4", subdirectory: "ArtistEditions")
                    ?? Bundle.main.url(forResource: name, withExtension: "mp4")
                #expect(bundled != nil, "Missing bundle video \(name)")
            }
        }
        #expect(featured.first?.videoResource == "redBreath")
    }

}
