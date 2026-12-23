#if os(iOS)
import Foundation
import UIKit
import UserNotifications

/// A temporary local file for the system notification attachment. UserNotifications
/// copies the file during submission; the caller removes its own directory afterward.
struct NotificationPreviewAttachment: @unchecked Sendable {
    let attachment: UNNotificationAttachment
    let directory: URL

    @MainActor
    static func make(for preview: NotificationPreviewContent) -> Self? {
        let size = CGSize(width: 360, height: 360)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image: UIImage
        switch preview {
        case .badge(let artwork):
            guard let asset = UIImage(named: artwork.image), asset.size.width > 0, asset.size.height > 0 else { return nil }
            image = renderer.image { context in
                UIColor(red: 0.18, green: 0.14, blue: 0.11, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                let scale = min(310 / asset.size.width, 280 / asset.size.height)
                let bounds = CGSize(width: asset.size.width * scale, height: asset.size.height * scale)
                asset.draw(in: CGRect(x: (size.width - bounds.width) / 2, y: 16, width: bounds.width, height: bounds.height))
                draw(artwork.plaque, in: CGRect(x: 14, y: 306, width: 332, height: 43), fontSize: 27, weight: .semibold)
            }
        case .metric(let metric):
            guard metric.isValid else { return nil }
            image = renderer.image { context in
                UIColor(red: 0.21, green: 0.28, blue: 0.23, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
                let fontSize: CGFloat = metric.value.count > 9 ? 39 : 64
                draw(metric.value, in: CGRect(x: 16, y: 115, width: 328, height: 100), fontSize: fontSize, weight: .bold)
                draw(metric.label, in: CGRect(x: 24, y: 226, width: 312, height: 80), fontSize: 28, weight: .medium)
            }
        }
        guard let data = image.pngData() else { return nil }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("dune-notification-\(UUID().uuidString)", isDirectory: true)
        let url = directory.appendingPathComponent("preview.png")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            let attachment = try UNNotificationAttachment(identifier: "dune-preview", url: url)
            return .init(attachment: attachment, directory: directory)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            return nil
        }
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: directory)
    }

    @MainActor
    private static func draw(_ text: String, in rect: CGRect, fontSize: CGFloat, weight: UIFont.Weight) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: fontSize, weight: weight),
            .foregroundColor: UIColor(red: 0.98, green: 0.92, blue: 0.81, alpha: 1),
            .paragraphStyle: paragraph
        ]
        (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: attributes, context: nil)
    }
}
#endif
