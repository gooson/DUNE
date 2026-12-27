import SwiftUI

/// Running-only session page with accumulated distance as the primary reading.
struct CardioDistanceMetricsPage: View {
    @Environment(WorkoutManager.self) private var workoutManager
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    @ScaledMetric(relativeTo: .caption2) private var compactTextSize: CGFloat = 10

    var body: some View {
        TimelineView(.periodic(from: .now, by: isLuminanceReduced ? 10 : 1)) { context in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: usesCompactIncline ? 0 : DS.Spacing.xs) {
                    if workoutManager.canSwitchEnvironment, !dynamicTypeSize.isAccessibilitySize {
                        compactDistanceHero(at: context.date)
                    } else {
                        if workoutManager.canSwitchEnvironment {
                            CardioEnvironmentButton(date: context.date)
                        }
                        distanceHeader
                        distanceValue
                    }

                    HStack(alignment: .top, spacing: DS.Spacing.md) {
                        metric(
                            label: "Elapsed",
                            value: formattedElapsed(at: context.date),
                            identifier: "watch-running-elapsed-value"
                        )

                        metric(
                            label: "Avg Pace",
                            value: formattedAveragePace(at: context.date),
                            unit: "/km",
                            identifier: "watch-running-average-pace-value",
                            accessibilityLabel: "Average Pace"
                        )
                    }

                    if workoutManager.supportsTreadmillIncline && !usesCompactIncline {
                        TreadmillInclineButton(
                            percent: workoutManager.treadmillInclinePercent,
                            onChange: workoutManager.setTreadmillIncline
                        )
                    }

                    HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                        Image(systemName: "heart.fill")
                            .font(DS.Typography.metricLabel)
                            .foregroundStyle(zoneColor)
                            .accessibilityHidden(true)

                        Text(workoutManager.heartRate > 0 ? Int(workoutManager.heartRate).formatted() : "--")
                            .font(DS.Typography.secondaryMetric)
                            .foregroundStyle(zoneColor)
                            .contentTransition(.numericText())
                            .accessibilityIdentifier("watch-running-heart-rate-value")
                            .accessibilityLabel("Heart Rate")
                            .accessibilityValue(Text(verbatim: workoutManager.heartRate > 0
                                ? "\(Int(workoutManager.heartRate)) bpm" : "-- bpm"))

                        Text("bpm")
                            .font(DS.Typography.metricLabel)
                            .foregroundStyle(.secondary)

                        Spacer(minLength: DS.Spacing.xs)

                        Group {
                            if let index = workoutManager.displayedZoneIndex {
                                Text("Zone \(index)")
                            } else {
                                Text("Zone \("--")")
                            }
                        }
                        .font(DS.Typography.metricLabel.weight(.semibold))
                        .foregroundStyle(zoneColor)
                        .lineLimit(1)
                        .accessibilityIdentifier("watch-running-heart-rate-zone-label")
                    }

                    HRZoneBar(
                        activeIndex: workoutManager.displayedZoneIndex,
                        zoneCount: workoutManager.displayedZoneCount
                    )
                    .accessibilityIdentifier("watch-running-heart-rate-zones")

                }
                .padding(.horizontal, DS.Spacing.sm)
                .padding(.bottom, usesCompactIncline ? DS.Spacing.xxs : DS.Spacing.md)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityIdentifier("watch-running-distance-metrics")
    }

    private var usesCompactIncline: Bool {
        workoutManager.supportsTreadmillIncline && !dynamicTypeSize.isAccessibilitySize
    }

    private var compactCaptionSize: CGFloat { min(compactTextSize, 12) }

    private var distanceHeader: some View {
        HStack(alignment: .firstTextBaseline) {
            distanceTitle
            Spacer(minLength: DS.Spacing.xs)
            if workoutManager.isPaused && !workoutManager.canSwitchEnvironment {
                pausedLabel
            }
        }
    }

    private func compactDistanceHero(at date: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: DS.Spacing.xxs) {
                CardioEnvironmentButton(date: date, compact: true)
                Spacer(minLength: 0)
                if usesCompactIncline {
                    TreadmillInclineButton(
                        percent: workoutManager.treadmillInclinePercent,
                        isCompact: true,
                        onChange: workoutManager.setTreadmillIncline
                    )
                    .fixedSize()
                } else {
                    distanceTitle
                }
            }
            .frame(minHeight: 44, alignment: .topLeading)

            distanceValue
                // Preserve the rounded digits while reclaiming unused space below their baseline.
                .fixedSize(horizontal: false, vertical: true)
                .frame(height: 42, alignment: .topLeading)
        }
    }

    private var distanceTitle: some View {
        Text("Distance")
            .font(usesCompactIncline ? .system(size: compactCaptionSize + 1, weight: .medium) : DS.Typography.metricLabel)
            .foregroundStyle(.secondary)
    }

    private var pausedLabel: some View {
        Text("Paused")
            .font(usesCompactIncline ? .system(size: compactCaptionSize, weight: .medium) : DS.Typography.metricLabel)
            .foregroundStyle(DS.Color.caution)
            .accessibilityIdentifier("watch-running-paused-indicator")
    }

    private var distanceValue: some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
            Text(workoutManager.distanceKm, format: .number.precision(.fractionLength(2)))
                .font(DS.Typography.primaryMetric)
                .foregroundStyle(DS.Color.activity)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .accessibilityIdentifier("watch-running-distance-value")
                .accessibilityLabel("Distance")
                .accessibilityValue(Text(verbatim: "\(workoutManager.distanceKm.formatted(.number.precision(.fractionLength(2)))) km"))

            Text("km")
                .font(DS.Typography.metricLabel)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var zoneColor: Color {
        workoutManager.displayedZoneIndex.map {
            HRZoneBar.color(for: $0, count: workoutManager.displayedZoneCount)
        } ?? .secondary
    }

    private func metric(
        label: LocalizedStringKey,
        value: String,
        unit: LocalizedStringKey? = nil,
        identifier: String,
        accessibilityLabel: LocalizedStringKey? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(label)
                .font(DS.Typography.metricLabel)
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xxs) {
                Text(value)
                    .font(DS.Typography.secondaryMetric)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityIdentifier(identifier)
                    .accessibilityLabel(accessibilityLabel ?? label)
                    .accessibilityValue(Text(value))

                if let unit {
                    Text(unit)
                        .font(DS.Typography.metricLabel)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func formattedElapsed(at date: Date) -> String {
        let seconds = max(0, Int(workoutManager.activeElapsedTime(at: date)))
        let minutes = seconds / 60
        let remainingSeconds = seconds % 60
        let paddedSeconds = remainingSeconds.formatted(.number.precision(.integerLength(2)))

        if minutes >= 60 {
            let hours = minutes / 60
            let paddedMinutes = (minutes % 60).formatted(.number.precision(.integerLength(2)))
            return "\(hours.formatted()):\(paddedMinutes):\(paddedSeconds)"
        }
        return "\(minutes.formatted()):\(paddedSeconds)"
    }

    private func formattedAveragePace(at date: Date) -> String {
        let distance = workoutManager.distanceKm
        guard distance > 0.01 else { return "--:--" }

        let secondsPerKilometer = workoutManager.activeElapsedTime(at: date) / distance
        guard secondsPerKilometer.isFinite, secondsPerKilometer > 0, secondsPerKilometer < 3600 else {
            return "--:--"
        }

        let roundedSeconds = Int(secondsPerKilometer.rounded())
        let minutes = roundedSeconds / 60
        let seconds = roundedSeconds % 60
        return "\(minutes.formatted()):\(seconds.formatted(.number.precision(.integerLength(2))))"
    }
}

#Preview("Running distance") {
    CardioDistanceMetricsPage()
        .environment(WorkoutManager.shared)
}
