import SwiftUI

private typealias WorkoutLoad = DailyWorkoutLoadService

struct DailyWorkoutLoadCard: View {
    let snapshot: DailyWorkoutLoadService.Snapshot?

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 44

    private var palette: ScoreHeroPalette { .init(theme: theme, colorScheme: colorScheme) }

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            if snapshot != nil {
                NavigationLink(value: ActivityDetailDestination.workoutLoadDetail) {
                    summaryCard.contentShape(Rectangle())
                }
                .buttonStyle(CardNavigationButtonStyle())
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("activity-workout-load-card")
                .accessibilityHint("View Details")
            } else {
                summaryCard.accessibilityIdentifier("activity-workout-load-card")
            }
            if let snapshot, let share = HeroShareSnapshot.workoutLoad(snapshot, day: .now) {
                HeroShareFooter(snapshot: share, tint: palette.ink)
                    .padding(.horizontal, DS.Spacing.lg)
                    .padding(.bottom, DS.Spacing.sm)
            }
        }
        .background { cardSurface }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.sm) {
                Label {
                    Text("Today's Workout Load")
                } icon: {
                    Image(systemName: "waveform.path")
                        .foregroundStyle(palette.heroAccent)
                }
                .font(.headline)
                Spacer(minLength: DS.Spacing.sm)
                if snapshot != nil {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.muted)
                        .accessibilityHidden(true)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                    score
                    scoreUnit
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    score
                    scoreUnit
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(WorkoutLoadDisplay.summaryStatus(snapshot))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.heroAccent)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("activity-workout-load-status")

            if let range = snapshot?.range {
                WorkoutLoadGauge(range: range, total: snapshot?.total.value, palette: palette)
                    .padding(.top, DS.Spacing.sm)
            } else if snapshot != nil {
                Text("Suggested range pending")
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .accessibilityIdentifier("activity-workout-load-range")
            }

            if let snapshot, snapshot.total.value != nil,
               let coverage = WorkoutLoadDisplay.coverage(snapshot.visibility) {
                Text(coverage)
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.lg)
        .foregroundStyle(palette.ink)
    }

    private var score: some View {
        Text(verbatim: WorkoutLoadDisplay.points(snapshot?.total.value))
            .font(.system(size: scoreSize, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(palette.heroHighlight)
            .accessibilityIdentifier("activity-workout-load-value")
    }

    @ViewBuilder
    private var scoreUnit: some View {
        if snapshot?.total.value != nil {
            Text("Load points")
                .font(.subheadline)
                .foregroundStyle(palette.muted)
        }
    }

    @ViewBuilder
    private var cardSurface: some View {
        let shape = RoundedRectangle(cornerRadius: DS.Radius.lg)
        if !palette.isDesert, let edition = ArtistThemeEdition.forTheme(theme) {
            ArtistCardSurface(edition: edition, cornerRadius: DS.Radius.lg, isScoreSurface: true)
        } else {
            shape.fill(palette.surface)
                .overlay {
                    LinearGradient(
                        colors: [.black.opacity(0.15), palette.heroAccent.opacity(0.13)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
                .overlay(alignment: .topTrailing) {
                    if palette.isDesert && !dynamicTypeSize.isAccessibilitySize {
                        GeometryReader { proxy in
                            WorkoutLoadDesertArtwork(palette: palette)
                                .frame(width: min(proxy.size.width * 0.60, 380),
                                       height: min(proxy.size.height * 0.78, 185))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        }
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(palette.border, lineWidth: 1) }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Fixed desert silhouettes follow the approved sunset illustration without adding motion.
private struct WorkoutLoadDesertArtwork: View {
    let palette: ScoreHeroPalette

    private static let ridges: [Path] = [
        Path { path in
            path.move(to: CGPoint(x: -8, y: 106))
            path.addCurve(to: CGPoint(x: 135, y: 71), control1: CGPoint(x: 47, y: 103), control2: CGPoint(x: 91, y: 64))
            path.addCurve(to: CGPoint(x: 250, y: 51), control1: CGPoint(x: 179, y: 78), control2: CGPoint(x: 204, y: 58))
        },
        Path { path in
            path.move(to: CGPoint(x: -8, y: 98))
            path.addCurve(to: CGPoint(x: 175, y: 80), control1: CGPoint(x: 83, y: 66), control2: CGPoint(x: 111, y: 102))
            path.addCurve(to: CGPoint(x: 252, y: 78), control1: CGPoint(x: 239, y: 58), control2: CGPoint(x: 228, y: 68))
        },
        Path { path in
            path.move(to: CGPoint(x: -8, y: 125))
            path.addCurve(to: CGPoint(x: 170, y: 87), control1: CGPoint(x: 78, y: 128), control2: CGPoint(x: 121, y: 65))
            path.addCurve(to: CGPoint(x: 254, y: 79), control1: CGPoint(x: 219, y: 109), control2: CGPoint(x: 221, y: 108))
        },
        Path { path in
            path.move(to: CGPoint(x: -8, y: 118))
            path.addCurve(to: CGPoint(x: 193, y: 103), control1: CGPoint(x: 47, y: 89), control2: CGPoint(x: 123, y: 137))
            path.addCurve(to: CGPoint(x: 255, y: 99), control1: CGPoint(x: 263, y: 69), control2: CGPoint(x: 245, y: 96))
        }
    ]

    var body: some View {
        Canvas { context, size in
            var drawing = context
            drawing.scaleBy(x: size.width / 228, y: size.height / 145)
            let sun = CGPoint(x: 150, y: 64)
            drawing.fill(Path(ellipseIn: CGRect(x: 75, y: -11, width: 150, height: 150)),
                         with: .radialGradient(Gradient(colors: [palette.heroAccent.opacity(0.66), .clear]),
                                               center: sun, startRadius: 0, endRadius: 75))
            drawing.fill(Path(ellipseIn: CGRect(x: 128, y: 42, width: 44, height: 44)),
                         with: .color(palette.paleGold))
            for (index, ridge) in Self.ridges.enumerated() {
                var dune = ridge
                dune.addLine(to: CGPoint(x: 255, y: 158))
                dune.addLine(to: CGPoint(x: -8, y: 158))
                dune.closeSubpath()
                drawing.fill(dune, with: .color(palette.surface))
                drawing.fill(dune, with: .color(palette.heroAccent.opacity(Double(4 - index) * 0.035)))
                for line in 0..<9 {
                    let offset = CGAffineTransform(translationX: -CGFloat(line) * 0.9, y: CGFloat(line) * 2.65)
                    let opacity = line == 0 ? 0.84 : 0.38 - Double(line) * 0.029
                    drawing.stroke(ridge.applying(offset), with: .color(palette.heroAccent.opacity(opacity)),
                                   lineWidth: line == 0 ? 1.2 : 0.68)
                }
            }
        }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.46)],
                             startPoint: .leading, endPoint: .trailing))
        .mask(LinearGradient(stops: [.init(color: .black, location: 0.56), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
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
            .accessibilityHidden(true)
            WorkoutLoadGaugeLabels(fraction: (range.lowerBound + range.upperBound) / (2 * maximum)) {
                Text(verbatim: 0.formattedWithSeparator)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
                Text("Suggested \(WorkoutLoadDisplay.range(range))")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .accessibilityIdentifier("activity-workout-load-range")
                Text(verbatim: maximum.formattedWithSeparator())
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(palette.muted)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Place the range under its band, clamped between endpoints. Narrow widths get a second row.
private struct WorkoutLoadGaugeLabels: Layout {
    let fraction: Double
    private let spacing: CGFloat = DS.Spacing.sm

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let ideal = sizes.reduce(0) { $0 + $1.width } + spacing * 2
        let width = proposal.width ?? ideal
        if width >= ideal {
            return CGSize(width: width, height: sizes.map(\.height).max() ?? 0)
        }
        let rangeHeight = subviews[1].sizeThatFits(.init(width: width, height: nil)).height
        return CGSize(width: width, height: max(sizes[0].height, sizes[2].height) + spacing + rangeHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let ideal = sizes.reduce(0) { $0 + $1.width } + spacing * 2
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY), anchor: .topLeading, proposal: .unspecified)
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.minY), anchor: .topTrailing, proposal: .unspecified)
        if bounds.width >= ideal {
            let halfWidth = sizes[1].width / 2
            let minCenter = bounds.minX + sizes[0].width + spacing + halfWidth
            let maxCenter = bounds.maxX - sizes[2].width - spacing - halfWidth
            let center = min(maxCenter, max(minCenter, bounds.minX + bounds.width * fraction))
            subviews[1].place(at: CGPoint(x: center, y: bounds.minY), anchor: .top, proposal: .unspecified)
        } else {
            let y = bounds.minY + max(sizes[0].height, sizes[2].height) + spacing
            subviews[1].place(at: CGPoint(x: bounds.minX, y: y), anchor: .topLeading,
                              proposal: .init(width: bounds.width, height: nil))
        }
    }
}

struct DailyWorkoutLoadDetailView: View {
    let snapshot: DailyWorkoutLoadService.Snapshot?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                Text("Today's Workout Load")
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("activity-workout-load-detail-title")
                if let snapshot {
                    DailyWorkoutLoadContributionsView(snapshot: snapshot)
                    DailyWorkoutLoadEvidenceView(snapshot: snapshot)
                } else {
                    Text("Loading workout records…")
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .frame(maxWidth: 700, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .accessibilityIdentifier("activity-workout-load-detail-scroll")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Today's Workout Load")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct DailyWorkoutLoadEvidenceView: View {
    let snapshot: DailyWorkoutLoadService.Snapshot

    var body: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text("Suggested Range")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("activity-workout-load-evidence-title")
                    if let range = snapshot.range {
                        Text(verbatim: WorkoutLoadDisplay.range(range))
                            .font(DS.Typography.cardScore.monospacedDigit())
                        Text("Load points")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if let coverage = WorkoutLoadDisplay.coverage(snapshot.visibility) {
                            Text(coverage)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text(rangeStatus(snapshot))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                Divider()
                baseline(snapshot)
                if let recovery = snapshot.recovery {
                    Divider()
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
                Text("The range uses the previous 28 days of workouts with intensity data. Today's readiness can lower the range.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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
    let snapshot: DailyWorkoutLoadService.Snapshot

    var body: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        title.fixedSize(horizontal: true, vertical: false)
                        Spacer(minLength: DS.Spacing.sm)
                        total.fixedSize(horizontal: true, vertical: false)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        title
                        total
                    }
                }
                Text(WorkoutLoadDisplay.summaryStatus(snapshot))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                if !snapshot.contributions.isEmpty {
                    ForEach(snapshot.contributions) { contribution in
                        if contribution.id != snapshot.contributions.first?.id {
                            Divider()
                        }
                        row(contribution, total: snapshot.total.value)
                    }
                    Text("Load points combine workout time and intensity.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var title: some View {
        Text("Workout Contributions")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("activity-workout-load-contributions-title")
    }

    @ViewBuilder
    private var total: some View {
        if let total = snapshot.total.value {
            Text("\(WorkoutLoadDisplay.points(total)) load points")
                .font(.title3.weight(.semibold).monospacedDigit())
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

enum WorkoutLoadDisplay {
    static func points(_ value: Double?) -> String {
        guard let value else { return "—" }
        if value > 0, value < 0.05 { return "<\(0.1.formattedWithSeparator(fractionDigits: 1))" }
        return value.formattedWithSeparator(fractionDigits: value.rounded() == value ? 0 : 1)
    }

    fileprivate static func range(_ range: ClosedRange<Double>) -> String {
        "\(points(range.lowerBound))–\(points(range.upperBound))"
    }

    fileprivate static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))
    }

    fileprivate static func status(_ snapshot: WorkoutLoad.Snapshot?) -> LocalizedStringKey {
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

    fileprivate static func summaryStatus(_ snapshot: WorkoutLoad.Snapshot?) -> LocalizedStringKey {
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

    fileprivate static func coverage(_ visibility: WorkoutLoad.Visibility) -> LocalizedStringKey? {
        switch visibility {
        case .observed: nil
        case .failed: "Couldn't load workout records"
        case .unavailable: "Apple Health workouts are unavailable"
        case .unconfirmed: "Apple Health workout access is unconfirmed"
        }
    }

    fileprivate static func source(_ source: WorkoutLoad.Source) -> LocalizedStringKey {
        switch source {
        case .recordedZones: "Recorded heart rate zones"
        case .averageHeartRate: "Estimated from average heart rate"
        case .recordedEffort: "Estimated from saved effort"
        case .missingIntensity: "Excluded · no heart rate or effort"
        case .missingDuration: "Excluded · no workout time"
        }
    }
}

// Share observed totals and explicitly identified partial contributions.
extension HeroShareSnapshot {
    static func workoutLoad(_ snapshot: DailyWorkoutLoadService.Snapshot, day: Date) -> Self? {
        guard let total = snapshot.total.value, total.isFinite,
              total >= 0, total.rounded() < Double(Int.max) else { return nil }
        let status: String
        switch snapshot.total {
        case .partial:
            status = String(localized: "Some workout load is missing")
        case .noWorkouts:
            guard snapshot.visibility == .observed else { return nil }
            status = String(localized: "No workouts recorded today")
        case .complete:
            guard snapshot.visibility == .observed else { return nil }
            if let range = snapshot.range {
                if total < range.lowerBound { status = String(localized: "Below the suggested range") }
                else if total > range.upperBound { status = String(localized: "Above the suggested range") }
                else { status = String(localized: "In the suggested range") }
            } else {
                status = String(localized: "Estimated workout load")
            }
        case .missingIntensity, .unobserved:
            return nil
        }
        let evidence: Evidence
        if let range = snapshot.range, range.lowerBound.isFinite, range.upperBound.isFinite,
           range.lowerBound >= 0 {
            evidence = .range(lower: range.lowerBound, upper: range.upperBound,
                              maximum: max(total, range.upperBound, 1), value: total)
        } else {
            evidence = .none
        }
        let coverage: String?
        switch snapshot.visibility {
        case .observed: coverage = nil
        case .failed: coverage = String(localized: "Couldn't load workout records")
        case .unavailable: coverage = String(localized: "Apple Health workouts are unavailable")
        case .unconfirmed: coverage = String(localized: "Apple Health workout access is unconfirmed")
        }
        return Self(metric: .workoutLoad, value: Int(total.rounded()), total: nil,
                    date: day, evidence: evidence,
                    displayValue: WorkoutLoadDisplay.points(total),
                    unit: String(localized: "Load points"),
                    status: status,
                    footerNote: coverage,
                    isPartial: { if case .partial = snapshot.total { return true }; return false }())
    }
}
