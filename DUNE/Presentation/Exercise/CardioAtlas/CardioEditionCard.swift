import SwiftUI
import UIKit

/// The export canvas uses a fixed point size; ImageRenderer supplies the output scale.
@MainActor
struct CardioEditionCard: View {
    static let size = CGSize(width: 360, height: 600)

    let session: CardioAtlasSession
    let metrics: CardioShareMetrics
    let layout: CardioShareLayout
    let theme: AppTheme
    let location: WorkoutLocationPayload
    let mapImage: UIImage?
    var showsDate = true
    var shareAppearance: ColorScheme? = nil

    private var isContour: Bool { theme == .contourAtlas }
    private var isPoster: Bool { layout == .poster }
    private var palette: Palette {
        if let shareAppearance, let edition = ArtistThemeEdition.forTheme(theme) {
            return Palette(edition: edition, scheme: shareAppearance)
        }
        return Palette(contour: isContour, poster: isPoster)
    }
    private var hasMap: Bool { !location.route.isEmpty && mapImage != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Text(session.activityType.displayName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(palette.accent)
                .padding(.horizontal, 24)
                .padding(.top, 17)
            distance
                .padding(.top, 5)
            statistics
                .padding(.top, 15)
            Spacer(minLength: 6)
            if hasMap, let mapImage {
                Image(uiImage: mapImage)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: Self.size.width, height: 239)
                    .clipped()
                    .overlay(alignment: .bottomTrailing) {
                        Text(verbatim: "© Apple Maps")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(palette.ink)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 3)
                            .background(palette.background.opacity(0.84), in: Capsule())
                            .padding(12)
                    }
                    .accessibilityLabel("Shared workout map")
            } else {
                artwork
                    .frame(height: 239)
                    .clipped()
                    .accessibilityHidden(true)
            }
            if let place = location.place, !place.name.isEmpty {
                HStack(spacing: 7) {
                    if isPoster { Image(systemName: "mappin.circle") }
                    Text(verbatim: place.name).lineLimit(1)
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24)
                .frame(height: 43)
            }
            if let weather = metrics.weather, !weather.isEmpty {
                HStack(spacing: 6) {
                    if isPoster { Image(systemName: "cloud.sun") }
                    Text("Workout Weather")
                    Spacer(minLength: 8)
                    Text(verbatim: weather).fontWeight(.semibold).lineLimit(1)
                }
                .font(.system(size: 12))
                .foregroundStyle(palette.ink)
                .padding(.horizontal, 24)
                .frame(height: 46)
                .background(alignment: .top) { palette.rule.frame(height: 1) }
            }
        }
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .background {
            ZStack(alignment: .topTrailing) {
                palette.background
                if isPoster {
                    RadialGradient(
                        colors: [palette.glow.opacity(0.48), .clear],
                        center: .topTrailing, startRadius: 8, endRadius: 310
                    )
                }
            }
            .frame(width: Self.size.width, height: Self.size.height)
            .clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 19).strokeBorder(palette.rule.opacity(0.45), lineWidth: 1) }
    }

    var spokenSummary: String {
        var parts = [
            session.activityType.displayName,
            distanceValue + " km", String(localized: "Workout Time") + " " + durationValue
        ]
        if showsDate {
            parts.insert(session.date.formatted(date: .abbreviated, time: .omitted), at: 1)
        }
        if let pace = metrics.pace {
            parts.append(String(localized: "Average Pace") + " " + Self.paceValue(pace) + " /km")
        }
        if let heart = metrics.heartRate {
            parts.append(String(localized: "Average Heart Rate") + " " + heart.rounded().formatted() + " bpm")
        }
        if let name = location.place?.name, !name.isEmpty { parts.append(name) }
        if let weather = metrics.weather { parts.append(weather) }
        return parts.joined(separator: ", ")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            HStack(spacing: 5) {
                Image(systemName: "mountain.2")
                    .font(.system(size: 12, weight: .bold))
                Text(verbatim: "DUNE")
                    .tracking(4)
            }
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(palette.accent)
            Spacer()
            if showsDate {
                Text(session.date, format: .dateTime.year().month().day())
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.subtle)
            }
        }
        .padding(.bottom, 17)
        .background(alignment: .bottom) { palette.rule.frame(height: 1) }
        .padding(.horizontal, 24)
        .padding(.top, 22)
    }

    private var distance: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(verbatim: distanceValue)
                .font(.system(size: 82, weight: .bold,
                              design: isPoster ? .serif : .rounded))
                .tracking(-5)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
            Text(verbatim: distanceUnit)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(palette.accent)
        }
        .foregroundStyle(palette.ink)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    private var statistics: some View {
        HStack(alignment: .top, spacing: 0) {
            statistic(durationValue, unit: nil, label: "Workout Time")
            if let pace = metrics.pace, pace.isFinite, pace > 0 {
                separator
                statistic(Self.paceValue(pace), unit: "/km", label: "Average Pace")
            }
            if let heartRate = metrics.heartRate, heartRate.isFinite, heartRate > 0 {
                separator
                statistic(heartRate.formatted(.number.precision(.fractionLength(0))),
                          unit: "bpm", label: "Average Heart Rate")
            }
        }
        .padding(.horizontal, 24)
    }

    private var separator: some View {
        palette.rule.frame(width: 1, height: 49).padding(.horizontal, 10)
    }

    private func statistic(_ value: String, unit: String?, label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(verbatim: value).font(.system(size: 20, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.65)
                if let unit { Text(verbatim: unit).font(.system(size: 11, weight: .semibold)) }
            }
            .foregroundStyle(palette.ink)
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(palette.subtle)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var artwork: some View {
        Group {
            if let image = ArtistThemeEdition.forTheme(theme)?.artwork(
                for: shareAppearance == nil ? .today : .train,
                scheme: shareAppearance ?? (isPoster ? .dark : .light)).poster {
                Image(uiImage: image)
                    .resizable().scaledToFill()
                    .frame(width: Self.size.width, height: 239)
                    .clipped()
                    .opacity(isPoster ? 0.52 : 0.72)
            } else {
                palette.background
            }
        }
        .overlay {
            LinearGradient(colors: [palette.background, .clear, palette.background],
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private var distanceValue: String {
        guard let meters = session.distanceMeters, meters.isFinite, meters > 0 else { return "—" }
        return (meters / 1_000).formatted(.number.precision(.fractionLength(2)))
    }

    private var distanceUnit: String { "km" }

    private var durationValue: String {
        guard session.duration.isFinite else { return "—" }
        let total = Int(min(31_622_400, max(0, session.duration)).rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 { return "\(hours):\(String(minutes).leftPadded):\(String(seconds).leftPadded)" }
        return "\(minutes):\(String(seconds).leftPadded)"
    }

    static func paceValue(_ seconds: Double) -> String {
        let rounded = Int(seconds.rounded())
        return "\(rounded / 60):\(String(rounded % 60).leftPadded)"
    }
}

private extension String {
    var leftPadded: String { count < 2 ? "0" + self : self }
}

private struct Palette {
    let background: Color
    let ink: Color
    let subtle: Color
    let accent: Color
    let rule: Color
    let glow: Color

    init(contour: Bool, poster: Bool) {
        let prefix = contour ? "ShareContour" : "ShareDune"
        let mode = poster ? "Poster" : "Record"
        background = Color(prefix + mode + "Background")
        ink = Color(prefix + mode + "Ink")
        subtle = Color(prefix + mode + "Subtle")
        accent = Color(prefix + mode + "Accent")
        rule = Color(prefix + mode + "Rule")
        glow = Color(prefix + "Glow")
    }

    @MainActor
    init(edition: ArtistThemeEdition, scheme: ColorScheme) {
        background = edition.ground(for: scheme)
        ink = edition.ink(for: scheme)
        subtle = ink.opacity(0.72)
        accent = edition.accent(for: scheme)
        rule = edition.rim(for: scheme)
        glow = edition.highlight
    }
}
