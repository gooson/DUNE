import Charts
import OSLog
import SwiftData
import SwiftUI

struct CardioWorkoutDetailSection<HeartRate: View>: View {
    let sport: CardioDetailSport
    let workoutID: String?
    let record: ExerciseRecord?
    let workoutDate: Date
    let duration: TimeInterval
    let pace: Double?
    let speed: Double?
    let elevation: Double?
    let floors: Double?
    let isStairMachine: Bool
    let confirmedHealthKitFloors: Double?
    let heartRateAverage: Double?
    let heartRateSamples: [HeartRateSample]
    let route: [WorkoutRoutePoint]
    let viewportWidth: CGFloat
    @ViewBuilder var heartRate: () -> HeartRate

    @AppStorage private var storedFirst: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var modelContext
    @Environment(\.workoutRecordIsReadOnly) private var isReadOnly
    @State private var isEditingFloors = false
    @State private var floorText = ""
    @State private var floorSaveFailed = false
    @State private var importedFloorCorrection: StairMachineFloorCorrection?
    @State private var detail = CardioWorkoutDetail()
    @State private var segments: [CardioWorkoutDetail.Segment] = []
    @State private var isExpanded = false
    @State private var isEditing = false
    @State private var isLoading = true
    @State private var couldNotLoad = false

    init(
        sport: CardioDetailSport, workoutID: String?, record: ExerciseRecord?, workoutDate: Date,
        duration: TimeInterval, pace: Double?, speed: Double?, elevation: Double?, floors: Double?,
        isStairMachine: Bool = false, confirmedHealthKitFloors: Double? = nil,
        heartRateAverage: Double?, heartRateSamples: [HeartRateSample], route: [WorkoutRoutePoint],
        viewportWidth: CGFloat,
        @ViewBuilder heartRate: @escaping () -> HeartRate
    ) {
        self.sport = sport
        self.workoutID = workoutID
        self.record = record
        self.workoutDate = workoutDate
        self.duration = duration
        self.pace = pace
        self.speed = speed
        self.elevation = elevation
        self.floors = floors
        self.isStairMachine = isStairMachine
        self.confirmedHealthKitFloors = confirmedHealthKitFloors
        self.heartRateAverage = heartRateAverage
        self.heartRateSamples = heartRateSamples
        self.route = route
        self.viewportWidth = viewportWidth
        self.heartRate = heartRate
        _storedFirst = AppStorage(wrappedValue: "", sport.preferenceKey)
    }

    private var order: [CardioDetailMetric] { sport.metricOrder(first: storedFirst) }

    private var activeRoute: [WorkoutRoutePoint] { route.isEmpty ? detail.route : route }

    var body: some View {
        let order = order

        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Cardio Metrics")
                    .font(.headline)
                    .accessibilityIdentifier("cardio-detail-heading")

                if let source = detail.sourceName, !source.isEmpty {
                    Text(source)
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                }
                if isStairMachine {
                    stairFloorRows
                } else if sport == .stairs, let value = positive(floors) {
                    metricRow("Floors Climbed", value: value.formattedWithSeparator(fractionDigits: 0))
                }
                ForEach(order, id: \.self) { metric in
                    summaryRow(metric)
                }

                Divider()

                Button {
                    isExpanded.toggle()
                } label: {
                    HStack(spacing: DS.Spacing.sm) {
                        Text("Splits and Intervals")
                        Spacer()
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("cardio-detail-button-segments")
                .accessibilityValue(isExpanded ? Text("Expanded") : Text("Collapsed"))

                if isExpanded { segmentContents }

                Button {
                    isEditing = true
                } label: {
                    HStack(spacing: DS.Spacing.sm) {
                        Label("Edit Metric Order", systemImage: "arrow.up.arrow.down")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("cardio-detail-button-edit")
                .accessibilityValue(Text(order.first?.name ?? ""))
            }
            .padding(DS.Spacing.md)
            .workoutSummarySurface(cornerRadius: DS.Radius.md)

            ForEach(order, id: \.self) { metric in
                chart(metric)
            }
        }
        .sheet(isPresented: $isEditingFloors) {
            NavigationStack {
                Form {
                    if UIDevice.current.userInterfaceIdiom == .pad {
                        HStack(spacing: DS.Spacing.md) {
                            stairFloorInput
                            stairFloorSaveButton
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                        }
                    } else {
                        stairFloorInput
                    }
                    if floorSaveFailed {
                        Text("Could not save floors")
                            .foregroundStyle(DS.Color.negative)
                    }
                }
                .navigationTitle("Console Floors")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { isEditingFloors = false }
                            .accessibilityIdentifier("cardio-stair-floor-cancel")
                    }
                    if UIDevice.current.userInterfaceIdiom != .pad {
                        ToolbarItem(placement: .confirmationAction) {
                            stairFloorSaveButton
                        }
                    }
                }
            }
            .presentationDetents(UIDevice.current.userInterfaceIdiom == .pad ? [.large] : [.medium, .large])
        }
        .sheet(isPresented: $isEditing) {
            CardioMetricOrderEditor(sport: sport, storedFirst: $storedFirst)
        }
        .task(id: workoutID) {
            if record == nil, let workoutID {
                importedFloorCorrection = ImportedStairFloorCorrectionStore.shared.correction(for: workoutID)
            }
            await load()
        }
        .onChange(of: route) { rebuildSegments() }
        .onChange(of: heartRateSamples.last?.date) { rebuildSegments() }
    }

    @ViewBuilder
    private var stairFloorRows: some View {
        let count = ImportedStairFloorCorrectionStore.displayCount(
            confirmedHealthKitFloors: confirmedHealthKitFloors,
            measured: floors,
            estimate: record?.stairFloorEstimate,
            levelEstimate: record.flatMap {
                StairMachineFloorCount.estimate(levelChanges: $0.cardioMachineLevelChanges, duration: $0.duration)
            },
            correction: record?.stairFloorCorrection ?? importedFloorCorrection,
            hasLinkedRecord: record != nil
        )
        switch count {
        case .measured(let value):
            stairFloorRow("Floors Climbed", value: value.formattedWithSeparator(fractionDigits: 0))
        case .estimated(let value), .levelEstimated(let value):
            stairFloorRow(
                "Estimated Floors",
                value: value == 0 ? String(localized: "Below One Floor") : "≈\(value.formattedWithSeparator)"
            )
            Text(count == .levelEstimated(value) ? LocalizedStringKey("Levels · PowerMill reference") : "Watch steps · 16 per floor")
                .font(.caption)
                .foregroundStyle(DS.Color.textSecondary)
        case .console(let value):
            stairFloorRow("Console Floors", value: value.formattedWithSeparator)
        case nil:
            stairFloorRow("Floors Climbed", value: String(localized: "No floors recorded"))
        }
        if canEditStairFloors {
            Button {
                floorText = (record?.stairFloorCorrection ?? importedFloorCorrection).map { String($0.floors) } ?? ""
                floorSaveFailed = false
                isEditingFloors = true
            } label: {
                Text(count == nil ? LocalizedStringKey("Enter Floors") : LocalizedStringKey("Edit Floors"))
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("cardio-detail-stair-floor-edit")
        }
    }

    private func stairFloorRow(_ label: LocalizedStringKey, value: String) -> some View {
        metricRow(label, value: value, identifier: "cardio-detail-stair-floor-count")
    }

    private var validFloorInput: Int? {
        guard let value = Int(floorText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...9_999).contains(value) else { return nil }
        return value
    }

    private var canEditStairFloors: Bool {
        guard !isReadOnly, StairMachineFloorCount.validMeasurement(confirmedHealthKitFloors) == nil else {
            return false
        }
        return record != nil || (workoutID.flatMap { UUID(uuidString: $0) } != nil
            && StairMachineFloorCount.validMeasurement(floors) == nil)
    }

    private var stairFloorInput: some View {
        TextField("Floors Climbed", text: $floorText)
            .keyboardType(UIDevice.current.userInterfaceIdiom == .pad ? .numbersAndPunctuation : .numberPad)
            .accessibilityIdentifier("cardio-stair-floor-input")
    }

    private var stairFloorSaveButton: some View {
        Button("Save", action: saveFloorCorrection)
            .disabled(validFloorInput == nil)
            .accessibilityIdentifier("cardio-stair-floor-save")
    }

    private func saveFloorCorrection() {
        guard let value = validFloorInput, canEditStairFloors else { return }
        let correction = StairMachineFloorCorrection(floors: value, editedAt: .now)
        if let record {
            let previous = record.stairFloorCorrection
            record.stairFloorCorrection = correction
            do {
                try modelContext.save()
                isEditingFloors = false
            } catch {
                record.stairFloorCorrection = previous
                floorSaveFailed = true
            }
            return
        }
        guard let workoutID, StairMachineFloorCount.validMeasurement(floors) == nil else { return }
        if ImportedStairFloorCorrectionStore.shared.setCorrection(correction, for: workoutID) {
            importedFloorCorrection = correction
            isEditingFloors = false
        } else {
            floorSaveFailed = true
        }
    }

    @ViewBuilder
    private func summaryRow(_ metric: CardioDetailMetric) -> some View {
        switch metric {
        case .pace:
            if let value = positive(pace) {
                metricRow("Avg Pace", value: "\(cardioClock(value)) /km", metric: metric)
            }
        case .speed:
            if let value = positive(speed) {
                metricRow("Avg Speed", value: "\((value * 3.6).formattedWithSeparator(fractionDigits: 1)) km/h", metric: metric)
            }
        case .heartRate:
            if let value = positive(heartRateAverage) {
                metricRow("Avg Heart Rate", value: "\(value.formattedWithSeparator(fractionDigits: 0)) bpm", metric: metric)
            }
        case .elevation:
            if let value = positive(elevation) {
                metricRow("Elevation Gain", value: "\(value.formattedWithSeparator(fractionDigits: 0)) m", metric: metric)
            }
        case .levels:
            if let value = positive(record?.cardioMachineLevelAverage) {
                metricRow("Avg Level", value: value.formattedWithSeparator(fractionDigits: 1), metric: metric)
            }
            if let value = record?.cardioMachineLevelMax, value > 0 {
                metricRow("Max Level", value: value.formatted())
            }
        }
    }

    private func metricRow(
        _ title: LocalizedStringKey, value: String, metric: CardioDetailMetric? = nil, identifier: String? = nil
    ) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xxs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            Text(title).foregroundStyle(DS.Color.textSecondary)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 0) }
            Text(value).fontWeight(.semibold).monospacedDigit()
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier ?? "cardio-detail-metric-\(metric?.rawValue ?? "additional")")
    }

    @ViewBuilder
    private var segmentContents: some View {
        if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Spacing.sm)
        } else if segments.isEmpty {
            Text(couldNotLoad || detail.distanceUnavailable
                 ? "Could not load splits or intervals"
                 : "No splits or intervals recorded")
                .font(.footnote)
                .foregroundStyle(DS.Color.textSecondary)
                .padding(.top, DS.Spacing.xs)
                .accessibilityIdentifier("cardio-detail-segments-empty")
        } else {
            CardioSegmentTable(
                segments: segments, sport: sport,
                availableWidth: viewportWidth - 2 * (DS.Spacing.lg + DS.Spacing.md)
            )
        }
    }

    @ViewBuilder
    private func chart(_ metric: CardioDetailMetric) -> some View {
        switch metric {
        case .heartRate:
            heartRate()
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("cardio-detail-chart-heartRate")
        case .levels:
            if let record, !record.cardioMachineLevelChanges.isEmpty {
                CardioMachineLevelHistoryView(changes: record.cardioMachineLevelChanges, duration: duration)
            }
        case .pace, .speed:
            let values = segments.filter { $0.kind == .split }
                .compactMap { metric == .pace ? $0.pace : $0.speed }
            if !values.isEmpty {
                trend(metric) {
                    Chart(Array(values.enumerated()), id: \.offset) { index, value in
                        BarMark(
                            x: .value("Splits", String(index + 1)),
                            y: .value(metric.name, value)
                        )
                        .foregroundStyle(DS.Color.activity)
                        .accessibilityLabel(Text("Split \(index + 1)"))
                        .accessibilityValue(Text(metric == .pace
                            ? "\(cardioClock(value)) /km"
                            : "\(value.formattedWithSeparator(fractionDigits: 1)) km/h"))
                    }
                    .chartYAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { axis in
                            AxisGridLine()
                            AxisValueLabel {
                                if let value = axis.as(Double.self) {
                                    if metric == .pace {
                                        Text(verbatim: "\(cardioClock(value)) /km")
                                    } else {
                                        Text(verbatim: "\(value.formatted()) km/h")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        case .elevation:
            let points = WorkoutLocationPayload.normalizedRoute(
                activeRoute.filter { $0.altitude != nil }, limit: 300
            )
            if points.count > 1, let first = points.first {
                trend(metric) {
                    Chart {
                        ForEach(points, id: \.timestamp) { point in
                            if let altitude = point.altitude {
                                PointMark(
                                    x: .value("Elapsed Time", point.timestamp.timeIntervalSince(first.timestamp) / 60),
                                    y: .value("Elevation", altitude)
                                )
                                .symbolSize(5)
                                .foregroundStyle(DS.Color.activity)
                            }
                        }
                    }
                    .chartYAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { axis in
                            AxisGridLine()
                            AxisValueLabel {
                                if let value = axis.as(Double.self) {
                                    Text(verbatim: "\(value.formatted()) m")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func trend<Content: View>(_ metric: CardioDetailMetric, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(metric.name)
                .font(.headline)
            content()
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .frame(height: 128)
        }
        .padding(DS.Spacing.md)
        .chartSurface(cornerRadius: DS.Radius.md, topBloomHeight: 34)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardio-detail-chart-\(metric.rawValue)")
    }

    private func load() async {
        isLoading = true
        couldNotLoad = false
        var loaded = CardioWorkoutDetail()

        if let workoutID {
            do {
                loaded = try await CardioWorkoutDetailQuery().fetch(workoutID: workoutID, sport: sport)
            } catch {
                guard !Task.isCancelled else { return }
                couldNotLoad = true
                AppLogger.healthKit.debug("Workout segments unavailable: \(error.localizedDescription, privacy: .private)")
            }
        }
        #if DEBUG
        if let fixture = TestDataSeeder.cardioDetailFixture(workoutID: workoutID, date: workoutDate) {
            loaded = fixture
        }
        #endif

        guard !Task.isCancelled else { return }
        detail = loaded
        rebuildSegments()
        isLoading = false
    }

    private func rebuildSegments() {
        var input = detail
        input.route = activeRoute
        segments = input.segments(for: sport, heartRate: heartRateSamples)
    }

    private func positive(_ number: Double?) -> Double? {
        guard let number, number.isFinite, number > 0 else { return nil }
        return number
    }

}

private func cardioClock(_ seconds: Double) -> String {
    guard seconds.isFinite, (0..<1_000_000).contains(seconds) else { return "–" }
    return Duration.seconds(seconds.rounded()).formatted(.time(pattern: .minuteSecond))
}

struct CardioSummaryLayout<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            if !dynamicTypeSize.isAccessibilitySize {
                HStack(spacing: DS.Spacing.xl) { content() }
                    .fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: DS.Spacing.sm) { content() }
        }
    }
}

private struct CardioMetricOrderEditor: View {
    let sport: CardioDetailSport
    @Binding var storedFirst: String
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String

    init(sport: CardioDetailSport, storedFirst: Binding<String>) {
        self.sport = sport
        _storedFirst = storedFirst
        _selected = State(initialValue: sport.metrics.contains { $0.rawValue == storedFirst.wrappedValue }
                          ? storedFirst.wrappedValue : "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(sport.metrics, id: \.self) { metric in
                        option(title: Text(metric.name), value: metric.rawValue)
                    }
                    option(title: Text("Default Order"), value: "")
                } header: {
                    Text("Preferred First Chart")
                } footer: {
                    Text(sport.displayName)
                }
            }
            .scrollContentBackground(.hidden)
            .background { SheetWaveBackground() }
            .englishNavigationTitle("Edit Metric Order")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("cardio-detail-button-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        storedFirst = selected
                        dismiss()
                    }
                    .accessibilityIdentifier("cardio-detail-button-save")
                }
            }
        }
    }

    private func option(title: Text, value: String) -> some View {
        Button {
            selected = value
        } label: {
            HStack {
                title.foregroundStyle(.primary)
                Spacer()
                if selected == value {
                    Image(systemName: "checkmark")
                        .foregroundStyle(DS.Color.activity)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected == value ? .isSelected : [])
        .accessibilityIdentifier("cardio-detail-option-\(value.isEmpty ? "default" : value)")
    }
}

private struct CardioSegmentTable: View {
    let segments: [CardioWorkoutDetail.Segment]
    let sport: CardioDetailSport
    let availableWidth: CGFloat
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct Group: Identifiable {
        let kind: CardioWorkoutDetail.Segment.Kind
        let rows: [CardioWorkoutDetail.Segment]
        var id: CardioWorkoutDetail.Segment.Kind { kind }

        var label: LocalizedStringKey {
            switch kind {
            case .split: "Automatic Splits"
            case .lap: "Recorded Laps"
            case .interval: "Recorded Intervals"
            }
        }
    }

    var body: some View {
        let groups = [CardioWorkoutDetail.Segment.Kind.split, .lap, .interval].compactMap { kind -> Group? in
            let rows = segments.filter { $0.kind == kind }
            return rows.isEmpty ? nil : Group(kind: kind, rows: rows)
        }
        let minimumColumnWidth: CGFloat = sport == .stairs ? 280 : 350
        rows(groups, wide: !dynamicTypeSize.isAccessibilitySize && availableWidth >= minimumColumnWidth)
            .padding(.top, DS.Spacing.sm)
    }

    private func rows(_ groups: [Group], wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            ForEach(groups) { group in
                Text(group.label)
                    .font(.subheadline.weight(.semibold))
                if wide {
                    columns(title: Text("Segment"), time: Text("Duration"), movement: Text(sport.movementName),
                            heartRate: Text("Heart Rate"))
                        .font(.caption)
                        .foregroundStyle(DS.Color.textSecondary)
                        .accessibilityHidden(true)
                }
                let distances = cumulativeDistances(group.rows)
                ForEach(Array(group.rows.enumerated()), id: \.offset) { index, row in
                    let title = rowTitle(row, index: index, cumulativeMeters: distances[index])
                    let time = cardioClock(row.activeSeconds)
                    let bpm = row.averageBPM.map { "\($0.formattedWithSeparator(fractionDigits: 0)) bpm" }
                    let movement = movementValue(row)
                    GroupBox {
                        if wide {
                            columns(title: title, time: Text(time), movement: Text(movement ?? "–"),
                                    heartRate: Text(bpm ?? "–"))
                        } else {
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                title.fontWeight(.semibold)
                                compactField("Duration", value: time)
                                if let movement { compactField(sport.movementName, value: movement) }
                                if let bpm { compactField("Heart Rate", value: bpm) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .font(.subheadline.monospacedDigit())
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("cardio-detail-segment-\(group.kind)-\(index)")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(wide ? "cardio-detail-segments-wide" : "cardio-detail-segments-compact")
    }

    @ViewBuilder
    private func compactField(_ title: LocalizedStringKey, value: String) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(title).foregroundStyle(DS.Color.textSecondary)
                Text(value).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            LabeledContent {
                Text(value)
            } label: {
                Text(title)
            }
        }
    }

    private func columns(title: Text, time: Text, movement: Text, heartRate: Text) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            title.frame(maxWidth: .infinity, alignment: .leading)
            time.frame(maxWidth: .infinity, alignment: .trailing)
            if sport != .stairs {
                movement.frame(maxWidth: .infinity, alignment: .trailing)
            }
            heartRate.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func cumulativeDistances(_ rows: [CardioWorkoutDetail.Segment]) -> [Double] {
        var distance = 0.0
        return rows.map { row in
            distance += row.meters ?? 0
            return distance
        }
    }

    private func rowTitle(_ row: CardioWorkoutDetail.Segment, index: Int, cumulativeMeters: Double) -> Text {
        switch row.kind {
        case .split:
            if row.meters != nil {
                let distance = cumulativeMeters / 1_000
                let value = distance.formatted(.number.precision(.fractionLength(0...2)))
                return Text("\(value) km")
            }
            return Text("Split \(index + 1)")
        case .lap: return Text("Lap \(index + 1)")
        case .interval: return Text("Interval \(index + 1)")
        }
    }

    private func movementValue(_ row: CardioWorkoutDetail.Segment) -> String? {
        switch sport {
        case .running: row.pace.map { "\(cardioClock($0)) /km" }
        case .cycling: row.speed.map { "\($0.formattedWithSeparator(fractionDigits: 1)) km/h" }
        case .stairs: nil
        }
    }
}

private extension CardioDetailSport {
    var displayName: String {
        switch self {
        case .running: WorkoutActivityType.running.displayName
        case .cycling: WorkoutActivityType.cycling.displayName
        case .stairs: WorkoutActivityType.stairClimbing.displayName
        }
    }

    var movementName: LocalizedStringKey {
        switch self {
        case .running: "Pace"
        case .cycling: "Speed"
        case .stairs: "Level"
        }
    }
}

private extension CardioDetailMetric {
    var name: String {
        switch self {
        case .pace: String(localized: "Pace")
        case .speed: String(localized: "Speed")
        case .heartRate: String(localized: "Heart Rate")
        case .elevation: String(localized: "Elevation")
        case .levels: String(localized: "Level History")
        }
    }
}
