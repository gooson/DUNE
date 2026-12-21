import SwiftUI

enum CompetitionDisplay {
    // The labels identify fixed KST scoring buckets. The bounds of a round use local time.
    static let day = Date.FormatStyle(timeZone: CompetitionWeek.timeZone)

    @MainActor
    static func onWeekChange(_ action: @MainActor () async -> Void) async {
        while !Task.isCancelled {
            let end = CompetitionWeek.containing(.now).end
            do {
                try await Task.sleep(for: .seconds(max(1, end.timeIntervalSinceNow)))
            } catch { return }
            guard !Task.isCancelled else { return }
            await action()
        }
    }

    static func rank(_ number: Int) -> String {
        String(localized: "Rank \(number.formattedWithSeparator)")
    }

    static func date(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}

extension CompetitionEvent {
    var leagueTitle: String {
        switch self {
        case .weeklyActivity: String(localized: "Weekly Activity")
        case .fiveK: String(localized: "5K Time")
        }
    }

    var leagueRules: String {
        switch self {
        case .weeklyActivity:
            String(localized: "30 minutes earns 100 points per day, up to 700 per week. 24 minutes earns 80 points.")
        case .fiveK:
            String(localized: "Your fastest continuous 5 km from a completed outdoor run counts, including stops. Indoor runs and estimates from average pace or total distance are excluded.")
        }
    }

    func leagueValue(_ score: Int?) -> String {
        guard let score else { return "—" }
        switch self {
        case .weeklyActivity: return String(localized: "\(score.formattedWithSeparator) pts")
        case .fiveK:
            return Duration.seconds(score).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 2)))
        }
    }
}

extension CompetitionScope {
    var leagueTitle: String {
        switch self {
        case .world: String(localized: "Global Rankings")
        case .friends: String(localized: "Friend Rankings")
        }
    }
}

struct CompetitionPeriod: View {
    let week: CompetitionWeek

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                if week == CompetitionPreseason.week { Text("Preseason") }
                Text(verbatim: CompetitionDisplay.date(week.start) + " – " + CompetitionDisplay.date(week.end))
            }
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "calendar")
        }
        .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
    }
}

struct CompetitionMedal: View {
    let event: CompetitionEvent
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(BadgeRevealPalette.bronze).offset(y: size * 0.012)
            Circle().fill(BadgeRevealPalette.goldRamp)
            Circle()
                .strokeBorder(BadgeRevealPalette.gold.opacity(0.9), lineWidth: 1)
            Circle()
                .fill(BadgeRevealPalette.bronze.opacity(0.30))
                .frame(width: size * 0.94)
            engravings
            Circle()
                .fill(.radialGradient(
                    colors: [BadgeRevealPalette.enamel, BadgeRevealPalette.ground],
                    center: .topLeading, startRadius: 0, endRadius: size * 0.86
                ))
                .overlay {
                    Circle().strokeBorder(BadgeRevealPalette.gold.opacity(0.73), lineWidth: 1.5)
                }
                .frame(width: size * 0.83)
            dial
            Image(systemName: event == .weeklyActivity ? "trophy.fill" : "flag.checkered")
                .font(.system(size: size * 0.39, weight: .semibold))
                .foregroundStyle(BadgeRevealPalette.goldRamp)
                .shadow(color: .black.opacity(0.52), radius: 4, y: 5)
                .offset(y: -size * 0.04)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var engravings: some View {
        Canvas { context, size in
            var marks = Path()
            let center = size.width / 2
            for index in 0..<104 {
                let angle = Double(index) * .pi / 52
                let inner = center * 0.885
                let outer = center * 0.942
                marks.move(to: CGPoint(x: center + cos(angle) * inner, y: center + sin(angle) * inner))
                marks.addLine(to: CGPoint(x: center + cos(angle) * outer, y: center + sin(angle) * outer))
            }
            context.stroke(marks, with: .color(BadgeRevealPalette.bronze.opacity(0.57)), lineWidth: 0.8)
        }
        .frame(width: size, height: size)
    }

    private var dial: some View {
        Canvas { context, size in
            let center = size.width / 2
            var marks = Path()
            for index in 0..<40 {
                let angle = Double(index) * .pi / 20
                let outer = center * 0.92
                let inner = center * (index.isMultiple(of: 5) ? 0.83 : 0.88)
                marks.move(to: CGPoint(x: center + cos(angle) * inner, y: center + sin(angle) * inner))
                marks.addLine(to: CGPoint(x: center + cos(angle) * outer, y: center + sin(angle) * outer))
            }
            context.stroke(marks, with: .color(BadgeRevealPalette.gold.opacity(0.48)), lineWidth: 1.25)

            var contours = Path()
            for index in 0..<13 {
                let y = size.height * CGFloat(index) / 12
                contours.move(to: CGPoint(x: 0, y: y))
                contours.addQuadCurve(to: CGPoint(x: size.width, y: y),
                                      control: CGPoint(x: center, y: y + size.height * 0.12))
            }
            context.stroke(contours, with: .color(.white.opacity(0.075)), lineWidth: 1)
        }
        .frame(width: size * 0.80, height: size * 0.80)
        .clipShape(Circle())
    }
}

struct CompetitionRow: View {
    let title: String
    let icon: String
    var subtitle: String?
    var value: String?
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            Image(systemName: icon)
                .foregroundStyle(theme.accentColor).frame(width: 24).accessibilityHidden(true)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
            layout {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(title).font(.headline)
                    if let subtitle {
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    Text(value).font(.headline.monospacedDigit()).foregroundStyle(theme.accentColor)
                }
            }
            Image(systemName: "chevron.right")
                .font(.caption).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .contentShape(Rectangle())
    }
}

struct CompetitionTabs<Value: Equatable>: View {
    @Binding var selection: Value
    let items: [(Value, String, String)]
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                let (value, title, identifier) = items[index]
                let selected = selection == value
                Button { selection = value } label: {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selected ? theme.accentColor : Color.secondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                        .overlay(alignment: .bottom) {
                            Rectangle()
                                .fill(selected ? theme.accentColor : Color.secondary.opacity(DS.Opacity.border))
                                .frame(height: selected ? 2 : 1)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(identifier)
            }
        }
    }
}

struct CompetitionStatusView: View {
    let model: CompetitionModel

    var body: some View {
        switch model.status {
        case .idle, .loaded:
            EmptyView()
        case .refreshing:
            ProgressView("Updating scores…")
                .accessibilityIdentifier("competition-refreshing")
        case .publishingConflict:
            notice("An existing published score could not be matched to this iPhone. Updates are paused for this round.", icon: "iphone", id: "conflict")
        case .previewChanged:
            notice("Your scores changed. Review them and confirm again.", icon: "arrow.clockwise", id: "preview-changed")
        case .noEvidence:
            notice("No eligible workouts yet this week.", icon: "figure.run", id: "empty")
        case .offline:
            notice("Couldn’t refresh. Check your connection and try again.", icon: "wifi.slash", id: "offline")
        case .unavailable:
            notice("Game Center is unavailable. Check your account or try again later.", icon: "exclamationmark.circle", id: "error")
        }
    }

    private func notice(_ title: LocalizedStringKey, icon: String, id: String) -> some View {
        Label(title, systemImage: icon)
            .font(.subheadline)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("competition-\(id)")
    }
}

struct CompetitionPublicationNotice: View {
    var body: some View {
        Text("Score publishing is coming soon. Preview your scores and browse rankings without sharing.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("competition-publication-disabled")
    }
}
