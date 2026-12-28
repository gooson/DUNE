import SwiftUI

extension AppTheme {
    /// Prefix for themed assets.
    ///
    /// Desert is the default/base theme and uses unprefixed asset names.
    var assetPrefix: String? {
        switch self {
        case .desertWarm:
            nil
        case .oceanCool:
            "Ocean"
        case .forestGreen:
            "Forest"
        case .sakuraCalm:
            "Sakura"
        case .arcticDawn:
            "Arctic"
        case .solarPop:
            "Solar"
        case .contourAtlas:
            "Contour"
        case .waterLilies:
            "Lily"
        case .patisserie:
            "Patisserie"
        case .crimsonWake:
            "CrimsonWake"
        case .quietHand:
            "QuietHand"
        case .redBreath:
            "RedBreath"
        case .nacre:
            "Nacre"
        }
    }

    /// Resolves an asset name using theme prefix conventions.
    ///
    /// - Parameters:
    ///   - defaultAsset: Asset name used by the default Desert theme.
    ///   - variantSuffix: Suffix appended to theme prefix for non-default themes.
    /// - Returns: Resolved asset name for the current theme.
    func themedAssetName(defaultAsset: String, variantSuffix: String) -> String {
        guard let prefix = assetPrefix else { return defaultAsset }
        return "\(prefix)\(variantSuffix)"
    }
}

private extension AppTheme {
    func themedColor(defaultAsset: String, variantSuffix: String) -> Color {
        Color(themedAssetName(defaultAsset: defaultAsset, variantSuffix: variantSuffix))
    }
}

// MARK: - Primary Accent & Brand Colors

extension AppTheme {
    /// Primary accent color (replaces warmGlow / OceanAccent / ForestAccent).
    var accentColor: Color {
        themedColor(defaultAsset: "AccentColor", variantSuffix: "Accent")
    }

    /// Foreground for a prominent button filled with this theme's accent.
    func prominentButtonForegroundColor(for colorScheme: ColorScheme) -> Color {
        var environment = EnvironmentValues()
        environment.colorScheme = colorScheme
        let color = accentColor.resolve(in: environment)
        let luminance = 0.2126 * color.linearRed + 0.7152 * color.linearGreen + 0.0722 * color.linearBlue
        return luminance < 0.179 ? .white : .black
    }

    /// Bronze/copper for hero text gradient start.
    var bronzeColor: Color {
        themedColor(defaultAsset: "DesertBronze", variantSuffix: "Bronze")
    }

    /// Cool secondary for ring bottom, gradient end.
    var duskColor: Color {
        themedColor(defaultAsset: "DesertDusk", variantSuffix: "Dusk")
    }

    /// Muted decorative text.
    var sandColor: Color {
        themedColor(defaultAsset: "SandMuted", variantSuffix: "Sand")
    }
}

// MARK: - Tab Wave Colors

extension AppTheme {
    var tabTodayColor: Color { accentColor }

    var tabTrainColor: Color {
        themedColor(defaultAsset: "TabTrain", variantSuffix: "TabTrain")
    }

    var tabWellnessColor: Color {
        themedColor(defaultAsset: "TabWellness", variantSuffix: "TabWellness")
    }

    var tabLifeColor: Color {
        themedColor(defaultAsset: "TabLife", variantSuffix: "TabLife")
    }
}

// MARK: - Gradients

extension AppTheme {
    /// Hero/metric value text gradient — Bronze → Accent horizontal blend.
    var heroTextGradient: LinearGradient {
        LinearGradient(
            colors: [bronzeColor, accentColor],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    /// Detail view score text gradient — Bronze → Dusk vertical.
    var detailScoreGradient: LinearGradient {
        LinearGradient(
            colors: [bronzeColor, duskColor],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Section title accent bar gradient.
    var sectionAccentGradient: LinearGradient {
        LinearGradient(
            colors: [accentColor.opacity(DS.Opacity.strong), duskColor.opacity(DS.Opacity.border)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Card background gradient — theme accent → clear.
    var cardBackgroundGradient: LinearGradient {
        LinearGradient(
            colors: [accentColor.opacity(DS.Opacity.subtle), .clear],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - Ocean Wave-Specific Colors

extension AppTheme {
    /// Deepest ocean wave layer (back).
    var oceanDeepColor: Color { Color("OceanDeep") }

    /// Middle ocean wave layer.
    var oceanMidColor: Color { Color("OceanMid") }

    /// Surface ocean wave layer (front).
    var oceanSurfaceColor: Color { Color("OceanSurface") }

    /// Foam highlight on wave crests.
    var oceanFoamColor: Color { Color("OceanFoam") }

    /// Soft blue-gray mist.
    var oceanMistColor: Color { Color("OceanMist") }
}

// MARK: - Arctic Wave-Specific Colors

extension AppTheme {
    /// Deep arctic haze layer (back).
    var arcticDeepColor: Color { Color("ArcticDeep") }

    /// Aurora ribbon glow layer (mid).
    var arcticAuroraColor: Color { Color("ArcticAurora") }

    /// Frost highlight layer (front).
    var arcticFrostColor: Color { Color("ArcticFrost") }
}

// MARK: - Solar Wave-Specific Colors

extension AppTheme {
    /// Deep ember layer (back).
    var solarEmberColor: Color { Color("SolarEmber") }

    /// Warm core layer (mid).
    var solarCoreColor: Color { Color("SolarCore") }

    /// Bright glow layer (front).
    var solarGlowColor: Color { Color("SolarGlow") }
}

// MARK: - Score Colors

extension AppTheme {
    var scoreExcellent: Color {
        themedColor(defaultAsset: "ScoreExcellent", variantSuffix: "ScoreExcellent")
    }

    var scoreGood: Color {
        themedColor(defaultAsset: "ScoreGood", variantSuffix: "ScoreGood")
    }

    var scoreFair: Color {
        themedColor(defaultAsset: "ScoreFair", variantSuffix: "ScoreFair")
    }

    var scoreTired: Color {
        themedColor(defaultAsset: "ScoreTired", variantSuffix: "ScoreTired")
    }

    var scoreWarning: Color {
        themedColor(defaultAsset: "ScoreWarning", variantSuffix: "ScoreWarning")
    }
}

// MARK: - Metric Colors

extension AppTheme {
    var metricHRV: Color {
        themedColor(defaultAsset: "MetricHRV", variantSuffix: "MetricHRV")
    }

    var metricRHR: Color {
        themedColor(defaultAsset: "MetricRHR", variantSuffix: "MetricRHR")
    }

    var metricHeartRate: Color {
        themedColor(defaultAsset: "MetricHeartRate", variantSuffix: "MetricHeartRate")
    }

    var metricSleep: Color {
        themedColor(defaultAsset: "MetricSleep", variantSuffix: "MetricSleep")
    }

    var metricActivity: Color {
        themedColor(defaultAsset: "MetricActivity", variantSuffix: "MetricActivity")
    }

    var metricSteps: Color {
        themedColor(defaultAsset: "MetricSteps", variantSuffix: "MetricSteps")
    }

    var metricBody: Color {
        themedColor(defaultAsset: "MetricBody", variantSuffix: "MetricBody")
    }
}

// MARK: - Weather Colors (Theme-Aware)

extension AppTheme {
    var weatherClearColor: Color { accentColor }

    var weatherRainColor: Color {
        themedColor(defaultAsset: "WeatherRain", variantSuffix: "WeatherRain")
    }

    var weatherSnowColor: Color {
        themedColor(defaultAsset: "WeatherSnow", variantSuffix: "WeatherSnow")
    }

    var weatherCloudyColor: Color {
        themedColor(defaultAsset: "WeatherCloudy", variantSuffix: "WeatherCloudy")
    }

    var weatherNightColor: Color {
        themedColor(defaultAsset: "WeatherNight", variantSuffix: "WeatherNight")
    }

    var weatherWindColor: Color { sandColor }
}

#if os(iOS)
// MARK: - Outdoor Fitness Level Colors

extension AppTheme {
    func outdoorFitnessColor(for level: OutdoorFitnessLevel) -> Color {
        switch level {
        case .great:   scoreExcellent
        case .okay:    scoreGood
        case .caution: scoreTired
        case .indoor:  scoreWarning
        }
    }
}
#endif

// MARK: - Glass Border Classification

extension AppTheme {
    /// Whether this theme uses a glass-style card border with custom surface gradients.
    var usesGlassBorder: Bool {
        switch self {
        case .sakuraCalm, .arcticDawn, .solarPop, .waterLilies, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre: true
        case .desertWarm, .oceanCool, .forestGreen, .contourAtlas: false
        }
    }
}

// MARK: - Card Surface

extension AppTheme {
    /// Leave space between the navigation controls and the first card for the full artwork.
    var tabArtworkTopPadding: CGFloat { self == .nacre ? 72 : 0 }

    var cardBackground: Color {
        themedColor(defaultAsset: "CardBackground", variantSuffix: "CardBackground")
    }

    /// Arctic and Solar directions use dark compact previews in both appearances.
    var directionPreviewBackground: LinearGradient {
        let colors: [Color]
        switch self {
        case .arcticDawn:
            colors = [Color(red: 0.125, green: 0.243, blue: 0.365), Color(red: 0.078, green: 0.165, blue: 0.282)]
        case .solarPop:
            colors = [Color(red: 0.439, green: 0.251, blue: 0.196), Color(red: 0.275, green: 0.173, blue: 0.165)]
        default:
            colors = [cardBackground, cardBackground]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var directionPreviewTextColor: Color {
        self == .arcticDawn || self == .solarPop ? .white : .primary
    }

    /// Compact preview actions stay readable on the direction's actual card surface.
    func directionPreviewActionColor(for colorScheme: ColorScheme) -> Color {
        switch self {
        case .oceanCool where colorScheme == .light:
            Color(red: 0.090, green: 0.435, blue: 0.514)
        case .forestGreen where colorScheme == .light:
            Color(red: 0.541, green: 0.392, blue: 0.114)
        case .sakuraCalm where colorScheme == .light:
            Color(red: 0.678, green: 0.243, blue: 0.404)
        case .solarPop:
            Color(red: 1, green: 0.722, blue: 0.478)
        default:
            accentColor
        }
    }
}

// MARK: - Display Name

extension AppTheme {
    /// Opaque contour surfaces need a readable neutral instead of translucent tertiary text.
    var secondaryTextColor: Color {
        self == .contourAtlas ? sandColor : DS.Color.textSecondary
    }

    var tertiaryTextStyle: AnyShapeStyle {
        self == .contourAtlas ? AnyShapeStyle(sandColor) : AnyShapeStyle(.tertiary)
    }
}

extension AppTheme {
    var displayNameResource: LocalizedStringResource {
        switch self {
        case .desertWarm: "Desert Warm"
        case .oceanCool: "Ocean Cool"
        case .forestGreen: "Forest Green"
        case .sakuraCalm: "Sakura Calm"
        case .arcticDawn: "Arctic Dawn"
        case .solarPop: "Solar Pop"
        case .contourAtlas: "Contour Atlas"
        case .waterLilies: "Water Lilies"
        case .patisserie: "Pâtisserie"
        case .crimsonWake: "Crimson Wake"
        case .quietHand: "The Quiet Hand"
        case .redBreath: "Red Breath"
        case .nacre: "Nacre"
        }
    }

    var displayName: String { String(localized: displayNameResource) }
}
