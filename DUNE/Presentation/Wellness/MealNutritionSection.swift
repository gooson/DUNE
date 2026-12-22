import Charts
import SwiftUI

struct MealNutritionSection: View {
    @State private var store = MealStore.shared
    @State private var records: [MealRecord] = []
    @State private var failed = false
    @State private var showDetail = false

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Nutrition").font(DS.Typography.sectionTitle)
                .accessibilityAddTraits(.isHeader)
            Button {
                showDetail = true
            } label: {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    HStack {
                        Text("Today’s nutrition").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    if failed { Text("Meal records are unavailable.").foregroundStyle(.secondary) }
                    else { MealMacroSummary(summary: MealNutritionSummary(records: records)) }
                    Divider()
                    HStack {
                        Text("Nutrition score")
                        Spacer()
                        Text("Awaiting data").foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    HStack {
                        Text("Meals and blood glucose")
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                .padding(DS.Spacing.lg)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("wellness-meal-summary")
        }
        .task(id: store.revision) {
            do { records = try store.records(on: .now); failed = false }
            catch { failed = true }
        }
        .sheet(isPresented: $showDetail) {
            MealNutritionDetailSheet(store: store)
        }
    }
}

struct MealNutritionDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let store: MealStore
    @State private var day = Date.now
    @State private var days = 1
    @State private var records: [MealRecord] = []
    @State private var measurements: [MealGlucoseReading] = []
    @State private var loadedGlucose = false
    @State private var glucoseLoading = false
    @State private var glucoseAuthorizing = false
    @State private var glucoseError = false
    @State private var recordError = false
    @State private var selectedReading: MealGlucoseReading?
    @State private var wantsGlucose = false
    @State private var glucoseRequest = UUID()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    DatePicker("Date", selection: $day, in: ...Date.now, displayedComponents: .date)
                        .datePickerStyle(.compact)
                        .accessibilityIdentifier("meal-nutrition-date")
                    Picker("Period", selection: $days) {
                        Text("Day").tag(1)
                        Text("7 days").tag(7)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("meal-nutrition-period")
                    let summary = MealNutritionSummary(records: records)
                    if recordError { Text("Meal records are unavailable.").foregroundStyle(.secondary) }
                    MealMacroSummary(summary: summary)
                        .padding(DS.Spacing.lg)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Nutrition score").font(DS.Typography.sectionTitle)
                        Text("Awaiting data").font(.title2.weight(.semibold))
                            .accessibilityIdentifier("meal-nutrition-score-pending")
                        Text("A score requires complete food-group and nutrient records.").font(.subheadline).foregroundStyle(.secondary)
                        LabeledContent("Recorded days", value: "\(summary.recordedDays)/\(days)")
                            .accessibilityIdentifier("meal-nutrition-recorded-days")
                        LabeledContent("Foods with missing values", value: summary.incompleteItems.formatted())
                        Text("Korean Healthy Eating Index (KHEI)")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(DS.Spacing.lg)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
                    glucoseSection
                }
                .padding(DS.Spacing.lg)
                .frame(maxWidth: DS.Layout.rootContentMaxWidth)
                .frame(maxWidth: .infinity)
            }
            .background { SheetWaveBackground() }
            .navigationTitle("Nutrition")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("meal-nutrition-done") } }
            .task(id: detailKey) {
                loadRecords()
                measurements = []
                loadedGlucose = false
                selectedReading = nil
                if wantsGlucose { await loadGlucose(requestAccess: false) }
            }
        }
    }

    private var detailKey: DetailKey { DetailKey(day: day, days: days, revision: store.revision) }

    private var interval: DateInterval? {
        let calendar = Calendar.current
        guard let selected = calendar.dateInterval(of: .day, for: day),
              let start = calendar.date(byAdding: .day, value: 1 - days, to: selected.start) else { return nil }
        return DateInterval(start: start, end: selected.end)
    }

    private var glucoseSection: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Meals and blood glucose").font(DS.Typography.sectionTitle)
            if glucoseLoading || glucoseAuthorizing { ProgressView() }
            else if glucoseError { Text("Could not load glucose records. Try again.").foregroundStyle(.secondary) }
            else if loadedGlucose && measurements.isEmpty {
                Text("No glucose measurements received.").foregroundStyle(.secondary)
                    .accessibilityIdentifier("meal-glucose-empty")
            }
            if !measurements.isEmpty {
                Text(verbatim: measurements.first?.unit ?? "").font(.caption).foregroundStyle(.secondary)
                Chart {
                    ForEach(measurements) { reading in
                        PointMark(x: .value("Time", reading.date), y: .value("Glucose", reading.value))
                            .foregroundStyle(.teal)
                            .symbolSize(24)
                    }
                    ForEach(records) { record in
                        RuleMark(x: .value("Meal", record.consumedAt))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.orange)
                    }
                }
                .chartXScale(domain: interval.map { $0.start...$0.end } ?? day...day.addingTimeInterval(86_400))
                .frame(height: 180)
                .accessibilityIdentifier("meal-glucose-chart")
                Text("Glucose measurements and meal times are shown together. Missing readings remain blank.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Measurements").font(.headline)
                ForEach(measurements.reversed().prefix(100)) { reading in
                    Button {
                        selectedReading = reading
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(verbatim: reading.date.formatted(date: .abbreviated, time: .shortened))
                                Text(verbatim: reading.source.name).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(verbatim: "\(MealDisplay.value(reading.value)) \(reading.unit)")
                                .monospacedDigit()
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("meal-glucose-reading")
                }
                if let selectedReading {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Measurement source").font(.headline)
                        Text(verbatim: selectedReading.source.name)
                        if let device = selectedReading.source.device { Text(verbatim: device) }
                        Text(verbatim: selectedReading.date.formatted(date: .abbreviated, time: .shortened))
                        Text(verbatim: "\(MealDisplay.value(selectedReading.value)) \(selectedReading.unit)")
                        Text(verbatim: selectedReading.id.uuidString).font(.caption2).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("meal-glucose-source")
                }
            }
            Button("Load glucose from Health", systemImage: "heart.text.clipboard") {
                Task { await loadGlucose(requestAccess: true) }
            }
            .disabled(glucoseLoading || glucoseAuthorizing)
            .accessibilityIdentifier("meal-glucose-load")
        }
        .padding(DS.Spacing.lg)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: DS.Radius.lg))
    }

    private func loadRecords() {
        do {
            guard let interval else { return }
            records = try store.records(in: interval)
            recordError = false
        } catch { records = []; recordError = true }
    }

    private func loadGlucose(requestAccess: Bool) async {
        if requestAccess {
            guard !glucoseAuthorizing else { return }
            glucoseAuthorizing = true
            defer { glucoseAuthorizing = false }
            do {
                try await MealHealthService.shared.requestGlucoseReadAccess()
                wantsGlucose = true
                await loadGlucose(requestAccess: false)
            } catch { glucoseError = true }
            return
        }
        guard let interval else { return }
        let request = UUID()
        glucoseRequest = request
        glucoseLoading = true
        defer { if glucoseRequest == request { glucoseLoading = false } }
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("--uitesting"), arguments.contains("--ui-test-meal-glucose") {
            measurements = [(1.0, 92.0), (2.0, 118.0)].map { hour, value in
                let id = UUID()
                return MealGlucoseReading(id: id, date: interval.start.addingTimeInterval(hour * 3600), value: value,
                                          unit: "mg/dL", source: MealHealthSource(id: id, name: "Synthetic glucose sensor",
                                                                                bundleIdentifier: "test.sensor", device: "Test sensor"))
            }
            loadedGlucose = true
            wantsGlucose = true
            glucoseError = false
            return
        }
        #endif
        do {
            wantsGlucose = true
            let readings = try await MealHealthService.shared.glucose(in: interval)
            guard self.interval == interval, glucoseRequest == request, !Task.isCancelled else { return }
            measurements = readings
            loadedGlucose = true
            glucoseError = false
        } catch {
            guard glucoseRequest == request, self.interval == interval, !Task.isCancelled else { return }
            measurements = []
            glucoseError = true
        }
    }
    private struct DetailKey: Equatable { let day: Date; let days: Int; let revision: Int }
}
