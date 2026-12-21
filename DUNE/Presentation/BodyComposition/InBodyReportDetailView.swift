import SwiftUI
import SwiftData
import Charts

struct InBodyReportDetailView: View {
    let record: InBodyMeasurementRecord
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Query(sort: \InBodyMeasurementRecord.date) private var history: [InBodyMeasurementRecord]
    @State private var regionKind: RegionKind = .muscle
    @State private var showTrend = false
    @State private var retrying = false
    @State private var retryError: String?

    private enum RegionKind { case muscle, fat }
    private var measurement: InBodyMeasurement? { record.measurement }

    var body: some View {
        ScrollView {
            Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityIdentifier("inbody-detail-screen")
            VStack(alignment: .leading, spacing: DS.Spacing.xxl) {
                if let measurement {
                    summary(measurement)
                    if !measurement.isHistorical {
                        regionSection(measurement)
                        metricCard("Body Composition", metrics: [.weight, .skeletalMuscleMass, .bodyFatMass, .leanBodyMass, .totalBodyWater, .protein, .minerals], measurement: measurement)
                        metricCard("Obesity and Metabolism", metrics: [.height, .bodyMassIndex, .bodyFatPercentage, .waistHipRatio, .visceralFatLevel, .obesityDegree, .basalMetabolicRate, .recommendedCalorieIntake], measurement: measurement)
                        metricCard("Weight Control", metrics: [.targetWeight, .weightControl, .fatControl, .muscleControl], measurement: measurement)
                        extras(measurement)
                    } else {
                        StandardCard { Text("This past report contains the date, weight, skeletal muscle mass, and body fat percentage only.") }
                    }
                    sourceCard(measurement)
                } else {
                    ContentUnavailableView("Report Unavailable", systemImage: "doc.questionmark", description: Text("The saved report could not be opened."))
                }
            }
            .padding(DS.Spacing.lg)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("InBody Result")
        .navigationDestination(isPresented: $showTrend) { trendView }
    }

    private func summary(_ report: InBodyMeasurement) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading) {
                        Text(report.isHistorical ? String(localized: "Past Measurement") : report.values[.score] != nil ? String(localized: "InBody Score") : String(localized: "InBody Result"))
                            .font(.headline).foregroundStyle(DS.Color.body)
                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let score = report.values[.score] {
                        ZStack {
                            ProgressRingView(progress: min(score / 100, 1), ringColor: DS.Color.body, lineWidth: 7, size: 72)
                            Text(score.formatted(.number.precision(.fractionLength(0))))
                                .font(.title2.bold()).monospacedDigit()
                        }.frame(width: 72, height: 72)
                    }
                }
                ViewThatFits {
                    HStack(spacing: DS.Spacing.lg) {
                        keyValue(.weight, report: report)
                        keyValue(.skeletalMuscleMass, report: report)
                        keyValue(.bodyFatPercentage, report: report)
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                        keyValue(.weight, report: report)
                        keyValue(.skeletalMuscleMass, report: report)
                        keyValue(.bodyFatPercentage, report: report)
                    }
                }
                Button { showTrend = true } label: {
                    Label("View Trends", systemImage: "chart.xyaxis.line")
                }
                .accessibilityIdentifier("inbody-view-trends")
            }
        }
    }
    private func keyValue(_ metric: InBodyMetric, report: InBodyMeasurement) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(metric.label).font(.caption).foregroundStyle(.secondary)
            Text(report.values[metric].map { "\($0.formatted()) \(metric.unit)" } ?? "—")
                .font(.headline).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func regionSection(_ report: InBodyMeasurement) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Regional Analysis").font(DS.Typography.sectionTitle)
                Picker("Regional Analysis", selection: $regionKind) {
                    Text("Muscle").tag(RegionKind.muscle)
                    Text("Body Fat").tag(RegionKind.fat)
                }.pickerStyle(.segmented)
                .accessibilityIdentifier(regionKind == .muscle ? "inbody-region-muscle" : "inbody-region-fat")
                let grades = regionKind == .muscle ? report.muscleGrades : report.fatGrades
                let masses = (regionKind == .muscle ? report.regionalMuscleMass : report.regionalFatMass) ?? [:]
                if grades.isEmpty && masses.isEmpty {
                    Text("No regional grades were recorded.").foregroundStyle(.secondary)
                } else {
                    if !grades.isEmpty {
                        HStack(alignment: .top, spacing: DS.Spacing.sm) {
                            anatomy(front: true, grades: grades)
                            anatomy(front: false, grades: grades)
                        }
                        .frame(maxWidth: 520)
                        .frame(maxWidth: .infinity)
                    }
                    ForEach(InBodyRegion.allCases, id: \.self) { region in
                        HStack {
                            Text(region.label)
                            Spacer()
                            if let mass = masses[region] { Text("\(mass.formatted()) kg").monospacedDigit() }
                            if let grade = grades[region] { Text(grade.label).foregroundStyle(gradeColor(grade)) }
                            else if masses[region] == nil { Text("Not Recorded").foregroundStyle(.secondary) }
                        }
                    }
                    Text("Left and right match the person measured.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
    private func anatomy(front: Bool, grades: [InBodyRegion: InBodyGrade]) -> some View {
        let parts = front ? RegionPath.frontPaths : RegionPath.backPaths
        let outline = front ? MuscleMapData.frontOutlineShape : MuscleMapData.backOutlineShape
        return VStack {
            GeometryReader { geometry in
                let scale = min(geometry.size.width / 724, geometry.size.height / 1448)
                ZStack(alignment: .topLeading) {
                    outline.fill(DS.Color.body.opacity(0.12))
                    ForEach(parts) { part in
                        part.shape.fill(gradeColor(region(for: part).flatMap { grades[$0] }))
                    }
                }
                .frame(width: 724, height: 1448)
                .scaleEffect(scale)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
            }
            .frame(height: sizeClass == .regular ? 300 : 230)
            Text(front ? String(localized: "Front") : String(localized: "Back")).font(.caption).foregroundStyle(.secondary)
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
    private func gradeColor(_ grade: InBodyGrade?) -> Color {
        switch grade {
        case .below: DS.Color.desertDusk
        case .standard: DS.Color.activity
        case .above: regionKind == .muscle ? DS.Color.body : DS.Color.rhr
        case nil: DS.Color.textSecondary.opacity(0.3)
        }
    }
    private func metricCard(_ title: LocalizedStringKey, metrics: [InBodyMetric], measurement: InBodyMeasurement) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text(title).font(DS.Typography.sectionTitle)
                ForEach(metrics.filter { measurement.values[$0] != nil }, id: \.self) { metric in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading) {
                            Text(metric.label)
                            if let range = measurement.ranges[metric] {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Reference: \(range.lower.formatted())–\(range.upper.formatted()) \(metric.unit)")
                                    let value = measurement.values[metric, default: 0]
                                    let fraction = max(0, min(1, (value - range.lower) / (range.upper - range.lower)))
                                    GeometryReader { bar in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(DS.Color.body.opacity(0.15))
                                            Circle().fill(DS.Color.body).frame(width: 8, height: 8).offset(x: max(0, bar.size.width - 8) * fraction)
                                        }
                                    }.frame(height: 8)
                                }.font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text("\(measurement.values[metric, default: 0].formatted()) \(metric.unit)")
                            .monospacedDigit()
                    }
                }
                if metrics.allSatisfy({ measurement.values[$0] == nil }) {
                    Text("No values recorded.").foregroundStyle(.secondary)
                }
            }
        }
    }
    private func extras(_ report: InBodyMeasurement) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Report Details").font(DS.Typography.sectionTitle)
                if let grade = report.bmiGrade { row(String(localized: "BMI Grade"), grade.label) }
                if let grade = report.bodyFatGrade { row(String(localized: "Body Fat Grade"), grade.label) }
                if let age = report.values[.age] { row(String(localized: "Age on report"), age.formatted()) }
                if let sex = report.sex { row(String(localized: "Sex on report"), sex == "male" ? String(localized: "Male") : String(localized: "Female")) }
                if let values = report.csvValues, !values.isEmpty {
                    ForEach(InBodyCSVMetric.allCases.filter { values[$0] != nil }, id: \.self) { metric in
                        if let value = values[metric] {
                            row(metric.label, [value.formatted(), metric.unit].filter { !$0.isEmpty }.joined(separator: " "))
                        }
                    }
                }
                if let ratios = report.regionalWaterRatio, !ratios.isEmpty {
                    Text("Regional Extracellular Water Ratio").font(.headline)
                    ForEach(InBodyRegion.allCases.filter { ratios[$0] != nil }, id: \.self) { region in
                        if let value = ratios[region] { row(region.label, value.formatted()) }
                    }
                }
                if !report.impedance.isEmpty {
                    Text("Impedance · Ω").font(.headline)
                    ForEach(InBodyRegion.allCases, id: \.self) { region in
                        let low = report.impedance[InBodyMeasurement.impedanceKey(frequency: 20, region: region)]
                        let high = report.impedance[InBodyMeasurement.impedanceKey(frequency: 100, region: region)]
                        if low != nil || high != nil { row(region.label, "20 kHz: \(low?.formatted() ?? "—") · 100 kHz: \(high?.formatted() ?? "—")") }
                    }
                }
                if !report.exerciseCalories.isEmpty {
                    Text("Exercise Calories · 30 min").font(.headline)
                    ForEach(InBodyMeasurement.exercises.filter { report.exerciseCalories[$0] != nil }, id: \.self) { exercise in
                        row(InBodyExerciseLabel.label(exercise), "\(report.exerciseCalories[exercise, default: 0].formatted()) kcal")
                    }
                }
            }
        }
    }
    private func row(_ title: String, _ value: String) -> some View {
        HStack { Text(title); Spacer(); Text(value).foregroundStyle(.secondary) }
    }
    private func sourceCard(_ report: InBodyMeasurement) -> some View {
        StandardCard {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Record Source").font(DS.Typography.sectionTitle)
                row(String(localized: "Input Method"), record.source.label)
                if let model = report.deviceModel { row(String(localized: "Device"), model) }
                row(String(localized: "DUNE"), String(localized: "Saved"))
                row(String(localized: "Health App"), record.syncState.label)
                if record.syncState == .failed || record.syncState == .pending {
                    Button { retry() } label: { Label("Retry Health App Save", systemImage: "arrow.clockwise") }
                        .disabled(retrying)
                    if let retryError { Text(retryError).foregroundStyle(DS.Color.caution) }
                }
                Text("Original files and member details are not stored.")
                    .font(.caption).foregroundStyle(.secondary)
            }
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
    private var trendView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xxl) {
                ForEach([InBodyMetric.weight, .skeletalMuscleMass, .bodyFatPercentage], id: \.self) { metric in
                    StandardCard {
                        VStack(alignment: .leading) {
                            Text(metric.label).font(DS.Typography.sectionTitle)
                            let points = history.compactMap { item -> TrendPoint? in
                                guard let value = item.measurement?.values[metric] else { return nil }
                                return TrendPoint(id: item.id, date: item.date, value: value)
                            }
                            if points.count > 1 {
                                if let latest = points.last {
                                    Text("\(latest.value.formatted(.number.precision(.fractionLength(0...1)))) \(metric.unit)")
                                        .font(.title2.weight(.semibold)).monospacedDigit()
                                }
                                Chart(points) { point in
                                    LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                                    PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                                }
                                .chartYScale(domain: .automatic(includesZero: false))
                                .frame(height: 180)
                            } else {
                                Text("Two measurements are needed to show a trend.").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }.padding(DS.Spacing.lg)
        }
        .background { DetailWaveBackground() }
        .englishNavigationTitle("Body Trends")
        .overlay(alignment: .topLeading) { Color.clear.frame(width: 1, height: 1).accessibilityElement().accessibilityIdentifier("inbody-trend-screen") }
    }
    private struct TrendPoint: Identifiable { let id: UUID; let date: Date; let value: Double }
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
        case .standard: String(localized: "Standard")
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
