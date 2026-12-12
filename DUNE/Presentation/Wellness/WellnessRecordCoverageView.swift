import SwiftUI

struct WellnessRecordCoverageView: View {
    private typealias Coverage = WellnessRecordCoverage

    let loadCoverage: @Sendable () async throws -> WellnessRecordCoverage

    @State private var coverage: Coverage?
    @State private var isLoading = false
    @State private var loadFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                if let coverage {
                    summary(coverage)
                    StandardCard {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Coverage.Metric.allCases, id: \.self) { metric in
                                if metric != .sleep { Divider().accessibilityHidden(true) }
                                NavigationLink {
                                    WellnessRecordCoverageDetail(metric: metric, history: coverage[metric], window: coverage.window)
                                } label: {
                                    HStack(spacing: DS.Spacing.md) {
                                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                            Text(metric.title).font(.headline)
                                            Text(coverage[metric].summary).font(.subheadline).foregroundStyle(.secondary)
                                        }
                                        Spacer(minLength: 0)
                                        Image(systemName: "chevron.right")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                    }
                                    .padding(.vertical, DS.Spacing.sm)
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("wellness-record-coverage-metric-\(metric.rawValue)")
                            }
                        }
                    }
                    if coverage.histories.values.contains(where: \.isUnavailable) {
                        retryButton
                    }
                } else if loadFailed {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            Text("Could not load").font(.headline)
                            retryButton
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    ProgressView("Loading records")
                        .frame(maxWidth: .infinity)
                        .padding()
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("wellness-record-coverage-scroll")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Record Coverage")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if coverage == nil { await load() }
        }
        .refreshable { await load() }
    }

    private func summary(_ coverage: Coverage) -> some View {
        HeroCard(tintColor: DS.Color.sleep) {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Label("Sleep record coverage", systemImage: "moon.zzz")
                    .font(.headline)
                switch coverage[.sleep] {
                case .unavailable:
                    Text("Could not load")
                        .font(DS.Typography.sectionTitle)
                case .records(let days):
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                            observedDays(days.count)
                            dayLimit
                        }
                        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            observedDays(days.count)
                            dayLimit
                        }
                    }
                    availabilityStrip(coverage.window.days, history: coverage[.sleep])
                }
                Text(verbatim: coverage.window.displayRange)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func availabilityStrip(_ dates: [Date], history: Coverage.History) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(alignment: .top, spacing: DS.Spacing.sm) {
                ForEach(Array(stride(from: 0, to: dates.count, by: 7)), id: \.self) { start in
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        HStack(spacing: DS.Spacing.xxs) {
                            ForEach(dates[start..<min(start + 7, dates.count)], id: \.self) { day in
                                let recorded = history.hasReading(on: day)
                                dayMark(recorded: recorded)
                                    .accessibilityLabel(Text(day, format: .dateTime.month().day()))
                                    .accessibilityValue(recorded ? Text("Has a record") : Text("No record"))
                            }
                        }
                        Text(dates[start], format: .dateTime.month(.defaultDigits).day())
                            .font(.caption2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.lg) { stripLegend }
                VStack(alignment: .leading, spacing: DS.Spacing.xs) { stripLegend }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }

    private func dayMark(recorded: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: DS.Spacing.xxs)
        return shape
            .fill(recorded ? DS.Color.sleep : Color.clear)
            .overlay { shape.strokeBorder(recorded ? Color.clear : Color.secondary.opacity(0.5)) }
            .frame(height: DS.Spacing.lg)
            .accessibilityElement()
    }

    @ViewBuilder
    private var stripLegend: some View {
        HStack(spacing: DS.Spacing.xs) {
            dayMark(recorded: true).frame(width: DS.Spacing.sm)
            Text("Has a record")
        }
        HStack(spacing: DS.Spacing.xs) {
            dayMark(recorded: false).frame(width: DS.Spacing.sm)
            Text("No record")
        }
    }

    private var retryButton: some View {
        Button("Try again") { Task { await load() } }
            .disabled(isLoading)
    }

    private func observedDays(_ count: Int) -> some View {
        Text(count, format: .number)
            .font(DS.Typography.heroScore)
            .monospacedDigit()
            .accessibilityIdentifier("wellness-record-coverage-observed-days")
    }

    private var dayLimit: some View {
        Text("of 28 days")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    private func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await loadCoverage()
            guard !Task.isCancelled else { return }
            coverage = loaded
            loadFailed = false
        } catch {
            loadFailed = coverage == nil
        }
    }
}

private struct WellnessRecordCoverageDetail: View {
    let metric: WellnessRecordCoverage.Metric
    let history: WellnessRecordCoverage.History
    let window: WellnessRecordCoverage.Window

    var body: some View {
        let readings = history.readings
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(metric.title).font(DS.Typography.sectionTitle)
                    Text(verbatim: window.displayRange).font(.subheadline).foregroundStyle(.secondary)
                }
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.md) {
                        if readings.isEmpty {
                            Text(history.summary)
                        } else {
                            ForEach(readings, id: \.day) { reading in
                                if reading.day != readings.first?.day { Divider().accessibilityHidden(true) }
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(reading.day, format: .dateTime.year().month(.abbreviated).day())
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .accessibilityIdentifier("wellness-record-coverage-record-date")
                                    Text(verbatim: metric.formatted(reading.value))
                                        .font(.headline)
                                    if reading.sources.isEmpty {
                                        Text("Read from Apple Health")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                    } else {
                                        if metric == .rhr {
                                            Text(reading.measuredAt, format: .dateTime.hour().minute())
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(ListFormatter.localizedString(byJoining: reading.sources))
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .accessibilityIdentifier("wellness-record-coverage-record-source")
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("wellness-record-coverage-detail")
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Record Details")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private extension WellnessRecordCoverage.Window {
    var displayRange: String {
        "\(start.formatted(date: .abbreviated, time: .omitted)) – \(lastDay.formatted(date: .abbreviated, time: .omitted))"
    }
}

private extension WellnessRecordCoverage.History {
    var summary: LocalizedStringKey {
        switch self {
        case .unavailable: "Could not load"
        case .records(let days) where days.isEmpty: "No readings in this period"
        case .records(let days): "\(days.count) of 28 days"
        }
    }
}

private extension WellnessRecordCoverage.Metric {
    var title: LocalizedStringKey {
        switch self {
        case .sleep: "Sleep"
        case .rhr: "Resting heart rate"
        case .steps: "Steps"
        case .vo2max: "VO₂ max"
        }
    }

    func formatted(_ value: Double) -> String {
        switch self {
        case .sleep: VitalSourceMetric.sleep.formatted(value)
        case .rhr: VitalSourceMetric.rhr.formatted(value)
        case .steps: value.formatted(.number.precision(.fractionLength(0)))
        case .vo2max: String(localized: "\(value.formatted(.number.precision(.fractionLength(1)))) mL/kg/min")
        }
    }
}
