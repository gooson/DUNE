import SwiftUI
import UIKit

/// A fixed, self-contained canvas for both the preview and ImageRenderer.
struct HeroSharePoster: View {
    let snapshot: HeroShareSnapshot
    let format: HeroShareFormat
    let theme: AppTheme
    let scheme: ColorScheme
    let showsDate: Bool
    let qrCode: UIImage?

    private var edition: ArtistThemeEdition? { ArtistThemeEdition.forTheme(theme) }
    private var ground: Color { edition?.ground(for: scheme) ?? Color(red: 0.08, green: 0.09, blue: 0.08) }
    private var ink: Color { edition?.ink(for: scheme) ?? .white }
    private var hero: Color { edition?.hero ?? Color(red: 0.13, green: 0.16, blue: 0.13) }
    private let panelInk = Color(red: 0.94, green: 0.96, blue: 0.92)
    private let chartInk = Color(red: 0.77, green: 0.88, blue: 0.67)

    private var isStory: Bool { format == .story }
    private var size: CGSize { format.size }
    private var panelTop: CGFloat { isStory ? 351 : 218 }
    private var panelHeight: CGFloat { isStory ? 133 : 126 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ground
            artwork
            LinearGradient(stops: [.init(color: ground.opacity(0.85), location: 0),
                                   .init(color: ground.opacity(0.80), location: 0.45),
                                   .init(color: .clear, location: 0.84)],
                           startPoint: .leading, endPoint: .trailing)
                .mask {
                    LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)
                }
                .frame(height: panelTop + 20)

            brand
                .position(x: isStory ? 100 : 92, y: isStory ? 102 : 33)

            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(snapshot.metric.title)
                        .font(.system(size: 17, weight: .medium))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    if snapshot.metric == .energy {
                        Text("Estimate")
                            .font(.system(size: 10, weight: .medium))
                    } else if snapshot.isCalibrating {
                        Text("Calibrating")
                            .font(.system(size: 10, weight: .medium))
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(snapshot.value.formatted())
                        .font(.system(size: 91, weight: .semibold, design: .rounded))
                        .tracking(-5)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    if let total = snapshot.total {
                        Text(verbatim: "/ " + total.formatted())
                            .font(.system(size: 20, weight: .medium))
                        if snapshot.metric == .habits {
                            Text("completed")
                                .font(.system(size: 12, weight: .medium))
                        }
                    } else {
                        Text(verbatim: "%")
                            .font(.system(size: 25, weight: .medium))
                    }
                }
            }
            .foregroundStyle(ink)
            .frame(width: isStory ? 300 : 315, alignment: .leading)
            .position(x: 180, y: isStory ? 246 : 141)

            if snapshot.evidence != .none || showsDate || snapshot.isExample {
                evidencePanel
                    .frame(width: 320, height: panelHeight)
                    .position(x: 180, y: panelTop + panelHeight / 2)
            }

            footer
                .position(x: 180, y: isStory ? 528 : 393)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .environment(\.colorScheme, scheme)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var artwork: some View {
        if let image = edition?.artwork(for: snapshot.metric.preset, scheme: scheme).poster {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: isStory ? 385 : 278)
                .clipped()
                .mask {
                    LinearGradient(stops: [.init(color: isStory ? .clear : .black, location: 0),
                                           .init(color: .black, location: 0.16),
                                           .init(color: .black, location: 0.62),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .offset(y: isStory ? 50 : 0)
        }
    }

    private var brand: some View {
        HStack(spacing: 8) {
            Image("HeroShareAppIcon")
                .resizable()
                .frame(width: 22, height: 22)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            Text(verbatim: "DUNE")
                .font(.system(size: 13, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(ink)
        }
        .frame(width: 140, alignment: .leading)
    }

    private var evidencePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            evidence
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            if showsDate || snapshot.isExample {
                HStack {
                    if snapshot.isExample { Text("Example Estimate") }
                    if showsDate { Text(snapshot.date, format: .dateTime.year().month(.abbreviated).day()) }
                }
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(panelInk.opacity(0.8))
                .padding(.top, 7)
            }
        }
        .padding(14)
        .background(hero.opacity(0.96), in: RoundedRectangle(cornerRadius: 15))
    }

    @ViewBuilder
    private var evidence: some View {
        switch snapshot.evidence {
        case .trend(let points):
            VStack(alignment: .leading, spacing: 9) {
                if snapshot.metric == .energy {
                    Text("Based on sleep, time awake, and workouts")
                } else {
                    Text("Recent Condition Scores")
                }
                trend(points)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(panelInk)
        case .components(let components):
            HStack(spacing: 5) {
                ForEach(components, id: \.self) { component in
                    VStack(spacing: 8) {
                        Image(systemName: component.symbol)
                            .font(.system(size: 17, weight: .light))
                            .frame(width: 33, height: 33)
                            .background(chartInk.opacity(0.13), in: Circle())
                        Text(component.title)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                    }
                    .foregroundStyle(panelInk)
                    .frame(maxWidth: .infinity)
                }
            }
        case .habits:
            if let total = snapshot.total, total > 12 {
                GeometryReader { geometry in
                    Capsule()
                        .fill(panelInk.opacity(0.12))
                        .overlay(alignment: .leading) {
                            Capsule().fill(chartInk)
                                .frame(width: geometry.size.width * CGFloat(snapshot.value) / CGFloat(total))
                        }
                }
                .frame(height: 16)
            } else if let total = snapshot.total {
                HStack(spacing: 7) {
                    ForEach(0..<total, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 5)
                            .fill(index < snapshot.value ? chartInk : panelInk.opacity(0.12))
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                    }
                }
            }
        case .none:
            Spacer(minLength: 0)
        }
    }

    private func trend(_ points: [HeroShareSnapshot.Point]) -> some View {
        Canvas { context, canvas in
                guard !points.isEmpty else { return }
                let inset: CGFloat = 5
                let chart = CGRect(x: inset, y: inset, width: canvas.width - inset * 2, height: canvas.height - inset * 2)
                var path = Path()
                var previousSegment: Int?
                for point in points {
                    let location = CGPoint(
                        x: chart.minX + chart.width * CGFloat(min(max(point.position, 0), 1)),
                        y: chart.maxY - chart.height * CGFloat(min(max(point.value, 0), 100)) / 100
                    )
                    if previousSegment == point.segment { path.addLine(to: location) }
                    else { path.move(to: location) }
                    previousSegment = point.segment
                    context.fill(Path(ellipseIn: CGRect(x: location.x - 2.5, y: location.y - 2.5, width: 5, height: 5)), with: .color(chartInk))
                }
                context.stroke(path, with: .color(chartInk), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .padding(.vertical, 6)
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 6) {
                Text("My day, DUNE")
                    .font(.system(size: 13, weight: .medium))
                if qrCode != nil {
                    Text("DUNE on the App Store")
                        .font(.system(size: 10))
                }
            }
            .foregroundStyle(ink)
            Spacer(minLength: 0)
            if let qrCode {
                Image(uiImage: qrCode)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 164.0 / 3, height: 164.0 / 3)
            }
        }
        .frame(width: 300)
    }
}
