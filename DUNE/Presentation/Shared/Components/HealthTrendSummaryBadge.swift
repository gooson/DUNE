import SwiftUI

/// A compact entry summary. Only a qualified change is promoted on overview cards.
struct HealthTrendSummaryBadge: View {
    let comparison: HealthTrendComparison?

    var body: some View {
        if let comparison, let direction = comparison.direction,
           let average = comparison.recentAverage {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: direction == .increase ? "arrow.up.right" : "arrow.down.right")
                if direction == .increase {
                    Text("Above average for 5 days")
                } else {
                    Text("Below average for 5 days")
                }
                Text("·")
                Text(MetricDetailValueFormatter(
                    category: comparison.metric.category,
                    unitOverride: comparison.metric == .sleep ? "" : nil
                ).string(from: average))
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(comparison.metric.category.themeColor)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("health-trend-summary-\(comparison.metric.rawValue)")
        }
    }
}
