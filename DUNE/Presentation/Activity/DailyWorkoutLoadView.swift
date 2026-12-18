import SwiftUI

private typealias WorkoutLoad = DailyWorkoutLoadService

struct DailyWorkoutLoadCard: View {
    let snapshot: DailyWorkoutLoadService.Snapshot?

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var palette: ScoreHeroPalette { .init(theme: theme, colorScheme: colorScheme) }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Label {
                Text("Today's Workout Load")
            } icon: {
                Image(systemName: "waveform.path")
                    .foregroundStyle(palette.heroAccent)
            }
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("activity-workout-load-card")

            if let range = snapshot?.range {
                if dynamicTypeSize.isAccessibilitySize {
                    stackedMetrics(range)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .bottom, spacing: DS.Spacing.md) {
                            score
                                .fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 0)
                            rangeLabel(range, alignment: .trailing)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        stackedMetrics(range)
                    }
                }
            } else {
                score
                if snapshot != nil {
                    Text("Suggested range pending")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("activity-workout-load-range")
                }
            }

            Text(WorkoutLoadDisplay.summaryStatus(snapshot))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.heroHighlight)
                .accessibilityIdentifier("activity-workout-load-status")
            if let range = snapshot?.range {
                WorkoutLoadGauge(range: range, total: snapshot?.total.value, palette: palette)
            }
            if let snapshot, snapshot.total.value != nil,
               let coverage = WorkoutLoadDisplay.coverage(snapshot.visibility) {
                Text(coverage)
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
            if snapshot != nil {
                separator
                if dynamicTypeSize.isAccessibilitySize {
                    stackedLinks
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: DS.Spacing.sm) {
                            evidenceLink(compact: true)
                            Rectangle()
                                .fill(palette.border)
                                .frame(width: 1, height: 24)
                                .accessibilityHidden(true)
                            contributionsLink(compact: true)
                        }
                        stackedLinks
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .foregroundStyle(palette.ink)
        .background {
            RoundedRectangle(cornerRadius: DS.Radius.lg)
                .fill(palette.surface)
                .overlay {
                    RoundedRectangle(cornerRadius: DS.Radius.lg)
                        .strokeBorder(palette.border, lineWidth: 1)
                }
        }
    }

    private var score: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(verbatim: WorkoutLoadDisplay.points(snapshot?.total.value))
                .font(DS.Typography.heroScore.monospacedDigit())
                .foregroundStyle(palette.heroHighlight)
                .accessibilityIdentifier("activity-workout-load-value")
            if snapshot?.total.value != nil {
                Text("Load points")
                    .font(.caption)
                    .foregroundStyle(palette.muted)
            }
        }
    }

    private func rangeLabel(_ range: ClosedRange<Double>, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: DS.Spacing.xxs) {
            Text("Suggested range")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.muted)
            Text(verbatim: WorkoutLoadDisplay.range(range))
                .font(.title3.weight(.semibold).monospacedDigit())
                .accessibilityIdentifier("activity-workout-load-range")
        }
    }

    private func stackedMetrics(_ range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            score
            rangeLabel(range, alignment: .leading)
        }
    }

    private var stackedLinks: some View {
        VStack(spacing: 0) {
            evidenceLink(compact: false)
            separator
            contributionsLink(compact: false)
        }
    }

    private var separator: some View {
        Rectangle()
            .fill(palette.border)
            .frame(height: 1)
            .accessibilityHidden(true)
    }

    private func evidenceLink(compact: Bool) -> some View {
        WorkoutLoadLink(
            "Suggested Range", destination: .workoutLoadEvidence,
            identifier: "activity-workout-load-evidence-link",
            compact: compact, chevronColor: palette.muted
        )
    }

    private func contributionsLink(compact: Bool) -> some View {
        WorkoutLoadLink(
            "Workout Contributions", destination: .workoutLoadContributions,
            identifier: "activity-workout-load-contributions-link",
            compact: compact, chevronColor: palette.muted
        )
    }
}

private struct WorkoutLoadGauge: View {
    let range: ClosedRange<Double>
    let total: Double?
    let palette: ScoreHeroPalette

    private var maximum: Double {
        max(1, max(range.upperBound, total ?? 0) * 1.15).rounded(.up)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Canvas { context, size in
                let inset = 2.0
                let width = max(0, size.width - 2 * inset)
                let height = 13.0
                let top = (size.height - height) / 2
                let track = CGRect(x: inset, y: top, width: width, height: height)
                context.fill(Path(roundedRect: track, cornerRadius: 6), with: .color(palette.ink.opacity(0.23)))

                if let total, total > 0 {
                    let completed = CGRect(x: inset, y: top, width: width * total / maximum, height: height)
                    context.fill(Path(roundedRect: completed, cornerRadius: 6), with: .linearGradient(
                        Gradient(colors: [palette.heroAccent.opacity(0.65), palette.heroAccent]),
                        startPoint: CGPoint(x: completed.minX, y: completed.midY),
                        endPoint: CGPoint(x: completed.maxX, y: completed.midY)
                    ))
                }

                let lower = inset + width * range.lowerBound / maximum
                let upper = inset + width * range.upperBound / maximum
                let band = CGRect(x: lower, y: top, width: max(3, upper - lower), height: height)
                let shape = Path(roundedRect: band, cornerRadius: 3)
                context.fill(shape, with: .color(palette.heroHighlight))
                context.drawLayer { layer in
                    layer.clip(to: shape)
                    let lines = Path { path in
                        for x in stride(from: band.minX - height, to: band.maxX, by: 6) {
                            path.move(to: CGPoint(x: x, y: band.maxY))
                            path.addLine(to: CGPoint(x: x + height, y: band.minY))
                        }
                    }
                    layer.stroke(lines, with: .color(palette.surface), lineWidth: 2)
                }

                if let total {
                    let x = inset + width * total / maximum
                    let marker = CGRect(x: x - 2, y: 1, width: 4, height: size.height - 2)
                    let path = Path(roundedRect: marker, cornerRadius: 2)
                    context.stroke(path, with: .color(palette.surface), lineWidth: 2)
                    context.fill(path, with: .color(palette.ink))
                }
            }
            .frame(height: 24)
            HStack {
                Text(verbatim: 0.formattedWithSeparator)
                Spacer()
                Text(verbatim: maximum.formattedWithSeparator())
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(palette.muted)
        }
        .accessibilityHidden(true)
    }
}

struct DailyWorkoutLoadEvidenceView: View {
    let snapshot: DailyWorkoutLoadService.Snapshot?

    var body: some View {
        WorkoutLoadDetail(
            title: "Suggested Range", navigationTitle: "Suggested Range", identifier: "activity-workout-load-evidence-title"
        ) {
            if let snapshot {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        if let range = snapshot.range {
                            Text(verbatim: WorkoutLoadDisplay.range(range))
                                .font(DS.Typography.cardScore.monospacedDigit())
                            Text("Load points")
                                .foregroundStyle(.secondary)
                            if let coverage = WorkoutLoadDisplay.coverage(snapshot.visibility) {
                                Text(coverage)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text(rangeStatus(snapshot))
                                .font(.headline)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        baseline(snapshot)
                        Divider()
                        if let recovery = snapshot.recovery {
                            line("Training Readiness", value: recovery.score.formattedWithSeparator)
                            Divider()
                            line("Sleep used for readiness", value: WorkoutLoadDisplay.duration(recovery.sleepMinutes * 60))
                            Text(recovery.sleepDate, format: .dateTime.month(.abbreviated).day())
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("The range uses today's measured readiness and sleep.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("The range uses the previous 28 days of workouts with intensity data. Today's readiness can lower the range.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                WorkoutLoadLink(
                    "Workout Contributions", destination: .workoutLoadContributions,
                    identifier: "activity-workout-load-evidence-contributions-link"
                )
            }
        }
    }

    private func rangeStatus(_ snapshot: WorkoutLoad.Snapshot) -> LocalizedStringKey {
        if snapshot.visibility == .failed { return "Couldn't load workout records" }
        if snapshot.visibility == .unavailable, snapshot.baselineDays < WorkoutLoad.requiredWorkoutDays {
            return "Apple Health workouts are unavailable"
        }
        if snapshot.visibility == .unconfirmed, snapshot.baselineDays < WorkoutLoad.requiredWorkoutDays {
            return "Apple Health workout access is unconfirmed"
        }
        if snapshot.baselineMedian == nil { return "Collecting workout history" }
        return "Waiting for readiness and sleep"
    }

    private func baseline(_ snapshot: WorkoutLoad.Snapshot) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if let median = snapshot.baselineMedian {
                line("Personal workout baseline", value: WorkoutLoadDisplay.points(median))
                Text("\(snapshot.baselineDays.formattedWithSeparator) workout days in the previous 28 days")
                    .foregroundStyle(.secondary)
            } else if snapshot.visibility == .observed {
                Text("More workout days needed")
                    .font(.subheadline.weight(.semibold))
                ProgressView(value: Double(snapshot.baselineDays), total: Double(WorkoutLoad.requiredWorkoutDays))
                    .accessibilityHidden(true)
                Text("\(snapshot.baselineDays.formattedWithSeparator) of \(WorkoutLoad.requiredWorkoutDays.formattedWithSeparator) workout days")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.footnote)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("activity-workout-load-baseline")
    }

    private func line(_ title: LocalizedStringKey, value: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).fixedSize()
                Spacer(minLength: DS.Spacing.sm)
                Text(verbatim: value).fixedSize()
            }
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title)
                Text(verbatim: value)
            }
        }
        .font(.subheadline.weight(.semibold))
    }
}

struct DailyWorkoutLoadContributionsView: View {
    let snapshot: DailyWorkoutLoadService.Snapshot?

    var body: some View {
        WorkoutLoadDetail(
            title: "Workout Contributions", navigationTitle: "Workout Contributions",
            identifier: "activity-workout-load-contributions-title"
        ) {
            if let snapshot {
                Text(WorkoutLoadDisplay.status(snapshot))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !snapshot.contributions.isEmpty {
                    StandardCard {
                        VStack(spacing: DS.Spacing.md) {
                            ForEach(snapshot.contributions) { contribution in
                                if contribution.id != snapshot.contributions.first?.id {
                                    Divider()
                                }
                                row(contribution, total: snapshot.total.value)
                            }
                        }
                    }
                    Text("Load points combine workout time and intensity.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func row(_ contribution: WorkoutLoad.Contribution, total: Double?) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(contribution.workout.startedAt, format: .dateTime.hour().minute())
                .font(.caption)
                .foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: contribution.workout.name).fixedSize()
                    Spacer(minLength: DS.Spacing.sm)
                    amount(contribution).fixedSize()
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(verbatim: contribution.workout.name)
                    amount(contribution)
                }
            }
            .font(.headline)
            if let seconds = contribution.workout.duration, seconds > 0, seconds <= 86_400 {
                Text(verbatim: WorkoutLoadDisplay.duration(seconds))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(WorkoutLoadDisplay.source(contribution.source))
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let origin = contribution.workout.originName, !origin.isEmpty {
                Text(verbatim: origin)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let load = contribution.load, let total, total > 0 {
                ProgressView(value: load, total: total)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("activity-workout-load-contribution-\(contribution.id)")
    }

    private func amount(_ contribution: WorkoutLoad.Contribution) -> some View {
        Group {
            if let load = contribution.load {
                Text("\(WorkoutLoadDisplay.points(load)) load points")
            } else {
                Text("—")
                    .accessibilityHidden(true)
            }
        }
        .monospacedDigit()
    }
}

private struct WorkoutLoadDetail<Content: View>: View {
    let title: LocalizedStringKey
    let navigationTitle: String
    let identifier: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text(title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(identifier)
                content()
            }
            .padding()
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct WorkoutLoadLink: View {
    let title: LocalizedStringKey
    let destination: ActivityDetailDestination
    let identifier: String
    let compact: Bool
    let chevronColor: Color

    init(
        _ title: LocalizedStringKey,
        destination: ActivityDetailDestination,
        identifier: String,
        compact: Bool = false,
        chevronColor: Color = .secondary
    ) {
        self.title = title
        self.destination = destination
        self.identifier = identifier
        self.compact = compact
        self.chevronColor = chevronColor
    }

    var body: some View {
        NavigationLink(value: destination) {
            if compact {
                HStack(spacing: DS.Spacing.xs) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(chevronColor)
                        .accessibilityHidden(true)
                }
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            } else {
                CardNavigationHeader(chevronColor: chevronColor) {
                    Text(title).font(.subheadline.weight(.semibold))
                }
            }
        }
        .buttonStyle(CardNavigationButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

private enum WorkoutLoadDisplay {
    static func points(_ value: Double?) -> String {
        guard let value else { return "—" }
        if value > 0, value < 0.05 { return "<\(0.1.formattedWithSeparator(fractionDigits: 1))" }
        return value.formattedWithSeparator(fractionDigits: value.rounded() == value ? 0 : 1)
    }

    static func range(_ range: ClosedRange<Double>) -> String {
        "\(points(range.lowerBound))–\(points(range.upperBound))"
    }

    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    static func status(_ snapshot: WorkoutLoad.Snapshot?) -> LocalizedStringKey {
        guard let snapshot else { return "Loading workout records…" }
        switch snapshot.total {
        case .complete(let value):
            guard let range = snapshot.range, snapshot.visibility == .observed else { return "Estimated workout load" }
            if value < range.lowerBound { return "Below the suggested range" }
            if value > range.upperBound { return "Above the suggested range" }
            return "In the suggested range"
        case .partial: return "Some workout load is missing"
        case .noWorkouts: return "No workouts recorded today"
        case .missingIntensity:
            if snapshot.contributions.allSatisfy({ $0.source == .missingDuration }) {
                return "Workout time is missing"
            }
            return "Intensity data is missing"
        case .unobserved:
            return coverage(snapshot.visibility) ?? "Apple Health workout access is unconfirmed"
        }
    }

    static func summaryStatus(_ snapshot: WorkoutLoad.Snapshot?) -> LocalizedStringKey {
        guard let snapshot, snapshot.visibility == .observed,
              case .complete(let value) = snapshot.total, let range = snapshot.range else {
            return status(snapshot)
        }
        if value < range.lowerBound {
            return "\(points(range.lowerBound - value)) points below the suggested lower limit"
        }
        if value > range.upperBound {
            return "\(points(value - range.upperBound)) points above the suggested upper limit"
        }
        return status(snapshot)
    }

    static func coverage(_ visibility: WorkoutLoad.Visibility) -> LocalizedStringKey? {
        switch visibility {
        case .observed: nil
        case .failed: "Couldn't load workout records"
        case .unavailable: "Apple Health workouts are unavailable"
        case .unconfirmed: "Apple Health workout access is unconfirmed"
        }
    }

    static func source(_ source: WorkoutLoad.Source) -> LocalizedStringKey {
        switch source {
        case .recordedZones: "Recorded heart rate zones"
        case .averageHeartRate: "Estimated from average heart rate"
        case .recordedEffort: "Estimated from saved effort"
        case .missingIntensity: "Excluded · no heart rate or effort"
        case .missingDuration: "Excluded · no workout time"
        }
    }
}
