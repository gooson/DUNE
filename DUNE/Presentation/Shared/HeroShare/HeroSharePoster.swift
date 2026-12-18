import SwiftUI
import UIKit

/// The same fixed canvas is used for the preview and the exported PNG.
struct HeroSharePoster: View {
    let snapshot: HeroShareSnapshot
    let format: HeroShareFormat
    let theme: AppTheme
    let scheme: ColorScheme
    let showsDate: Bool
    let qrCode: UIImage?
    var showsEventTimes = false

    private var edition: ArtistThemeEdition? { ArtistThemeEdition.forTheme(theme) }
    private var ground: Color { edition?.ground(for: scheme) ?? DesertPalette.surface }
    private var ink: Color { edition?.ink(for: scheme) ?? DesertPalette.ink }
    private var accent: Color { edition?.accent(for: scheme) ?? theme.accentColor }
    private var chartInk: Color {
        switch snapshot.metric {
        case .recovery, .tonightSleep: theme.metricSleep
        default: accent
        }
    }

    private var isStory: Bool { format == .story }
    private var size: CGSize { format.size }
    private var panelTop: CGFloat { isStory ? 351 : 218 }
    private var panelHeight: CGFloat { isStory ? 133 : 108 }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ground
            artwork
            LinearGradient(stops: [.init(color: ground.opacity(0.91), location: 0),
                                   .init(color: ground.opacity(0.76), location: 0.43),
                                   .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
                .mask {
                    LinearGradient(colors: [.black, .black, .clear], startPoint: .top, endPoint: .bottom)
                }
                .frame(height: panelTop + 20)

            brand
                .position(x: 96, y: isStory ? 102 : 37)

            heroValue
                .frame(width: 306, alignment: .leading)
                .position(x: 180, y: isStory ? 245 : 136)

            evidencePanel
                .frame(width: 306, height: panelHeight)
                .position(x: 180, y: panelTop + panelHeight / 2)

            footer
                .position(x: 180, y: isStory ? 530 : 384)
        }
        .foregroundStyle(ink)
        .frame(width: size.width, height: size.height)
        .clipped()
        .environment(\.colorScheme, scheme)
        .accessibilityElement(children: .combine)
    }

    private var heroValue: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(snapshot.metric.title)
                .font(.system(size: 20, weight: .semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(snapshot.displayValue ?? snapshot.value.formatted())
                    .font(.system(size: snapshot.displayValue == nil ? 86 : 63, weight: .bold, design: .rounded))
                    .tracking(-2.5)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                if let total = snapshot.total {
                    Text(verbatim: "/ " + total.formatted())
                        .font(.system(size: 20, weight: .semibold))
                } else if let unit = snapshot.unit {
                    Text(verbatim: unit)
                        .font(.system(size: 22, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                } else if snapshot.metric == .energy {
                    Text(verbatim: "%")
                        .font(.system(size: 25, weight: .semibold))
                }
            }
            if let status = snapshot.status {
                Text(verbatim: status)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(2)
            } else if snapshot.metric == .energy {
                Text("Estimate").font(.system(size: 13, weight: .semibold))
            } else if snapshot.isCalibrating {
                Text("Calibrating").font(.system(size: 13, weight: .semibold))
            } else if snapshot.metric == .habits {
                Text("completed").font(.system(size: 13, weight: .semibold))
            }
        }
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
                .frame(width: 19, height: 19)
                .clipShape(RoundedRectangle(cornerRadius: 5))
            Text(verbatim: "DUNE")
                .font(.system(size: 13, weight: .semibold))
                .tracking(1.2)
        }
        .frame(width: 140, alignment: .leading)
    }

    private var evidencePanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(ink.opacity(0.16)).frame(height: 1)
            evidence
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        }
        .font(.system(size: 12, weight: .medium))
    }

    @ViewBuilder
    private var evidence: some View {
        switch snapshot.evidence {
        case .trend(let points):
            VStack(alignment: .leading, spacing: 6) {
                if snapshot.metric == .energy { Text("Based on sleep, time awake, and workouts") }
                else { Text("Recent Condition Scores") }
                trend(points)
            }
        case .components(let components):
            HStack(spacing: 5) {
                ForEach(components, id: \.self) { component in
                    VStack(spacing: 6) {
                        Image(systemName: component.symbol)
                            .font(.system(size: 15, weight: .medium))
                            .frame(width: 33, height: 33)
                            .foregroundStyle(component == .sleep ? theme.metricSleep : chartInk)
                            .background(chartInk.opacity(0.10), in: Circle())
                        Text(component.title)
                            .font(.system(size: 10, weight: .medium))
                            .lineLimit(2)
                            .minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        case .habits:
            if let total = snapshot.total, total > 10 {
                meter(progress: Double(snapshot.value) / Double(total))
            } else if let total = snapshot.total {
                HStack(spacing: 5) {
                    ForEach(0..<total, id: \.self) { index in
                        Image(systemName: index < snapshot.value ? "checkmark.circle.fill" : "circle.dashed")
                            .font(.system(size: 25, weight: .light))
                            .foregroundStyle(index < snapshot.value ? chartInk : ink.opacity(0.36))
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        case .facts(let facts):
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(facts.prefix(4).enumerated()), id: \.offset) { _, fact in
                    VStack(alignment: .leading, spacing: 6) {
                        if let symbol = fact.symbol {
                            Image(systemName: symbol).foregroundStyle(chartInk)
                        }
                        Text(verbatim: fact.title)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(ink.opacity(0.78))
                            .lineLimit(2)
                        Text(verbatim: fact.value)
                            .font(.system(size: 15, weight: .semibold))
                            .minimumScaleFactor(0.65)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        case .timeline(let events):
            HStack(alignment: .top, spacing: 4) {
                ForEach(Array(events.prefix(6).enumerated()), id: \.offset) { _, event in
                    VStack(spacing: 4) {
                        Image(systemName: event.symbol)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(event.isPlanned ? ink.opacity(0.55) : chartInk)
                            .frame(width: 30, height: 30)
                            .background(chartInk.opacity(0.10), in: Circle())
                        Text(verbatim: event.title).lineLimit(2).minimumScaleFactor(0.75)
                        if let status = event.status {
                            Text(verbatim: status).foregroundStyle(ink.opacity(0.72)).lineLimit(2)
                        }
                        if showsEventTimes, let time = event.time {
                            Text(time, format: .dateTime.hour().minute()).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                    .font(.system(size: 9, weight: .medium))
                    .frame(maxWidth: .infinity)
                }
            }
        case .bars(let minutes):
            VStack(alignment: .leading, spacing: 5) {
                Text("Sleep History (hours)")
                bars(minutes)
            }
        case .range(let lower, let upper, let maximum, let value):
            VStack(alignment: .leading, spacing: 8) {
                rangeMeter(lower: lower, upper: upper, maximum: maximum, value: value)
                HStack {
                    Text(verbatim: "0")
                    Spacer()
                    Text(verbatim: "\(WorkoutLoadDisplay.points(lower))–\(WorkoutLoadDisplay.points(upper))")
                    Spacer()
                    Text(verbatim: WorkoutLoadDisplay.points(maximum))
                }
                .font(.system(size: 10, weight: .medium))
            }
        case .meter(let value):
            VStack(alignment: .leading, spacing: 8) {
                Text("Predicted score")
                meter(progress: Double(value) / 100)
                HStack { Text(verbatim: "0"); Spacer(); Text(verbatim: "100") }
                    .font(.system(size: 10, weight: .medium))
            }
        case .none:
            Spacer(minLength: 0)
        }
    }

    private func meter(progress: Double) -> some View {
        GeometryReader { geometry in
            let fraction = CGFloat(progress.isFinite ? min(max(progress, 0), 1) : 0)
            Capsule().fill(ink.opacity(0.15))
                .overlay(alignment: .leading) {
                    Capsule().fill(chartInk).frame(width: geometry.size.width * fraction)
                }
        }
        .frame(height: 9)
    }

    private func rangeMeter(lower: Double, upper: Double, maximum: Double, value: Double) -> some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let scale = maximum.isFinite && maximum > 0 ? maximum : 1
            let start = CGFloat(min(max(lower / scale, 0), 1)) * width
            let end = CGFloat(min(max(upper / scale, 0), 1)) * width
            let position = CGFloat(min(max(value / scale, 0), 1)) * width
            ZStack(alignment: .leading) {
                Capsule().fill(ink.opacity(0.15)).frame(height: 8)
                RoundedRectangle(cornerRadius: 3).fill(chartInk.opacity(0.30))
                    .frame(width: max(end - start, 1), height: 24).offset(x: start)
                Capsule().fill(chartInk).frame(width: position, height: 8)
                Circle().fill(chartInk)
                    .overlay { Circle().strokeBorder(ground, lineWidth: 2) }
                    .frame(width: 13, height: 13).offset(x: min(max(position - 6.5, 0), max(width - 13, 0)))
            }
        }
        .frame(height: 24)
    }

    private func bars(_ values: [Int?]) -> some View {
        let maximum = max(values.compactMap { $0 }.max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, value in
                RoundedRectangle(cornerRadius: 3)
                    .fill(value == nil ? .clear : chartInk.opacity(0.72))
                    .frame(maxWidth: .infinity)
                    .frame(height: CGFloat(max(value ?? 0, 0)) / CGFloat(maximum) * 52)
            }
        }
        .frame(height: 54, alignment: .bottom)
    }

    private func trend(_ points: [HeroShareSnapshot.Point]) -> some View {
        Canvas { context, canvas in
            let inset: CGFloat = 5
            let chart = CGRect(x: inset, y: inset, width: max(0, canvas.width - inset * 2), height: max(0, canvas.height - inset * 2))
            var path = Path()
            var previousSegment: Int?
            for point in points where point.position.isFinite {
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
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Rectangle().fill(ink.opacity(0.16)).frame(height: 1)
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let note = snapshot.footerNote {
                        Text(verbatim: note).font(.system(size: 12, weight: .medium)).lineLimit(2)
                    } else {
                        Text("DUNE on the App Store").font(.system(size: 11, weight: .medium))
                    }
                    if snapshot.isPartial { Text("Partial records").font(.system(size: 10)) }
                    if snapshot.isExample { Text("Example Estimate").font(.system(size: 10)) }
                    if showsDate {
                        Text(snapshot.date, format: .dateTime.year().month(.abbreviated).day())
                            .font(.system(size: 11))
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
        }
        .frame(width: 306)
    }
}
