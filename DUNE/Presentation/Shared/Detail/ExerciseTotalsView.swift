import SwiftUI

/// Displays aggregate exercise totals (workouts, duration, calories, distance) for the selected period.
struct ExerciseTotalsView: View {
    let totals: ExerciseTotals
    let tintColor: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Period Totals")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Label("Duration", systemImage: "clock")
                        .font(.subheadline)
                        .foregroundStyle(tintColor)
                    Text(formatDuration(totals.totalDuration))
                        .font(DS.Typography.heroScore)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)

                totalItem(
                    icon: "number",
                    label: "Workouts",
                    value: totals.workoutCount.formattedWithSeparator
                )
                if let calories = totals.totalCalories {
                    totalItem(
                        icon: "flame",
                        label: "Calories",
                        value: "\(Int(calories).formattedWithSeparator) kcal"
                    )
                }
                if let meters = totals.totalDistanceMeters {
                    totalItem(
                        icon: "point.bottomleft.forward.to.point.topright.scurvepath",
                        label: "Distance",
                        value: formatDistance(meters)
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("exercise-period-totals")
    }

    private func totalItem(icon: String, label: LocalizedStringKey, value: String) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: DS.Spacing.md))
        return VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Divider()
            layout {
                Label {
                    Text(label).foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: icon).foregroundStyle(tintColor)
                }
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
                Text(value)
                    .font(.headline.monospacedDigit())
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: - Formatting

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes) min"
    }

    private func formatDistance(_ meters: Double) -> String {
        if meters >= 1000 {
            return "\((meters / 1000.0).formattedWithSeparator(fractionDigits: 1)) km"
        }
        return "\(Int(meters).formattedWithSeparator) m"
    }
}
