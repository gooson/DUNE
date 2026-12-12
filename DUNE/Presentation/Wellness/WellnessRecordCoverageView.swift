import SwiftUI

struct WellnessRecordCoverageView: View {
    private typealias Coverage = WellnessRecordCoverage

    @State private var coverage: Coverage?
    @State private var isLoading = false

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
                Text(verbatim: coverage.window.displayRange)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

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
                    HStack(spacing: DS.Spacing.sm) {
                        ForEach(Array(stride(from: 0, to: coverage.window.days.count, by: 7)), id: \.self) { start in
                            HStack(spacing: DS.Spacing.xxs) {
                                ForEach(coverage.window.days[start..<min(start + 7, coverage.window.days.count)], id: \.self) { day in
                                    let hasReading = days[day] != nil
                                    RoundedRectangle(cornerRadius: DS.Spacing.xxs)
                                        .fill(hasReading ? DS.Color.sleep : Color.secondary.opacity(DS.Opacity.light))
                                        .frame(height: DS.Spacing.lg)
                                        .accessibilityLabel(Text(day, format: .dateTime.month().day()))
                                        .accessibilityValue(hasReading ? Text("Has a record") : Text("No readings yet"))
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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
        guard let loaded = try? await WellnessRecordCoverageLoader.fetch(), !Task.isCancelled else { return }
        coverage = loaded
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
                                        Text(reading.measuredAt, format: .dateTime.hour().minute())
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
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
        case .records(let days) where days.isEmpty: "No readings yet"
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
