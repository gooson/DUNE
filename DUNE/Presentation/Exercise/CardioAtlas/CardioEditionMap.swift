import MapKit
import SwiftUI
import UIKit

/// Renders only the route already prepared for public sharing.
@MainActor
enum CardioEditionMap {
    static func snapshot(
        location: WorkoutLocationPayload,
        layout: CardioShareLayout,
        theme: AppTheme
    ) async throws -> UIImage? {
        guard let first = location.route.first else { return nil }
        // One sample per output pixel along the long axis. Preserve breaks across skipped points.
        let visible = WorkoutLocationPayload.normalizedRoute(location.route, limit: 720)
        let segments = CardioAtlasRouteGeometry.segments(visible)
        let options = MKMapSnapshotter.Options()
        options.size = CGSize(width: 720, height: 478)
        options.scale = 1
        options.mapType = .mutedStandard
        options.showsBuildings = false
        options.traitCollection = UITraitCollection(userInterfaceStyle: layout == .poster ? .dark : .light)
        options.region = CardioAtlasRouteGeometry.region(
            for: segments,
            fallback: CLLocationCoordinate2D(latitude: first.latitude, longitude: first.longitude)
        )
        let tile = try await MKMapSnapshotter(options: options).start()
        try Task.checkCancellation()
        return render(tile, segments: segments, layout: layout, theme: theme)
    }

    private static func render(
        _ tile: MKMapSnapshotter.Snapshot,
        segments: [[CLLocationCoordinate2D]],
        layout: CardioShareLayout,
        theme: AppTheme
    ) -> UIImage {
        let size = tile.image.size
        let isPoster = layout == .poster
        let isContour = theme == .contourAtlas
        let prefix = isContour ? "ShareContour" : "ShareDune"
        let mode = isPoster ? "Poster" : "Record"
        let paper = UIColor(named: prefix + mode + "Background") ?? .systemBackground
        let route = UIColor(named: prefix + mode + "Route") ?? .systemGreen
        let casing = UIColor(named: prefix + mode + "RouteCasing") ?? .white
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let graphics = context.cgContext
            paper.setFill()
            graphics.fill(CGRect(origin: .zero, size: size))
            tile.image.draw(in: CGRect(origin: .zero, size: size), blendMode: .normal,
                            alpha: isPoster ? 0.48 : 0.59)

            // The bundled edition art joins the print surface to the real map tiles.
            if let art = ArtistThemeEdition.forTheme(theme)?.artwork(for: .today,
                            scheme: isPoster ? .dark : .light).poster {
                let rect = aspectFillRect(image: art.size, canvas: size)
                art.draw(in: rect, blendMode: .softLight, alpha: isPoster ? 0.58 : 0.38)
            }

            graphics.setLineCap(.round)
            graphics.setLineJoin(.round)
            for segment in segments {
                let points = segment.map(tile.point(for:))
                guard let first = points.first else { continue }
                let path = UIBezierPath()
                path.move(to: first)
                if points.count == 1 {
                    path.addLine(to: CGPoint(x: first.x + 0.1, y: first.y + 0.1))
                } else {
                    for point in points.dropFirst() { path.addLine(to: point) }
                }
                graphics.addPath(path.cgPath)
                graphics.setStrokeColor(casing.cgColor)
                graphics.setLineWidth(12)
                graphics.strokePath()
                graphics.addPath(path.cgPath)
                graphics.setStrokeColor(route.cgColor)
                graphics.setLineWidth(6)
                graphics.strokePath()
            }

            // The image meets the card surface without a hard tile edge.
            let colors = [paper.cgColor, paper.withAlphaComponent(0).cgColor,
                          paper.withAlphaComponent(0).cgColor, paper.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors, locations: [0, 0.18, 0.82, 1]) {
                graphics.drawLinearGradient(gradient, start: .zero,
                                            end: CGPoint(x: 0, y: size.height), options: [])
            }
        }
    }

    private static func aspectFillRect(image: CGSize, canvas: CGSize) -> CGRect {
        let scale = max(canvas.width / image.width, canvas.height / image.height)
        let scaled = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: (canvas.width - scaled.width) / 2,
                      y: (canvas.height - scaled.height) / 2,
                      width: scaled.width, height: scaled.height)
    }
}
