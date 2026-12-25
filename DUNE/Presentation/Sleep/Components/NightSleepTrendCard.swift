import SwiftUI

enum NightSleepDuration {
    static func formatted(minutes: Double) -> String {
        let rounded = Int(max(0, minutes).rounded())
        if rounded < 60 { return String(localized: "\(rounded) min") }
        return String(localized: "\(rounded / 60)h \(rounded % 60)min")
    }
}

struct NightSleepTrendCard: View {
    typealias Trend = NightSleepInsights.Trend

    let trend: Trend
    var embedded = false

    @State private var selectedDate: Date?

    private var selected: Trend.Day? {
        trend.days.first { $0.date == selectedDate } ?? trend.days.last
    }

    private var scale: Double { max(480, trend.days.compactMap(\.minutes).max() ?? 0) }

    var body: some View {
        if embedded {
            content
        } else {
            StandardCard { content }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    heading
                    Spacer(minLength: DS.Spacing.sm)
                    periodLabel
                }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    heading
                    periodLabel
                }
            }

            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                if !embedded { comparisonLabel }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: DS.Spacing.lg) {
                        previous.fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        recent.fixedSize(horizontal: true, vertical: false)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        previous
                        recent
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("night-sleep-trend-summary")

            if !trend.days.isEmpty {
                chart
                HStack {
                    if let date = trend.days.first?.date { Text(shortDate(date)) }
                    Spacer()
                    if let date = trend.days.last?.date { Text(shortDate(date)) }
                }
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
                if embedded {
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            selectedReading.fixedSize()
                            Spacer(minLength: DS.Spacing.sm)
                            comparisonLabel.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            selectedReading
                            comparisonLabel
                        }
                    }
                } else {
                    selectedReading.frame(maxWidth: .infinity)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("night-sleep-trend-card")
    }

    private var comparisonLabel: some View {
        Text(comparison)
            .font(embedded ? .caption.weight(.semibold) : .title3.weight(.semibold))
            .foregroundStyle(embedded ? DS.Color.sleep : Color.primary)
            .accessibilityIdentifier("night-sleep-trend-comparison")
    }

    private var selectedReading: some View {
        Text(selectedLabel)
            .font(.caption.weight(.semibold).monospacedDigit())
            .accessibilityIdentifier("night-sleep-trend-reading")
    }

    private var heading: some View {
        Label("Sleep Duration Trend", systemImage: "chart.xyaxis.line")
            .font(.headline)
            .foregroundStyle(DS.Color.sleep)
            .accessibilityAddTraits(.isHeader)
    }

    private var periodLabel: some View {
        Text("Last 28 Days").font(.caption).foregroundStyle(.secondary)
    }

    private var previous: some View {
        period(trend.previous, title: "Previous 23 Days", tint: .secondary)
            .accessibilityIdentifier("night-sleep-trend-period-previous")
    }

    private var recent: some View {
        period(trend.recent, title: "Last 5 Days", tint: DS.Color.sleep)
            .accessibilityIdentifier("night-sleep-trend-period-recent")
    }

    private func period(_ summary: Trend.Summary, title: LocalizedStringKey, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(tint)
            if let minutes = summary.meanMinutes {
                Text(NightSleepDuration.formatted(minutes: minutes))
                    .font(.headline.monospacedDigit())
            } else {
                Text("—").font(.headline).accessibilityLabel(Text("Not enough records"))
            }
            if !embedded {
                Text("\(shortDate(summary.startDate))–\(shortDate(summary.endDate))")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text("\(summary.recordedCount) nights recorded")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var comparison: String {
        guard let previous = trend.previous.meanMinutes, let recent = trend.recent.meanMinutes else {
            return String(localized: "No comparison yet")
        }
        let difference = recent.rounded() - previous.rounded()
        guard difference != 0 else { return String(localized: "Daily average held steady") }
        let duration = NightSleepDuration.formatted(minutes: abs(difference))
        return difference > 0
            ? String(localized: "Daily average up \(duration)")
            : String(localized: "Daily average down \(duration)")
    }

    private var selectedLabel: String {
        guard let selected else { return String(localized: "No record") }
        let date = shortDate(selected.date)
        if let minutes = selected.minutes {
            return "\(date) · \(NightSleepDuration.formatted(minutes: minutes))"
        }
        return String(localized: "\(date) · No record")
    }

    private var chart: some View {
        GeometryReader { geometry in
            Canvas { context, size in
                let slot = size.width / CGFloat(trend.days.count)
                let plotHeight = size.height - 2
                let recentStart = max(0, trend.days.count - 5)
                for (index, day) in trend.days.enumerated() {
                    let x = CGFloat(index) * slot
                    let isSelected = day.date == selected?.date
                    if isSelected {
                        let highlight = CGRect(x: x, y: 0, width: slot, height: size.height)
                        context.fill(Path(highlight), with: .color(DS.Color.sleep.opacity(0.14)))
                    }
                    if let minutes = day.minutes {
                        let height = plotHeight * CGFloat(minutes / scale)
                        let bar = CGRect(x: x + slot * 0.17, y: size.height - height, width: slot * 0.66, height: height)
                        let tint: Color = index >= recentStart || isSelected ? DS.Color.sleep : .secondary
                        context.fill(Path(roundedRect: bar, cornerRadius: min(2, slot * 0.22)),
                                     with: .color(tint.opacity(isSelected ? 1 : 0.55)))
                    }
                }
                let split = CGFloat(recentStart) * slot
                drawAverage(trend.previous.meanMinutes, from: 0, to: split, tint: .secondary, in: context, height: size.height)
                drawAverage(trend.recent.meanMinutes, from: split, to: size.width, tint: DS.Color.sleep, in: context, height: size.height)
            }
            .contentShape(Rectangle())
            .gesture(SpatialTapGesture().onEnded { tap in
                selectDay(at: tap.location.x, width: geometry.size.width)
            })
            .simultaneousGesture(
                DragGesture(minimumDistance: 8).onChanged { drag in
                    guard embedded, abs(drag.translation.width) > abs(drag.translation.height) * 1.8 else { return }
                    selectDay(at: drag.location.x, width: geometry.size.width)
                }, including: embedded ? .all : .none
            )
        }
        .frame(height: embedded ? 76 : 104)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Daily sleep duration chart"))
        .accessibilityValue(selectedLabel)
        .accessibilityAdjustableAction { direction in
            guard let selected, let index = trend.days.firstIndex(where: { $0.date == selected.date }) else { return }
            switch direction {
            case .increment:
                if index + 1 < trend.days.count { selectedDate = trend.days[index + 1].date }
            case .decrement:
                if index > 0 { selectedDate = trend.days[index - 1].date }
            @unknown default:
                break
            }
        }
        .accessibilityIdentifier("night-sleep-trend-chart")
    }

    private func selectDay(at x: CGFloat, width: CGFloat) {
        guard width > 0, !trend.days.isEmpty else { return }
        let index = Int(x / width * CGFloat(trend.days.count))
        selectedDate = trend.days[min(max(index, 0), trend.days.count - 1)].date
    }

    private func drawAverage(_ average: Double?, from start: CGFloat, to end: CGFloat, tint: Color,
                             in context: GraphicsContext, height: CGFloat) {
        guard let average, start < end else { return }
        let y = height - (height - 2) * CGFloat(average / scale)
        let line = Path { path in
            path.move(to: CGPoint(x: start, y: y))
            path.addLine(to: CGPoint(x: end, y: y))
        }
        context.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    private func shortDate(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).day())
    }
}
