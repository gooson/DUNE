import SwiftUI

// P2 perf fix — cached gradients at file scope (static stored properties
// are not allowed inside generic types like HeroCard<Content>).
private enum GlassCardGradients {
    // Desert Warm
    private static let desertHeroBorder = LinearGradient(
        colors: [
            DS.Color.warmGlow.opacity(DS.Opacity.strong),
            DS.Color.warmGlow.opacity(DS.Opacity.subtle)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let desertDarkBorder = LinearGradient(
        colors: [
            DS.Color.warmGlow.opacity(DS.Opacity.strong),
            DS.Color.desertDusk.opacity(DS.Opacity.cardBorder)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let desertBottomSeparator = LinearGradient(
        colors: [
            DS.Color.warmGlow.opacity(0),
            DS.Color.warmGlow.opacity(DS.Opacity.cardBorder),
            DS.Color.warmGlow.opacity(0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Ocean Cool
    private static let oceanAccent = Color("OceanAccent")
    private static let oceanDusk = Color("OceanDusk")
    private static let oceanHeroBorder = LinearGradient(
        colors: [
            oceanAccent.opacity(DS.Opacity.strong),
            oceanAccent.opacity(DS.Opacity.subtle)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let oceanDarkBorder = LinearGradient(
        colors: [
            oceanAccent.opacity(DS.Opacity.strong),
            oceanDusk.opacity(DS.Opacity.cardBorder)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let oceanBottomSeparator = LinearGradient(
        colors: [
            oceanAccent.opacity(0),
            oceanAccent.opacity(DS.Opacity.cardBorder),
            oceanAccent.opacity(0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Forest Green
    private static let forestAccent = Color("ForestAccent")
    private static let forestDusk = Color("ForestDusk")
    private static let forestHeroBorder = LinearGradient(
        colors: [
            forestAccent.opacity(DS.Opacity.strong),
            forestAccent.opacity(DS.Opacity.subtle)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let forestDarkBorder = LinearGradient(
        colors: [
            forestAccent.opacity(DS.Opacity.strong),
            forestDusk.opacity(DS.Opacity.cardBorder)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let forestBottomSeparator = LinearGradient(
        colors: [
            forestAccent.opacity(0),
            forestAccent.opacity(DS.Opacity.cardBorder),
            forestAccent.opacity(0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Sakura Calm
    private static let sakuraAccent = Color("SakuraAccent")
    private static let sakuraDusk = Color("SakuraDusk")
    private static let sakuraHeroBorder = LinearGradient(
        colors: [
            sakuraAccent.opacity(DS.Opacity.strong),
            sakuraAccent.opacity(DS.Opacity.subtle)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let sakuraDarkBorder = LinearGradient(
        colors: [
            sakuraAccent.opacity(DS.Opacity.strong),
            sakuraDusk.opacity(DS.Opacity.cardBorder)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let sakuraBottomSeparator = LinearGradient(
        colors: [
            sakuraAccent.opacity(0),
            sakuraAccent.opacity(DS.Opacity.cardBorder),
            sakuraAccent.opacity(0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Arctic Dawn
    private static let arcticAccent = Color("ArcticAccent")
    private static let arcticAurora = Color("ArcticAurora")
    private static let arcticDusk = Color("ArcticDusk")
    private static let arcticFrost = Color("ArcticFrost")
    private static let arcticHeroBorder = LinearGradient(
        colors: [
            arcticFrost.opacity(DS.Opacity.strong),
            arcticAccent.opacity(DS.Opacity.subtle)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let arcticDarkBorder = LinearGradient(
        colors: [
            arcticFrost.opacity(DS.Opacity.strong),
            arcticDusk.opacity(DS.Opacity.cardBorder)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let arcticBottomSeparator = LinearGradient(
        colors: [
            arcticFrost.opacity(0),
            arcticFrost.opacity(DS.Opacity.cardBorder),
            arcticFrost.opacity(0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )

    // Solar Pop
    private static let solarAccent = Color("SolarAccent")
    private static let solarDusk = Color("SolarDusk")
    private static let solarCore = Color("SolarCore")
    private static let solarGlow = Color("SolarGlow")
    private static let solarEmber = Color("SolarEmber")

    private static let solarHeroBorder = LinearGradient(
        colors: [
            solarGlow.opacity(DS.Opacity.strong),
            solarAccent.opacity(DS.Opacity.subtle)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let solarDarkBorder = LinearGradient(
        colors: [
            solarGlow.opacity(DS.Opacity.strong),
            solarDusk.opacity(DS.Opacity.cardBorder)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let solarBottomSeparator = LinearGradient(
        colors: [
            solarGlow.opacity(0),
            solarGlow.opacity(DS.Opacity.cardBorder),
            solarGlow.opacity(0)
        ],
        startPoint: .leading,
        endPoint: .trailing
    )
    // Water Lilies
    private static let lilyAccent = Color("LilyAccent")
    private static let lilyDusk = Color("LilyDusk")
    private static let lilySand = Color("LilySand")
    private static let lilyHeroBorder = LinearGradient(
        colors: [lilyAccent.opacity(0.58), lilySand.opacity(0.18)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let lilyDarkBorder = LinearGradient(
        colors: [lilyAccent.opacity(0.38), lilyDusk.opacity(0.20)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
    private static let lilyBottomSeparator = LinearGradient(
        colors: [.clear, lilyAccent.opacity(0.22), .clear],
        startPoint: .leading,
        endPoint: .trailing
    )
    static let clearBorder = LinearGradient(
        colors: [Color.clear, Color.clear],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func heroBorder(for theme: AppTheme) -> LinearGradient {
        switch theme {
        case .desertWarm:  desertHeroBorder
        case .oceanCool:   oceanHeroBorder
        case .forestGreen: forestHeroBorder
        case .sakuraCalm:  sakuraHeroBorder
        case .arcticDawn:  arcticHeroBorder
        case .solarPop:    solarHeroBorder
        case .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre: clearBorder
        case .waterLilies: lilyHeroBorder
        }
    }
    static func darkBorder(for theme: AppTheme) -> LinearGradient {
        switch theme {
        case .desertWarm:  desertDarkBorder
        case .oceanCool:   oceanDarkBorder
        case .forestGreen: forestDarkBorder
        case .sakuraCalm:  sakuraDarkBorder
        case .arcticDawn:  arcticDarkBorder
        case .solarPop:    solarDarkBorder
        case .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre: clearBorder
        case .waterLilies: lilyDarkBorder
        }
    }
    static func bottomSeparator(for theme: AppTheme) -> LinearGradient {
        switch theme {
        case .desertWarm:  desertBottomSeparator
        case .oceanCool:   oceanBottomSeparator
        case .forestGreen: forestBottomSeparator
        case .sakuraCalm:  sakuraBottomSeparator
        case .arcticDawn:  arcticBottomSeparator
        case .solarPop:    solarBottomSeparator
        case .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre: clearBorder
        case .waterLilies: lilyBottomSeparator
        }
    }

    static func heroSurface(for theme: AppTheme, colorScheme: ColorScheme) -> LinearGradient {
        switch theme {
        case .sakuraCalm:
            LinearGradient(
                colors: [
                    sakuraAccent.opacity(colorScheme == .dark ? 0.22 : 0.28),
                    Color("SakuraIvory").opacity(colorScheme == .dark ? 0.12 : 0.16),
                    Color("SakuraPetal").opacity(colorScheme == .dark ? 0.10 : 0.12),
                    sakuraDusk.opacity(colorScheme == .dark ? 0.10 : 0.00),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .arcticDawn:
            LinearGradient(
                colors: [
                    arcticAurora.opacity(colorScheme == .dark ? 0.20 : 0.24),
                    arcticFrost.opacity(colorScheme == .dark ? 0.16 : 0.20),
                    arcticDusk.opacity(colorScheme == .dark ? 0.10 : 0.04),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .solarPop:
            LinearGradient(
                colors: [
                    solarGlow.opacity(colorScheme == .dark ? 0.22 : 0.24),
                    solarCore.opacity(colorScheme == .dark ? 0.16 : 0.18),
                    solarEmber.opacity(colorScheme == .dark ? 0.10 : 0.04),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .waterLilies:
            LinearGradient(
                colors: [
                    lilyDusk.opacity(colorScheme == .dark ? 0.30 : 0.25),
                    lilyAccent.opacity(colorScheme == .dark ? 0.22 : 0.18),
                    lilySand.opacity(colorScheme == .dark ? 0.12 : 0.10),
                    .clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .desertWarm, .oceanCool, .forestGreen:
            LinearGradient(
                colors: [
                    theme.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.26),
                    theme.duskColor.opacity(colorScheme == .dark ? 0.14 : 0.12),
                    .clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre:
            clearBorder
        }
    }

    static func standardSurface(for theme: AppTheme, colorScheme: ColorScheme) -> LinearGradient {
        switch theme {
        case .waterLilies:
            LinearGradient(
                colors: [
                    lilySand.opacity(colorScheme == .dark ? 0.16 : 0.14),
                    lilyAccent.opacity(colorScheme == .dark ? 0.10 : 0.08),
                    .clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .sakuraCalm:
            LinearGradient(
                colors: [
                    Color("SakuraIvory").opacity(colorScheme == .dark ? 0.14 : 0.16),
                    sakuraAccent.opacity(colorScheme == .dark ? 0.12 : 0.14),
                    Color("SakuraPetal").opacity(colorScheme == .dark ? 0.08 : 0.10),
                    sakuraDusk.opacity(colorScheme == .dark ? 0.10 : 0.00),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .arcticDawn:
            LinearGradient(
                colors: [
                    arcticFrost.opacity(colorScheme == .dark ? 0.18 : 0.16),
                    arcticAurora.opacity(colorScheme == .dark ? 0.14 : 0.12),
                    arcticDusk.opacity(colorScheme == .dark ? 0.10 : 0.03),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .solarPop:
            LinearGradient(
                colors: [
                    solarGlow.opacity(colorScheme == .dark ? 0.18 : 0.16),
                    solarCore.opacity(colorScheme == .dark ? 0.14 : 0.12),
                    solarDusk.opacity(colorScheme == .dark ? 0.10 : 0.03),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .desertWarm, .oceanCool, .forestGreen:
            LinearGradient(
                colors: [
                    theme.accentColor.opacity(colorScheme == .dark ? 0.10 : 0.11),
                    theme.duskColor.opacity(colorScheme == .dark ? 0.06 : 0.05),
                    .clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre:
            clearBorder
        }
    }

    static func inlineSurface(for theme: AppTheme, colorScheme: ColorScheme) -> LinearGradient {
        switch theme {
        case .waterLilies:
            LinearGradient(
                colors: [lilySand.opacity(colorScheme == .dark ? 0.11 : 0.10), .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .sakuraCalm:
            LinearGradient(
                colors: [
                    Color("SakuraIvory").opacity(colorScheme == .dark ? 0.12 : 0.13),
                    sakuraAccent.opacity(colorScheme == .dark ? 0.08 : 0.10),
                    sakuraDusk.opacity(colorScheme == .dark ? 0.08 : 0.00),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .arcticDawn:
            LinearGradient(
                colors: [
                    arcticFrost.opacity(colorScheme == .dark ? 0.13 : 0.12),
                    arcticAurora.opacity(colorScheme == .dark ? 0.10 : 0.08),
                    arcticDusk.opacity(colorScheme == .dark ? 0.08 : 0.02),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .solarPop:
            LinearGradient(
                colors: [
                    solarGlow.opacity(colorScheme == .dark ? 0.14 : 0.12),
                    solarCore.opacity(colorScheme == .dark ? 0.10 : 0.08),
                    solarDusk.opacity(colorScheme == .dark ? 0.08 : 0.02),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .desertWarm, .oceanCool, .forestGreen, .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre:
            clearBorder
        }
    }

    static func topBloom(for theme: AppTheme, colorScheme: ColorScheme) -> LinearGradient {
        switch theme {
        case .waterLilies:
            LinearGradient(
                colors: [
                    lilyAccent.opacity(colorScheme == .dark ? 0.14 : 0.12),
                    lilySand.opacity(colorScheme == .dark ? 0.08 : 0.07),
                    .clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .sakuraCalm:
            LinearGradient(
                colors: [
                    Color("SakuraPetal").opacity(colorScheme == .dark ? 0.18 : 0.20),
                    Color("SakuraIvory").opacity(colorScheme == .dark ? 0.10 : 0.12),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .arcticDawn:
            LinearGradient(
                colors: [
                    arcticFrost.opacity(colorScheme == .dark ? 0.20 : 0.18),
                    arcticAurora.opacity(colorScheme == .dark ? 0.10 : 0.09),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .solarPop:
            LinearGradient(
                colors: [
                    solarGlow.opacity(colorScheme == .dark ? 0.20 : 0.18),
                    solarCore.opacity(colorScheme == .dark ? 0.10 : 0.09),
                    Color.clear
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        case .desertWarm, .oceanCool, .forestGreen, .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre:
            clearBorder
        }
    }

    static func cardBorder(for theme: AppTheme, colorScheme: ColorScheme) -> LinearGradient {
        switch theme {
        case .waterLilies:
            LinearGradient(
                colors: [
                    lilyAccent.opacity(colorScheme == .dark ? 0.34 : 0.28),
                    lilySand.opacity(colorScheme == .dark ? 0.24 : 0.20),
                    lilyDusk.opacity(colorScheme == .dark ? 0.14 : 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .sakuraCalm:
            LinearGradient(
                colors: [
                    Color("SakuraPetal").opacity(colorScheme == .dark ? 0.36 : 0.30),
                    sakuraAccent.opacity(colorScheme == .dark ? 0.24 : 0.21),
                    sakuraDusk.opacity(colorScheme == .dark ? 0.18 : 0.12)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .arcticDawn:
            LinearGradient(
                colors: [
                    arcticFrost.opacity(colorScheme == .dark ? 0.36 : 0.30),
                    arcticAccent.opacity(colorScheme == .dark ? 0.24 : 0.21),
                    arcticDusk.opacity(colorScheme == .dark ? 0.16 : 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .solarPop:
            LinearGradient(
                colors: [
                    solarGlow.opacity(colorScheme == .dark ? 0.36 : 0.30),
                    solarAccent.opacity(colorScheme == .dark ? 0.24 : 0.21),
                    solarDusk.opacity(colorScheme == .dark ? 0.16 : 0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .desertWarm, .oceanCool, .forestGreen, .contourAtlas, .patisserie, .crimsonWake, .quietHand, .redBreath, .nacre:
            clearBorder
        }
    }
}

/// Card finish for an edition, with a lighter surface for reading and an opaque score surface.
struct ArtistCardSurface: View {
    let edition: ArtistThemeEdition
    let cornerRadius: CGFloat
    var isScoreSurface = false
    var emphasized = false

    @Environment(\.colorScheme) private var colorScheme

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }
    private var fill: Color { isScoreSurface && edition.theme != .nacre ? edition.hero : edition.surface(for: colorScheme) }
    private var rim: Color { edition.theme == .nacre ? edition.rim(for: colorScheme).opacity(0.3) : isScoreSurface ? edition.highlight.opacity(0.36) : edition.rim(for: colorScheme) }

    var body: some View {
        shape.fill(fill)
            .overlay {
                if edition.theme != .nacre && (isScoreSurface || emphasized || edition.theme == .arcticDawn) {
                    shape.fill(LinearGradient(
                        colors: [edition.highlight.opacity(isScoreSurface ? 0.17 : 0.09), .clear],
                        startPoint: .topTrailing,
                        endPoint: .bottomLeading
                    ))
                }
            }
            .overlay {
                if isScoreSurface, !edition.usesTabArtwork, let poster = edition.poster {
                    GeometryReader { proxy in
                        Image(uiImage: poster)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                    }
                    .mask(LinearGradient(colors: [.clear, .black], startPoint: .center, endPoint: .bottomTrailing))
                    .opacity(edition.theme == .waterLilies ? 0.20 : 0.11)
                }
            }
            .overlay { shape.strokeBorder(rim, lineWidth: 1) }
            .overlay {
                if isScoreSurface, edition.theme == .contourAtlas {
                    shape.inset(by: 4).strokeBorder(rim, lineWidth: 1)
                }
            }
            .overlay(alignment: .top) {
                if edition.hasRaisedEdge || (isScoreSurface && edition.theme == .sakuraCalm) {
                    Rectangle()
                        .fill(edition.highlight)
                        .frame(height: edition.hasRaisedEdge ? 2 : 1)
                }
            }
            .clipShape(shape)
            .shadow(color: edition.hasRaisedEdge ? edition.rim(for: .dark).opacity(0.35) : .clear,
                    radius: 0, x: 1, y: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct WorkoutSummarySurfaceModifier: ViewModifier {
    let cornerRadius: CGFloat

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let edition = ArtistThemeEdition.forTheme(theme)
        content
            .foregroundStyle(edition?.heroInk ?? Color.primary)
            .environment(\.colorScheme, edition == nil ? colorScheme : .dark)
            .background {
                if let edition {
                    ArtistCardSurface(edition: edition, cornerRadius: cornerRadius, isScoreSurface: true)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius).fill(.ultraThinMaterial)
                }
            }
    }
}

extension View {
    func workoutSummarySurface(cornerRadius: CGFloat) -> some View {
        modifier(WorkoutSummarySurfaceModifier(cornerRadius: cornerRadius))
    }
}

/// Hero card — dashboard hero, sleep score, prominent information.
struct HeroCard<Content: View>: View {
    let tintColor: Color
    var usesScoreSurface = false
    @ViewBuilder let content: () -> Content

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var cornerRadius: CGFloat { sizeClass == .regular ? DS.Radius.xxl : DS.Radius.xl }
    private var cardPadding: CGFloat { sizeClass == .regular ? DS.Spacing.xxxl : DS.Spacing.xxl }

    var body: some View {
        let edition = ArtistThemeEdition.forTheme(theme)
        content()
            .frame(maxWidth: .infinity)
            .padding(cardPadding)
            .environment(\.colorScheme, usesScoreSurface && edition != nil ? .dark : colorScheme)
            .background {
                if let edition {
                    ArtistCardSurface(edition: edition, cornerRadius: cornerRadius,
                                      isScoreSurface: usesScoreSurface, emphasized: true)
                } else if theme == .desertWarm {
                    DesertCardSurface(cornerRadius: cornerRadius)
                } else if theme == .contourAtlas {
                    ContourCardSurface(cornerRadius: cornerRadius, emphasized: true)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            theme.accentColor.opacity(DS.Opacity.medium),
                                            tintColor.opacity(DS.Opacity.light)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(GlassCardGradients.heroSurface(for: theme, colorScheme: colorScheme))
                        )
                        .overlay(alignment: .top) {
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(GlassCardGradients.topBloom(for: theme, colorScheme: colorScheme))
                                .frame(height: sizeClass == .regular ? 72 : 58)
                        }
                        // Accent border — top-leading highlight fades to subtle bottom-trailing
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .strokeBorder(
                                    GlassCardGradients.heroBorder(for: theme),
                                    lineWidth: 1
                                )
                        )

                }
            }
    }
}

/// Standard card — metric cards, chart containers.
struct StandardCard<Content: View>: View {
    var padding: CGFloat?
    @ViewBuilder let content: () -> Content

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appTheme) private var theme

    private var cornerRadius: CGFloat { sizeClass == .regular ? DS.Radius.lg : DS.Radius.md }
    private var resolvedPadding: CGFloat {
        padding ?? (sizeClass == .regular ? DS.Spacing.xl : DS.Spacing.lg)
    }

    var body: some View {
        content()
            .padding(resolvedPadding)
            .background {
                if let edition = ArtistThemeEdition.forTheme(theme) {
                    ArtistCardSurface(edition: edition, cornerRadius: cornerRadius)
                } else if theme == .desertWarm {
                    DesertCardSurface(cornerRadius: cornerRadius, isSupporting: true)
                } else if theme == .contourAtlas {
                    ContourCardSurface(cornerRadius: cornerRadius, emphasized: false)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(.thinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(GlassCardGradients.standardSurface(for: theme, colorScheme: colorScheme))
                        )
                        .overlay(alignment: .top) {
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(GlassCardGradients.topBloom(for: theme, colorScheme: colorScheme))
                                .frame(height: sizeClass == .regular ? 52 : 42)
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .strokeBorder(
                                    theme.usesGlassBorder
                                        ? GlassCardGradients.cardBorder(for: theme, colorScheme: colorScheme)
                                        : (colorScheme == .dark
                                            ? GlassCardGradients.darkBorder(for: theme)
                                            : GlassCardGradients.clearBorder),
                                    lineWidth: 1
                                )
                        )
                        .shadow(
                            color: colorScheme == .dark
                                ? theme.accentColor.opacity(DS.Opacity.light)
                                : .black.opacity(DS.Opacity.subtle),
                            radius: 10,
                            y: 2
                        )

                }
            }
    }
}

/// Inline card — history rows, list items.
struct InlineCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var cardPadding: CGFloat { sizeClass == .regular ? DS.Spacing.lg : DS.Spacing.md }
    private var cornerRadius: CGFloat { sizeClass == .regular ? DS.Radius.md : DS.Radius.sm }

    var body: some View {
        content()
            .padding(cardPadding)
            .background {
                if let edition = ArtistThemeEdition.forTheme(theme) {
                    ArtistCardSurface(edition: edition, cornerRadius: cornerRadius)
                } else if theme == .desertWarm {
                    DesertCardSurface(cornerRadius: cornerRadius)
                } else if theme == .contourAtlas {
                    ContourCardSurface(cornerRadius: cornerRadius, emphasized: false)
                } else {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .fill(GlassCardGradients.inlineSurface(for: theme, colorScheme: colorScheme))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: cornerRadius)
                                .strokeBorder(
                                    theme.usesGlassBorder
                                        ? GlassCardGradients.cardBorder(for: theme, colorScheme: colorScheme)
                                        : GlassCardGradients.clearBorder,
                                    lineWidth: theme.usesGlassBorder ? 0.9 : 0
                                )
                        )

                }
            }
            .overlay(alignment: .bottom) {
                if ArtistThemeEdition.forTheme(theme) == nil {
                    GlassCardGradients.bottomSeparator(for: theme)
                        .frame(height: 0.5)
                        .padding(.horizontal, DS.Spacing.md)
                }
            }
    }
}

/// Opaque limestone/graphite surface keeps topographic decoration behind the data.
struct ContourCardSurface: View {
    let cornerRadius: CGFloat
    var emphasized = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(ContourPalette.surface)
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(ContourPalette.ink.opacity(0.18), lineWidth: 0.75)
            }
            .overlay(alignment: .topLeading) {
                if emphasized {
                    Capsule()
                        .fill(ContourPalette.accent)
                        .frame(width: 32, height: 3)
                        .padding(.leading, cornerRadius)
                }
            }
    }
}

#Preview("Contour Card") {
    HeroCard(tintColor: .clear) {
        Text("Condition")
    }
    .environment(\.appTheme, .contourAtlas)
    .padding()
    .background { ContourBackground() }
}
