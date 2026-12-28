import SwiftUI

struct ProgressRingView: View {
    let progress: Double // 0.0 ... 1.0
    let ringColor: Color
    var lineWidth: CGFloat = 14
    var size: CGFloat = 160
    var useWarmGradient: Bool = false
    var showsTravelingHighlight: Bool = false
    /// Arc tip color — the color at the progress endpoint.
    /// When nil, defaults to ringColor. Set to "next tier" color
    /// so the arc visually reaches toward the next level.
    var gradientTipColor: Color? = nil

    @State private var animatedProgress: Double = 0
    @State private var highlightPosition: Double = 0
    @State private var isVisible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appTheme) private var theme

    /// Gradient stops — location 0 = arc start, location 1 = arc end.
    /// endAngle is scoped to progress so the gradient maps exactly to the visible arc.
    private var gradientStops: [Gradient.Stop] {
        let tip = gradientTipColor ?? ringColor
        if useWarmGradient {
            return Cache.accentGradientStops(base: ringColor, tipColor: tip, theme: theme)
        } else {
            return [
                Gradient.Stop(color: ringColor.opacity(0.6), location: 0),
                Gradient.Stop(color: ringColor, location: 0.82),
                Gradient.Stop(color: tip, location: 1)
            ]
        }
    }

    /// Arc extent in degrees — used as AngularGradient endAngle.
    /// Uses animatedProgress so gradient tracks the arc during animation.
    private var arcDegrees: Double {
        max(0.01, min(1.0, animatedProgress)) * 360
    }

    var body: some View {
        ZStack {
            if theme == .nacre {
                NacreRing(progress: animatedProgress, width: lineWidth)
            } else {
                // Background track
                Circle()
                    .stroke(ringColor.opacity(DS.Opacity.border), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                // Progress arc
                Circle()
                    .trim(from: 0, to: animatedProgress)
                    .stroke(
                        AngularGradient(
                            stops: gradientStops,
                            center: .center,
                            startAngle: .degrees(0),
                            endAngle: .degrees(arcDegrees)
                        ),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))

                if showsTravelingHighlight && isVisible && scenePhase == .active && !reduceMotion && animatedProgress > 0.05 {
                    Circle()
                        .trim(from: 0, to: 0.035)
                        .stroke(
                            Color.white.opacity(0.95),
                            style: StrokeStyle(lineWidth: lineWidth * 0.42, lineCap: .round)
                        )
                        .shadow(color: theme.accentColor.opacity(0.85), radius: 4)
                        .rotationEffect(.degrees(-90 + highlightPosition * arcDegrees))
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            isVisible = true
            animatedProgress = 0
            if reduceMotion {
                animatedProgress = progress
            } else {
                withAnimation(DS.Animation.slow) {
                    animatedProgress = progress
                }
                startTravelingHighlight()
            }
        }
        .onDisappear {
            isVisible = false
            highlightPosition = 0
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && isVisible && !reduceMotion {
                startTravelingHighlight()
            } else {
                highlightPosition = 0
            }
        }
        .onChange(of: reduceMotion) { _, isReduced in
            if isReduced {
                highlightPosition = 0
                animatedProgress = progress
            } else {
                startTravelingHighlight()
            }
        }
        .onChange(of: progress) { _, newValue in
            if reduceMotion {
                animatedProgress = newValue
            } else {
                withAnimation(DS.Animation.emphasize) {
                    animatedProgress = newValue
                }
            }
        }
    }

    private func startTravelingHighlight() {
        guard showsTravelingHighlight else { return }
        highlightPosition = 0
        withAnimation(.linear(duration: 5).repeatForever(autoreverses: false)) {
            highlightPosition = 1
        }
    }

    // Correction #83 — static color caching for accent gradient (per-theme)
    // endAngle is scoped to animatedProgress, so locations 0–1 map to the visible arc only.
    // Note: Gradient.Stop arrays are lightweight value types; per-frame allocation is acceptable
    // because base/tipColor vary per caller, making full static caching impractical.
    private enum Cache {
        // Ocean Cool
        static let oceanAccent06 = Color("OceanAccent").opacity(0.6)
        // Forest Green
        static let forestAccent06 = Color("ForestAccent").opacity(0.6)
        // Sakura Calm
        static let sakuraAccent06 = Color("SakuraAccent").opacity(0.6)
        // Arctic Dawn
        static let arcticAccent06 = Color("ArcticAccent").opacity(0.6)
        // Solar Pop
        static let solarAccent06 = Color("SolarAccent").opacity(0.6)
        static let lilyGlint = Color("LilyAccent").opacity(0.64)
        static let patisserieGlint = Color("PatisserieHighlight")

        static func accentGradientStops(base: Color, tipColor: Color, theme: AppTheme) -> [Gradient.Stop] {
            switch theme {
            case .desertWarm:
                // Dark shadow → status color (desert warmth at arc start)
                return [
                    .init(color: base.opacity(0.3), location: 0),
                    .init(color: base.opacity(0.8), location: 0.2),
                    .init(color: base, location: 0.78),
                    .init(color: base.exposureAdjust(1.1), location: 0.88),
                    .init(color: tipColor.exposureAdjust(1.2), location: 0.93),
                    .init(color: tipColor.exposureAdjust(0.2), location: 1)
                ]
            case .oceanCool:
                return [
                    .init(color: oceanAccent06, location: 0),
                    .init(color: base, location: 0.82),
                    .init(color: tipColor, location: 1)
                ]
            case .forestGreen:
                return [
                    .init(color: forestAccent06, location: 0),
                    .init(color: base, location: 0.82),
                    .init(color: tipColor, location: 1)
                ]
            case .sakuraCalm:
                return [
                    .init(color: sakuraAccent06, location: 0),
                    .init(color: base, location: 0.82),
                    .init(color: tipColor, location: 1)
                ]
            case .arcticDawn:
                return [
                    .init(color: arcticAccent06, location: 0),
                    .init(color: base, location: 0.82),
                    .init(color: tipColor, location: 1)
                ]
            case .contourAtlas:
                return [
                    .init(color: base, location: 0),
                    .init(color: base, location: 0.82),
                    .init(color: tipColor, location: 1)
                ]
            case .solarPop:
                return [
                    .init(color: solarAccent06, location: 0),
                    .init(color: base, location: 0.82),
                    .init(color: tipColor, location: 1)
                ]
            case .patisserie:
                return [
                    .init(color: base.opacity(0.75), location: 0),
                    .init(color: base, location: 0.84),
                    .init(color: tipColor, location: 0.95),
                    .init(color: patisserieGlint, location: 1)
                ]
            case .crimsonWake, .quietHand, .redBreath, .nacre:
                return [
                    .init(color: base.opacity(0.72), location: 0),
                    .init(color: base, location: 0.84),
                    .init(color: tipColor, location: 1)
                ]
            case .waterLilies:
                return [
                    .init(color: base.opacity(0.75), location: 0),
                    .init(color: base, location: 0.86),
                    .init(color: lilyGlint, location: 0.93),
                    .init(color: tipColor, location: 1)
                ]
            }
        }
    }
}

/// The 4-tab hero ring keeps the same geometry and numeric hierarchy as Today.
struct TabHeroScoreRing: View {
    let progress: Double
    let value: String
    let caption: LocalizedStringKey
    var ringColor: Color? = nil
    var highlightColor: Color? = nil
    let tipColor: Color
    var trackColor: Color? = nil
    var textColor: Color? = nil
    var secondaryTextColor: Color? = nil
    let accessibilityLabel: LocalizedStringKey
    let accessibilityIdentifier: String

    @Environment(\.appTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var resolvedRingColor: Color {
        ringColor ?? (theme == .desertWarm ? Color(red: 0.886, green: 0.718, blue: 0.380) : theme.accentColor)
    }

    private var resolvedHighlightColor: Color {
        highlightColor ?? (theme == .desertWarm ? Color(red: 0.969, green: 0.843, blue: 0.471) : theme.duskColor)
    }

    private var resolvedTrackColor: Color {
        trackColor ?? (theme == .desertWarm ? Color(red: 0.435, green: 0.353, blue: 0.227) : theme.accentColor)
    }

    var body: some View {
        ZStack {
            if theme == .nacre {
                NacreRing(progress: progress, width: 9)
            } else {
                Circle()
                    .stroke(resolvedTrackColor.opacity(0.3), lineWidth: 11)
                Circle()
                    .trim(from: 0, to: min(1, max(0, progress)))
                    .stroke(
                        AngularGradient(
                            colors: [resolvedRingColor.opacity(0.55), resolvedRingColor, resolvedHighlightColor, tipColor],
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: 11, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .shadow(color: resolvedHighlightColor.opacity(reduceMotion ? 0 : 0.4), radius: 5)
            }
            VStack(spacing: 2) {
                Text(value)
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text(caption)
                    .font(.system(size: 10, weight: .bold))
                    .tracking(1)
                    .foregroundStyle(secondaryTextColor ?? theme.directionPreviewTextColor.opacity(0.74))
            }
            .foregroundStyle(textColor ?? theme.directionPreviewTextColor)
        }
        .frame(width: 124, height: 124)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityLabel))
        .accessibilityIdentifier(accessibilityIdentifier)
    }
}

// MARK: - All-Levels Preview

struct NacreRing: View {
    let progress: CGFloat
    let width: CGFloat
    @Environment(\.colorScheme) private var scheme

    private static let darkColors = ["C2B7E7", "92DBCE", "FFEFD0", "8DBFCE", "D5C3DE", "9AE4D9", "FAF2DA"]
        .compactMap { Color(hex: $0) }
    private static let lightColors = ["67799A", "376055", "E4BE82", "4DACA9", "23696C", "AC8FB3", "34666D"]
        .compactMap { Color(hex: $0) }

    private var colors: [Color] { scheme == .dark ? Self.darkColors : Self.lightColors }

    var body: some View {
        let fraction = min(1, max(0, progress))
        let gold = Color("NacreBronze")
        ZStack {
            Circle().stroke(gold.opacity(0.65), lineWidth: 0.6)
            Circle().inset(by: width + 2).stroke(gold.opacity(0.5), lineWidth: 0.6)
            Circle().inset(by: width / 2 + 1)
                .stroke(gold.opacity(0.18), lineWidth: width)
            Circle().inset(by: width / 2 + 1)
                .trim(from: 0, to: fraction)
                .stroke(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        lineWidth: width)
                .rotationEffect(.degrees(-90))
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = min(size.width, size.height) / 2 - 1
                var path = Path()
                for index in 0..<64 where CGFloat(index) / 64 < fraction {
                    let angle = CGFloat(index) * .pi / 32
                    path.move(to: CGPoint(x: center.x + sin(angle) * (radius - width),
                                          y: center.y - cos(angle) * (radius - width)))
                    path.addLine(to: CGPoint(x: center.x + sin(angle + 0.09) * radius,
                                             y: center.y - cos(angle + 0.09) * radius))
                }
                context.stroke(path, with: .color(.black.opacity(0.45)), lineWidth: 0.55)
            }
            if fraction > 0 {
                Circle().fill(Color("NacreAccent"))
                    .frame(width: width * 0.75, height: width * 0.75)
                    .overlay { Circle().stroke(gold, lineWidth: 1) }
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 1 + width * 0.125)
                    .rotationEffect(.degrees(360 * fraction))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Ring Gradient — All Levels") {
    let levels: [(score: Int, status: ConditionScore.Status)] = [
        (10, .warning),
        (19, .warning),
        (20, .tired),
        (30, .tired),
        (39, .tired),
        (40, .fair),
        (50, .fair),
        (59, .fair),
        (60, .good),
        (70, .good),
        (79, .good),
        (80, .excellent),
        (90, .excellent),
        (95, .excellent),
        (100, .excellent)
    ]

    ScrollView {
        VStack(spacing: 24) {
            ForEach(levels, id: \.score) { level in
                HStack(spacing: 16) {
                    ProgressRingView(
                        progress: Double(level.score) / 100.0,
                        ringColor: level.status.color,
                        lineWidth: 10,
                        size: 80,
                        useWarmGradient: true,
                        gradientTipColor: level.status.nextTierColor
                    )

                    VStack(alignment: .leading) {
                        Text("\(level.score) — \(level.status.label)")
                            .font(.headline)
                        Text("ring: \(level.status.rawValue)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("tip: \(nextTierLabel(level.status))")
                            .font(.caption)
                            .foregroundStyle(level.status.nextTierColor)
                    }

                    Spacer()
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical)
    }
    .background(Color(white: 0.12))
    .preferredColorScheme(.dark)
}

private func nextTierLabel(_ status: ConditionScore.Status) -> String {
    status.nextTierStatus.rawValue
}

private extension ConditionScore.Status {
    /// The status tier this score is heading toward (for preview label derivation).
    var nextTierStatus: ConditionScore.Status {
        switch self {
        case .warning:   .tired
        case .tired:     .fair
        case .fair:      .good
        case .good:      .excellent
        case .excellent: .excellent
        }
    }
}
