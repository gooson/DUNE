import SwiftUI

struct WidgetMetric: Identifiable {
    let kind: WidgetSurfaceMetric
    var id: WidgetSurfaceMetric { kind }
    let title: String
    let compactTitle: String
    let score: Int?
    let statusLabel: String
    let message: String?
    let color: Color
    let icon: String

    var progress: Double {
        Double(Swift.max(0, Swift.min(score ?? 0, 100))) / 100.0
    }

    var scoreText: String {
        score.map { "\($0)" } ?? "--"
    }

    var tintColor: Color {
        hasScore ? color : WidgetDS.Color.textTertiary
    }

    /// Keep text readable while the ring and icon retain the status color.
    var textColor: Color {
        WidgetDS.isDesertWarm ? .primary : tintColor
    }

    var focusStatusColor: Color {
        WidgetDS.isRedBreath ? WidgetDS.Color.ink : WidgetDS.themeAccent
    }

    var secondaryText: String {
        hasScore ? statusLabel : WidgetMetricText.openDune
    }

    var detailText: String {
        guard hasScore else { return WidgetMetricText.openDune }
        guard let message, !message.isEmpty else { return statusLabel }
        return message
    }

    var hasScore: Bool {
        score != nil
    }
}

enum WidgetMetricText {
    static let condition = String(localized: "Condition")
    static let readiness = String(localized: "Readiness")
    static let wellness = String(localized: "Wellness")
    static let openDune = String(localized: "Open DUNE")
    static let today = String(localized: "Today")
    static let noRecord = String(localized: "No record")
    static let yesterday = String(localized: "Yesterday")
    static let lastRecord = String(localized: "Last record")
    static let noComparison = String(localized: "No comparison record")
    static let points = String(localized: "points")
    static let recordTimeUnavailable = String(localized: "Record time unavailable")
    static func recordedOn(_ date: Date?) -> String {
        guard let date else { return recordTimeUnavailable }
        let formattedDate = date.formatted(.dateTime.month().day().hour().minute())
        return String(localized: "Recorded on \(formattedDate)")
    }
}

extension WellnessDashboardEntry {
    var metrics: [WidgetMetric] {
        [
            WidgetMetric(
                kind: .condition,
                title: WidgetMetricText.condition,
                compactTitle: "C",
                score: conditionScore,
                statusLabel: WidgetDS.labelForConditionStatus(conditionStatusRaw),
                message: conditionMessage,
                color: WidgetDS.colorForConditionStatus(conditionStatusRaw),
                icon: WidgetDS.iconForConditionStatus(conditionStatusRaw)
            ),
            WidgetMetric(
                kind: .readiness,
                title: WidgetMetricText.readiness,
                compactTitle: "R",
                score: readinessScore,
                statusLabel: WidgetDS.labelForReadinessStatus(readinessStatusRaw),
                message: readinessMessage,
                color: WidgetDS.colorForReadinessStatus(readinessStatusRaw),
                icon: WidgetDS.iconForReadinessStatus(readinessStatusRaw)
            ),
            WidgetMetric(
                kind: .wellness,
                title: WidgetMetricText.wellness,
                compactTitle: "W",
                score: wellnessScore,
                statusLabel: WidgetDS.labelForWellnessStatus(wellnessStatusRaw),
                message: wellnessMessage,
                color: WidgetDS.colorForWellnessStatus(wellnessStatusRaw),
                icon: WidgetDS.iconForWellnessStatus(wellnessStatusRaw)
            )
        ]
    }

    var lowestMetric: WidgetMetric? {
        metrics
            .filter(\.hasScore)
            .min { lhs, rhs in
                (lhs.score ?? 0) < (rhs.score ?? 0)
            }
    }
}

struct WidgetArtHeader: View {
    let title: String
    let date: Date?
    var height: CGFloat = 46

    var body: some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(1.3)
            Spacer(minLength: 4)
            if let date {
                Text(date, format: .dateTime.month(.abbreviated).day().weekday(.abbreviated))
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(
                        WidgetDS.isDesertWarm ? WidgetDS.Color.paper.opacity(0.85) : .black.opacity(0.6),
                        in: Capsule()
                    )
                    .privacySensitive()
            }
        }
        .foregroundStyle(WidgetDS.isDesertWarm ? WidgetDS.Color.ink : .white)
        .padding(.horizontal, 15)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .background {
            GeometryReader { geometry in
                Image(WidgetDS.themeArtName, bundle: .main)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .overlay {
                        LinearGradient(
                            colors: WidgetDS.isDesertWarm
                                ? [WidgetDS.Color.paper.opacity(0.9), WidgetDS.Color.paper.opacity(0.35), .clear]
                                : [.black.opacity(0.75), .black.opacity(0.25), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct WidgetScoreNumber: View {
    let score: Int?
    var size: CGFloat = 46

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(score.map(String.init) ?? "--")
                .font(.system(size: size, weight: .bold, design: .rounded))
                .tracking(-2)
            if score != nil {
                Text(WidgetMetricText.points)
                    .font(.system(size: 12, weight: .semibold))
            }
        }
        .foregroundStyle(WidgetDS.Color.ink)
        .monospacedDigit()
        .minimumScaleFactor(0.7)
        .lineLimit(1)
        .privacySensitive()
    }
}

struct WidgetScoreEmptyView: View {
    let family: WidgetSurfaceFamily
    let title: String
    let headline: String
    let caption: String
    var destination: WidgetLinkDestination = .today

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetArtHeader(title: title, date: nil)
            Spacer(minLength: 0)
            Text(headline)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(WidgetDS.Color.ink)
                .padding(.horizontal, 14)
                .accessibilityIdentifier(WidgetSurfaceAccessibility.placeholderMessageID(for: family))
            Text(caption)
                .font(.caption)
                .foregroundStyle(WidgetDS.Color.mutedInk)
                .lineLimit(2)
                .padding(.top, 4)
                .padding(.horizontal, 14)
            Spacer(minLength: 0)
            HStack {
                Text(WidgetMetricText.openDune)
                Spacer()
                Image(systemName: "arrow.up.right")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(WidgetDS.themeAccent)
            .padding(.horizontal, 14)
            .padding(.bottom, 12)
        }
        .background(WidgetDS.Color.paper)
        .widgetURL(destination.url)
        .accessibilityIdentifier(WidgetSurfaceAccessibility.placeholderLaneID(for: family))
        .accessibilityLabel("\(WidgetMetricText.openDune). \(caption)")
    }
}
