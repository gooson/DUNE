import Foundation
import SwiftUI
import Testing
import UIKit
@testable import DUNE

@Suite("AppTheme")
struct AppThemeTests {
    @Test("Raw values are stable (persisted in UserDefaults)")
    func rawValuesStable() {
        #expect(AppTheme.desertWarm.rawValue == "desertWarm")
        #expect(AppTheme.oceanCool.rawValue == "oceanCool")
        #expect(AppTheme.forestGreen.rawValue == "forestGreen")
        #expect(AppTheme.sakuraCalm.rawValue == "sakuraCalm")
        #expect(AppTheme.arcticDawn.rawValue == "arcticDawn")
        #expect(AppTheme.solarPop.rawValue == "solarPop")
        #expect(AppTheme.contourAtlas.rawValue == "contourAtlas")
        #expect(AppTheme.waterLilies.rawValue == "waterLilies")
        #expect(AppTheme.patisserie.rawValue == "patisserie")
        #expect(AppTheme.crimsonWake.rawValue == "crimsonWake")
        #expect(AppTheme.quietHand.rawValue == "quietHand")
        #expect(AppTheme.redBreath.rawValue == "redBreath")
    }

    @Test("Codable round-trip preserves identity")
    func codableRoundTrip() throws {
        for theme in AppTheme.allCases {
            let data = try JSONEncoder().encode(theme)
            let decoded = try JSONDecoder().decode(AppTheme.self, from: data)
            #expect(decoded == theme)
        }
    }

    @Test("CaseIterable includes all themes")
    func allCases() {
        #expect(AppTheme.allCases.count == 13)
        #expect(AppTheme.allCases.contains(.desertWarm))
        #expect(AppTheme.allCases.contains(.oceanCool))
        #expect(AppTheme.allCases.contains(.forestGreen))
        #expect(AppTheme.allCases.contains(.sakuraCalm))
        #expect(AppTheme.allCases.contains(.arcticDawn))
        #expect(AppTheme.allCases.contains(.solarPop))
        #expect(AppTheme.allCases.contains(.contourAtlas))
        #expect(AppTheme.allCases.contains(.waterLilies))
        #expect(AppTheme.allCases.contains(.patisserie))
        #expect(AppTheme.allCases.contains(.crimsonWake))
        #expect(AppTheme.allCases.contains(.quietHand))
        #expect(AppTheme.allCases.contains(.redBreath))
        #expect(AppTheme.allCases.contains(.nacre))
    }

    @Test("Init from unknown rawValue returns nil")
    func unknownRawValue() {
        #expect(AppTheme(rawValue: "neonPunk") == nil)
        #expect(AppTheme(rawValue: "") == nil)
    }

    @Test("Persisted rawValue resolver normalizes legacy artic aliases")
    func persistedRawValueResolver() {
        #expect(AppTheme.resolvedTheme(fromPersistedRawValue: "artic") == .arcticDawn)
        #expect(AppTheme.resolvedTheme(fromPersistedRawValue: "articDawn") == .arcticDawn)
        #expect(AppTheme.resolvedTheme(fromPersistedRawValue: " arcticDawn ") == .arcticDawn)
        #expect(AppTheme.normalizedRawValue(fromPersistedRawValue: "articDawn") == AppTheme.arcticDawn.rawValue)
        #expect(AppTheme.resolvedTheme(fromPersistedRawValue: " redBreath ") == .redBreath)
    }

    @Test("Asset prefix mapping is stable for each theme")
    func assetPrefixMapping() {
        #expect(AppTheme.desertWarm.assetPrefix == nil)
        #expect(AppTheme.oceanCool.assetPrefix == "Ocean")
        #expect(AppTheme.forestGreen.assetPrefix == "Forest")
        #expect(AppTheme.sakuraCalm.assetPrefix == "Sakura")
        #expect(AppTheme.arcticDawn.assetPrefix == "Arctic")
        #expect(AppTheme.solarPop.assetPrefix == "Solar")
        #expect(AppTheme.contourAtlas.assetPrefix == "Contour")
        #expect(AppTheme.waterLilies.assetPrefix == "Lily")
        #expect(AppTheme.patisserie.assetPrefix == "Patisserie")
        #expect(AppTheme.crimsonWake.assetPrefix == "CrimsonWake")
        #expect(AppTheme.quietHand.assetPrefix == "QuietHand")
        #expect(AppTheme.redBreath.assetPrefix == "RedBreath")
    }

    @Test("usesGlassBorder returns true for glass-border themes")
    func glassBorderThemes() {
        let glassThemes: [AppTheme] = [.sakuraCalm, .arcticDawn, .solarPop, .waterLilies, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre]
        let plainThemes: [AppTheme] = [.desertWarm, .oceanCool, .forestGreen, .contourAtlas]

        for theme in glassThemes {
            #expect(theme.usesGlassBorder == true)
        }
        for theme in plainThemes {
            #expect(theme.usesGlassBorder == false)
        }
    }

    @Test("Contour selection survives persisted-value normalization")
    func contourPersistence() {
        #expect(AppTheme.resolvedTheme(fromPersistedRawValue: " contourAtlas ") == .contourAtlas)
        #expect(AppTheme.normalizedRawValue(fromPersistedRawValue: "contourAtlas") == "contourAtlas")
    }

    @Test("Water Lilies selection survives persisted-value normalization")
    func waterLiliesPersistence() {
        #expect(AppTheme.resolvedTheme(fromPersistedRawValue: " waterLilies ") == .waterLilies)
        #expect(AppTheme.normalizedRawValue(fromPersistedRawValue: "waterLilies") == "waterLilies")
    }

    @Test("Pâtisserie selection survives persisted-value normalization")
    func patisseriePersistence() {
        #expect(AppTheme.resolvedTheme(fromPersistedRawValue: " patisserie ") == .patisserie)
        #expect(AppTheme.normalizedRawValue(fromPersistedRawValue: "patisserie") == "patisserie")
    }

    @Test("Maritime themes survive persisted-value normalization")
    func maritimePersistence() {
        for theme in [AppTheme.crimsonWake, .quietHand] {
            #expect(AppTheme.resolvedTheme(fromPersistedRawValue: " \(theme.rawValue) ") == theme)
            #expect(AppTheme.normalizedRawValue(fromPersistedRawValue: theme.rawValue) == theme.rawValue)
        }
    }

    @Test("Every selectable theme has a bundled artist edition")
    @MainActor
    func installedArtistEditions() {
        for theme in AppTheme.allCases {
            #expect(ArtistThemeEdition.forTheme(theme) != nil, "Missing artist edition for \(theme.rawValue)")
        }
    }

    @Test("Pâtisserie text remains readable on its paper and card surfaces")
    @MainActor
    func patisserieContrast() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            for foregroundName in ["PatisserieInk", "PatisserieAccent", "PatisserieSand"] {
                let foreground = try #require(UIColor(named: foregroundName)).resolvedColor(with: traits)
                for backgroundName in ["PatisserieBackground", "PatisserieCardBackground"] {
                    let background = try #require(UIColor(named: backgroundName)).resolvedColor(with: traits)
                    #expect(contrast(foreground, on: background) >= 4.5,
                            "\(foregroundName) must remain readable on \(backgroundName) in \(style)")
                }
            }
        }
    }

    @Test("Every theme resolves required themed color assets")
    @MainActor
    func requiredAssets() throws {
        let suffixes = [
            "Accent", "Bronze", "Dusk", "Sand", "CardBackground",
            "TabTrain", "TabWellness", "TabLife",
            "ScoreExcellent", "ScoreGood", "ScoreFair", "ScoreTired", "ScoreWarning",
            "MetricHRV", "MetricRHR", "MetricHeartRate", "MetricSleep", "MetricActivity", "MetricSteps", "MetricBody",
            "WeatherRain", "WeatherSnow", "WeatherCloudy", "WeatherNight"
        ]
        let defaultNames = [
            "Accent": "AccentColor", "Bronze": "DesertBronze",
            "Dusk": "DesertDusk", "Sand": "SandMuted"
        ]
        for theme in AppTheme.allCases {
            for suffix in suffixes {
                let name = theme.themedAssetName(defaultAsset: defaultNames[suffix] ?? suffix, variantSuffix: suffix)
                #expect(UIColor(named: name) != nil, "Missing asset for \(theme.rawValue): \(name)")
            }
        }
    }

    @Test("Maritime accent remains readable on its card surface")
    @MainActor
    func maritimeAccentContrast() throws {
        for prefix in ["CrimsonWake", "QuietHand", "Nacre"] {
            for style in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: style)
                let accent = try #require(UIColor(named: "\(prefix)Accent")).resolvedColor(with: traits)
                let card = try #require(UIColor(named: "\(prefix)CardBackground")).resolvedColor(with: traits)
                #expect(contrast(accent, on: card) >= 4.5, "\(prefix) accent must remain readable in \(style)")
            }
        }
    }

    @Test("Contour resolves every required color asset in both appearances")
    @MainActor
    func contourAssets() throws {
        let suffixes = [
            "Accent", "Bronze", "Dusk", "Sand", "Background", "Ink", "CardBackground",
            "TabTrain", "TabWellness", "TabLife",
            "ScoreExcellent", "ScoreGood", "ScoreFair", "ScoreTired", "ScoreWarning",
            "MetricHRV", "MetricRHR", "MetricHeartRate", "MetricSleep", "MetricActivity", "MetricSteps", "MetricBody",
            "WeatherRain", "WeatherSnow", "WeatherCloudy", "WeatherNight"
        ]
        for style in [UIUserInterfaceStyle.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: style)
            for suffix in suffixes {
                let name = AppTheme.contourAtlas.themedAssetName(defaultAsset: "unused", variantSuffix: suffix)
                let color = try #require(UIColor(named: name), "Missing asset: \(name)")
                #expect(color.resolvedColor(with: traits).cgColor.alpha == 1)
            }
            for foreground in ["ContourAccent", "ContourBronze", "ContourSand"] {
                let text = try #require(UIColor(named: foreground)).resolvedColor(with: traits)
                for background in ["ContourBackground", "ContourCardBackground"] {
                    let surface = try #require(UIColor(named: background)).resolvedColor(with: traits)
                    let values = [luminance(text), luminance(surface)].sorted()
                    #expect((values[1] + 0.05) / (values[0] + 0.05) >= 4.5,
                            "\(foreground) must remain readable on \(background)")
                }
            }
        }
    }

    @Test("Today data trace and timestamps stay readable on its dark hero")
    @MainActor
    func todayDataContrast() {
        for scheme in [ColorScheme.light, .dark] {
            let traits = UITraitCollection(userInterfaceStyle: scheme == .light ? .light : .dark)
            for theme in AppTheme.allCases {
                let palette = ScoreHeroPalette(theme: theme, colorScheme: scheme)
                let surface = UIColor(palette.surface).resolvedColor(with: traits)
                let line = UIColor(palette.trendLine).resolvedColor(with: traits)
                let caption = UIColor(palette.muted).resolvedColor(with: traits)
                #expect(contrast(line, on: surface) >= 3,
                        "\(theme.rawValue) \(scheme): real trend must remain distinguishable")
                #expect(contrast(caption, on: surface) >= 4.5,
                        "\(theme.rawValue) \(scheme): small time labels must remain readable")
            }
        }
    }

    private func contrast(_ foreground: UIColor, on background: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        foreground.getRed(&r, green: &g, blue: &b, alpha: &a)
        background.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let composite = UIColor(red: r * a + br * (1 - a), green: g * a + bg * (1 - a),
                                blue: b * a + bb * (1 - a), alpha: 1)
        let values = [luminance(composite), luminance(background)].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    private func luminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let linear = [r, g, b].map { value in
            let value = Double(value)
            return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722
    }
}
