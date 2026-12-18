import Foundation
import Testing
import UIKit
@testable import DUNE

@Suite("AppIconStyle")
struct AppIconStyleTests {
    @Test("Approved silhouettes and default remain stable")
    func approvedStyles() {
        #expect(AppIconStyle.allCases.map(\.sourceConceptNumber) == [82, 71, 87])
        #expect(AppIconStyle.defaultStyle == .interleave)
        #expect(AppIconStyle(rawValue: "interleave") == .interleave)
        #expect(AppIconStyle(rawValue: "ocean") == .ocean)
        #expect(AppIconStyle(rawValue: "flow") == .flow)
    }

    @Test("Exactly three Home Screen icons and every themed launch brand are bundled")
    @MainActor
    func completeAssetAndBundleContract() throws {
        let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let primary = try #require(icons["CFBundlePrimaryIcon"] as? [String: Any])
        let alternates = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
        var names = Set<String>()
        #expect(primary["CFBundleIconName"] as? String == "AppIcon")
        for style in AppIconStyle.allCases {
            #expect(UIImage(named: style.previewAssetName) != nil)
            if let name = style.alternateIconName {
                #expect(alternates[name] != nil, "Missing alternate icon \(name)")
                names.insert(name)
            } else {
                #expect(style == .defaultStyle)
            }
            for theme in AppTheme.allCases {
                #expect(UIImage(named: style.launchBrandAssetName(for: theme)) != nil)
            }
        }
        #expect(names == ["AppIcon-ocean-desertWarm", "AppIcon-flow-desertWarm"])
        #expect(Set(alternates.keys) == names)
    }

    @Test("Default theme uses P04 while every other theme owns its palette")
    func paletteMapping() {
        #expect(AppTheme.desertWarm.appIconPaletteName == String(localized: "Coral × Sand"))
        #expect(AppTheme.oceanCool.appIconPaletteName == String(localized: "Mint × Periwinkle"))
        #expect(AppTheme.forestGreen.appIconPaletteName == String(localized: "Sage × Cream"))
        #expect(AppTheme.patisserie.appIconPaletteName == String(localized: "Rose × Cream"))
        #expect(AppTheme.crimsonWake.appIconPaletteName == String(localized: "Crimson × Brass"))
        #expect(AppTheme.quietHand.appIconPaletteName == String(localized: "Oxblood × Amber"))
        #expect(AppTheme.redBreath.appIconPaletteName == AppTheme.crimsonWake.appIconPaletteName)
        #expect(Set(AppTheme.allCases.map(\.appIconPaletteName)).count == AppTheme.allCases.count - 1)
    }

    @Test("Persisted icon choice survives defaults round trip")
    func persistence() throws {
        let suite = "AppIconStyleTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(AppIconStyle.flow.rawValue, forKey: AppIconStyle.storageKey)
        #expect(AppIconStyle(rawValue: defaults.string(forKey: AppIconStyle.storageKey) ?? "") == .flow)
    }
}
