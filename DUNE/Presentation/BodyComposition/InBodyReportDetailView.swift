import SwiftUI
import SwiftData
import Charts

struct InBodyReportDetailView: View {
    let record: InBodyMeasurementRecord
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Query(sort: \InBodyMeasurementRecord.date) private var history: [InBodyMeasurementRecord]
    @State private var regionKind: RegionKind = .muscle
    @State private var selectedRegion: InBodyRegion?
    @State private var selectedImpedanceRegion: InBodyRegion?
    @State private var selectedFrequency = 20
    @State private var showRanges = false
    @State private var showExercises = false
    @State private var showRegionalWater = false
    @State private var showTrend = false
    @State private var selectedTrend: TrendMetric = .standard(.weight)
    @State private var retrying = false
    @State private var retryError: String?

    private enum RegionKind { case muscle, fat }
    private let summaryMetrics: [InBodyMetric] = [.weight, .skeletalMuscleMass, .bodyFatPercentage]
    private let compositionMetrics: [InBodyMetric] = [.weight, .skeletalMuscleMass, .bodyFatMass, .leanBodyMass, .totalBodyWater, .protein, .minerals]
    private let balanceMetrics: [InBodyCSVMetric] = [.upperLowerBalance, .upperLeftRightBalance, .lowerLeftRightBalance]
    private let waterMetrics: [InBodyCSVMetric] = [.intracellularWater, .extracellularWater, .extracellularWaterRatio]

    var body: some View {
        ScrollView {
            let samples = reportHistory
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                if let report = record.measurement {
                    summary(report, samples: samples)
                    if report.isHistorical {
                        StandardCard { Text("This past report contains the date, weight, skeletal muscle mass, and body fat percentage only.") }
                    } else {
                        compositionCard(report)
                        obesityCard(report)
                        weightControlCard(report)
                        energyCard(report)
                        regionSection(report)
                        balanceCard(report)
                        impedanceCard(report)
                        exerciseCard(report)
                        waterCard(report)
                        additionalCard(report)
                    }
                    sourceCard(report)
                } else {
                    ContentUnavailableView("Report Unavailable", systemImage: "doc.questionmark", description: Text("The saved report could not be opened."))
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: sizeClass == .regular ? DS.Layout.rootContentMaxWidth : .infinity)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .topLeading) {
            Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityIdentifier("inbody-detail-screen")
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("InBody Result")
        .navigationDestination(isPresented: $showTrend) { trendView }
    }

    // MARK: - Overview

    private var reportHistory: [ReportSnapshot] {
        history.compactMap { item in
            item.measurement.map { ReportSnapshot(id: item.id, date: item.date, measurement: $0) }
        }
    }

    private struct ReportSnapshot {
        let id: UUID
        let date: Date
        let measurement: InBodyMeasurement
    }

    private func summary(_ report: InBodyMeasurement, samples: [ReportSnapshot]) -> some View {
        StandardCard(padding: 0) {
            VStack(spacing: 0) {
                if let score = report[.score] {
                    scoreBanner(score)
                } else {
                    HStack {
                        Text(report.isHistorical ? "Past Measurement" : "InBody Result")
                            .font(DS.Typography.sectionTitle).foregroundStyle(DS.Color.body)
                        Spacer(minLength: DS.Spacing.sm)
                    }
                    .padding(DS.Spacing.lg)
                }

                let layout = dynamicType.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.md))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: DS.Spacing.sm))
                layout {
                    ForEach(summaryMetrics, id: \.self) { metric in
                        summaryMetric(metric, report: report, samples: samples)
                    }
                }
                .padding(DS.Spacing.lg)
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        trendButton
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.footnote).foregroundStyle(.secondary)
                        trendButton
                    }
                }
                .padding(.horizontal, DS.Spacing.lg)
                .padding(.vertical, DS.Spacing.sm)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: sizeClass == .regular ? DS.Radius.lg : DS.Radius.md))
        .inBodySectionIdentifier("inbody-summary-card")
    }

    private func scoreBanner(_ score: Double) -> some View {
        HStack {
            ZStack {
                ProgressRingView(
                    progress: min(max(score / 100, 0), 1),
                    ringColor: DS.Color.body,
                    lineWidth: 9,
                    size: 132,
                    gradientTipColor: DS.Color.rhr
                )
                if score > 100 {
                    Circle()
                        .trim(from: 0, to: min((score - 100) / 100, 1))
                        .stroke(DS.Color.rhr, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 112, height: 112)
                        .accessibilityHidden(true)
                }
                VStack(spacing: DS.Spacing.xxs) {
                    Text("InBody Score").font(.caption.weight(.semibold)).foregroundStyle(DS.Color.body)
                    Text(score.formatted(.number.precision(.fractionLength(0))))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .monospacedDigit()
                }
            }
            .frame(width: 140, height: 146)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
        }
        .padding(DS.Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            if let edition = ArtistThemeEdition.forTheme(theme),
               let image = edition.artwork(for: .wellness, scheme: colorScheme).poster {
                GeometryReader { proxy in
                    let width = max(0, proxy.size.width)
                    let height = max(0, proxy.size.height)
                    if width > 0, height > 0 {
                        Image(uiImage: image)
                            .resizable().scaledToFill()
                            .frame(width: width, height: height, alignment: .trailing)
                            .clipped().accessibilityHidden(true)
                    }
                }
                .overlay {
                    LinearGradient(
                        colors: [edition.surface(for: colorScheme), edition.surface(for: colorScheme).opacity(0.85), .clear],
                        startPoint: .leading, endPoint: .trailing
                    )
                }
            } else {
                LinearGradient(colors: [DS.Color.body.opacity(0.19), DS.Color.rhr.opacity(0.08), .clear],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .inBodySectionIdentifier("inbody-score-banner")
    }

    private var trendButton: some View {
        Button {
            selectedTrend = .standard(.weight)
            showTrend = true
        } label: {
            Label("View Trends", systemImage: "chart.xyaxis.line")
                .font(.subheadline.weight(.semibold)).foregroundStyle(DS.Color.body)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("inbody-view-trends")
    }

    private func summaryMetric(_ metric: InBodyMetric, report: InBodyMeasurement, samples: [ReportSnapshot]) -> some View {
        let color: Color = switch metric {
        case .skeletalMuscleMass: DS.Color.activityWater
        case .bodyFatPercentage: DS.Color.rhr
        default: DS.Color.body
        }
        let points = trendPoints(.standard(metric), samples: samples.filter { $0.date <= record.date }).suffix(10)
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            Text(metric.label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let value = report[metric] {
                Text(formattedValue(value, unit: metric.unit))
                    .font(.title2.weight(.bold)).monospacedDigit()
                    .minimumScaleFactor(0.7).lineLimit(1)
                if points.count > 1 {
                    Chart(Array(points)) { point in
                        LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                            .foregroundStyle(color)
                            .lineStyle(StrokeStyle(lineWidth: 2))
                        PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                            .foregroundStyle(color).symbolSize(16)
                    }
                    .chartXAxis(.hidden)
                    .chartYAxis(.hidden)
                    .chartYScale(domain: .automatic(includesZero: false))
                    .frame(height: 28)
                    .accessibilityHidden(true)
                }
            } else {
                Text("Not Recorded").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.Spacing.xxs)
    }

    private func formattedValue(_ value: Double, unit: String = "") -> String {
        [value.formatted(.number.precision(.fractionLength(0...3))), unit]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: - Composition and reported interpretation

    @ViewBuilder
    private func compositionCard(_ report: InBodyMeasurement) -> some View {
        if compositionMetrics.contains(where: { report[$0] != nil }) || !report.ranges.isEmpty {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Body Composition").font(DS.Typography.sectionTitle)
                        Spacer()
                        if let weight = report[.weight] {
                            Text(verbatim: "\(InBodyMetric.weight.label) \(formattedValue(weight, unit: "kg"))")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    let parts: [(String, Double, Color)] = [
                        (InBodyMetric.leanBodyMass.label, report[.leanBodyMass] ?? 0, DS.Color.activityWater),
                        (InBodyMetric.bodyFatMass.label, report[.bodyFatMass] ?? 0, DS.Color.rhr)
                    ]
                    if report[.leanBodyMass] != nil, report[.bodyFatMass] != nil {
                        compositionBar(parts: parts)
                    }
                    let available = [InBodyMetric.leanBodyMass, .bodyFatMass].compactMap { metric -> MeasurementTile? in
                        report[metric].map { MeasurementTile(title: metric.label, value: formattedValue($0, unit: metric.unit),
                                                              tint: metric == .leanBodyMass ? DS.Color.activityWater : DS.Color.rhr) }
                    }
                    measurementGrid(available, columns: 2)
                    let main = [InBodyMetric.totalBodyWater, .protein, .minerals].compactMap { metric in
                        report[metric].map { MeasurementTile(title: metric.label, value: formattedValue($0, unit: metric.unit)) }
                    }
                    if !main.isEmpty {
                        Divider()
                        measurementGrid(main, columns: 3)
                    }
                    let knownRanges = InBodyMetric.allCases.filter { report[$0] != nil && report.ranges[$0] != nil }
                    if !knownRanges.isEmpty {
                        Divider()
                        DisclosureGroup(isExpanded: $showRanges) {
                            ForEach(knownRanges, id: \.self) { metric in
                                if let value = report[metric], let range = report.ranges[metric] {
                                    referenceBar(metric, value: value, range: range)
                                        .padding(.vertical, DS.Spacing.sm)
                                }
                            }
                        } label: {
                            Text("Report Reference Range").font(.subheadline.weight(.semibold)).foregroundStyle(DS.Color.body)
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("inbody-reference-range")
                    }
                }
            }
            .inBodySectionIdentifier("inbody-composition-card")
        }
    }

    private func compositionBar(parts: [(String, Double, Color)]) -> some View {
        let total = parts.reduce(0) { $0 + $1.1 }
        return GeometryReader { proxy in
            if total > 0, total.isFinite {
                HStack(spacing: 0) {
                    ForEach(parts.indices, id: \.self) { index in
                        let part = parts[index]
                        Rectangle()
                            .fill(part.2)
                            .frame(width: max(0, proxy.size.width * CGFloat(part.1 / total)))
                    }
                }
                .clipShape(Capsule())
            }
        }
        .frame(height: 15)
        .accessibilityHidden(true)
    }

    private func referenceBar(_ metric: InBodyMetric, value: Double, range: InBodyReferenceRange) -> some View {
        let span = max(range.upper - range.lower, 0.01)
        let minimum = min(value, max(metric.validRange.lowerBound, range.lower - span * 0.4))
        let maximum = max(value, min(metric.validRange.upperBound, range.upper + span * 0.4))
        let domain = max(maximum - minimum, 0.01)
        return VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack {
                Text(metric.label).font(.subheadline.weight(.semibold))
                Spacer()
                Text(formattedValue(value, unit: metric.unit)).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            GeometryReader { proxy in
                let width = max(0, proxy.size.width)
                ZStack(alignment: .leading) {
                    Capsule().fill(.secondary.opacity(0.20))
                    Rectangle().fill(DS.Color.body.opacity(0.65))
                        .frame(width: max(0, width * CGFloat((range.upper - range.lower) / domain)))
                        .offset(x: width * CGFloat((range.lower - minimum) / domain))
                    Circle().fill(colorScheme == .dark ? .white : DS.Color.body)
                        .overlay { Circle().stroke(DS.Color.cardBackground, lineWidth: 2) }
                        .frame(width: 12, height: 12)
                        .offset(x: max(0, min(max(0, width - 12), width * CGFloat((value - minimum) / domain) - 6)))
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)
            Text("Reference: \(range.lower.formatted())–\(range.upper.formatted()) \(metric.unit)")
                .font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("inbody-reference-\(metric.rawValue)")
        }
    }

    @ViewBuilder
    private func obesityCard(_ report: InBodyMeasurement) -> some View {
        let metrics: [InBodyMetric] = [.bodyMassIndex, .bodyFatPercentage, .waistHipRatio, .visceralFatLevel, .obesityDegree]
        if metrics.contains(where: { report[$0] != nil }) || report.bmiGrade != nil || report.bodyFatGrade != nil {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    HStack {
                        Text("Obesity Evaluation").font(DS.Typography.sectionTitle)
                        Spacer()
                        if report.bmiGrade != nil || report.bodyFatGrade != nil {
                            Text("Report Assessment").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    let cards = [InBodyMetric.bodyMassIndex, .bodyFatPercentage].compactMap { metric -> MeasurementTile? in
                        let grade = metric == .bodyMassIndex ? report.bmiGrade : report.bodyFatGrade
                        guard report[metric] != nil || grade != nil else { return nil }
                        return MeasurementTile(
                            title: metric.label,
                            value: report[metric].map { formattedValue($0, unit: metric.unit) } ?? String(localized: "Not Recorded"),
                            note: grade?.label,
                            noteColor: grade.map { assessmentColor($0, fat: true) },
                            raised: true
                        )
                    }
                    measurementGrid(cards, columns: 2)
                    let extra = [InBodyMetric.waistHipRatio, .visceralFatLevel, .obesityDegree].compactMap { metric in
                        report[metric].map { MeasurementTile(title: metric.label, value: formattedValue($0, unit: metric.unit)) }
                    }
                    measurementGrid(extra, columns: 3)
                }
            }
            .inBodySectionIdentifier("inbody-obesity-card")
        }
    }

    @ViewBuilder
    private func weightControlCard(_ report: InBodyMeasurement) -> some View {
        if [InBodyMetric.targetWeight, .weightControl, .fatControl, .muscleControl].contains(where: { report[$0] != nil }) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    HStack {
                        Text("Weight Control").font(DS.Typography.sectionTitle)
                        Spacer()
                        Text("Report Basis").font(.caption).foregroundStyle(.secondary)
                    }
                    if let current = report[.weight], let target = report[.targetWeight] {
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .center, spacing: DS.Spacing.sm) {
                                weightEndpoint(String(localized: "Current Weight"), value: current, color: .primary)
                                VStack(spacing: DS.Spacing.xxs) {
                                    if let control = report[.weightControl] {
                                        Text(signedValue(control, unit: "kg")).font(.caption.weight(.semibold))
                                            .foregroundStyle(DS.Color.body)
                                    }
                                    HStack(spacing: 0) {
                                        Rectangle().fill(DS.Color.body.opacity(0.5)).frame(height: 1)
                                        Image(systemName: "chevron.right").foregroundStyle(DS.Color.body)
                                    }
                                }
                                .frame(minWidth: 42, maxWidth: .infinity)
                                weightEndpoint(InBodyMetric.targetWeight.label, value: target, color: DS.Color.body)
                            }
                            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                                weightEndpoint(String(localized: "Current Weight"), value: current, color: .primary)
                                weightEndpoint(InBodyMetric.targetWeight.label, value: target, color: DS.Color.body)
                                if let control = report[.weightControl] { Text(signedValue(control, unit: "kg")) }
                            }
                        }
                    } else {
                        measurementGrid([InBodyMetric.targetWeight, .weightControl].compactMap { metric in
                            report[metric].map { MeasurementTile(title: metric.label, value: metric == .weightControl ? signedValue($0, unit: metric.unit) : formattedValue($0, unit: metric.unit)) }
                        }, columns: 2)
                    }
                    let controls = [InBodyMetric.fatControl, .muscleControl].compactMap { metric in
                        report[metric].map { value in
                            MeasurementTile(title: metric.label,
                                            value: formattedValue(abs(value), unit: metric.unit),
                                            tint: value == 0 ? .primary : metric == .fatControl ? DS.Color.rhr : DS.Color.activityWater,
                                            symbol: value < 0 ? "arrow.down" : value > 0 ? "arrow.up" : nil)
                        }
                    }
                    if !controls.isEmpty { Divider(); measurementGrid(controls, columns: 2) }
                }
            }
            .inBodySectionIdentifier("inbody-weight-control-card")
        }
    }

    private func weightEndpoint(_ label: String, value: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(formattedValue(value, unit: "kg")).font(.title2.bold()).monospacedDigit()
                .foregroundStyle(color).fixedSize(horizontal: true, vertical: false)
        }
    }

    private func signedValue(_ value: Double, unit: String) -> String {
        (value > 0 ? "+" : "") + formattedValue(value, unit: unit)
    }

    @ViewBuilder
    private func energyCard(_ report: InBodyMeasurement) -> some View {
        let entries = [InBodyMetric.basalMetabolicRate, .recommendedCalorieIntake].compactMap { metric in
            report[metric].map { MeasurementTile(title: metric.label, value: formattedValue($0, unit: metric.unit)) }
        }
        if !entries.isEmpty {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    Text("Energy Metabolism").font(DS.Typography.sectionTitle)
                    measurementGrid(entries, columns: 2)
                }
            }
            .inBodySectionIdentifier("inbody-energy-card")
        }
    }

    private struct MeasurementTile: Identifiable {
        let title: String
        let value: String
        var tint: Color = .primary
        var note: String?
        var noteColor: Color?
        var raised = false
        var symbol: String?
        var id: String { title }
    }

    @ViewBuilder
    private func measurementGrid(_ items: [MeasurementTile], columns: Int) -> some View {
        if !items.isEmpty {
            let count = dynamicType.isAccessibilitySize ? 1 : min(items.count, columns)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: DS.Spacing.sm), count: max(1, count)),
                      alignment: .leading, spacing: DS.Spacing.md) {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
                            Text(item.title).font(.caption).foregroundStyle(.secondary)
                            if let note = item.note {
                                Spacer(minLength: 0)
                                Text(note).font(.caption.weight(.semibold))
                                    .foregroundStyle(item.noteColor ?? .secondary)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: DS.Spacing.xxs) {
                            if let symbol = item.symbol {
                                Image(systemName: symbol).font(.headline).accessibilityHidden(true)
                            }
                            Text(item.value).font(.title2.bold()).monospacedDigit()
                                .minimumScaleFactor(0.65).lineLimit(dynamicType.isAccessibilitySize ? nil : 1)
                        }
                        .foregroundStyle(item.tint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, item.raised ? DS.Spacing.md : DS.Spacing.xxs)
                    .padding(.vertical, item.raised ? DS.Spacing.md : DS.Spacing.xxs)
                    .background {
                        if item.raised {
                            RoundedRectangle(cornerRadius: DS.Radius.md).fill(.primary.opacity(0.05))
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(item.symbol == "arrow.down" ? "-\(item.value)" : item.symbol == "arrow.up" ? "+\(item.value)" : item.value)
                }
            }
        }
    }

    // MARK: - Regional measurements

    private func regionSection(_ report: InBodyMeasurement) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text("Regional Analysis").font(DS.Typography.sectionTitle)
                        Spacer()
                        regionPicker.frame(maxWidth: 180)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        Text("Regional Analysis").font(DS.Typography.sectionTitle)
                        regionPicker
                    }
                }
                let grades = regionKind == .muscle ? report.muscleGrades : report.fatGrades
                let masses = (regionKind == .muscle ? report.regionalMuscleMass : report.regionalFatMass) ?? [:]
                if grades.isEmpty && masses.isEmpty {
                    Text("No regional grades were recorded.").foregroundStyle(.secondary)
                } else {
                    HStack(alignment: .top, spacing: DS.Spacing.sm) {
                        anatomy(front: true, grades: grades)
                        anatomy(front: false, grades: grades)
                    }
                    .frame(maxWidth: 530)
                    .frame(maxWidth: .infinity)
                    if !grades.isEmpty {
                        HStack(spacing: DS.Spacing.md) {
                            ForEach([InBodyGrade.below, .standard, .above], id: \.self) { grade in
                                HStack(spacing: DS.Spacing.xs) {
                                    Circle().fill(gradeColor(grade)).frame(width: 9, height: 9)
                                    Text(grade.label).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    VStack(spacing: DS.Spacing.sm) {
                        regionalPair(.rightArm, .leftArm, grades: grades, masses: masses)
                        regionalTile(.trunk, grades: grades, masses: masses)
                        regionalPair(.rightLeg, .leftLeg, grades: grades, masses: masses)
                    }
                    Text("Left and right match the person measured.")
                        .font(.caption).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .inBodySectionIdentifier("inbody-regional-card")
    }

    private var regionPicker: some View {
        Picker("Regional Analysis", selection: $regionKind) {
            Text("Muscle").tag(RegionKind.muscle)
            Text(String(localized: "Regional body fat", defaultValue: "Body Fat")).tag(RegionKind.fat)
        }
        .pickerStyle(.segmented)
        .frame(minHeight: 44)
        .accessibilityIdentifier(regionKind == .muscle ? "inbody-region-muscle" : "inbody-region-fat")
        .onChange(of: regionKind) { _, _ in selectedRegion = nil }
    }

    private func regionalPair(_ first: InBodyRegion, _ second: InBodyRegion,
                              grades: [InBodyRegion: InBodyGrade], masses: [InBodyRegion: Double]) -> some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: DS.Spacing.sm))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            regionalTile(first, grades: grades, masses: masses)
            regionalTile(second, grades: grades, masses: masses)
        }
    }

    private func regionalTile(_ region: InBodyRegion, grades: [InBodyRegion: InBodyGrade], masses: [InBodyRegion: Double]) -> some View {
        let grade = grades[region]
        let isSelected = selectedRegion == region
        return Button {
            selectedRegion = isSelected ? nil : region
        } label: {
            HStack(alignment: .center) {
                Circle().fill(gradeColor(grade)).frame(width: 8, height: 8)
                Text(region.label).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                Spacer(minLength: DS.Spacing.xxs)
                VStack(alignment: .trailing, spacing: DS.Spacing.xxs) {
                    if let mass = masses[region] {
                        Text(formattedValue(mass, unit: "kg")).font(.subheadline.bold()).monospacedDigit().foregroundStyle(.primary)
                    }
                    if let grade {
                        Text(grade.label).font(.caption.weight(.semibold)).foregroundStyle(gradeColor(grade))
                    } else if masses[region] == nil {
                        Text("Not Recorded").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(DS.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: DS.Radius.sm).fill(.primary.opacity(0.05)))
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .strokeBorder(isSelected ? DS.Color.body : .clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("inbody-region-\(region.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func anatomy(front: Bool, grades: [InBodyRegion: InBodyGrade]) -> some View {
        let parts = front ? RegionPath.frontPaths : RegionPath.backPaths
        let outline = front ? MuscleMapData.frontOutlineShape : MuscleMapData.backOutlineShape
        return VStack {
            GeometryReader { geometry in
                let width = max(geometry.size.width, 0)
                let height = max(geometry.size.height, 0)
                let scale = min(width / 724, height / 1448)
                if scale > 0 {
                    ZStack(alignment: .topLeading) {
                        outline.fill(.secondary.opacity(0.16))
                        ForEach(parts) { part in
                            let partRegion = region(for: part)
                            part.shape.fill(gradeColor(partRegion.flatMap { grades[$0] }))
                                .opacity(selectedRegion == nil || selectedRegion == partRegion ? 1 : 0.32)
                        }
                    }
                    .frame(width: 724, height: 1448)
                    .scaleEffect(scale)
                    .position(x: width / 2, y: height / 2)
                }
            }
            .frame(height: sizeClass == .regular ? 280 : 228)
            .accessibilityHidden(true)
            Text(front ? String(localized: "Front View") : String(localized: "Rear View"))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private struct RegionPath: Identifiable {
        let id: String
        let group: MuscleGroup
        let partID: String
        let front: Bool
        let midpoint: CGFloat
        let shape: MuscleBodyShape
        static let frontPaths = make(MuscleMapData.svgFrontParts, front: true)
        static let backPaths = make(MuscleMapData.svgBackParts, front: false)
        private static func make(_ parts: [MuscleBodyPart], front: Bool) -> [RegionPath] {
            parts.flatMap { part in
                part.pathData.enumerated().map { index, data in
                    let path = SVGPathParser.parse(data)
                    return RegionPath(id: "\(part.id)-\(index)", group: part.muscle, partID: part.id, front: front,
                                      midpoint: path.boundingRect.midX - part.xOffset,
                                      shape: MuscleBodyShape(cachedPath: path, xOffset: part.xOffset))
                }
            }
        }
    }
    private func region(for part: RegionPath) -> InBodyRegion? {
        let onScreenLeft = part.midpoint < MuscleMapData.svgFrontViewBox.width / 2
        let rightSide = part.front ? onScreenLeft : !onScreenLeft
        switch part.group {
        case .chest, .back, .traps, .lats, .core: return .trunk
        case .glutes, .quadriceps, .hamstrings, .calves: return rightSide ? .rightLeg : .leftLeg
        case .shoulders, .biceps, .triceps, .forearms: return rightSide ? .rightArm : .leftArm
        }
    }
    private func assessmentColor(_ grade: InBodyGrade, fat: Bool) -> Color {
        switch grade {
        case .below: colorScheme == .dark ? DS.Color.desertDusk.mix(with: .white, by: 0.3) : DS.Color.desertDusk.mix(with: .black, by: 0.2)
        case .standard: DS.Color.activityWater
        case .above: fat ? DS.Color.rhr : DS.Color.body
        }
    }

    private func gradeColor(_ grade: InBodyGrade?) -> Color {
        grade.map { assessmentColor($0, fat: regionKind == .fat) } ?? DS.Color.textSecondary.opacity(0.3)
    }

    @ViewBuilder
    private func balanceCard(_ report: InBodyMeasurement) -> some View {
        if let values = report.csvValues, balanceMetrics.contains(where: { values[$0] != nil }) {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    HStack {
                        Text("Body Balance").font(DS.Typography.sectionTitle)
                        Spacer()
                        Text("Original CSV").font(.caption).foregroundStyle(.secondary)
                    }
                    measurementGrid(balanceMetrics.compactMap { metric in
                        values[metric].map { MeasurementTile(title: metric.label, value: formattedValue($0), symbol: "figure.stand") }
                    }, columns: 3)
                    Text("CSV balance codes have no verified interpretation.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .inBodySectionIdentifier("inbody-balance-card")
        }
    }

    // MARK: - Detailed raw measurements

    @ViewBuilder
    private func impedanceCard(_ report: InBodyMeasurement) -> some View {
        if !report.impedance.isEmpty {
            let maximum = max(1, ceil((report.impedance.values.max() ?? 1) / 50) * 50)
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    HStack {
                        Text("Impedance · Ω").font(DS.Typography.sectionTitle)
                        Spacer()
                        Text(verbatim: "0 – \(maximum.formatted()) Ω").font(.caption).foregroundStyle(.secondary)
                    }
                    if dynamicType >= .xxxLarge {
                        HStack {
                            impedanceHeader(20)
                            impedanceHeader(100)
                        }
                        ForEach(InBodyRegion.allCases, id: \.self) { region in
                            VStack(alignment: .leading) {
                                Text(region.label).font(.subheadline.weight(.semibold))
                                ForEach(InBodyMeasurement.frequencies, id: \.self) { frequency in
                                    HStack {
                                        Text(verbatim: "\(frequency) kHz").foregroundStyle(.secondary)
                                        impedanceCell(region, frequency: frequency, report: report, maximum: maximum)
                                    }
                                }
                            }
                        }
                    } else {
                        HStack {
                            Text("Regional Analysis").font(.caption).foregroundStyle(.secondary)
                                .lineLimit(1).frame(width: 74, alignment: .leading)
                            impedanceHeader(20)
                            impedanceHeader(100)
                        }
                        ForEach(InBodyRegion.allCases, id: \.self) { region in
                            HStack(spacing: DS.Spacing.xs) {
                                Text(region.label).font(.subheadline.weight(.semibold))
                                    .lineLimit(2).frame(width: 74, alignment: .leading)
                                impedanceCell(region, frequency: 20, report: report, maximum: maximum)
                                impedanceCell(region, frequency: 100, report: report, maximum: maximum)
                            }
                        }
                    }
                    if let region = selectedImpedanceRegion,
                       let value = report.impedance[InBodyMeasurement.impedanceKey(frequency: selectedFrequency, region: region)] {
                        HStack {
                            Text(verbatim: "\(region.label) · \(selectedFrequency) kHz").font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Text(formattedValue(value, unit: "Ω")).font(.headline).monospacedDigit()
                                .foregroundStyle(impedanceColor(selectedFrequency))
                        }
                        .padding(DS.Spacing.sm)
                        .background(RoundedRectangle(cornerRadius: DS.Radius.sm).fill(.primary.opacity(0.05)))
                    }
                }
            }
            .inBodySectionIdentifier("inbody-impedance-card")
        }
    }

    private func impedanceColor(_ frequency: Int) -> Color {
        frequency == 20 ? DS.Color.body : DS.Color.activityWater
    }

    private func impedanceHeader(_ frequency: Int) -> some View {
        Button {
            selectedFrequency = frequency
        } label: {
            HStack(spacing: DS.Spacing.xxs) {
                Circle().fill(impedanceColor(frequency)).frame(width: 8, height: 8)
                Text(verbatim: "\(frequency) kHz").font(.caption.weight(.semibold))
                    .foregroundStyle(impedanceColor(frequency))
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(selectedFrequency == frequency ? Color.primary.opacity(0.08) : Color.clear))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("inbody-impedance-frequency-\(frequency)")
        .accessibilityAddTraits(selectedFrequency == frequency ? .isSelected : [])
    }

    private func impedanceCell(_ region: InBodyRegion, frequency: Int, report: InBodyMeasurement, maximum: Double) -> some View {
        let value = report.impedance[InBodyMeasurement.impedanceKey(frequency: frequency, region: region)]
        let selected = selectedImpedanceRegion == region && selectedFrequency == frequency
        return Button {
            guard value != nil else { return }
            selectedFrequency = frequency
            selectedImpedanceRegion = region
        } label: {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: DS.Radius.sm).fill(.primary.opacity(0.07))
                if let value {
                    GeometryReader { proxy in
                        Rectangle().fill(impedanceColor(frequency).opacity(0.3))
                            .frame(width: max(0, proxy.size.width * CGFloat(value / maximum)))
                    }
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                }
                Text(value.map { formattedValue($0) } ?? "—")
                    .font(.subheadline.bold()).monospacedDigit().foregroundStyle(.primary)
                    .minimumScaleFactor(0.7).lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
            .frame(minHeight: 44)
            .overlay {
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .strokeBorder(selected ? impedanceColor(frequency) : .clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
        .disabled(value == nil)
        .accessibilityLabel(Text(verbatim: "\(region.label) · \(frequency) kHz"))
        .accessibilityValue(value.map { formattedValue($0, unit: "Ω") } ?? String(localized: "Not Recorded"))
        .accessibilityIdentifier("inbody-impedance-\(frequency)-\(region.rawValue)")
    }

    @ViewBuilder
    private func exerciseCard(_ report: InBodyMeasurement) -> some View {
        let entries = report.exerciseCalories.sorted { lhs, rhs in
            lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
        }
        if let maximum = entries.first?.value, maximum > 0 {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    Text("Exercise Calories · 30 min").font(DS.Typography.sectionTitle)
                    Text(verbatim: "0 – \(maximum.formatted()) kcal").font(.caption).foregroundStyle(.secondary)
                    ForEach(Array(entries.prefix(showExercises ? entries.count : 5).enumerated()), id: \.element.key) { index, entry in
                        HStack(spacing: DS.Spacing.sm) {
                            Text(verbatim: (index + 1).formatted()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                .frame(minWidth: 14)
                            Text(InBodyExerciseLabel.label(entry.key))
                                .font(.subheadline.weight(.medium)).frame(maxWidth: 95, alignment: .leading)
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(.primary.opacity(0.08))
                                    Capsule().fill(
                                        LinearGradient(colors: [DS.Color.body, DS.Color.rhr], startPoint: .leading, endPoint: .trailing)
                                    )
                                    .frame(width: max(0, proxy.size.width * CGFloat(entry.value / maximum)))
                                }
                            }
                            .frame(height: 8)
                            .accessibilityHidden(true)
                            Text(formattedValue(entry.value)).font(.headline).monospacedDigit()
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if entries.count > 5 {
                        Divider()
                        Button {
                            showExercises.toggle()
                        } label: {
                            HStack {
                                Spacer()
                                Text(showExercises ? "Show Less" : "Show All Exercises")
                                Image(systemName: showExercises ? "chevron.up" : "chevron.down")
                                Spacer()
                            }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(DS.Color.body)
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("inbody-exercises-expand")
                    }
                }
            }
            .inBodySectionIdentifier("inbody-exercise-card")
        }
    }

    @ViewBuilder
    private func waterCard(_ report: InBodyMeasurement) -> some View {
        let values = report.csvValues ?? [:]
        if waterMetrics.contains(where: { values[$0] != nil }) || !(report.regionalWaterRatio ?? [:]).isEmpty {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    Text("Water Distribution").font(DS.Typography.sectionTitle)
                    if let inside = values[.intracellularWater], let outside = values[.extracellularWater] {
                        compositionBar(parts: [("ICW", inside, DS.Color.steps), ("ECW", outside, DS.Color.activityWater)])
                    }
                    measurementGrid(waterMetrics.compactMap { metric in
                        values[metric].map { MeasurementTile(title: metric.label, value: formattedValue($0, unit: metric.unit),
                                                             tint: metric == .intracellularWater ? DS.Color.steps : metric == .extracellularWater ? DS.Color.activityWater : .primary) }
                    }, columns: 3)
                    if let ratios = report.regionalWaterRatio, !ratios.isEmpty {
                        Divider()
                        DisclosureGroup(isExpanded: $showRegionalWater) {
                            ForEach(InBodyRegion.allCases, id: \.self) { region in
                                if let value = ratios[region] {
                                    row(region.label, formattedValue(value)).padding(.vertical, DS.Spacing.xs)
                                }
                            }
                        } label: {
                            Text("Regional Extracellular Water Ratio")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(DS.Color.body)
                                .frame(minHeight: 44)
                        }
                        .accessibilityIdentifier("inbody-regional-water-expand")
                    }
                }
            }
            .inBodySectionIdentifier("inbody-water-card")
        }
    }

    @ViewBuilder
    private func additionalCard(_ report: InBodyMeasurement) -> some View {
        if let values = report.csvValues {
            let metrics = InBodyCSVMetric.allCases.filter { !balanceMetrics.contains($0) && !waterMetrics.contains($0) }
            let tiles = metrics.compactMap { metric in
                values[metric].map { MeasurementTile(title: metric.label, value: formattedValue($0, unit: metric.unit)) }
            }
            if !tiles.isEmpty {
                StandardCard {
                    VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                        HStack {
                            Text("Additional Measurements").font(DS.Typography.sectionTitle)
                            Spacer()
                            Text("CSV").font(.caption).foregroundStyle(.secondary)
                        }
                        measurementGrid(tiles, columns: 3)
                    }
                }
                .inBodySectionIdentifier("inbody-additional-card")
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
        }
    }

    private func sourceCard(_ report: InBodyMeasurement) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Record Source").font(DS.Typography.sectionTitle)
                sourceRow("calendar", title: String(localized: "Measurement Date"),
                          value: record.date.formatted(date: .abbreviated, time: .shortened))
                sourceRow("doc.text", title: String(localized: "Input Method"), value: record.source.label)
                if let model = report.deviceModel {
                    sourceRow("cpu", title: String(localized: "Device"), value: model)
                }
                if let age = report[.age] {
                    sourceRow("person", title: String(localized: "Age on report"), value: age.formatted())
                }
                if let sex = report.sex {
                    sourceRow("person", title: String(localized: "Sex on report"),
                              value: sex == "male" ? String(localized: "Male") : String(localized: "Female"))
                }
                if let height = report[.height] {
                    sourceRow("ruler", title: InBodyMetric.height.label, value: formattedValue(height, unit: "cm"))
                }
                sourceRow("checkmark.seal", title: String(localized: "DUNE"), value: String(localized: "Saved"))
                sourceRow("heart", title: String(localized: "Health App"), value: record.syncState.label)
                if record.syncState == .failed || record.syncState == .pending {
                    Button { retry() } label: {
                        Label("Retry Health App Save", systemImage: "arrow.clockwise").frame(minHeight: 44)
                    }
                    .disabled(retrying)
                    .accessibilityIdentifier("inbody-retry-health-app")
                    if let retryError { Text(retryError).foregroundStyle(DS.Color.caution) }
                }
                Text("Original files and member details are not stored.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .inBodySectionIdentifier("inbody-source-card")
    }

    private func sourceRow(_ icon: String, title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
            Image(systemName: icon).foregroundStyle(DS.Color.body).frame(width: 21)
                .accessibilityHidden(true)
            row(title, value)
        }
    }

    private func retry() {
        retrying = true; retryError = nil
        Task {
            do { try await InBodyImportStore.retry(record, context: context) }
            catch { retryError = String(localized: "Could not save to Health App. Check write permission and try again.") }
            retrying = false
        }
    }

    // MARK: - Exact report-based trends

    private enum TrendMetric: Hashable {
        case standard(InBodyMetric)
        case csv(InBodyCSVMetric)
        case regionalMuscle(InBodyRegion)
        case regionalFat(InBodyRegion)
        case regionalWater(InBodyRegion)
        case impedance(InBodyRegion, Int)
        case exercise(String)

        var label: String {
            switch self {
            case .standard(let metric): metric.label
            case .csv(let metric): metric.label
            case .regionalMuscle(let region): "\(region.label) · \(InBodyMetric.leanBodyMass.label)"
            case .regionalFat(let region): "\(region.label) · \(InBodyMetric.bodyFatMass.label)"
            case .regionalWater(let region): "\(region.label) · \(InBodyCSVMetric.extracellularWaterRatio.label)"
            case .impedance(let region, let frequency): "\(region.label) · \(frequency) kHz"
            case .exercise(let exercise): InBodyExerciseLabel.label(exercise)
            }
        }

        var unit: String {
            switch self {
            case .standard(let metric): metric.unit
            case .csv(let metric): metric.unit
            case .regionalMuscle, .regionalFat: "kg"
            case .regionalWater: ""
            case .impedance: "Ω"
            case .exercise: "kcal"
            }
        }

        func value(_ report: InBodyMeasurement) -> Double? {
            switch self {
            case .standard(let metric): report[metric]
            case .csv(let metric): report.csvValues?[metric]
            case .regionalMuscle(let region): report.regionalMuscleMass?[region]
            case .regionalFat(let region): report.regionalFatMass?[region]
            case .regionalWater(let region): report.regionalWaterRatio?[region]
            case .impedance(let region, let frequency): report.impedance[InBodyMeasurement.impedanceKey(frequency: frequency, region: region)]
            case .exercise(let exercise): report.exerciseCalories[exercise]
            }
        }
    }

    private func trendOptions(_ samples: [ReportSnapshot]) -> [TrendMetric] {
        var candidates = InBodyMetric.allCases.map(TrendMetric.standard)
        candidates.append(contentsOf: InBodyCSVMetric.allCases.filter { !balanceMetrics.contains($0) }.map(TrendMetric.csv))
        candidates.append(contentsOf: InBodyRegion.allCases.map(TrendMetric.regionalMuscle))
        candidates.append(contentsOf: InBodyRegion.allCases.map(TrendMetric.regionalFat))
        candidates.append(contentsOf: InBodyRegion.allCases.map(TrendMetric.regionalWater))
        candidates.append(contentsOf: InBodyRegion.allCases.flatMap { region in
            InBodyMeasurement.frequencies.map { TrendMetric.impedance(region, $0) }
        })
        candidates.append(contentsOf: InBodyMeasurement.exercises.map(TrendMetric.exercise))
        return candidates.filter { metric in samples.contains { metric.value($0.measurement) != nil } }
    }

    private func trendPoints(_ metric: TrendMetric, samples: [ReportSnapshot]) -> [TrendPoint] {
        samples.compactMap { point in
            guard let value = metric.value(point.measurement), value.isFinite else { return nil }
            return TrendPoint(id: point.id, date: point.date, value: value)
        }.sorted { lhs, rhs in
            lhs.date == rhs.date ? lhs.id.uuidString < rhs.id.uuidString : lhs.date < rhs.date
        }
    }

    private var trendView: some View {
        let samples = reportHistory
        let options = trendOptions(samples)
        let metric = options.contains(selectedTrend) ? selectedTrend : options.first ?? selectedTrend
        let points = trendPoints(metric, samples: samples)
        return ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                if !options.isEmpty {
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                            Picker("InBody Result", selection: Binding(
                                get: { metric },
                                set: { selectedTrend = $0 }
                            )) {
                                ForEach(options, id: \.self) { option in
                                    Text(option.label).tag(option)
                                }
                            }
                            .pickerStyle(.menu)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("inbody-trend-metric")
                            Text(metric.label).font(DS.Typography.sectionTitle)
                            if let latest = points.last {
                                Text(formattedValue(latest.value, unit: metric.unit))
                                    .font(.title2.weight(.semibold)).monospacedDigit()
                                Text(latest.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            if points.count > 1 {
                                Chart(points) { point in
                                    LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                                        .foregroundStyle(DS.Color.body)
                                    PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                                        .foregroundStyle(DS.Color.body)
                                }
                                .chartYScale(domain: .automatic(includesZero: false))
                                .frame(height: 220)
                                .accessibilityIdentifier("inbody-trend-chart")
                            } else {
                                Text("Two measurements are needed to show a trend.").foregroundStyle(.secondary)
                            }
                        }
                    }
                    StandardCard {
                        VStack(alignment: .leading, spacing: DS.Spacing.md) {
                            Text("InBody Result").font(DS.Typography.sectionTitle)
                            ForEach(points.reversed()) { point in
                                NavigationLink(value: InBodyReportDestination(id: point.id)) {
                                    HStack {
                                        Text(point.date.formatted(date: .abbreviated, time: .shortened))
                                            .font(.subheadline)
                                        Spacer()
                                        Text(formattedValue(point.value, unit: metric.unit))
                                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                    }
                                    .frame(minHeight: 44)
                                    .foregroundStyle(.primary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("inbody-trend-record")
                                if point.id != points.first?.id { Divider() }
                            }
                        }
                    }
                } else {
                    ContentUnavailableView("No Records", systemImage: "chart.xyaxis.line")
                }
            }
            .padding(DS.Spacing.lg)
            .frame(maxWidth: sizeClass == .regular ? DS.Layout.rootContentMaxWidth : .infinity)
            .frame(maxWidth: .infinity)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Body Trends")
        .overlay(alignment: .topLeading) {
            Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityIdentifier("inbody-trend-screen")
        }
    }

    private struct TrendPoint: Identifiable {
        let id: UUID
        let date: Date
        let value: Double
    }
}
extension InBodyMetric {
    var label: String {
        switch self {
        case .weight: String(localized: "Weight")
        case .bodyFatPercentage: String(localized: "Body Fat Percentage")
        case .leanBodyMass: String(localized: "Lean Body Mass")
        case .skeletalMuscleMass: String(localized: "Skeletal Muscle Mass")
        case .bodyMassIndex: String(localized: "BMI")
        case .height: String(localized: "Height")
        case .bodyFatMass: String(localized: "Body Fat Mass")
        case .totalBodyWater: String(localized: "Total Body Water")
        case .protein: String(localized: "Protein")
        case .minerals: String(localized: "Minerals")
        case .score: String(localized: "InBody Score")
        case .waistHipRatio: String(localized: "Waist-Hip Ratio")
        case .visceralFatLevel: String(localized: "Visceral Fat Level")
        case .obesityDegree: String(localized: "Obesity Degree")
        case .basalMetabolicRate: String(localized: "Basal Metabolic Rate")
        case .recommendedCalorieIntake: String(localized: "Recommended Calorie Intake")
        case .targetWeight: String(localized: "Target Weight")
        case .weightControl: String(localized: "Weight Control")
        case .fatControl: String(localized: "Fat Control")
        case .muscleControl: String(localized: "Muscle Control")
        case .age: String(localized: "Age on report")
        }
    }
}
extension InBodyRegion {
    var label: String {
        switch self {
        case .rightArm: String(localized: "Right Arm")
        case .leftArm: String(localized: "Left Arm")
        case .trunk: String(localized: "Trunk")
        case .rightLeg: String(localized: "Right Leg")
        case .leftLeg: String(localized: "Left Leg")
        }
    }
}
extension InBodyGrade {
    var label: String {
        switch self {
        case .below: String(localized: "Below")
        case .standard: String(localized: "Assessment Standard", defaultValue: "Standard")
        case .above: String(localized: "Above")
        }
    }
}
extension InBodyImportSource {
    var label: String {
        switch self {
        case .camera: String(localized: "Camera Scan")
        case .photo: String(localized: "Photo")
        case .pdf: String(localized: "PDF")
        case .csv: "CSV"
        case .manual: String(localized: "Manual Entry")
        }
    }
}
extension InBodyCSVMetric {
    var label: String {
        switch self {
        case .muscleMass: String(localized: "Muscle Mass")
        case .bodyAge: String(localized: "InBody Age")
        case .waistCircumference: String(localized: "Waist Circumference")
        case .visceralFatArea: String(localized: "Visceral Fat Area")
        case .intracellularWater: String(localized: "Intracellular Water")
        case .extracellularWater: String(localized: "Extracellular Water")
        case .extracellularWaterRatio: String(localized: "Extracellular Water Ratio")
        case .upperLowerBalance: String(localized: "Upper-Lower Balance Code")
        case .upperLeftRightBalance: String(localized: "Upper Body Balance Code")
        case .lowerLeftRightBalance: String(localized: "Lower Body Balance Code")
        case .legMuscleLevel: String(localized: "Leg Muscle Level")
        case .legMuscleMass: String(localized: "Leg Muscle Mass")
        case .boneMineralMass: String(localized: "Bone Mineral Mass")
        case .bodyCellMass: String(localized: "Body Cell Mass")
        case .skeletalMuscleIndex: String(localized: "Skeletal Muscle Index")
        case .wholeBodyPhaseAngle: String(localized: "Whole Body Phase Angle")
        }
    }
}
extension InBodySyncState {
    var label: String {
        switch self {
        case .notRequested: String(localized: "Not Requested")
        case .pending: String(localized: "Pending")
        case .synced: String(localized: "Saved")
        case .failed: String(localized: "Needs Retry")
        }
    }
}

enum InBodyExerciseLabel {
    static func label(_ key: String) -> String {
        switch key {
        case "walking": String(localized: "Walking")
        case "yoga": String(localized: "Yoga")
        case "stretching": String(localized: "Stretching")
        case "tableTennis": String(localized: "Table Tennis")
        case "bowling": String(localized: "Bowling")
        case "golf": String(localized: "Golf")
        case "pilates": String(localized: "Pilates")
        case "badminton": String(localized: "Badminton")
        case "cycling": String(localized: "Cycling")
        case "hiking": String(localized: "Hiking")
        case "tennis": String(localized: "Tennis")
        case "basketball": String(localized: "Basketball")
        case "soccer": String(localized: "Soccer")
        case "aerobics": String(localized: "Aerobics")
        case "swimming": String(localized: "Swimming")
        case "jogging": String(localized: "Jogging")
        case "stairs": String(localized: "Stair Climbing")
        case "squash": String(localized: "Squash")
        case "jumpRope": String(localized: "Jump Rope")
        case "running": String(localized: "Running")
        case "gateball": String(localized: "Gateball")
        case "boxing": String(localized: "Boxing")
        case "kendo": String(localized: "Kendo")
        case "racquetball": String(localized: "Racquetball")
        case "taekwondo": String(localized: "Taekwondo")
        default: key
        }
    }
}

private extension View {
    /// Give a section its own test marker without replacing identifiers on its controls.
    func inBodySectionIdentifier(_ identifier: String) -> some View {
        overlay(alignment: .topLeading) {
            Color.clear.frame(width: 1, height: 1).accessibilityElement()
                .accessibilityIdentifier(identifier)
        }
    }
}
