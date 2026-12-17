import SwiftUI

/// Ink and accents for insights on the theme's reading surface, including detail cards.
@MainActor
struct InsightStyle {
    let ink: Color
    let accent: Color
    private let markInkFraction: Double

    init(theme: AppTheme, colorScheme: ColorScheme) {
        let edition = ArtistThemeEdition.forTheme(theme)
        ink = edition?.ink(for: colorScheme) ?? .primary
        accent = edition?.accent(for: colorScheme) ?? theme.accentColor
        markInkFraction = colorScheme == .dark ? 0.35 : 0.45
    }

    var supportingText: Color { ink.opacity(0.8) }

    /// Keep the metric hue while giving fine symbols and bars some of the edition's contrast.
    func mark(_ tint: Color) -> Color {
        tint.mix(with: ink, by: markInkFraction)
    }
}

/// A single reading or short status, directly on its enclosing card.
struct InsightLead<Content: View>: View {
    let symbol: String
    let tint: Color
    var isStatus = false
    @ViewBuilder let content: () -> Content

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let style = InsightStyle(theme: theme, colorScheme: colorScheme)
        HStack(spacing: DS.Spacing.md) {
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: symbol)
                    .font(isStatus ? .subheadline.weight(.semibold) : .title3.weight(.semibold))
                    .foregroundStyle(style.mark(tint))
                    .frame(width: isStatus ? 32 : 44, height: isStatus ? 32 : 44)
                    .background(tint.opacity(DS.Opacity.border), in: Circle())
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs, content: content)
                .font(.subheadline.weight(isStatus ? .regular : .semibold))
                .foregroundStyle(style.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
