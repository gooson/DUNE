import SwiftUI

/// Data model for generating a shareable PR card image.
struct PRShareData: Sendable {
    let exerciseName: String
    let kindDisplayName: String
    let kindIconName: String
    let formattedValue: String
    let unitLabel: String?
    let formattedDelta: String?
    let date: Date
    var previous: String? = nil
    var previousFraction: Double? = nil
    var currentFraction: Double? = nil
}

/// Shareable personal record card rendered as a SwiftUI View.
/// Used with ImageRenderer to produce a sharable image.
struct PRShareCard: View {
    let data: PRShareData
    let accentColor: Color
    var showsDate = true
    var socialStyle: SocialShareCardStyle? = nil
    var minimumHeight: CGFloat = 0

    private var primaryInk: Color { socialStyle?.ink ?? .white }
    private var secondaryInk: Color { socialStyle?.ink.opacity(0.70) ?? .white.opacity(0.6) }
    private var quietInk: Color { socialStyle?.ink.opacity(0.58) ?? .white.opacity(0.5) }
    private var highlight: Color { socialStyle?.accent ?? accentColor }

    private var formattedDate: String {
        data.date.formatted(.dateTime.month(.abbreviated).day().year())
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            header
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, socialStyle == nil ? 20 : 42)
                .background { socialHeroArt }

            // Divider
            Rectangle()
                .fill(socialStyle?.ink.opacity(0.18) ?? .white.opacity(0.15))
                .frame(height: 1)

            // PR Value
            valueSection
                .padding(.horizontal, 24)
                .padding(.vertical, 24)

            if socialStyle != nil, let previous = data.previous,
               let previousFraction = data.previousFraction, let currentFraction = data.currentFraction {
                VStack(spacing: 18) {
                    comparisonRow("Previous", value: previous, fraction: previousFraction, color: secondaryInk)
                    comparisonRow("Current", value: data.formattedValue, fraction: currentFraction, color: highlight)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            if socialStyle != nil { Spacer(minLength: 0) }

            // Divider
            Rectangle()
                .fill(socialStyle?.ink.opacity(0.18) ?? .white.opacity(0.15))
                .frame(height: 1)

            // Footer
            footer
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
        }
        .frame(width: 360)
        .frame(minHeight: minimumHeight)
        .background {
            if let socialStyle { socialStyle.background } else { ShareCardPalette.backgroundGradient }
        }
        .clipShape(RoundedRectangle(cornerRadius: socialStyle == nil ? 20 : 0))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(socialStyle == nil ? .white.opacity(0.1) : .clear, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var socialHeroArt: some View {
        if let socialStyle,
           let poster = ArtistThemeEdition.forTheme(socialStyle.theme)?.artwork(for: .train, scheme: socialStyle.scheme).poster {
            Image(uiImage: poster)
                .resizable()
                .scaledToFill()
                .frame(width: 360, height: 145)
                .clipped()
                .overlay {
                    LinearGradient(colors: [socialStyle.backgroundColor.opacity(0.92),
                                            socialStyle.backgroundColor.opacity(0.50)],
                                   startPoint: .leading, endPoint: .trailing)
                }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let socialStyle { socialStyle.brand }
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill")
                .font(.title2)
                .foregroundStyle(.orange)

            VStack(alignment: .leading, spacing: 4) {
                Text("Personal Record")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(secondaryInk)

                Text(data.exerciseName)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(primaryInk)
            }

            Spacer()

            // Kind badge
            VStack(spacing: 2) {
                Image(systemName: data.kindIconName)
                    .font(.caption)
                    .foregroundStyle(highlight)
                Text(data.kindDisplayName)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(socialStyle?.ink ?? highlight)
            }
        }
        }
    }

    // MARK: - Value

    private var valueSection: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(data.formattedValue)
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .foregroundStyle(primaryInk)

                if let unit = data.unitLabel {
                    Text(unit)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(quietInk)
                }
            }

            if let delta = data.formattedDelta {
                Text(delta)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(socialStyle?.ink ?? DS.Color.positive)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((socialStyle?.accent ?? DS.Color.positive).opacity(0.2), in: Capsule())
            }
        }
    }

    private func comparisonRow(_ title: LocalizedStringKey, value: String,
                               fraction: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(title).foregroundStyle(secondaryInk)
                Spacer()
                Text(verbatim: [value, data.unitLabel].compactMap { $0 }.joined(separator: " "))
                    .foregroundStyle(primaryInk)
            }
            .font(.system(size: 13, weight: .semibold))
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(secondaryInk.opacity(0.2))
                    Capsule().fill(color)
                        .frame(width: geometry.size.width * min(max(fraction, 0), 1))
                }
            }
            .frame(height: 10)
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack {
            if showsDate {
                Text(formattedDate)
                    .font(.caption)
                    .foregroundStyle(quietInk)
            }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(socialStyle?.accent ?? DS.Color.positive)
                Text("DUNE")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(quietInk)
            }
        }
    }
}

/// Reuse the same palette as WorkoutShareCard for visual consistency.
private enum ShareCardPalette {
    static let backgroundGradient = LinearGradient(
        colors: [
            Color("ShareCardGradientStart"),
            Color("ShareCardGradientEnd")
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}
