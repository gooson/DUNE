import SwiftUI

/// Service for rendering a PRShareCard into a shareable UIImage.
/// Follows the same explicit-size pattern as WorkoutShareService (correction #209).
@MainActor
enum PRShareService {
    static let renderWidth: CGFloat = 360

    /// Render a PR share card to UIImage. Returns nil if rendering fails.
    static func renderShareImage(data: PRShareData, accentColor: Color) -> UIImage? {
        let renderSize = measuredRenderSize(data: data, accentColor: accentColor)
        guard renderSize.width > 0, renderSize.height > 0 else {
            AppLogger.ui.error("PR share image skipped because measured size was invalid: \(renderSize.debugDescription)")
            return nil
        }

        let card = renderableCard(data: data, accentColor: accentColor)
            .frame(width: renderSize.width, height: renderSize.height, alignment: .topLeading)
        let renderer = ImageRenderer(content: card)
        renderer.proposedSize = .init(width: renderSize.width, height: renderSize.height)
        renderer.scale = 3.0
        return renderer.uiImage
    }

    static func measuredRenderSize(data: PRShareData, accentColor: Color) -> CGSize {
        let hostingController = UIHostingController(
            rootView: renderableCard(data: data, accentColor: accentColor)
        )
        let measured = hostingController.sizeThatFits(
            in: CGSize(width: renderWidth, height: CGFloat.greatestFiniteMagnitude)
        )
        return CGSize(
            width: ceil(max(0, measured.width)),
            height: ceil(max(0, measured.height))
        )
    }

    /// Social poster rerenders the immutable record with an explicit date choice.
    static func renderPoster(data: PRShareData, accentColor: Color,
                             format: HeroShareFormat, theme: AppTheme,
                             scheme: ColorScheme, showsDate: Bool, showsQR: Bool = false) -> UIImage? {
        let card = PRShareCard(data: data, accentColor: accentColor, showsDate: showsDate,
                               socialStyle: .init(theme: theme, scheme: scheme),
                               minimumHeight: format == .feed ? 410 : 550)
            .frame(width: renderWidth)
            .fixedSize(horizontal: false, vertical: true)
        let measured = UIHostingController(rootView: card).sizeThatFits(
            in: CGSize(width: renderWidth, height: CGFloat.greatestFiniteMagnitude))
        guard measured.width > 0, measured.height > 0 else { return nil }
        let renderer = ImageRenderer(content: card.frame(width: renderWidth, height: measured.height))
        renderer.proposedSize = .init(width: renderWidth, height: measured.height)
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        return SpecializedSharePoster.render(card: image, format: format, theme: theme, scheme: scheme, showsQR: showsQR, fullBleed: true)
    }

    /// Build PRShareData from an ActivityPersonalRecord.
    static func buildShareData(from record: ActivityPersonalRecord) -> PRShareData {
        var data = PRShareData(
            exerciseName: record.localizedTitle,
            kindDisplayName: record.kind.displayName,
            kindIconName: record.kind.iconName,
            formattedValue: record.formattedValue,
            unitLabel: record.kind.unitLabel,
            formattedDelta: record.formattedDelta,
            date: record.date
        )
        if let previous = record.previousValue, previous.isFinite, previous > 0,
           record.value.isFinite, record.value > 0 {
            let maximum = max(previous, record.value)
            data.previous = record.kind.formattedValue(previous)
            data.previousFraction = previous / maximum
            data.currentFraction = record.value / maximum
        }
        return data
    }

    private static func renderableCard(data: PRShareData, accentColor: Color) -> some View {
        PRShareCard(data: data, accentColor: accentColor)
            .frame(width: renderWidth, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}
