import SwiftUI

/// DUNE Design System — single source of truth for all visual tokens.
enum DS {
    // MARK: - Color

    enum Color {
        // Score gradient (5 levels)
        static let scoreExcellent = SwiftUI.Color("ScoreExcellent")
        static let scoreGood      = SwiftUI.Color("ScoreGood")
        static let scoreFair      = SwiftUI.Color("ScoreFair")
        static let scoreTired     = SwiftUI.Color("ScoreTired")
        static let scoreWarning   = SwiftUI.Color("ScoreWarning")

        // Metric category (distinguishable when shown together)
        static let hrv       = SwiftUI.Color("MetricHRV")
        static let rhr       = SwiftUI.Color("MetricRHR")
        static let heartRate = SwiftUI.Color("MetricHeartRate")
        static let sleep     = SwiftUI.Color("MetricSleep")
        static let activity  = SwiftUI.Color("MetricActivity")
        /// Readable label on the light activity fill in both appearances.
        static let onActivity = SwiftUI.Color(red: 0.07, green: 0.08, blue: 0.09)
        static let steps     = SwiftUI.Color("MetricSteps")
        static let body      = SwiftUI.Color("MetricBody")
        static let posture   = SwiftUI.Color("MetricPosture")
        static let vitals    = SwiftUI.Color("WellnessVitals")
        static let fitness   = SwiftUI.Color("WellnessFitness")

        // Heart Rate Zones (5 levels)
        static let zone1 = SwiftUI.Color("HRZone1")
        static let zone2 = SwiftUI.Color("HRZone2")
        static let zone3 = SwiftUI.Color("HRZone3")
        static let zone4 = SwiftUI.Color("HRZone4")
        static let zone5 = SwiftUI.Color("HRZone5")

        // Feedback
        static let positive = SwiftUI.Color("Positive")
        static let negative = SwiftUI.Color("Negative")
        static let caution  = SwiftUI.Color("Caution")
        /// Readable label on the bright semantic fills used by prominent actions.
        static let onBrightAction = onActivity

        // Text
        static let textSecondary = SwiftUI.Color("TextSecondary")
        static let textTertiary  = SwiftUI.Color("TextTertiary")

        // Surface
        static let cardBackground = SwiftUI.Color("CardBackground")
        static let surfacePrimary = SwiftUI.Color("SurfacePrimary")

        // Warm glow (derived from AccentColor for icon-aligned highlights)
        static let warmGlow = SwiftUI.Color("AccentColor")

        // Desert Palette — extracted from Desert Horizon ring gradient
        static let desertDusk   = SwiftUI.Color("DesertDusk")    // Cool blue-gray (ring bottom)
        static let desertBronze = SwiftUI.Color("DesertBronze")  // Copper/bronze (ring number)
        static let sandMuted    = SwiftUI.Color("SandMuted")     // Muted sand (decorative text)
        /// Semantic alias — primary readable text on dark warm backgrounds.
        static let primaryText  = sandMuted

        // Activity Category Colors — Desert Horizon Chart Palette
        static let activityCardio    = SwiftUI.Color("ActivityCardio")    // Desert Gold
        static let activityStrength  = SwiftUI.Color("ActivityStrength")  // Copper
        static let activityMindBody  = SwiftUI.Color("ActivityMindBody")  // Dusk Lavender
        static let activityDance     = SwiftUI.Color("ActivityDance")     // Desert Rose
        static let activityCombat    = SwiftUI.Color("ActivityCombat")    // Terracotta
        static let activitySports    = SwiftUI.Color("ActivitySports")    // Dusk Slate
        static let activityWater     = SwiftUI.Color("ActivityWater")     // Oasis Teal
        static let waterAction       = SwiftUI.Color("WaterAction")
        static let activityWinter    = SwiftUI.Color("ActivityWinter")    // Twilight
        static let activityOutdoor   = SwiftUI.Color("ActivityOutdoor")   // Desert Sage
        static let activityOther     = SwiftUI.Color("ActivityOther")     // Warm Stone

        // Weather condition colors — Desert Horizon extensions
        static let weatherRain   = SwiftUI.Color("WeatherRain")    // Oasis rain — cool teal
        static let weatherSnow   = SwiftUI.Color("WeatherSnow")    // Frost sand — muted ivory
        static let weatherCloudy = SwiftUI.Color("WeatherCloudy")  // Cloud shadow — desertDusk family
        static let weatherNight  = SwiftUI.Color("WeatherNight")   // Desert night — deep indigo

        // Tab wave identity — Desert Horizon palette
        static let tabTrain    = SwiftUI.Color("TabTrain")     // Desert Coral
        static let tabWellness = SwiftUI.Color("TabWellness")  // Oasis Teal
        static let tabLife     = SwiftUI.Color("TabLife")       // Desert Amber
        /// Type-erased primaryText with hierarchical fallback for ternary expressions.
        static func primaryTextStyle(
            active: Bool,
            fallback: AnyShapeStyle = AnyShapeStyle(.tertiary)
        ) -> AnyShapeStyle {
            active ? AnyShapeStyle(primaryText) : fallback
        }
    }

    // MARK: - Opacity

    enum Opacity {
        /// Background wave decorations, empty-state fills (0.06)
        static let subtle: Double = 0.06
        /// Card shadow, badge background tint (0.08)
        static let light: Double = 0.08
        /// Tab background gradient mid-stop (0.10)
        static let medium: Double = 0.10
        /// Card border in dark mode (0.15)
        static let border: Double = 0.15
        /// Overlay tint, no-data fills (0.20)
        static let overlay: Double = 0.20
        /// Card border in light mode (0.25)
        static let cardBorder: Double = 0.25
        /// Hero card border highlight (0.30)
        static let strong: Double = 0.30
    }

    // MARK: - Gradient

    enum Gradient {
        /// Tab background gradient fade-out point (slightly below center)
        static let tabBackgroundEnd = UnitPoint(x: 0.5, y: 0.6)
        /// Sheet/modal gradient fade-out point (center)
        static let sheetBackgroundEnd = UnitPoint(x: 0.5, y: 0.5)

        // Hero card ring gradient direction
        static let heroRingStart = UnitPoint(x: 0, y: 0)
        static let heroRingEnd = UnitPoint(x: 1, y: 1)

        /// Hero/metric value text — DesertBronze → WarmGlow horizontal blend
        static let heroText = LinearGradient(
            colors: [DS.Color.desertBronze, DS.Color.warmGlow],
            startPoint: .leading,
            endPoint: .trailing
        )

        /// Detail view score text — DesertBronze → DesertDusk vertical (same as HeroScoreCard ring number)
        static let detailScore = LinearGradient(
            colors: [DS.Color.desertBronze, DS.Color.desertDusk],
            startPoint: .top,
            endPoint: .bottom
        )

        /// Section title accent bar gradient
        static let sectionAccent = LinearGradient(
            colors: [DS.Color.warmGlow.opacity(DS.Opacity.strong), DS.Color.desertDusk.opacity(DS.Opacity.border)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Spacing (4pt grid)

    enum Spacing {
        static let xxs: CGFloat = 2
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
        static let xxxl: CGFloat = 32
    }

    // MARK: - Layout

    enum Layout {
        /// Shared reading column for the four root tabs on regular-width screens.
        static let rootContentMaxWidth: CGFloat = 760
    }

    // MARK: - Corner Radius

    enum Radius {
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 24
    }

    // MARK: - Animation

    enum Animation {
        /// Quick snap (toggles, small state changes)
        static let snappy = SwiftUI.Animation.spring(duration: 0.25, bounce: 0.05)
        /// Standard interaction (cards, transitions)
        static let standard = SwiftUI.Animation.spring(duration: 0.35, bounce: 0.1)
        /// Emphasize (hero elements, large movements)
        static let emphasize = SwiftUI.Animation.spring(duration: 0.6, bounce: 0.15)
        /// Slow entrance (score ring fill)
        static let slow = SwiftUI.Animation.spring(duration: 1.0, bounce: 0.1)
        /// Numeric value changes (score counters)
        static let numeric = SwiftUI.Animation.easeOut(duration: 0.6)
        /// Subtle wave drift (background decoration) tuned for calmer motion.
        static let waveDrift = SwiftUI.Animation.linear(duration: 12).repeatForever(autoreverses: false)
        /// Sand shimmer flash (period transition overlay)
        static let shimmer = SwiftUI.Animation.easeInOut(duration: 0.4)
        /// Weather atmosphere color transition (slow cross-fade)
        static let atmosphereTransition = SwiftUI.Animation.easeInOut(duration: 1.5)

        // MARK: Rich Animation Presets

        /// Card/section entrance (staggered appear)
        static let cardEntrance = SwiftUI.Animation.spring(duration: 0.5, bounce: 0.15)
        /// Press-down feedback (instant feel)
        static let pressDown = SwiftUI.Animation.spring(duration: 0.2, bounce: 0.0)
        /// Press-up release (bouncy return)
        static let pressUp = SwiftUI.Animation.spring(duration: 0.4, bounce: 0.15)
        /// Chart draw reveal (left-to-right)
        static let chartDraw = SwiftUI.Animation.easeOut(duration: 0.8)

        /// Stagger delay for sequential card/section appearance.
        /// - Parameters:
        ///   - index: Position in sequence (0-based).
        ///   - base: Delay per item in seconds.
        ///   - maxIndex: Maximum index to apply delay (items beyond appear simultaneously).
        static func staggerDelay(index: Int, base: Double = 0.06, maxIndex: Int = 12) -> Double {
            Double(min(index, maxIndex)) * base
        }
    }

    // MARK: - Typography (Dynamic Type compatible)

    enum Typography {
        /// Large score display (detail views). Scales with Dynamic Type via .largeTitle base.
        static let heroScore = Font.system(.largeTitle, design: .rounded, weight: .bold)
        /// Card-level score display (hero card, summary header). Scales with Dynamic Type via .title base.
        static let cardScore = Font.system(.title, design: .rounded, weight: .bold)
        /// Section headers.
        static let sectionTitle = Font.title3.weight(.semibold)
    }
}
