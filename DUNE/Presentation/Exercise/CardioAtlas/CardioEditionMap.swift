import MapKit
import SwiftUI
import UIKit

/// Renders only the route already prepared for public sharing.
@MainActor
enum CardioEditionMap {
    static func snapshot(
        location: WorkoutLocationPayload,
        layout: CardioShareLayout,
        theme: AppTheme,
        scheme: ColorScheme? = nil
    ) async throws -> UIImage? {
        guard let first = location.route.first else { return nil }
        // One sample per output pixel along the long axis. Preserve breaks across skipped points.
        let visible = WorkoutLocationPayload.normalizedRoute(location.route, limit: 720)
        let segments = CardioAtlasRouteGeometry.segments(visible)
        let options = MKMapSnapshotter.Options()
        options.size = CGSize(width: 720, height: 478)
        options.scale = 1
        let configuration = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
        configuration.pointOfInterestFilter = .excludingAll
        options.preferredConfiguration = configuration
        options.traitCollection = UITraitCollection(userInterfaceStyle: (scheme ?? (layout == .poster ? .dark : .light)) == .dark ? .dark : .light)
        options.region = CardioAtlasRouteGeometry.region(
            for: segments,
            fallback: CLLocationCoordinate2D(latitude: first.latitude, longitude: first.longitude)
        )
        let tile = try await MKMapSnapshotter(options: options).start()
        try Task.checkCancellation()
        return render(tile, segments: segments, layout: layout, theme: theme, scheme: scheme)
    }

    private static func render(
        _ tile: MKMapSnapshotter.Snapshot,
        segments: [[CLLocationCoordinate2D]],
        layout: CardioShareLayout,
        theme: AppTheme,
        scheme: ColorScheme?
    ) -> UIImage {
        let size = tile.image.size
        let isPoster = scheme.map { $0 == .dark } ?? (layout == .poster)
        let isContour = theme == .contourAtlas
        let prefix = isContour ? "ShareContour" : "ShareDune"
        let mode = isPoster ? "Poster" : "Record"
        let edition = ArtistThemeEdition.forTheme(theme)
        let palette = scheme.flatMap { scheme in
            edition.map { (paper: UIColor($0.ground(for: scheme)), route: UIColor($0.accent(for: scheme)), casing: UIColor($0.ink(for: scheme))) }
        }
        let paper = palette?.paper ?? UIColor(named: prefix + mode + "Background") ?? .systemBackground
        let route = palette?.route ?? UIColor(named: prefix + mode + "Route") ?? .systemGreen
        let casing = palette?.casing ?? UIColor(named: prefix + mode + "RouteCasing") ?? .white
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let graphics = context.cgContext
            paper.setFill()
            graphics.fill(CGRect(origin: .zero, size: size))
            let bounds = CGRect(origin: .zero, size: size)
            // Keep luminance detail from the road network but use the edition's pigments.
            if let art = edition?.artwork(for: scheme == nil ? .today : .train,
                            scheme: isPoster ? .dark : .light).poster {
                let rect = aspectFillRect(image: art.size, canvas: size)
                art.draw(in: rect, blendMode: .normal, alpha: isPoster ? 0.60 : 0.85)
                if isPoster {
                    let tint = UIColor(named: prefix + "Glow") ?? paper
                    graphics.setBlendMode(.multiply)
                    graphics.setFillColor(tint.cgColor)
                    graphics.fill(bounds)
                    graphics.setBlendMode(.normal)
                }
            }
            tile.image.draw(in: bounds, blendMode: isPoster ? .screen : .multiply, alpha: isPoster ? 0.54 : 0.78)

            // The image meets the card surface without a hard tile edge.
            let colors = [paper.cgColor, paper.withAlphaComponent(0).cgColor,
                          paper.withAlphaComponent(0).cgColor, paper.cgColor] as CFArray
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: colors, locations: [0, 0.18, 0.82, 1]) {
                graphics.drawLinearGradient(gradient, start: .zero,
                                            end: CGPoint(x: 0, y: size.height), options: [])
            }

            // Draw the protected route last so the feathered tile edges never obscure it.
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
                graphics.setLineWidth(14)
                graphics.strokePath()
                graphics.addPath(path.cgPath)
                graphics.setStrokeColor(route.cgColor)
                graphics.setLineWidth(7)
                graphics.strokePath()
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
