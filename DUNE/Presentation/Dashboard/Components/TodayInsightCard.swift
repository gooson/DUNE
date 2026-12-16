import SwiftUI

struct TodayInsightSnapshot {
    let day: Date
    let cutoff: Date
    let historical: Bool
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

    private var style: InsightStyle { InsightStyle(theme: theme, colorScheme: colorScheme) }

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
            InsightLead(symbol: "figure.run", tint: theme.metricActivity) {
                Text(verbatim: workout.title)
                    .accessibilityIdentifier("today-insight-workout")
                let duration = workout.duration.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
                if let duration {
                    Text(insightDuration(duration))
                        .font(DS.Typography.cardScore.monospacedDigit())
                }
                if let distance = workout.distance, distance.isFinite, distance > 0 {
                    Text(insightDistance(distance))
                        .font(duration == nil ? DS.Typography.cardScore.monospacedDigit() : .subheadline)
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
        let stepsOnly = activity.workouts.isEmpty && activity.steps != nil
        InsightLead(symbol: stepsOnly ? "figure.walk" : "sun.horizon",
                    tint: stepsOnly ? theme.metricSteps : theme.metricActivity, isStatus: !snapshot.hasReading) {
            Text("Today’s activity")
                .fontWeight(.semibold)
                .accessibilityIdentifier("today-insight-activity")
            if let duration = activity.totalDuration {
                Text(insightDuration(duration))
                    .font(DS.Typography.cardScore.monospacedDigit())
            }
            if !activity.workouts.isEmpty {
                Text("Workouts: \(activity.workouts.count.formatted())")
                    .font(.subheadline)
            }
            if let steps = activity.steps {
                let count = steps.formatted(.number.precision(.fractionLength(0)))
                Text("\(count) steps")
                    .font(activity.totalDuration == nil ? DS.Typography.cardScore.monospacedDigit() : .subheadline)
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
            InsightLead(symbol: VitalSourceMetric.sleep.symbolName, tint: theme.metricSleep) {
                Text(snapshot.historical ? LocalizedStringKey("Sleep on this date") : "Last night’s sleep")
                Text(VitalSourceMetric.sleep.formatted(sleep))
                    .font(DS.Typography.cardScore.monospacedDigit())
                    .accessibilityIdentifier(snapshot.historical ? "today-date-sleep" : "today-brief-sleep")
            }
            if let comparison = snapshot.evidence.sleepComparison {
                TodayBriefEvidenceView.sleepInterpretation(comparison)
                    .font(.subheadline)
                    .accessibilityIdentifier("today-brief-sleep-interpretation")
            } else if snapshot.evidence.sleep.reading != nil {
                Text("No earlier sleep records to compare.")
                    .font(.subheadline)
            } else {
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
            InsightLead(symbol: VitalSourceMetric.sleep.symbolName, tint: theme.metricSleep, isStatus: true) {
                noSleepStatus
                    .accessibilityIdentifier("today-date-sleep")
            }
        }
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
        let scale = max(1, minutes, comparison.averageMinutes)
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            row(historical ? "Sleep on this date" : "Last night’s sleep", minutes: minutes, scale: scale, muted: false)
            row("Recent sleep average", minutes: comparison.averageMinutes, scale: scale, muted: true)
            Text("Nights measured: \(comparison.measuredDays.formatted())")
                .font(.caption)
                .foregroundStyle(style.supportingText)
        }
    }

    private func row(_ title: LocalizedStringKey, minutes: Double, scale: Double, muted: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            LabeledContent {
                Text(VitalSourceMetric.sleep.formatted(minutes))
                    .fontWeight(.semibold)
            } label: {
                Text(title)
            }
            .font(.caption)
            ProgressView(value: minutes, total: scale)
                .tint(style.mark(theme.metricSleep).opacity(muted ? 0.64 : 1))
                .accessibilityHidden(true)
        }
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

        Divider()
        switch snapshot.focus {
        case .sleep:
            if snapshot.failed {
                TodayInsightHighlight(snapshot: snapshot)
            }
        case .pending:
            TodayInsightHighlight(snapshot: snapshot)
        case .workout(let workout):
            TodayInsightHighlight(snapshot: snapshot)
            TodayInsightWorkoutFacts(workout: workout, showsSummary: false)
        case .activity(let activity):
            TodayInsightHighlight(snapshot: snapshot)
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
