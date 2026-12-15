import Charts
import SwiftUI

// This route is deliberately separate from HealthMetric so the existing metric history stays available.
struct WellnessVitalSourceSummary<Footer: View>: View {
    let refreshSignal: Int
    let refreshGeneration: Int
    @ViewBuilder let footer: () -> Footer
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        SectionGroup(title: "Measurement records", icon: "waveform.path.ecg", iconColor: DS.Color.vitals,
                     sectionIdentifier: "wellness-vital-source-summary") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 220 : (sizeClass == .regular ? 180 : 145)), spacing: DS.Spacing.sm)], spacing: DS.Spacing.sm) {
                ForEach(VitalSourceMetric.allCases, id: \.self) { metric in
                    VitalSourceSummaryRow(metric: metric, refresh: .init(signal: refreshSignal, generation: refreshGeneration))
                }
            }
            footer()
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

extension VitalSourceMetric {
    var symbolName: String {
        switch self {
        case .hrv: "waveform.path.ecg"
        case .rhr: "heart"
        case .sleep: "moon.zzz"
        }
    }

    var axisUnit: LocalizedStringKey {
        switch self {
        case .hrv: "ms"
        case .rhr: "bpm"
        case .sleep: "hours"
        }
    }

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
    @State private var history: VitalSourceHistory?
    @State private var isLoading = true
    @State private var failed = false

    var body: some View {
        NavigationLink {
            WellnessVitalSourceRangeView(metric: metric, initialHistory: isLoading ? nil : history)
        } label: {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                HStack {
                    Image(systemName: metric.symbolName)
                        .foregroundStyle(metric.tint)
                        .accessibilityHidden(true)
                    Text(metric.title).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .accessibilityHidden(true)
                }
                reading
                if let history, !isLoading, !failed, let latest = history.latest {
                    Text(latest.measuredAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(DS.Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
            .padding(DS.Spacing.md)
            .contentShape(Rectangle())
            .background(metric.tint.opacity(0.08), in: RoundedRectangle(cornerRadius: DS.Radius.md))
            .overlay { RoundedRectangle(cornerRadius: DS.Radius.md).strokeBorder(metric.tint.opacity(0.24)) }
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
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text(metric.formatted(latest.value))
                        .font(.title3.weight(.bold).monospacedDigit())
                        .foregroundStyle(metric.tint)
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
    @State private var selectedDay: Date?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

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
            HeroCard(tintColor: metric.tint) {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.lg))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: DS.Spacing.lg))
                layout {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Last measured").font(.subheadline).foregroundStyle(DS.Color.textSecondary)
                        Text(metric.formatted(latest.value)).font(.largeTitle.bold().monospacedDigit()).foregroundStyle(metric.tint)
                            .minimumScaleFactor(0.75)
                            .accessibilityIdentifier("vital-source-latest-value")
                        Text(latest.measuredAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.subheadline).foregroundStyle(DS.Color.textSecondary)
                            .accessibilityIdentifier("vital-source-latest-time")
                        if let position = history.rangePosition {
                            Text(position)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(metric.tint)
                                .accessibilityIdentifier("vital-source-range-position")
                        }
                    }
                    if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    Image(systemName: metric.symbolName)
                        .font(.largeTitle)
                        .foregroundStyle(metric.tint)
                        .frame(width: 72, height: 72)
                        .background(metric.tint.opacity(0.12), in: Circle())
                        .accessibilityHidden(true)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("vital-source-latest")

            if history.isStale {
                Label("No reading today", systemImage: "clock")
                    .font(.subheadline)
                    .foregroundStyle(DS.Color.textSecondary)
                    .accessibilityIdentifier("vital-source-state-stale")
            }
        } else {
            ContentUnavailableView("No readings yet", systemImage: "waveform.path.ecg", description: Text("Readings from Apple Health will appear here."))
                .accessibilityIdentifier("vital-source-state-empty")
        }

        if history.latest != nil {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Text("Last 7 days").font(DS.Typography.sectionTitle)
                    HStack {
                        Text(weekPeriod(history))
                        Spacer()
                        Text(metric.axisUnit)
                    }
                    .font(.caption).foregroundStyle(DS.Color.textSecondary)
                    VitalSourceWeekChart(metric: metric, history: history, selectedDay: $selectedDay)
                        .frame(height: 200)
                    if let point = history.week.first(where: { $0.day == selectedDay }), let value = point.value {
                        Text(verbatim: point.day.formatted(date: .abbreviated, time: .omitted) + " · " + metric.formatted(value))
                            .font(.subheadline.weight(.medium))
                            .accessibilityIdentifier("vital-source-selected-reading")
                    } else if selectedDay != nil {
                        Text("No readings yet")
                            .font(.subheadline)
                            .accessibilityIdentifier("vital-source-selected-empty")
                    }
                    Text("Days without a reading are left blank.")
                        .font(.caption).foregroundStyle(DS.Color.textSecondary)
                }
            }

            StandardCard {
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

    private func weekPeriod(_ history: VitalSourceHistory) -> String {
        guard let first = history.week.first, let last = history.week.last else { return "" }
        return "\(first.day.formatted(date: .abbreviated, time: .omitted))–\(last.day.formatted(date: .abbreviated, time: .omitted))"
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
    @Binding var selectedDay: Date?

    private var values: [Double] { history.week.compactMap(\.value) }

    private var yDomain: ClosedRange<Double> {
        if metric == .sleep {
            let upper = max(values.max() ?? 0, history.range?.upperBound ?? 0)
            return 0...max(1, upper / 60 * 1.2)
        }
        let bounds = values + [history.range?.lowerBound, history.range?.upperBound].compactMap { $0 }
        let low = bounds.min() ?? 0
        let high = bounds.max() ?? 1
        let padding = max(1, (high - low) * 0.2)
        return max(0, low - padding)...(high + padding)
    }

    private func midpoint(_ day: Date) -> Date {
        Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: day) ?? day
    }

    var body: some View {
        let firstDay = history.week.first?.day ?? Date()
        let lastDay = history.week.last?.day ?? firstDay
        let endDay = Calendar.current.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay
        let dayCenters = history.week.map { midpoint($0.day) }
        VStack(spacing: DS.Spacing.xs) {
            Chart {
                if let range = history.range, let first = history.week.first {
                    RectangleMark(xStart: .value("Start", first.day), xEnd: .value("End", endDay),
                                  yStart: .value("Low", metric == .sleep ? range.lowerBound / 60 : range.lowerBound),
                                  yEnd: .value("High", metric == .sleep ? range.upperBound / 60 : range.upperBound))
                        .foregroundStyle(metric.tint.opacity(0.12))
                }
                ForEach(history.week) { point in
                    if let value = point.value {
                        if metric == .sleep {
                            BarMark(x: .value("Day", point.day, unit: .day), y: .value("Reading", value / 60))
                                .foregroundStyle(metric.tint.opacity(selectedDay == point.day ? 1 : 0.7))
                        } else {
                            PointMark(x: .value("Day", midpoint(point.day)), y: .value("Reading", value))
                                .foregroundStyle(metric.tint)
                                .symbolSize(selectedDay == point.day ? 90 : 40)
                        }
                    }
                }
                if metric != .sleep {
                    ForEach(0..<max(0, history.week.count - 1), id: \.self) { index in
                        if let first = history.week[index].value, let second = history.week[index + 1].value {
                            LineMark(x: .value("Day", midpoint(history.week[index].day)), y: .value("Reading", first), series: .value("Segment", index))
                                .foregroundStyle(metric.tint)
                            LineMark(x: .value("Day", midpoint(history.week[index + 1].day)), y: .value("Reading", second), series: .value("Segment", index))
                                .foregroundStyle(metric.tint)
                        }
                    }
                }
                if let selectedDay {
                    RuleMark(x: .value("Selected day", midpoint(selectedDay)))
                        .foregroundStyle(metric.tint.opacity(0.5))
                }
            }
            .chartXScale(domain: firstDay...endDay)
            .chartYScale(domain: yDomain)
            .chartXAxis {
                AxisMarks(values: dayCenters) {
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                }
            }
            .chartYAxis { AxisMarks(position: .trailing) { AxisGridLine(); AxisValueLabel() } }
            .chartLegend(.hidden)
            .clipped()
            .accessibilityIdentifier("vital-source-week-chart")

            Text("Choose a day")
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 0) {
                ForEach(history.week) { point in
                    Button {
                        selectedDay = point.day
                    } label: {
                        Text(point.day.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selectedDay == point.day ? metric.tint.opacity(0.18) : .clear,
                                        in: RoundedRectangle(cornerRadius: DS.Radius.sm))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: point.day.formatted(date: .abbreviated, time: .omitted) + " · " + (point.value.map(metric.formatted) ?? String(localized: "No readings yet"))))
                    .accessibilityAddTraits(selectedDay == point.day ? .isSelected : [])
                    .accessibilityIdentifier("vital-source-day-\(history.week.firstIndex(where: { $0.day == point.day }) ?? 0)")
                }
            }
        }
        .onChange(of: history.week.last?.day, initial: true) {
            if let selectedDay, history.week.contains(where: { $0.day == selectedDay }) { return }
            selectedDay = history.week.last(where: { $0.value != nil })?.day
        }
    }
}

struct WellnessVitalSourceDetailsView: View {
    let metric: VitalSourceMetric
    let day: VitalSourceDay?
    var checkedAt: Date? = nil
    var dateBasis: LocalizedStringKey? = nil

    var body: some View {
        List {
            if let day {
                if let dateBasis {
                    Section {
                        Text(metric.formatted(day.value)).font(DS.Typography.sectionTitle)
                        if let checkedAt {
                            Text("Last checked \(checkedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(DS.Color.textSecondary)
                        }
                    } header: {
                        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            Text(dateBasis)
                            Text(day.day, format: .dateTime.year().month(.abbreviated).day())
                        }
                    }
                }
                Section {
                    ForEach(day.adopted.indices, id: \.self) { index in
                        recordRow(day.adopted[index], adopted: true)
                    }
                    ForEach(day.overlaps.indices, id: \.self) { index in
                        recordRow(day.overlaps[index], adopted: false)
                    }
                } header: {
                    if dateBasis == nil {
                        Text(day.day, format: .dateTime.year().month(.abbreviated).day())
                    } else {
                        Text("Measurement sources")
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
