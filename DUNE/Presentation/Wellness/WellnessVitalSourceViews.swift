import Charts
import SwiftUI

// This route is deliberately separate from HealthMetric so the existing metric history stays available.
struct WellnessVitalSourceSummary: View {
    let refreshSignal: Int
    let refreshGeneration: Int

    var body: some View {
        SectionGroup(title: "Measurement sources", icon: "waveform.path.ecg", iconColor: DS.Color.vitals,
                     sectionIdentifier: "wellness-vital-source-summary") {
            VStack(spacing: DS.Spacing.sm) {
                ForEach(VitalSourceMetric.allCases, id: \.self) { metric in
                    VitalSourceSummaryRow(metric: metric, refresh: .init(signal: refreshSignal, generation: refreshGeneration))
                }
            }
        }
    }
}

private extension VitalSourceHistory {
    var rangePosition: LocalizedStringKey? {
        guard let value = latest?.value, let range else { return nil }
        if value < range.lowerBound { return "Below personal range" }
        if value > range.upperBound { return "Above personal range" }
        return "Within personal range"
    }
}

private extension VitalSourceMetric {
    var title: LocalizedStringKey {
        switch self {
        case .hrv: "HRV"
        case .rhr: "Resting heart rate"
        case .sleep: "Sleep"
        }
    }

    var tint: Color {
        switch self {
        case .hrv: DS.Color.hrv
        case .rhr: DS.Color.rhr
        case .sleep: DS.Color.sleep
        }
    }

    func formatted(_ value: Double) -> String {
        switch self {
        case .hrv: return String(localized: "\(value.formatted(.number.precision(.fractionLength(0)))) ms")
        case .rhr: return String(localized: "\(value.formatted(.number.precision(.fractionLength(0)))) bpm")
        case .sleep:
            let minutes = Int(value.rounded())
            return String(localized: "\(minutes / 60)h \(minutes % 60)min")
        }
    }
}

@MainActor
private struct VitalSourceSummaryRow: View {
    struct Refresh: Equatable {
        let signal: Int
        let generation: Int
    }

    let metric: VitalSourceMetric
    let refresh: Refresh
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var history: VitalSourceHistory?
    @State private var isLoading = true
    @State private var failed = false

    var body: some View {
        NavigationLink {
            WellnessVitalSourceRangeView(metric: metric, initialHistory: isLoading ? nil : history)
        } label: {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.sm))
                : AnyLayout(HStackLayout(spacing: DS.Spacing.md))
            HStack(spacing: DS.Spacing.sm) {
                layout {
                    Label {
                        Text(metric.title).font(.body.weight(.medium))
                    } icon: {
                        Circle().fill(metric.tint).frame(width: 8, height: 8)
                    }
                    if !dynamicTypeSize.isAccessibilitySize {
                        Spacer(minLength: DS.Spacing.sm)
                    }
                    reading
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DS.Color.textSecondary)
                    .accessibilityHidden(true)
            }
            .padding(DS.Spacing.md)
            .contentShape(Rectangle())
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("wellness-vital-source-row-\(metric.rawValue)")
        .task(id: refresh) { await load() }
    }

    @ViewBuilder
    private var reading: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if failed {
                Text("Could not load")
            } else if let history, let latest = history.latest {
                VStack(alignment: dynamicTypeSize.isAccessibilitySize ? .leading : .trailing, spacing: DS.Spacing.xxs) {
                    Text(metric.formatted(latest.value))
                    Group {
                        if history.isStale {
                            Text(latest.measuredAt.formatted(date: .abbreviated, time: .omitted))
                        } else {
                            Text(history.rangePosition ?? "Range forming")
                        }
                    }
                    .font(.caption)
                }
            } else {
                Text("No readings yet")
            }
        }
        .font(.subheadline)
        .foregroundStyle(DS.Color.textSecondary)
    }

    private func load() async {
        isLoading = true
        failed = false
        do {
            let now = Date()
            let days = try await VitalSourceLoader.fetch(metric, now: now)
            guard !Task.isCancelled else { return }
            history = VitalSourceHistory(days: days, now: now)
        } catch {
            guard !Task.isCancelled else { return }
            history = nil
            failed = true
        }
        isLoading = false
    }
}

@MainActor
struct WellnessVitalSourceRangeView: View {
    let metric: VitalSourceMetric
    @State private var history: VitalSourceHistory?
    @State private var isLoading = false
    @State private var failed = false

    init(metric: VitalSourceMetric, initialHistory: VitalSourceHistory? = nil) {
        self.metric = metric
        _history = State(initialValue: initialHistory)
        _isLoading = State(initialValue: initialHistory == nil)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xxl) {
                if isLoading {
                    ProgressView("Loading readings")
                        .frame(maxWidth: .infinity, minHeight: 180)
                        .accessibilityIdentifier("vital-source-state-loading")
                } else if failed {
                    ContentUnavailableView {
                        Label("Could not load readings", systemImage: "arrow.clockwise")
                    } description: {
                        Text("Try again to check Apple Health readings.")
                    } actions: {
                        Button("Try again") { Task { await load() } }
                            .accessibilityIdentifier("vital-source-retry")
                    }
                    .accessibilityIdentifier("vital-source-state-error")
                } else if let history {
                    content(history)
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: DS.Layout.rootContentMaxWidth)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .navigationTitle(metric.title)
        .accessibilityIdentifier("vital-source-range-\(metric.rawValue)")
        .task { if history == nil { await load() } }
        .refreshable { await load() }
    }

    @ViewBuilder
    private func content(_ history: VitalSourceHistory) -> some View {
        if let latest = history.latest {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Last measured").font(.subheadline).foregroundStyle(DS.Color.textSecondary)
                Text(metric.formatted(latest.value)).font(.largeTitle.bold()).foregroundStyle(metric.tint)
                    .accessibilityIdentifier("vital-source-latest-value")
                Text(latest.measuredAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline).foregroundStyle(DS.Color.textSecondary)
                    .accessibilityIdentifier("vital-source-latest-time")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("vital-source-latest")

            if history.isStale {
                Label("No reading today", systemImage: "clock")
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
                    .accessibilityIdentifier("vital-source-state-stale")
            }
            if let position = history.rangePosition {
                Text(position)
                    .font(.subheadline.weight(.medium))
                    .accessibilityIdentifier("vital-source-range-position")
            }
        } else {
            ContentUnavailableView("No readings yet", systemImage: "waveform.path.ecg", description: Text("Readings from Apple Health will appear here."))
                .accessibilityIdentifier("vital-source-state-empty")
        }

        if history.latest != nil {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Last 7 days").font(DS.Typography.sectionTitle)
                VitalSourceWeekChart(metric: metric, history: history)
                    .frame(height: 180)
                    .accessibilityIdentifier("vital-source-week-chart")
                Text("Days without a reading are left blank.")
                    .font(.caption).foregroundStyle(DS.Color.textSecondary)
            }

            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Personal range").font(DS.Typography.sectionTitle)
                if let range = history.range {
                    Text("\(metric.formatted(range.lowerBound))–\(metric.formatted(range.upperBound))")
                        .font(.title3.weight(.semibold))
                    Text("Middle \(0.8.formatted(.percent)) of measured days in the last 28 days")
                        .font(.caption).foregroundStyle(DS.Color.textSecondary)
                    .accessibilityIdentifier("vital-source-state-ready")
                } else {
                    Text("Range forming")
                        .font(.title3.weight(.semibold))
                        .accessibilityIdentifier("vital-source-state-forming")
                    Text("A range needs 7 measured days in the last 28 days.")
                        .font(.caption).foregroundStyle(DS.Color.textSecondary)
                }
                Text("\(history.measuredDays) of 28 days measured")
                    .font(.subheadline)
                    .accessibilityIdentifier("vital-source-coverage")
            }
        }

        NavigationLink {
            WellnessVitalSourceDetailsView(metric: metric, day: history.latest)
        } label: {
            HStack {
                Text("Measurement sources")
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding(DS.Spacing.lg)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.md))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("vital-source-open-sources")
    }

    private func load() async {
        isLoading = true
        failed = false
        do {
            let now = Date()
            let days = try await VitalSourceLoader.fetch(metric, now: now)
            guard !Task.isCancelled else { return }
            history = VitalSourceHistory(days: days, now: now)
        } catch {
            guard !Task.isCancelled else { return }
            history = nil
            failed = true
        }
        isLoading = false
    }
}

private struct VitalSourceWeekChart: View {
    let metric: VitalSourceMetric
    let history: VitalSourceHistory

    var body: some View {
        Chart {
            if let range = history.range, let first = history.week.first, let last = history.week.last {
                RectangleMark(xStart: .value("Start", first.day), xEnd: .value("End", last.day),
                              yStart: .value("Low", range.lowerBound), yEnd: .value("High", range.upperBound))
                    .foregroundStyle(metric.tint.opacity(0.12))
            }
            ForEach(history.week) { point in
                if let value = point.value {
                    PointMark(x: .value("Day", point.day), y: .value("Reading", value))
                        .foregroundStyle(metric.tint)
                }
            }
            ForEach(0..<max(0, history.week.count - 1), id: \.self) { index in
                if let first = history.week[index].value, let second = history.week[index + 1].value {
                    LineMark(x: .value("Day", history.week[index].day), y: .value("Reading", first), series: .value("Segment", index))
                        .foregroundStyle(metric.tint)
                    LineMark(x: .value("Day", history.week[index + 1].day), y: .value("Reading", second), series: .value("Segment", index))
                        .foregroundStyle(metric.tint)
                }
            }
        }
        .chartXScale(domain: (history.week.first?.day ?? Date())...(history.week.last?.day ?? Date()))
        .chartXAxis { AxisMarks(values: .stride(by: .day)) { AxisGridLine(); AxisValueLabel(format: .dateTime.weekday(.narrow)) } }
        .chartLegend(.hidden)
    }
}

struct WellnessVitalSourceDetailsView: View {
    let metric: VitalSourceMetric
    let day: VitalSourceDay?

    var body: some View {
        List {
            if let day {
                Section(day.day.formatted(date: .abbreviated, time: .omitted)) {
                    ForEach(day.adopted.indices, id: \.self) { index in
                        recordRow(day.adopted[index], adopted: true)
                    }
                    ForEach(day.overlaps.indices, id: \.self) { index in
                        recordRow(day.overlaps[index], adopted: false)
                    }
                }
            } else {
                ContentUnavailableView("No readings yet", systemImage: "waveform.path.ecg")
            }
        }
        .navigationTitle("Measurement sources")
        .accessibilityIdentifier("vital-source-sources")
    }

    private func recordRow(_ record: VitalSourceRecord, adopted: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(adopted ? LocalizedStringKey("Used for daily reading") : LocalizedStringKey("Overlapping reading"))
                .font(.caption.weight(.medium)).foregroundStyle(DS.Color.textSecondary)
            Text(metric.formatted(record.value)).font(.headline)
            let time = record.end > record.start
                ? (record.start..<record.end).formatted(date: .abbreviated, time: .shortened)
                : record.start.formatted(date: .abbreviated, time: .shortened)
            Text(time)
                .accessibilityIdentifier("vital-source-record-time")
            Text([record.device, record.source].compactMap { $0 }.joined(separator: " · "))
                .accessibilityIdentifier("vital-source-record-source")
            if let receivedAt = record.receivedAt {
                Text("Received \(receivedAt.formatted(date: .abbreviated, time: .shortened))")
                    .accessibilityIdentifier("vital-source-record-received")
            } else {
                Text("Received time unavailable")
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(adopted ? "vital-source-adopted" : "vital-source-overlapping")
    }
}
