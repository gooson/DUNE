import SwiftUI
import SwiftData
import PhotosUI
import VisionKit
import UniformTypeIdentifiers
import PDFKit
import UIKit

struct InBodyImportSheet: View {
    let onSaved: (InBodyImportResult) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Query private var records: [InBodyMeasurementRecord]
    @State private var photo: PhotosPickerItem?
    @State private var source: InBodyImportSource = .manual
    @State private var reports: [InBodyMeasurement] = []
    @State private var selectedHistory = Set<Int>()
    @State private var selectedCSV = Set<Int>()
    @State private var draft = InBodyMeasurement(date: nil)
    @State private var fieldText: [InBodyMetric: String] = [:]
    @State private var date = Date()
    @State private var dateConfirmed = true
    @State private var stage: Stage = .choose
    @State private var showPhotos = false
    @State private var showFiles = false
    @State private var fileKind: InBodyImportSource = .pdf
    @State private var showScanner = false
    @State private var showPreview = false
    @State private var comparingReport = false
    @FocusState private var editingMetric: InBodyMetric?
    @State private var syncToHealth = false
    @State private var busy = false
    @State private var message: String?
    @State private var previewImage: UIImage?

    private enum Stage { case choose, review, history, csvReview, destination }
    private let core: [InBodyMetric] = [.weight, .bodyFatPercentage, .leanBodyMass, .bodyMassIndex, .height, .skeletalMuscleMass]
    private let composition: [InBodyMetric] = [.bodyFatMass, .totalBodyWater, .protein, .minerals, .score]
    private let metabolism: [InBodyMetric] = [.waistHipRatio, .visceralFatLevel, .obesityDegree, .basalMetabolicRate, .recommendedCalorieIntake]
    private let control: [InBodyMetric] = [.targetWeight, .weightControl, .fatControl, .muscleControl]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Color.clear.frame(height: 1)
                    .accessibilityElement()
                    .accessibilityIdentifier(stage == .choose ? "inbody-import-screen" : stage == .csvReview ? "inbody-csv-review-screen" : "inbody-review-screen")
                if stage == .review, comparingReport, let previewImage {
                    InBodyComparisonImage(image: previewImage)
                        .containerRelativeFrame(.vertical) { height, _ in min(260, height * 0.27) }
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.md))
                        .padding(.horizontal, DS.Spacing.lg)
                        .accessibilityIdentifier("inbody-report-comparison")
                }
                Form {
                    if let previewImage, stage == .choose {
                        Section("Report Preview") {
                            Button { showPreview = true } label: {
                                Image(uiImage: previewImage).resizable().scaledToFit().frame(maxHeight: 210)
                                    .accessibilityLabel("Selected report preview")
                            }.buttonStyle(.plain)
                        }
                    }
                    if busy { ProgressView("Reading measurements") }
                    if stage == .choose, let message { feedback(message) }
                    switch stage {
                    case .choose: choiceContent
                    case .review: reviewContent
                    case .history: historyContent
                    case .csvReview: csvReviewContent
                    case .destination: destinationContent
                    }
                }
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .disabled(busy)
                if stage != .choose { actionBar }
            }
            .background { SheetWaveBackground() }
            .englishNavigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if stage == .choose { dismiss() } else { stage = previousStage; message = nil }
                    } label: {
                        if stage == .choose { Text("Cancel") }
                        else { Label("Go Back", systemImage: "chevron.left").labelStyle(.iconOnly) }
                    }
                    .disabled(busy)
                    .accessibilityIdentifier("inbody-import-back")
                }
                if stage == .review, previewImage != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            comparingReport.toggle()
                        } label: {
                            if comparingReport { Label("Hide Report", systemImage: "xmark") }
                            else { Label("Compare Report", systemImage: "doc.viewfinder") }
                        }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("inbody-compare-report")
                    }
                }
            }
            .interactiveDismissDisabled(busy)
            .photosPicker(isPresented: $showPhotos, selection: $photo, matching: .images)
            .fileImporter(isPresented: $showFiles, allowedContentTypes: fileKind == .csv ? [.commaSeparatedText] : [.pdf]) { result in
                switch result {
                case .success(let url):
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                        guard size <= InBodyReportRecognizer.maxBytes else { throw InBodyReportRecognizer.RecognitionError.exceedsLimit }
                        let data = try Data(contentsOf: url, options: .mappedIfSafe)
                        guard data.count <= InBodyReportRecognizer.maxBytes else { throw InBodyReportRecognizer.RecognitionError.exceedsLimit }
                        if fileKind == .csv { readCSV(data) }
                        else {
                            previewImage = PDFDocument(data: data)?.page(at: 0)?.thumbnail(of: CGSize(width: 1000, height: 1400), for: .mediaBox)
                            readPDF(data)
                        }
                    }
                    catch { message = fileError }
                case .failure: message = fileError
                }
            }
            .sheet(isPresented: $showScanner) {
                InBodyDocumentScanner { result in
                    showScanner = false
                    guard let result else { return }
                    switch result {
                    case .success(let pages):
                        previewImage = pages.first.flatMap(makePreview)
                        readImages(pages, source: .camera)
                    case .failure:
                        message = String(localized: "Could not read the report. Try another image or enter values directly.")
                    }
                }
            }
            .sheet(isPresented: $showPreview) {
                NavigationStack {
                    if let previewImage {
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: previewImage).resizable().scaledToFit()
                                .frame(width: 650)
                                .accessibilityLabel("Selected report preview")
                        }
                        .englishNavigationTitle("Report Preview")
                        .toolbar { Button("Done") { showPreview = false } }
                    }
                }
            }
            .onChange(of: photo) { _, item in
                guard let item, !busy else { return }
                busy = true
                Task {
                    do {
                        guard let data = try await item.loadTransferable(type: Data.self) else { throw InBodyInputError.empty }
                        guard data.count <= InBodyReportRecognizer.maxBytes else { throw InBodyReportRecognizer.RecognitionError.exceedsLimit }
                        previewImage = makePreview(data)
                        readImages([data], source: .photo)
                    } catch {
                        message = String(localized: "Could not read the photo. Choose another photo or enter values directly.")
                        busy = false
                    }
                }
            }
        }
    }

    private var title: String {
        switch stage {
        case .choose: "Add Body Record"
        case .review: "Review Measurements"
        case .history: "Past Records"
        case .csvReview: "Review CSV Records"
        case .destination: "Save To"
        }
    }
    private var previousStage: Stage {
        if stage == .destination { return source == .csv ? .csvReview : reports.count < 2 ? .review : .history }
        return stage == .history ? .review : .choose
    }
    private var fileError: String {
        fileKind == .csv ? String(localized: "Could not open the CSV. Choose another file.") : String(localized: "Could not open the PDF. Choose another file.")
    }

    private var choiceContent: some View {
        Section {
            sourceButton("Scan Report", icon: "camera.viewfinder") {
                guard VNDocumentCameraViewController.isSupported else {
                    message = String(localized: "Camera is not available")
                    return
                }
                message = nil
                showScanner = true
            }
                .accessibilityIdentifier("inbody-import-camera")
            sourceButton("Choose Photo", icon: "photo.on.rectangle") {
                message = nil
                photo = nil
                showPhotos = true
            }.accessibilityIdentifier("inbody-import-photo")
            sourceButton("Import PDF", icon: "doc") {
                message = nil
                fileKind = .pdf
                showFiles = true
            }
                .accessibilityIdentifier("inbody-import-pdf")
            sourceButton("Import CSV", icon: "tablecells") {
                message = nil
                fileKind = .csv
                showFiles = true
            }
                .accessibilityIdentifier("inbody-import-csv")
            sourceButton("Enter Manually", icon: "square.and.pencil", action: startManual)
                .accessibilityIdentifier("inbody-import-manual")
            if ProcessInfo.processInfo.arguments.contains("--uitest-inbody-import") {
                Button("Load Sample Report") { loadFixture() }
                    .accessibilityIdentifier("inbody-import-fixture")
            }
        } footer: {
            Text("Reports stay on this device. Original files and member details are not saved.")
        }
    }

    private func sourceButton(_ title: LocalizedStringKey, icon: String, action: @escaping @MainActor () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
    }

    private func feedback(_ message: String) -> some View {
        Text(message)
            .font(.footnote)
            .foregroundStyle(DS.Color.caution)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("inbody-import-feedback")
    }

    private var reviewContent: some View {
        Group {
            reviewOverview
            metricSection("Health App Supported", metrics: core.filter { $0 != .skeletalMuscleMass })
            metricSection("DUNE Only", metrics: [.skeletalMuscleMass])
            assessmentSection
            metricSection("Body Composition", metrics: composition)
            metricSection("Obesity and Metabolism", metrics: metabolism)
            metricSection("Weight Control", metrics: control)
            Section("Report Profile") {
                if !draft.uncertainMetrics.contains(.age) { metricField(.age) }
                Picker("Sex on report", selection: $draft.sex) {
                    Text("Not Recorded").tag(Optional<String>.none)
                    Text("Male").tag(Optional("male"))
                    Text("Female").tag(Optional("female"))
                }
                Text("This does not change your Health profile.")
            }
            Section("Impedance") {
                ForEach([20, 100], id: \.self) { frequency in
                    ForEach(InBodyRegion.allCases, id: \.self) { region in
                        let key = InBodyMeasurement.impedanceKey(frequency: frequency, region: region)
                        LabeledContent {
                            TextField("—", text: Binding(get: { draft.impedance[key].map { String($0) } ?? "" }, set: { draft.impedance[key] = parseNumber($0) }))
                                .keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                                .accessibilityLabel("\(frequency) kHz · \(region.label)")
                        } label: {
                            Text("\(frequency) kHz · \(region.label)")
                        }
                    }
                }
            }
            Section("Exercise Calories · 30 min") {
                ForEach(InBodyMeasurement.exercises, id: \.self) { exercise in
                    TextField(InBodyExerciseLabel.label(exercise), text: Binding(get: { draft.exerciseCalories[exercise].map { String($0) } ?? "" }, set: { draft.exerciseCalories[exercise] = Double($0) }))
                        .keyboardType(.decimalPad)
                }
            }
        }
    }

    private var reviewOverview: some View {
        let pending = draft.uncertainMetrics.sorted { $0.rawValue < $1.rawValue }
        return Section {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.md) {
                    if let previewImage, !comparingReport {
                        Button { comparingReport = true } label: {
                            HStack(spacing: DS.Spacing.md) {
                                Image(uiImage: previewImage)
                                    .resizable().scaledToFit().frame(width: 36, height: 50)
                                    .clipShape(RoundedRectangle(cornerRadius: DS.Spacing.xs))
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    Text(draft.deviceModel ?? source.label).font(.headline).foregroundStyle(.primary)
                                    Text("Compare Report").font(.subheadline).foregroundStyle(theme.accentColor)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.left.and.arrow.down.right")
                                    .foregroundStyle(theme.accentColor)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("inbody-compare-thumbnail")
                        Divider()
                    }
                    DatePicker(selection: $date, in: ...Date(), displayedComponents: [.date, .hourAndMinute]) {
                        Text("Measurement Date").font(.subheadline.weight(.medium))
                    }
                    if !dateConfirmed {
                        Label("Confirm the measurement date from your report.", systemImage: "calendar.badge.exclamationmark")
                            .font(.subheadline).foregroundStyle(DS.Color.caution)
                        Button("Confirm Date") {
                            dateConfirmed = true
                            message = nil
                        }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("inbody-confirm-date")
                    }
                    reviewStatusNotice
                    if !pending.isEmpty {
                        Divider()
                        HStack(spacing: DS.Spacing.sm) {
                            Text("Needs Review").font(DS.Typography.sectionTitle)
                            Text(pending.count.formatted())
                                .font(.subheadline.bold()).monospacedDigit()
                                .foregroundStyle(theme.accentColor)
                                .padding(.horizontal, DS.Spacing.sm).padding(.vertical, DS.Spacing.xxs)
                                .background(theme.accentColor.opacity(DS.Opacity.medium), in: Capsule())
                                .contentTransition(.numericText())
                        }
                        Text("Tap a number to correct it against the report.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        ForEach(pending, id: \.self) { metric in
                            if metric != pending.first { Divider() }
                            reviewRow(metric)
                        }
                    }
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var reviewStatusNotice: some View {
        switch reviewStatus {
        case .supplement:
            Text("Missing grades will be added to your existing record. Saved values and grades stay unchanged.")
                .accessibilityIdentifier("inbody-import-supplement")
        case .alreadySaved:
            Text("These records are already saved.").foregroundStyle(.secondary)
        case .conflict:
            Text("A record already exists at this time. Check the measurement date and values.").foregroundStyle(DS.Color.caution)
        case .newRecord: EmptyView()
        }
    }

    private func reviewRow(_ metric: InBodyMetric) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(metric.label).font(.subheadline.weight(.medium))
            ViewThatFits(in: .horizontal) {
                HStack(spacing: DS.Spacing.sm) {
                    measurementInput(metric, needsReview: true)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    reviewActions(metric).fixedSize(horizontal: true, vertical: false)
                }
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    measurementInput(metric, needsReview: true)
                    reviewActions(metric)
                }
            }
        }
    }

    private func reviewActions(_ metric: InBodyMetric) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Button {
                fieldText[metric] = ""
                draft.uncertainMetrics.remove(metric)
            } label: {
                Text("Exclude Value").font(.subheadline).foregroundStyle(.secondary)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("inbody-exclude-\(metric.rawValue)")
            Button { draft.uncertainMetrics.remove(metric) } label: {
                Label("Confirm Value", systemImage: "checkmark")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, DS.Spacing.md)
                    .frame(minHeight: 44)
                    .background(theme.accentColor.opacity(DS.Opacity.medium), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("inbody-confirm-\(metric.rawValue)")
            .disabled(!(fieldText[metric].flatMap(parseNumber).map { metric.accepts($0) } ?? false))
        }
    }

    @ViewBuilder
    private func metricSection(_ title: LocalizedStringKey, metrics: [InBodyMetric]) -> some View {
        let visible = metrics.filter { !draft.uncertainMetrics.contains($0) }
        if !visible.isEmpty {
            Section(title) { ForEach(visible, id: \.self) { metric in metricField(metric) } }
        }
    }

    private func metricField(_ metric: InBodyMetric) -> some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text(metric.label)
                if let range = draft.ranges[metric] {
                    Text("Reference: \(range.lower.formatted())–\(range.upper.formatted()) \(metric.unit)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            measurementInput(metric, needsReview: false)
        }
    }

    private func measurementInput(_ metric: InBodyMetric, needsReview: Bool) -> some View {
        let focused = editingMetric == metric
        return HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.xs) {
            TextField("—", text: Binding(get: { fieldText[metric] ?? "" }, set: { fieldText[metric] = $0 }))
                .multilineTextAlignment(needsReview ? .leading : .trailing)
                .keyboardType(.numbersAndPunctuation)
                .textFieldStyle(.plain)
                .font(needsReview ? DS.Typography.cardScore : .body.weight(.semibold))
                .monospacedDigit()
                .minimumScaleFactor(0.7)
                .frame(minWidth: needsReview ? 60 : 44, maxWidth: needsReview ? 100 : 104, minHeight: 44)
                .focused($editingMetric, equals: metric)
                .accessibilityLabel(metric.label)
                .accessibilityIdentifier("inbody-\(needsReview ? "review" : "metric")-\(metric.rawValue)")
            if !metric.unit.isEmpty {
                Text(metric.unit).font(.subheadline).foregroundStyle(.secondary)
            }
            if needsReview {
                Image(systemName: "pencil").font(.subheadline).foregroundStyle(theme.accentColor)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottom) {
            if needsReview || focused {
                Capsule().fill(theme.accentColor.opacity(focused ? 1 : DS.Opacity.strong))
                    .frame(height: focused ? 2 : 1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { editingMetric = metric }
    }

    private var assessmentSection: some View {
        Section {
            StandardCard {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Report Assessment").font(DS.Typography.sectionTitle)
                    assessmentRow(.bodyMassIndex, grade: $draft.bmiGrade)
                    assessmentRow(.bodyFatPercentage, grade: $draft.bodyFatGrade)
                    Divider()
                    Text("Regional Grades").font(DS.Typography.sectionTitle)
                        .padding(.vertical, DS.Spacing.sm)
                    if !dynamicType.isAccessibilitySize {
                        HStack(spacing: DS.Spacing.xs) {
                            Color.clear.frame(width: 74, height: 1)
                            Text("Muscle").frame(maxWidth: .infinity)
                            Text(String(localized: "Regional body fat", defaultValue: "Body Fat")).frame(maxWidth: .infinity)
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    ForEach([InBodyRegion.leftArm, .rightArm, .trunk, .leftLeg, .rightLeg], id: \.self) { region in
                        regionRow(region)
                        if region != .rightLeg { Divider() }
                    }
                }
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    private func assessmentRow(_ metric: InBodyMetric, grade: Binding<InBodyGrade?>) -> some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        return layout {
            Text(metric.label).font(.subheadline.weight(.medium))
            if let value = fieldText[metric], !value.isEmpty, !draft.uncertainMetrics.contains(metric) {
                Text("\(value) \(metric.unit)").font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            if !dynamicType.isAccessibilitySize { Spacer(minLength: DS.Spacing.xs) }
            gradeMenu(metric.label, id: metric.rawValue, grade: grade, fat: true)
        }
    }

    private func regionRow(_ region: InBodyRegion) -> some View {
        let layout = dynamicType.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.xs))
        return layout {
            Text(region.label).font(.subheadline.weight(.medium))
                .frame(width: dynamicType.isAccessibilitySize ? nil : 74, alignment: .leading)
            ForEach([false, true], id: \.self) { fat in
                let category = fat ? String(localized: "Regional body fat", defaultValue: "Body Fat") : String(localized: "Muscle")
                let grades = fat ? $draft.fatGrades : $draft.muscleGrades
                HStack {
                    if dynamicType.isAccessibilitySize { Text(category).font(.subheadline) }
                    gradeMenu("\(category) \(region.label)", id: "\(fat ? "fat" : "muscle")-\(region.rawValue)",
                              grade: Binding(get: { grades.wrappedValue[region] }, set: { grades.wrappedValue[region] = $0 }), fat: fat)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func gradeMenu(_ title: String, id: String, grade: Binding<InBodyGrade?>, fat: Bool) -> some View {
        let selected = grade.wrappedValue
        let color: Color = switch selected {
        case .below: DS.Color.desertDusk
        case .standard: DS.Color.activityWater
        case .above: fat ? DS.Color.rhr : DS.Color.body
        case nil: .secondary
        }
        return Menu {
            Picker(title, selection: grade) {
                Text("Not Recorded").tag(Optional<InBodyGrade>.none)
                ForEach(InBodyGrade.allCases, id: \.self) { value in
                    Text(value.label).tag(Optional(value))
                }
            }
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(selected?.label ?? String(localized: "Not Recorded"))
                    .font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, DS.Spacing.sm)
            .frame(minHeight: 44)
            .background(color.opacity(DS.Opacity.light), in: RoundedRectangle(cornerRadius: DS.Radius.sm))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(selected?.label ?? String(localized: "Not Recorded"))
        .accessibilityIdentifier("inbody-grade-\(id)")
    }

    private var historyContent: some View {
        Section {
            Text("Past records include only the measurement date, weight, skeletal muscle mass, and body fat percentage.")
            ForEach(reports.indices, id: \.self) { index in
                let report = reports[index]
                if index == 0 { Label("Current Measurement", systemImage: "checkmark.circle.fill") }
                else if let date = report.date {
                    let duplicate = records.contains { Calendar.current.isDate($0.date, equalTo: date, toGranularity: .minute) }
                    Button {
                        if selectedHistory.contains(index) { selectedHistory.remove(index) }
                        else { selectedHistory.insert(index) }
                    } label: {
                        HStack(spacing: DS.Spacing.md) {
                            Image(systemName: selectedHistory.contains(index) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(DS.Color.body)
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                Text(date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.primary)
                                HStack(spacing: DS.Spacing.sm) {
                                    ForEach([InBodyMetric.weight, .skeletalMuscleMass, .bodyFatPercentage], id: \.self) { metric in
                                        if let value = report.values[metric] {
                                            Text("\(value.formatted()) \(metric.unit)")
                                                .font(.caption).foregroundStyle(.secondary)
                                                .accessibilityLabel(Text(verbatim: "\(metric.label): \(value.formatted()) \(metric.unit)"))
                                        }
                                    }
                                }
                                if duplicate { Text("Already Saved").font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedHistory.contains(index) ? .isSelected : [])
                    .disabled(duplicate || date >= self.date)
                    .accessibilityIdentifier("inbody-history-toggle-\(index)")
                }
            }
        }
    }
    private var reviewStatus: InBodyImportStore.ReviewStatus {
        var reviewed = draft
        reviewed.date = date
        reviewed.values = fieldText.compactMapValues(parseNumber)
        return InBodyImportStore.reviewStatus(for: reviewed, records: records, context: context)
    }

    private var hasNewRecords: Bool { reviewStatus == .newRecord || !selectedHistory.isEmpty }

    private var csvSelection: [InBodyMeasurement] {
        selectedCSV.sorted().compactMap { reports.indices.contains($0) ? reports[$0] : nil }
    }

    private var csvTargets: [Int: InBodyImportStore.CSVTarget] {
        Dictionary(uniqueKeysWithValues: zip(selectedCSV.sorted(), InBodyImportStore.csvTargets(for: csvSelection, records: records)))
    }

    private var csvReviewContent: some View {
        let targets = csvTargets
        return Group {
            Section {
                LabeledContent("CSV Measurements", value: reports.count.formatted())
                    .accessibilityIdentifier("inbody-csv-total")
                LabeledContent("Selected Records", value: selectedCSV.count.formatted())
                    .accessibilityIdentifier("inbody-csv-selected")
                Button(selectedCSV.count == reports.count ? "Deselect All" : "Select All") {
                    selectedCSV = selectedCSV.count == reports.count ? [] : Set(reports.indices)
                }
            } footer: {
                Text("CSV values replace matching records. Fields missing from the file are kept.")
            }
            Section("Measurement Date") {
                ForEach(reports.indices, id: \.self) { index in
                    let report = reports[index]
                    Button {
                        if selectedCSV.contains(index) { selectedCSV.remove(index) }
                        else { selectedCSV.insert(index) }
                    } label: {
                        HStack(spacing: DS.Spacing.md) {
                            Image(systemName: selectedCSV.contains(index) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(DS.Color.body)
                            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                if let date = report.date { Text(date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.primary) }
                                HStack(spacing: DS.Spacing.sm) {
                                    ForEach([InBodyMetric.weight, .skeletalMuscleMass, .bodyFatPercentage], id: \.self) { metric in
                                        if let value = report[metric] { Text("\(value.formatted()) \(metric.unit)").font(.caption).foregroundStyle(.secondary) }
                                    }
                                }
                                if let target = targets[index] {
                                    switch target {
                                    case .replace: Text("Overwrite Existing Record").font(.caption).foregroundStyle(DS.Color.caution)
                                    case .conflict: Text("Conflicting Record").font(.caption).foregroundStyle(DS.Color.caution)
                                    case .newRecord: EmptyView()
                                    }
                                }
                            }
                            Spacer()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selectedCSV.contains(index) ? .isSelected : [])
                    .accessibilityIdentifier("inbody-csv-row-\(index)")
                }
            }
        }
    }

    private var csvDestinationContent: some View {
        let targets = csvTargets.values
        let newCount = targets.filter { if case .newRecord = $0 { true } else { false } }.count
        let replaceCount = targets.filter { if case .replace = $0 { true } else { false } }.count
        let conflictCount = targets.count - newCount - replaceCount
        return Group {
            Section("DUNE") {
                LabeledContent("Records to Save", value: newCount.formatted()).accessibilityIdentifier("inbody-save-count")
                LabeledContent("Records to Overwrite", value: replaceCount.formatted()).accessibilityIdentifier("inbody-csv-overwrite-count")
                if conflictCount > 0 { LabeledContent("Conflicting Records", value: conflictCount.formatted()) }
                Text("CSV values replace matching records. Fields missing from the file are kept.")
            }
            Section("Health App") {
                Toggle("Save supported values to Health App", isOn: $syncToHealth)
                Text("Only values with write permission are saved to Health App.")
            }
        }
    }

    private var destinationContent: some View {
        Group {
            if source == .csv { csvDestinationContent }
            else {
            Section("DUNE") {
                if hasNewRecords {
                    LabeledContent("Records to Save", value: ((reviewStatus == .newRecord ? 1 : 0) + selectedHistory.count).formatted())
                        .accessibilityIdentifier("inbody-save-count")
                }
                if reviewStatus == .supplement {
                    Text("Missing grades will be added to your existing record. Saved values and grades stay unchanged.")
                    Text("Adding grades does not change Health App data or sync status.")
                } else {
                    Text("All reviewed values are saved in DUNE.")
                }
            }
            if hasNewRecords {
                Section("Health App") {
                    Toggle("Save supported values to Health App", isOn: $syncToHealth)
                    Text("Only values with write permission are saved to Health App.")
                    ForEach(core.filter { metric in
                        metric != .skeletalMuscleMass && ((reviewStatus == .newRecord && draft.values[metric] != nil) || selectedHistory.contains { reports[$0].values[metric] != nil })
                    }, id: \.self) { metric in
                        Text(metric.label)
                    }
                }
                Section("DUNE Only") { Text(InBodyMetric.skeletalMuscleMass.label) }
            }
            }
        }
    }
    private var actionBar: some View {
        VStack(spacing: DS.Spacing.sm) {
            if let message { feedback(message) }
            Button {
                switch stage {
                case .choose: break
                case .review:
                    guard validateDraft() else { return }
                    stage = reports.dropFirst().contains(where: { $0.isHistorical && $0.isValid() }) ? .history : .destination
                case .history: stage = .destination
                case .csvReview:
                    guard !csvSelection.isEmpty else { return }
                    stage = .destination
                case .destination: save()
                }
            } label: {
                Group {
                    if stage == .destination && source == .csv { Text("Save Records") }
                    else if stage == .destination && reviewStatus == .supplement {
                        if hasNewRecords { Text("Save Records and Add Grades") }
                        else { Text("Add Missing Grades") }
                    }
                    else if stage == .destination { Text("Save Record") }
                    else { Text("Continue") }
                }
                .font(.headline)
                .foregroundStyle(theme.prominentButtonForegroundColor(for: colorScheme))
                .frame(maxWidth: .infinity)
                .padding(.vertical, DS.Spacing.sm)
            }
            .buttonStyle(.borderedProminent)
            .disabled(busy || (stage == .csvReview && selectedCSV.isEmpty))
            .accessibilityIdentifier(stage == .destination ? "inbody-review-save" : "inbody-review-continue")
        }
        .padding(DS.Spacing.lg)
        // Keep the action area in the normal stack layout. A dynamically changing
        // safe-area bar on a sheet's Form can repeatedly invalidate UIKit scroll pockets.
        .background { DS.Color.cardBackground.ignoresSafeArea(edges: .bottom) }
    }

    private func startManual() {
        source = .manual; reports = []; draft = InBodyMeasurement(date: nil); date = Date(); dateConfirmed = true; previewImage = nil; fieldText = [:]; stage = .review; message = nil
    }
    private func makePreview(_ data: Data) -> UIImage? {
        InBodyReportRecognizer.thumbnail(from: data, maxEdge: 1400).map { UIImage(cgImage: $0) }
    }
    private func readImages(_ images: [Data], source: InBodyImportSource) {
        busy = true; message = nil
        Task {
            do { let found = try await InBodyReportRecognizer().recognize(images: images); accept(found, source: source) }
            catch { message = String(localized: "Could not read the report. Try another image or enter values directly.") }
            busy = false
        }
    }
    private func readPDF(_ data: Data) {
        busy = true; message = nil
        Task {
            do { let found = try await InBodyReportRecognizer().recognizePDF(data: data); accept(found, source: .pdf) }
            catch { message = String(localized: "Could not read the PDF. Try another file or enter values directly.") }
            busy = false
        }
    }
    private func readCSV(_ data: Data) {
        busy = true; message = nil; previewImage = nil
        Task {
            do {
                let found = try await Task.detached(priority: .userInitiated) { try InBodyCSVParser().parse(data) }.value
                source = .csv
                reports = found
                selectedCSV = Set(found.indices)
                stage = .csvReview
            } catch {
                message = String(localized: "Could not read the InBody CSV. Check the file format and measurements.")
            }
            busy = false
        }
    }
    private func accept(_ found: [InBodyMeasurement], source: InBodyImportSource) {
        guard let first = found.first else { message = String(localized: "No measurements were found. Enter values directly or try another report."); return }
        guard found.filter({ !$0.isHistorical }).count <= 1 else {
            message = String(localized: "Import one report at a time.")
            return
        }
        self.source = source
        comparingReport = false
        reports = [first] + found.dropFirst().filter { $0.isHistorical && $0.isValid() }
        selectedHistory = []; draft = first
        date = first.date ?? Date()
        dateConfirmed = first.date != nil && first.uncertainDate != true
        fieldText = first.values.mapValues { $0.formatted(.number.grouping(.never)) }
        stage = .review
    }
    private func validateDraft() -> Bool {
        guard dateConfirmed else { message = String(localized: "Confirm the measurement date from your report."); return false }
        draft.date = date
        draft.uncertainDate = nil
        draft.values = [:]
        for (metric, text) in fieldText where !text.trimmingCharacters(in: .whitespaces).isEmpty {
            guard let value = parseNumber(text), metric.accepts(value) else {
                message = String(localized: "Check values outside the expected range."); return false
            }
            draft.values[metric] = value
        }
        guard draft.values.keys.contains(where: { $0 != .age }) else {
            message = String(localized: "Enter at least one measurement."); return false
        }
        guard draft.isValid() else {
            message = String(localized: "Check the measurement date and any unclear values."); return false
        }
        switch InBodyImportStore.reviewStatus(for: draft, records: records, context: context) {
        case .newRecord, .supplement: break
        case .alreadySaved:
            message = String(localized: "These records are already saved."); return false
        case .conflict:
            message = String(localized: "A record already exists at this time. Check the measurement date and values."); return false
        }
        message = nil; return true
    }
    private func parseNumber(_ input: String) -> Double? {
        let text = input.trimmingCharacters(in: .whitespaces)
        if let value = Double(text) { return value }
        if let value = Double(text.replacingOccurrences(of: ",", with: ".")) { return value }
        return Double(text.replacingOccurrences(of: ",", with: ""))
    }
    private func save() {
        let chosen: [InBodyMeasurement]
        if source == .csv {
            chosen = csvSelection
            guard !chosen.isEmpty else { stage = .csvReview; return }
        } else {
            guard validateDraft() else { stage = .review; return }
            chosen = [draft] + selectedHistory.sorted().compactMap { reports.indices.contains($0) ? reports[$0] : nil }
        }
        busy = true
        Task {
            do {
                let result = try await InBodyImportStore.save(measurements: chosen, source: source, syncToHealthKit: syncToHealth, context: context)
                if result.savedCount + result.updatedCount + result.overwrittenCount > 0 { onSaved(result); dismiss() }
                else { message = source == .csv ? String(localized: "No CSV records were saved. Check the selected dates.") : String(localized: "These records are already saved.") }
            } catch { message = String(localized: "Could not save the record. Check the values and try again.") }
            busy = false
        }
    }
    private func loadFixture() {
        if ProcessInfo.processInfo.arguments.contains("--uitest-inbody-exam-date") {
            let boxes: [InBodyReportParser.Box] = [
                .init(text: "검사일시", bounds: CGRect(x: 0.45, y: 0.93, width: 0.10, height: 0.01)),
                .init(text: "2024.12.25.15:44", bounds: CGRect(x: 0.45, y: 0.91, width: 0.15, height: 0.01), confidence: 0.5),
                .init(text: "체중 70.0", bounds: CGRect(x: 0.30, y: 0.80, width: 0.15, height: 0.01)),
                .init(text: "단백질 10.8 (9.2~12.4)", bounds: CGRect(x: 0.30, y: 0.78, width: 0.25, height: 0.01)),
                .init(text: "체지방량 16.4 (8.0~15.0)", bounds: CGRect(x: 0.30, y: 0.76, width: 0.25, height: 0.01))
            ]
            accept(InBodyReportParser().parse(boxes: boxes), source: .photo)
            return
        }
        var sample = InBodyMeasurement(date: nil)
        sample.date = Calendar.current.date(byAdding: .day, value: -1, to: Date())
        sample.values = [.weight: 70.2, .skeletalMuscleMass: 32.1, .bodyFatPercentage: 17.8, .leanBodyMass: 57.7, .bodyMassIndex: 23.2, .bodyFatMass: 12.5, .score: 82]
        sample.muscleGrades = [.rightArm: .below, .leftArm: .above, .trunk: .standard, .rightLeg: .standard, .leftLeg: .standard]
        sample.fatGrades = [.rightArm: .below, .leftArm: .standard, .trunk: .above, .rightLeg: .standard, .leftLeg: .standard]
        if ProcessInfo.processInfo.arguments.contains("--uitest-inbody-correction") {
            sample.deviceModel = "InBody270"
            sample[.bodyMassIndex] = 10
            sample.uncertainMetrics = [.bodyMassIndex, .score]
            sample.bmiGrade = nil
            sample.bodyFatGrade = .above
            sample.muscleGrades[.leftArm] = nil
            previewImage = sampleReportPreview()
            accept([sample], source: .photo)
            return
        }
        if ProcessInfo.processInfo.arguments.contains("--uitest-inbody-reimport") {
            sample.date = Date(timeIntervalSince1970: 1_700_000_000)
            sample.bmiGrade = .standard
            sample.bodyFatGrade = .standard
            if records.isEmpty {
                sample.bmiGrade = nil
                sample.bodyFatGrade = nil
                sample.muscleGrades = [:]
                sample.fatGrades = [:]
            }
            accept([sample], source: .photo)
            return
        }
        var older = InBodyMeasurement(date: Calendar.current.date(byAdding: .day, value: -45, to: Date()))
        older.values = [.weight: 71.4, .skeletalMuscleMass: 31.5, .bodyFatPercentage: 19.1]
        older.isHistorical = true
        accept([sample, older], source: .photo)
    }

    private func sampleReportPreview() -> UIImage {
        let bounds = CGRect(x: 0, y: 0, width: 490, height: 620)
        return UIGraphicsImageRenderer(bounds: bounds).image { renderer in
            UIColor.white.setFill()
            renderer.fill(bounds)
            let lines = ["InBody   /   SAMPLE", "BMI                 24.7 kg/m²", "Body Fat            17.8 %",
                         "Weight              70.2 kg", "Muscle Mass         32.1 kg", "Left Arm            Standard",
                         "Right Arm           Below", "Trunk               Standard", "Left Leg            Standard",
                         "Right Leg           Standard"]
            for (index, line) in lines.enumerated() {
                let y = CGFloat(index) * 56 + 22
                (line as NSString).draw(at: CGPoint(x: 24, y: y), withAttributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: index == 0 ? 24 : 20, weight: .semibold),
                    .foregroundColor: index == 0 ? UIColor.systemRed : UIColor.black
                ])
                UIColor.lightGray.setFill()
                renderer.fill(CGRect(x: 24, y: y + 40, width: 442, height: 1))
            }
        }
    }
}

/// Keep the report in view while the form scrolls or the keyboard is open.
private struct InBodyComparisonImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ReportScrollView {
        ReportScrollView(image: image)
    }

    func updateUIView(_ uiView: ReportScrollView, context: Context) {}

    final class ReportScrollView: UIScrollView, UIScrollViewDelegate {
        private let page: UIImageView
        private var fittedWidth: CGFloat = 0

        init(image: UIImage) {
            page = UIImageView(image: image)
            super.init(frame: .zero)
            addSubview(page)
            delegate = self
            contentInsetAdjustmentBehavior = .never
            page.isAccessibilityElement = true
            page.accessibilityIdentifier = "inbody-report-comparison"
            page.accessibilityLabel = String(localized: "Selected report preview")
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.width > 0, bounds.width != fittedWidth, page.bounds.width > 0 else { return }
            fittedWidth = bounds.width
            let fit = bounds.width / page.bounds.width
            maximumZoomScale = max(4, fit * 5)
            minimumZoomScale = fit
            zoomScale = fit
            contentSize = page.frame.size
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? { page }
    }
}

private enum InBodyInputError: Error { case empty }

private struct InBodyDocumentScanner: UIViewControllerRepresentable {
    let completion: (Result<[Data], Error>?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }
    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let controller = VNDocumentCameraViewController()
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    @MainActor final class Coordinator: NSObject, @preconcurrency VNDocumentCameraViewControllerDelegate {
        let completion: (Result<[Data], Error>?) -> Void
        init(completion: @escaping (Result<[Data], Error>?) -> Void) { self.completion = completion }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            guard scan.pageCount <= InBodyReportRecognizer.maxPages else {
                completion(.failure(InBodyReportRecognizer.RecognitionError.exceedsLimit)); return
            }
            var pages: [Data] = []
            var totalBytes = 0
            for index in 0..<scan.pageCount {
                guard let data = autoreleasepool(invoking: { scan.imageOfPage(at: index).jpegData(compressionQuality: 0.9) }),
                      data.count <= InBodyReportRecognizer.maxBytes,
                      totalBytes + data.count <= InBodyReportRecognizer.maxBatchBytes
                else { completion(.failure(InBodyReportRecognizer.RecognitionError.exceedsLimit)); return }
                totalBytes += data.count
                pages.append(data)
            }
            completion(.success(pages))
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { completion(nil) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { completion(.failure(error)) }
    }
}
