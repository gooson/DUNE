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

    @Test("Public catalog lists the current patch first and excludes prerelease versions")
    func publicReleases() throws {
        let url = try #require(Bundle.main.url(forResource: "catalog", withExtension: "json"))
        let catalog = try JSONDecoder().decode(WhatsNewCatalogIndex.self, from: Data(contentsOf: url))
        #expect(catalog.releases.map(\.version) == ["1.0.1", "1.0.0"])
        #expect(WhatsNewManager.shared.currentRelease(for: "0.9.0") == nil)
    }

    @Test("Two-component app version resolves to the public release, without matching unrelated patches")
    func matchesPublicVersion() throws {
        let manager = WhatsNewManager.shared
        let release = try #require(manager.currentRelease(for: "1.0"))
        #expect(release.version == "1.0.0")
        #expect(manager.currentRelease(for: "1.0.0") == release)
        let patch = try #require(manager.currentRelease(for: manager.currentAppVersion()))
        #expect(patch.version == "1.0.1")
        #expect(patch == manager.latestRelease)
        #expect(manager.currentRelease(for: "1.0.2") == nil)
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
        #expect(featured.map(\.id) == ["life-quick-water"])
        #expect(release.features.filter(\.isRecent).map(\.id) ==
                ["life-quick-water", "nightlySleepPlan", "bodyAgeBeta", "stressContext", "workoutShareCard", "caffeineHistory",
                 "equipmentFloors"])
        #expect(Set(release.features.map(\.id)).count == release.features.count)
        let previous = try #require(WhatsNewManager.shared.currentRelease(for: "1.0.0"))
        #expect(Set(release.features.map(\.id)).isSuperset(of: previous.features.map(\.id)))

        #expect(previous.features.filter(\.isFeatured).map(\.id) == ["redBreathTheme"])
        #expect(previous.features.count == 21)
        #expect(release.features.count == 28)
        for feature in previous.features + release.features {
            #expect(!feature.media.isEmpty, "Missing visual evidence for \(feature.id)")
            #expect(feature.platform?.isEmpty == false, "Missing supported devices for \(feature.id)")
            #expect(feature.path?.isEmpty == false)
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
        #expect(release.features.first { $0.id == "redBreathTheme" }?.videoResource == "redBreath")
    }

}
