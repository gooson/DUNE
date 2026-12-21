import SwiftUI
import UIKit

/// Frames a freshly rendered specialized card without cropping its metrics or route.
@MainActor
enum SpecializedSharePoster {
    static func render(card: UIImage, format: HeroShareFormat, theme: AppTheme,
                       scheme: ColorScheme, showsQR: Bool = false, fullBleed: Bool = false) -> UIImage? {
        let size = CGSize(width: 1080, height: format == .feed ? 1350 : 1920)
        guard card.size.width > 0, card.size.height > 0 else { return nil }
        let formatSettings = UIGraphicsImageRendererFormat()
        formatSettings.scale = 1
        formatSettings.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: formatSettings)
        return renderer.image { context in
            let canvas = context.cgContext
            let edition = ArtistThemeEdition.forTheme(theme)
            let base = fullBleed ? UIColor(SocialShareCardStyle(theme: theme, scheme: scheme).backgroundColor)
                : (edition.map { UIColor($0.ground(for: scheme)) }
                   ?? (scheme == .dark ? UIColor.darkGray : UIColor.systemBackground))
            base.setFill()
            canvas.fill(CGRect(origin: .zero, size: size))
            (edition.map { UIColor($0.accent(for: scheme)) }
                ?? UIColor(theme.accentColor)).setFill()
            canvas.fill(CGRect(x: 0, y: 0, width: size.width, height: 12))
            let horizontalInset: CGFloat = fullBleed ? 0 : 48
            let verticalInset: CGFloat = fullBleed ? (format == .feed ? 0 : 102) : (format == .feed ? 72 : 180)
            let qrCode = showsQR ? UIImage(named: "HeroShareStoreQR") : nil
            let footerHeight: CGFloat = qrCode == nil ? 0 : 116
            let bottomInset = qrCode == nil ? verticalInset : max(verticalInset, 48)
            let available = CGSize(width: size.width - horizontalInset * 2,
                                   height: size.height - verticalInset - bottomInset - footerHeight)
            let scale = min(available.width / card.size.width, available.height / card.size.height)
            let imageSize = CGSize(width: card.size.width * scale, height: card.size.height * scale)
            let rect = CGRect(x: (size.width - imageSize.width) / 2,
                              y: fullBleed ? verticalInset : verticalInset + (available.height - imageSize.height) / 2,
                              width: imageSize.width, height: imageSize.height)
            card.draw(in: rect)
            if let qrCode {
                let footerY = size.height - bottomInset - 100
                let ink = edition.map { UIColor($0.ink(for: scheme)) }
                    ?? (scheme == .dark ? UIColor.white : UIColor.black)
                let label = NSAttributedString(string: String(localized: "DUNE on the App Store"), attributes: [
                    .font: UIFont.systemFont(ofSize: 31, weight: .semibold),
                    .foregroundColor: ink,
                ])
                let footerInset = max(horizontalInset, 60)
                label.draw(at: CGPoint(x: footerInset, y: footerY + 30))
                canvas.interpolationQuality = .none
                qrCode.draw(in: CGRect(x: size.width - footerInset - 100, y: footerY, width: 100, height: 100))
            }
        }
    }
}
