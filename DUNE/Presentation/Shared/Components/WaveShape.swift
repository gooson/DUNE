import SwiftUI

/// Sine-wave Shape for brand motif (aligns with app icon's HRV waveform).
///
/// Pre-computes normalised angles at init; `path(in:)` only evaluates
/// `sin(angle + phase)` and scales to rect — no heavy parsing per render
/// (Correction #82).
struct WaveShape: Shape {
    /// Wave height as a fraction of the rect height (0…1).
    let amplitude: CGFloat
    /// Number of full sine periods across the rect width.
    let frequency: CGFloat
    /// Phase offset in radians (0…2π). Animatable for drift effect.
    var phase: CGFloat
    /// Vertical center of the wave as a fraction of the rect height (0…1).
    let verticalOffset: CGFloat

    var animatableData: CGFloat {
        get { phase }
        set { phase = newValue }
    }

    /// Pre-computed normalised x positions and their corresponding angles.
    private let points: [(x: CGFloat, angle: CGFloat)]
    private static let sampleCount = 120

    init(
        amplitude: CGFloat = 0.03,
        frequency: CGFloat = 2,
        phase: CGFloat = 0,
        verticalOffset: CGFloat = 0.7
    ) {
        self.amplitude = amplitude
        self.frequency = frequency
        self.phase = phase
        self.verticalOffset = verticalOffset

        let count = Self.sampleCount
        var pts: [(x: CGFloat, angle: CGFloat)] = []
        pts.reserveCapacity(count + 1)
        for i in 0...count {
            let x = CGFloat(i) / CGFloat(count)
            let angle = x * frequency * 2 * .pi
            pts.append((x: x, angle: angle))
        }
        self.points = pts
    }

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }

        let amp = rect.height * amplitude
        let centerY = rect.height * verticalOffset

        var path = Path()
        for (i, pt) in points.enumerated() {
            let x = pt.x * rect.width
            let y = centerY + amp * sin(pt.angle + phase)

            if i == 0 {
                path.move(to: CGPoint(x: x, y: y))
            } else {
                path.addLine(to: CGPoint(x: x, y: y))
            }
        }

        // Close area to bottom of rect for fill
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: rect.height))
        path.closeSubpath()

        return path
    }
}

// MARK: - Convenience overlay

/// Subtle animated wave background decoration.
struct WaveOverlayView: View {
    var color: Color = DS.Color.warmGlow
    var opacity: Double = 0.04
    var amplitude: CGFloat = 0.03
    var frequency: CGFloat = 2
    var verticalOffset: CGFloat = 0.7
    /// Smooth fade-out at the bottom edge (0 = no fade, 1 = full fade).
    var bottomFade: CGFloat = 0

    @State private var phase: CGFloat = 0
    @Environment(\.waveReducedMotion) private var reduceMotion

    var body: some View {
        WaveShape(
            amplitude: amplitude,
            frequency: frequency,
            phase: phase,
            verticalOffset: verticalOffset
        )
        .fill(color.opacity(opacity))
        .bottomFadeMask(bottomFade)
        .allowsHitTesting(false)
        .task {
            guard !reduceMotion else { return }
            withAnimation(DS.Animation.waveDrift) {
                phase = 2 * .pi
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            Task { @MainActor in
                phase = 0
                withAnimation(DS.Animation.waveDrift) {
                    phase = 2 * .pi
                }
            }
        }
    }
}

// MARK: - Hero Start Line

struct TabHeroStartLine {
    static let coordinateSpace = "tab-hero-content"

    static func inset(for frame: CGRect) -> CGFloat {
        guard frame.height > 0 else { return 0 }
        return max(frame.minY + frame.height * 0.75, 0)
    }
}

struct TabHeroFramePreferenceKey: PreferenceKey {
    static let defaultValue: CGRect? = nil

    static func reduce(value: inout CGRect?, nextValue: () -> CGRect?) {
        value = nextValue() ?? value
    }
}

private struct TabHeroStartLineInsetKey: EnvironmentKey {
    static let defaultValue: CGFloat? = nil
}

extension EnvironmentValues {
    var tabHeroStartLineInset: CGFloat? {
        get { self[TabHeroStartLineInsetKey.self] }
        set { self[TabHeroStartLineInsetKey.self] = newValue }
    }
}

private struct TabHeroFrameReporter: ViewModifier {
    let coordinateSpaceName: String

    func body(content: Content) -> some View {
        content.background {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: TabHeroFramePreferenceKey.self,
                    value: proxy.frame(in: .named(coordinateSpaceName))
                )
            }
        }
    }
}

extension View {
    func reportTabHeroFrame(in coordinateSpaceName: String = TabHeroStartLine.coordinateSpace) -> some View {
        modifier(TabHeroFrameReporter(coordinateSpaceName: coordinateSpaceName))
    }
}

// MARK: - Tab Background

/// Tab root background: theme-aware wave motif + gradient.
/// Dispatches to theme-specific background layers based on `\.appTheme`.
struct TabWaveBackground: View {
    var forestArtwork: ForestTabWaveBackground.Artwork = .canopy

    @Environment(\.appTheme) private var theme

    var body: some View {
        Group {
            if let edition = ArtistThemeEdition.forTheme(theme) {
                ArtistThemeBackground(edition: edition, placement: .tab)
            } else {
                switch theme {
                case .desertWarm:  DesertTabWaveBackground()
                case .oceanCool:   OceanTabWaveBackground()
                case .forestGreen: ForestTabWaveBackground(artwork: forestArtwork)
                case .sakuraCalm:  SakuraTabWaveBackground()
                case .arcticDawn:  OceanLegacyArcticTabWaveBackground()
                case .solarPop:    SolarTabWaveBackground()
                case .contourAtlas: ContourBackground(style: .tab)
                case .waterLilies: WaterLiliesTabWaveBackground()
                case .patisserie: Color("PatisserieBackground")
                case .crimsonWake, .quietHand, .redBreath, .nacre: Color(theme.themedAssetName(defaultAsset: "CardBackground", variantSuffix: "Background"))
                }
            }
        }
        .id(theme)
        .modifier(AmbientScenePlayback())
        .modifier(HingeBrandBackground())
    }
}

// MARK: - Detail Background

/// Theme-aware detail wave background.
struct DetailWaveBackground: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        Group {
            if let edition = ArtistThemeEdition.forTheme(theme) {
                ArtistThemeBackground(edition: edition, placement: .detail)
            } else {
                switch theme {
                case .desertWarm:  DesertDetailWaveBackground()
                case .oceanCool:   OceanDetailWaveBackground()
                case .forestGreen: ForestDetailWaveBackground()
                case .sakuraCalm:  SakuraDetailWaveBackground()
                case .arcticDawn:  OceanLegacyArcticDetailWaveBackground()
                case .solarPop:    SolarDetailWaveBackground()
                case .contourAtlas: ContourBackground(style: .detail)
                case .waterLilies: WaterLiliesDetailWaveBackground()
                case .patisserie: Color("PatisserieBackground")
                case .crimsonWake, .quietHand, .redBreath, .nacre: Color(theme.themedAssetName(defaultAsset: "CardBackground", variantSuffix: "Background"))
                }
            }
        }
        .id(theme)
        .modifier(AmbientScenePlayback())
        .modifier(HingeBrandBackground())
    }
}

/// A discrete, decorative response only: hinge angle never drives layout or content.
private struct HingeBrandBackground: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPartiallyOpen = false

    @ViewBuilder
    func body(content: Content) -> some View {
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.1, macOS 27.1, visionOS 27.1, watchOS 27.1, *) {
            content
                .saturation(!reduceMotion && isPartiallyOpen ? 0.85 : 1)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isPartiallyOpen)
                .onHingeChange(isEnabled: !reduceMotion) { _, context in
                    let partiallyOpen = context.hinge?.status == .partiallyOpen
                    if isPartiallyOpen != partiallyOpen { isPartiallyOpen = partiallyOpen }
                }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Recreate only the decoration when playback changes. This cancels legacy
/// repeatForever layers and starts a complete static scene without touching
/// the surrounding screen's navigation, data, or input state.
private struct AmbientScenePlayback: ViewModifier {
    @Environment(\.appTheme) private var theme
    @Environment(\.waveReducedMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var isPaused: Bool { reduceMotion || scenePhase != .active }

    func body(content: Content) -> some View {
        let holdsFinalFrame = ArtistThemeEdition.forTheme(theme)?.playsOnce == true
        content
            .environment(\.waveAnimationEnabled, !isPaused)
            // Keep the consumed state of a one-shot when the app resumes.
            .id(isPaused && !holdsFinalFrame)
    }
}

// MARK: - Sheet Background

/// Theme-aware sheet wave background.
struct SheetWaveBackground: View {
    @Environment(\.appTheme) private var theme

    var body: some View {
        Group {
            if let edition = ArtistThemeEdition.forTheme(theme) {
                ArtistThemeBackground(edition: edition, placement: .sheet)
            } else {
                switch theme {
                case .desertWarm:  DesertSheetWaveBackground()
                case .oceanCool:   OceanSheetWaveBackground()
                case .forestGreen: ForestSheetWaveBackground()
                case .sakuraCalm:  SakuraSheetWaveBackground()
                case .arcticDawn:  OceanLegacyArcticSheetWaveBackground()
                case .solarPop:    SolarSheetWaveBackground()
                case .contourAtlas: ContourBackground(style: .sheet)
                case .waterLilies: WaterLiliesSheetWaveBackground()
                case .patisserie: Color("PatisserieBackground")
                case .crimsonWake, .quietHand, .redBreath, .nacre: Color(theme.themedAssetName(defaultAsset: "CardBackground", variantSuffix: "Background"))
                }
            }
        }
        .id(theme)
        .modifier(AmbientScenePlayback())
    }
}
