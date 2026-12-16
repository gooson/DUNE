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
}

struct TodayInsightHighlight: View {
    let snapshot: TodayInsightSnapshot

    @Environment(\.appTheme) private var theme

    var body: some View {
        switch snapshot.focus {
        case .sleep:
            sleepHighlight
        case .pending(let completion):
            TodayInsightSpotlight(tint: theme.metricActivity, symbol: "waveform.path") {
                Text("Checking workout record")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityIdentifier("today-insight-pending")
                LabeledContent("Workout ended") {
                    Text(completion.end, format: .dateTime.hour().minute())
                }
                .font(.subheadline)
            }
        case .workout(let workout):
            TodayInsightSpotlight(tint: theme.metricActivity, symbol: "figure.run") {
                Text(verbatim: workout.title)
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("today-insight-workout")
                if let duration = workout.duration, duration.isFinite, duration > 0 {
                    Text(insightDuration(duration))
                        .font(DS.Typography.heroScore.monospacedDigit())
                }
                if let distance = workout.distance, distance.isFinite, distance > 0 {
                    Text(insightDistance(distance))
                        .font(.subheadline.weight(.semibold))
                }
                if let end = workout.end {
                    LabeledContent(workout.estimatesEnd ? LocalizedStringKey("Estimated workout end") : "Workout ended") {
                        Text(end, format: .dateTime.hour().minute())
                    }
                    .font(.caption)
                }
            }
        case .activity(let activity):
            TodayInsightSpotlight(tint: theme.metricActivity, symbol: "sun.horizon") {
                Text("Today’s activity")
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("today-insight-activity")
                if let duration = activity.totalDuration {
                    Text(insightDuration(duration))
                        .font(DS.Typography.heroScore.monospacedDigit())
                }
                if !activity.workouts.isEmpty {
                    Text("Workouts: \(activity.workouts.count.formatted())")
                        .font(.subheadline)
                }
                if let steps = activity.steps {
                    let count = steps.formatted(.number.precision(.fractionLength(0)))
                    Text("\(count) steps")
                        .font(activity.totalDuration == nil ? DS.Typography.cardScore : .subheadline.weight(.semibold))
                }
                if !snapshot.canReadHealth, activity.workouts.isEmpty {
                    Text("Health data unavailable")
                        .font(.subheadline)
                } else if snapshot.activityLoading, activity.workouts.isEmpty, activity.steps == nil {
                    Text("Checking activity records")
                        .font(.subheadline)
                } else if snapshot.activityUnavailable {
                    Text("Activity records could not be loaded.")
                        .font(.subheadline)
                } else if activity.partial {
                    Text("Shows activity records that could be confirmed.")
                        .font(.caption)
                } else if activity.workouts.isEmpty, activity.steps == nil {
                    Text("No activity records yet today.")
                        .font(.subheadline)
                }
            }
        }
    }

    private var sleepHighlight: some View {
        TodayInsightSpotlight(tint: snapshot.sleepMinutes == nil ? theme.sandColor : theme.metricSleep,
                              symbol: snapshot.sleepMinutes == nil ? "waveform.path" : "moon.stars.fill") {
            if let sleep = snapshot.sleepMinutes {
                Text(snapshot.historical ? LocalizedStringKey("Sleep on this date") : "Last night’s sleep")
                    .font(.subheadline.weight(.semibold))
                Text(VitalSourceMetric.sleep.formatted(sleep))
                    .font(DS.Typography.heroScore.monospacedDigit())
                    .accessibilityIdentifier(snapshot.historical ? "today-date-sleep" : "today-brief-sleep")
                if let comparison = snapshot.evidence.sleepComparison {
                    TodayBriefEvidenceView.sleepInterpretation(comparison)
                        .font(.subheadline)
                        .accessibilityIdentifier("today-brief-sleep-interpretation")
                    Text("Nights measured: \(comparison.measuredDays.formatted())")
                        .font(.caption)
                } else if snapshot.evidence.sleep.reading != nil {
                    Text("No earlier sleep records to compare.")
                        .font(.subheadline)
                } else {
                    Text("Measurement sources unavailable")
                        .font(.subheadline)
                }
            } else if snapshot.failed {
                Text("Records could not be loaded.")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityIdentifier("today-insight-error")
            } else if let rhr = snapshot.evidence.restingHeartRate.reading {
                Text(VitalSourceMetric.rhr.title)
                    .font(.subheadline.weight(.semibold))
                Text(VitalSourceMetric.rhr.formatted(rhr.value))
                    .font(DS.Typography.heroScore.monospacedDigit())
                noSleepStatus
                    .font(.caption)
                    .accessibilityIdentifier("today-date-sleep")
            } else if let hrv = snapshot.evidence.hrv.reading {
                Text(VitalSourceMetric.hrv.title)
                    .font(.subheadline.weight(.semibold))
                Text(VitalSourceMetric.hrv.formatted(hrv.value))
                    .font(DS.Typography.heroScore.monospacedDigit())
                noSleepStatus
                    .font(.caption)
                    .accessibilityIdentifier("today-date-sleep")
            } else {
                noSleepStatus
                    .font(DS.Typography.sectionTitle)
                    .accessibilityIdentifier("today-date-sleep")
            }
        }
    }

    private var noSleepStatus: Text {
        switch snapshot.historicalSleep {
        case .readFailed: Text("Unable to load data.")
        case .noHealthAccess: Text("Health data unavailable")
        default:
            if !snapshot.canReadHealth {
                Text("Health data unavailable")
            } else if case .unavailable = snapshot.evidence.sleep {
                Text("Sleep could not be loaded.")
            } else {
                Text(snapshot.historical ? LocalizedStringKey("No record") : "No sleep record")
            }
        }
    }
}

struct TodayInsightSleepBars: View {
    let minutes: Double
    let comparison: TodayBriefEvidence.SleepComparison
    let historical: Bool

    var body: some View {
        let scale = max(1, minutes, comparison.averageMinutes)
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            row(historical ? "Sleep on this date" : "Last night’s sleep", minutes: minutes, scale: scale, muted: false)
            row("Recent sleep average", minutes: comparison.averageMinutes, scale: scale, muted: true)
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
                .tint(DS.Color.sleep.opacity(muted ? 0.64 : 1))
                .accessibilityHidden(true)
        }
    }
}

struct TodayInsightActivityBars: View {
    let activity: TodayInsight.Activity

    var body: some View {
        let durations = activity.workouts.filter { ($0.duration ?? 0) > 0 && $0.duration?.isFinite == true }
        if let total = activity.totalDuration, !durations.isEmpty {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                GeometryReader { geometry in
                    HStack(spacing: 0) {
                        ForEach(Array(durations.enumerated()), id: \.element.id) { index, workout in
                            Rectangle()
                                .fill(DS.Color.activity.opacity(index.isMultiple(of: 2) ? 1 : 0.48))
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
                                    .fill(DS.Color.activity.opacity(index.isMultiple(of: 2) ? 1 : 0.48))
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

        switch snapshot.focus {
        case .sleep:
            if snapshot.failed {
                TodayInsightHighlight(snapshot: snapshot)
            }
        case .pending:
            TodayInsightHighlight(snapshot: snapshot)
        case .workout(let workout):
            TodayInsightHighlight(snapshot: snapshot)
            StandardCard {
                TodayInsightWorkoutFacts(workout: workout, showsSummary: false)
            }
        case .activity(let activity):
            TodayInsightHighlight(snapshot: snapshot)
            if let steps = activity.steps {
                let count = steps.formatted(.number.precision(.fractionLength(0)))
                LabeledContent("Apple Health") { Text("\(count) steps") }
            }
            ForEach(activity.workouts) { workout in
                StandardCard {
                    TodayInsightWorkoutFacts(workout: workout)
                }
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

private struct TodayInsightSpotlight<Content: View>: View {
    let tint: Color
    let symbol: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs, content: content)
            .fixedSize(horizontal: false, vertical: true)
            .padding(DS.Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background(alignment: .topTrailing) {
                ZStack(alignment: .topTrailing) {
                    LinearGradient(colors: [.black, .black.opacity(0.62)], startPoint: .bottomLeading, endPoint: .topTrailing)
                        .background(tint)
                    Image(systemName: symbol)
                        .font(.system(size: 47, weight: .regular))
                        .foregroundStyle(.white.opacity(0.15))
                        .padding(DS.Spacing.sm)
                        .accessibilityHidden(true)
                }
                .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md))
            }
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
