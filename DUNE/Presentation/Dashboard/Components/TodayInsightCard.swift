import SwiftUI

enum TodayInsightLandscape: String {
    case night = "TodayInsightNight"
    case morning = "TodayInsightMorning"
    case evening = "TodayInsightEvening"

    init(date: Date, calendar: Calendar, historical: Bool) {
        let hour = calendar.component(.hour, from: date)
        if historical { self = .morning }
        else if hour < 6 { self = .night }
        else if hour >= 17 { self = .evening }
        else { self = .morning }
    }
}

/// The approved horizon artwork is decorative. All values and actions remain native views.
struct TodayInsightHeroCard<Content: View>: View {
    let landscape: TodayInsightLandscape
    @ViewBuilder let content: () -> Content

    @Environment(\.appTheme) private var theme
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var radius: CGFloat {
        if theme == .desertWarm { return 18 }
        return sizeClass == .regular ? DS.Radius.lg : DS.Radius.md
    }

    var body: some View {
        DashboardSupportCard {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(alignment: .topTrailing) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        artwork
                            .padding(.horizontal, -17)
                            .padding(.top, -17)
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: radius))
    }

    private var artwork: some View {
        GeometryReader { geometry in
            Image(landscape.rawValue)
                .resizable()
                .frame(width: min(geometry.size.width, 460), height: geometry.size.height)
                .mask {
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0.12), .init(color: .black.opacity(0.12), location: 0.28),
                                .init(color: .black, location: 0.82)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                }
                .mask {
                    LinearGradient(colors: [.black, .black, .black.opacity(0.85), .clear],
                                   startPoint: .top, endPoint: .bottom)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: 150)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct TodayInsightSnapshot {
    let day: Date
    let cutoff: Date
    let historical: Bool
    let landscape: TodayInsightLandscape
    let canReadHealth: Bool
    let evidence: TodayBriefEvidence
    let historicalSleep: TodayHistoricalSleep?
    let focus: TodayInsight.Focus
    let activityLoading: Bool

    var sleepMinutes: Double? {
        if let minutes = evidence.sleep.reading?.value { return minutes }
        if case .recorded(let minutes) = historicalSleep, (0...1440).contains(minutes) { return minutes }
        return nil
    }

    var failed: Bool {
        guard case .sleep = focus, canReadHealth, sleepMinutes == nil,
              case .unavailable = evidence.sleep, case .unavailable = evidence.hrv,
              case .unavailable = evidence.restingHeartRate else { return false }
        return true
    }

    var activityUnavailable: Bool {
        guard case .activity(let activity) = focus else { return false }
        return !activityLoading && activity.partial && activity.workouts.isEmpty && activity.steps == nil
    }

    var hasReading: Bool {
        switch focus {
        case .sleep:
            sleepMinutes != nil || evidence.restingHeartRate.reading != nil || evidence.hrv.reading != nil
        case .pending: false
        case .workout: true
        case .activity(let activity): !activity.workouts.isEmpty || activity.steps != nil
        }
    }

    var combinesMissingSleepAndHRV: Bool {
        guard !historical, canReadHealth, case .missing = evidence.sleep, case .missing = evidence.hrv else {
            return false
        }
        return true
    }
}

struct TodayInsightHighlight: View {
    let snapshot: TodayInsightSnapshot

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var style: InsightStyle { InsightStyle(theme: theme, colorScheme: colorScheme) }
    private var valueFont: Font { .largeTitle.bold().monospacedDigit() }

    var body: some View {
        switch snapshot.focus {
        case .sleep:
            sleepHighlight
        case .pending(let completion):
            InsightLead(symbol: "clock", tint: theme.metricActivity, isStatus: true) {
                Text("Checking workout record")
                    .fontWeight(.medium)
                    .accessibilityIdentifier("today-insight-pending")
                LabeledContent("Workout ended") {
                    Text(completion.end, format: .dateTime.hour().minute())
                }
                .font(.footnote)
                .foregroundStyle(style.supportingText)
            }
        case .workout(let workout):
            lead {
                Text(verbatim: workout.title)
                    .accessibilityIdentifier("today-insight-workout")
                let duration = workout.duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
                if let duration {
                    Text(insightDuration(duration))
                        .font(valueFont)
                }
                if let distance = workout.distance, distance.isFinite, distance > 0 {
                    Text(insightDistance(distance))
                        .font(duration == nil ? valueFont : .subheadline)
                }
            }
            if let end = workout.end {
                LabeledContent(workout.estimatesEnd ? LocalizedStringKey("Estimated workout end") : "Workout ended") {
                    Text(end, format: .dateTime.hour().minute())
                }
                .font(.footnote)
                .foregroundStyle(style.supportingText)
            }
        case .activity(let activity):
            activityHighlight(activity)
        }
    }

    @ViewBuilder
    private func activityHighlight(_ activity: TodayInsight.Activity) -> some View {
        lead {
            Text("Today’s activity")
                .fontWeight(.semibold)
                .accessibilityIdentifier("today-insight-activity")
            if let duration = activity.totalDuration {
                Text(insightDuration(duration))
                    .font(valueFont)
            }
            if !activity.workouts.isEmpty {
                Text("Workouts: \(activity.workouts.count.formatted())")
                    .font(.subheadline)
            }
            if let steps = activity.steps {
                let count = steps.formatted(.number.precision(.fractionLength(0)))
                Text("\(count) steps")
                    .font(activity.totalDuration == nil ? valueFont : .subheadline)
            }
            if !snapshot.hasReading {
                if !snapshot.canReadHealth {
                    Text("Health data unavailable")
                } else if snapshot.activityLoading {
                    Text("Checking activity records")
                } else if snapshot.activityUnavailable {
                    Text("Activity records could not be loaded.")
                } else {
                    Text("No activity records yet today.")
                }
            }
        }
        if snapshot.hasReading, activity.partial {
            Text("Shows activity records that could be confirmed.")
                .font(.footnote)
                .foregroundStyle(style.supportingText)
        }
    }

    @ViewBuilder
    private var sleepHighlight: some View {
        if let sleep = snapshot.sleepMinutes {
            lead {
                Text(snapshot.historical ? LocalizedStringKey("Sleep on this date") : "Last night’s sleep")
                Text(VitalSourceMetric.sleep.formatted(sleep))
                    .font(valueFont)
                    .accessibilityIdentifier(snapshot.historical ? "today-date-sleep" : "today-brief-sleep")
            }
            if snapshot.evidence.sleep.reading != nil, snapshot.evidence.sleepComparison == nil {
                Text("No earlier sleep records to compare.")
                    .font(.subheadline)
            } else if snapshot.evidence.sleep.reading == nil {
                Text("Measurement sources unavailable")
                    .font(.subheadline)
            }
        } else if snapshot.failed {
            InsightLead(symbol: "exclamationmark.circle", tint: style.accent, isStatus: true) {
                Text("Records could not be loaded.")
                    .accessibilityIdentifier("today-insight-error")
            }
        } else if let rhr = snapshot.evidence.restingHeartRate.reading {
            fallbackReading(.rhr, value: rhr.value, tint: theme.metricRHR)
        } else if let hrv = snapshot.evidence.hrv.reading {
            fallbackReading(.hrv, value: hrv.value, tint: theme.metricHRV)
        } else {
            lead {
                noSleepStatus
                    .font(.title3.weight(.semibold))
                    .padding(.trailing, dynamicTypeSize.isAccessibilitySize ? 0 : 76)
                    .accessibilityIdentifier("today-date-sleep")
            }
        }
    }

    private func lead<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs, content: content)
            .font(.headline)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DS.Spacing.sm)
    }

    @ViewBuilder
    private func fallbackReading(_ metric: VitalSourceMetric, value: Double, tint: Color) -> some View {
        InsightLead(symbol: metric.symbolName, tint: tint) {
            Text(metric.title)
            Text(metric.formatted(value))
                .font(DS.Typography.cardScore.monospacedDigit())
        }
        noSleepStatus
            .font(.footnote)
            .foregroundStyle(style.supportingText)
            .accessibilityIdentifier("today-date-sleep")
    }

    @ViewBuilder
    private var noSleepStatus: some View {
        switch snapshot.historicalSleep {
        case .readFailed: Text("Sleep could not be loaded.")
        case .noHealthAccess: Text("Health data unavailable")
        default:
            if !snapshot.canReadHealth {
                Text("Health data unavailable")
            } else if case .unavailable = snapshot.evidence.sleep {
                Text("Sleep could not be loaded.")
            } else if snapshot.historical {
                LabeledContent(VitalSourceMetric.sleep.title) { Text("No record") }
            } else if snapshot.combinesMissingSleepAndHRV {
                Text("No sleep or HRV readings yet today.")
            } else {
                Text("No sleep record yet today.")
            }
        }
    }
}

struct TodayInsightSleepBars: View {
    let minutes: Double
    let comparison: TodayBriefEvidence.SleepComparison
    let historical: Bool

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    private var style: InsightStyle { InsightStyle(theme: theme, colorScheme: colorScheme) }

    var body: some View {
        let scale = max(8 * 60, minutes, comparison.averageMinutes)
        let selectedDay: LocalizedStringKey = historical ? "Sleep on this date" : "Last night’s sleep"
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            ViewThatFits(in: .horizontal) {
                Grid(alignment: .leading, horizontalSpacing: DS.Spacing.sm, verticalSpacing: DS.Spacing.sm) {
                    gridRow(selectedDay, minutes: minutes, scale: scale, muted: false)
                    gridRow("Recent sleep average", minutes: comparison.averageMinutes, scale: scale, muted: true)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    stackedRow(selectedDay, minutes: minutes, scale: scale, muted: false)
                    stackedRow("Recent sleep average", minutes: comparison.averageMinutes, scale: scale, muted: true)
                }
            }
            .font(.subheadline)
            Text("Average of \(comparison.measuredDays.formatted()) recorded nights in the previous 14 days")
                .font(.caption)
                .foregroundStyle(style.supportingText)
        }
    }

    private func gridRow(_ title: LocalizedStringKey, minutes: Double, scale: Double, muted: Bool) -> some View {
        GridRow {
            Text(title).fixedSize()
            bar(minutes: minutes, scale: scale, muted: muted)
                .frame(minWidth: 52)
            duration(minutes, average: muted)
                .fixedSize()
                .gridColumnAlignment(.trailing)
        }
    }

    private func stackedRow(_ title: LocalizedStringKey, minutes: Double, scale: Double, muted: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            LabeledContent {
                duration(minutes, average: muted)
            } label: {
                Text(title)
            }
            bar(minutes: minutes, scale: scale, muted: muted)
        }
    }

    private func duration(_ minutes: Double, average: Bool) -> some View {
        Text(VitalSourceMetric.sleep.formatted(minutes))
            .fontWeight(.semibold)
            .monospacedDigit()
            .accessibilityIdentifier(average ? "today-brief-sleep-average" : "today-brief-sleep-comparison-value")
    }

    private func bar(minutes: Double, scale: Double, muted: Bool) -> some View {
        let tint = muted ? style.supportingText : style.mark(theme.metricSleep)
        return GeometryReader { geometry in
            Capsule().fill(style.ink.opacity(0.08))
                .overlay(alignment: .leading) {
                    Capsule().fill(tint)
                        .frame(width: geometry.size.width * min(max(minutes / scale, 0), 1))
                }
        }
        .frame(height: DS.Spacing.sm)
        .accessibilityHidden(true)
    }
}

struct TodayInsightActivityBars: View {
    let activity: TodayInsight.Activity

    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let tint = InsightStyle(theme: theme, colorScheme: colorScheme).mark(theme.metricActivity)
        let durations = activity.workouts.filter { ($0.duration ?? 0) > 0 && $0.duration?.isFinite == true }
        if let total = activity.totalDuration, !durations.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                GeometryReader { geometry in
                    HStack(spacing: 0) {
                        ForEach(Array(durations.enumerated()), id: \.element.id) { index, workout in
                            Rectangle()
                                .fill(tint.opacity(index.isMultiple(of: 2) ? 1 : 0.48))
                                .frame(width: geometry.size.width * ((workout.duration ?? 0) / total))
                        }
                    }
                }
                .frame(height: DS.Spacing.sm)
                .clipShape(Capsule())
                .accessibilityHidden(true)

                ForEach(Array(durations.enumerated()), id: \.element.id) { index, workout in
                    if let seconds = workout.duration {
                        LabeledContent {
                            Text(insightDuration(seconds))
                                .fontWeight(.semibold)
                        } label: {
                            HStack(spacing: DS.Spacing.xs) {
                                Circle()
                                    .fill(tint.opacity(index.isMultiple(of: 2) ? 1 : 0.48))
                                    .frame(width: DS.Spacing.xs, height: DS.Spacing.xs)
                                    .accessibilityHidden(true)
                                Text(verbatim: workout.title)
                            }
                        }
                        .font(.caption)
                    }
                }
            }
        }
    }
}

struct TodayInsightEvidenceHeader: View {
    let snapshot: TodayInsightSnapshot

    var body: some View {
        (snapshot.historical
         ? Text("Records for \(snapshot.day.formatted(.dateTime.month(.abbreviated).day()))")
         : Text("Today Insight"))
            .font(.title3.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
        if snapshot.historical {
            LabeledContent("End of selected day") {
                Text(snapshot.cutoff, format: .dateTime.month(.abbreviated).day().hour().minute())
            }
            .font(.subheadline)
            .accessibilityIdentifier("today-insight-evidence-cutoff")
        } else {
            LabeledContent("Records through") {
                Text(snapshot.cutoff, format: .dateTime.hour().minute())
            }
            .font(.subheadline)
            .accessibilityIdentifier("today-insight-evidence-cutoff")
        }

        TodayInsightHighlight(snapshot: snapshot)
        switch snapshot.focus {
        case .workout(let workout):
            TodayInsightWorkoutFacts(workout: workout, showsSummary: false)
        case .activity(let activity):
            TodayInsightActivityBars(activity: activity)
        case .sleep, .pending:
            EmptyView()
        }
    }
}

struct TodayInsightActivityEvidence: View {
    let activity: TodayInsight.Activity

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text("Today’s activity")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            if let steps = activity.steps {
                let count = steps.formatted(.number.precision(.fractionLength(0)))
                LabeledContent("Apple Health") { Text("\(count) steps") }
            }
            ForEach(activity.workouts) { workout in
                Divider()
                TodayInsightWorkoutFacts(workout: workout)
            }
        }
    }
}

private struct TodayInsightWorkoutFacts: View {
    let workout: TodayInsight.Workout
    var showsSummary = true

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if showsSummary {
                Text(verbatim: workout.title)
                    .font(.headline)
            }
            LabeledContent("Workout started") { Text(workout.start, format: .dateTime.hour().minute()) }
            if showsSummary, let end = workout.end {
                LabeledContent(workout.estimatesEnd ? LocalizedStringKey("Estimated workout end") : "Workout ended") {
                    Text(end, format: .dateTime.hour().minute())
                }
            }
            if showsSummary, let seconds = workout.duration, seconds.isFinite, seconds > 0 {
                LabeledContent("Duration", value: insightDuration(seconds))
            }
            if let source = workout.source {
                LabeledContent("Measurement sources", value: source)
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private func insightDuration(_ seconds: TimeInterval) -> String {
    let minutes = seconds / 60
    if minutes >= 60 {
        return VitalSourceMetric.sleep.formatted(minutes)
    }
    return (Duration.seconds(seconds)).formatted(.units(allowed: [.minutes, .seconds], width: .abbreviated, maximumUnitCount: 1))
}

private func insightDistance(_ meters: Double) -> String {
    Measurement(value: meters / 1000, unit: UnitLength.kilometers)
        .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0...1))))
}
