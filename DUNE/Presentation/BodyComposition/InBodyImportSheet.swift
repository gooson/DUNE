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
                Form {
                    if let previewImage, stage == .choose || stage == .review {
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
                        Button("Report Preview") { showPreview = true }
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
            Section("Measurement Date") {
                DatePicker("Date & Time", selection: $date, in: ...Date(), displayedComponents: [.date, .hourAndMinute])
                if !dateConfirmed {
                    Text("Confirm the measurement date from your report.").foregroundStyle(DS.Color.caution)
                    Button("Confirm Date") { dateConfirmed = true }
                }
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
            if !draft.uncertainMetrics.isEmpty {
                Section("Needs Review") {
                    Text("Check unclear values against your report, or leave them empty.")
                    ForEach(draft.uncertainMetrics.sorted(by: { $0.rawValue < $1.rawValue }), id: \.self) { metric in
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            HStack {
                                Text(metric.label)
                                Spacer()
                                Text(fieldText[metric] ?? "—")
                                Text(metric.unit).foregroundStyle(.secondary)
                            }
                            HStack {
                                Button("Exclude Value") {
                                    fieldText[metric] = ""
                                    draft.uncertainMetrics.remove(metric)
                                }
                                Spacer()
                                Button("Confirm Value") { draft.uncertainMetrics.remove(metric) }
                                    .disabled(!(fieldText[metric].flatMap(parseNumber).map { metric.accepts($0) } ?? false))
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            metricSection("Health App Supported", metrics: core.filter { $0 != .skeletalMuscleMass })
            metricSection("DUNE Only", metrics: [.skeletalMuscleMass])
            metricSection("Body Composition", metrics: composition)
            metricSection("Obesity and Metabolism", metrics: metabolism)
            metricSection("Weight Control", metrics: control)
            Section("Report Profile") {
                metricField(.age)
                Picker("Sex on report", selection: $draft.sex) {
                    Text("Not Recorded").tag(Optional<String>.none)
                    Text("Male").tag(Optional("male"))
                    Text("Female").tag(Optional("female"))
                }
                Text("This does not change your Health profile.")
            }
            Section("Regional Grades") {
                gradePicker("BMI Grade", grade: $draft.bmiGrade)
                gradePicker("Body Fat Grade", grade: $draft.bodyFatGrade)
                gradeFields("Muscle", grades: $draft.muscleGrades)
                gradeFields("Body Fat", grades: $draft.fatGrades)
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

    private func metricSection(_ title: LocalizedStringKey, metrics: [InBodyMetric]) -> some View {
        Section(title) { ForEach(metrics, id: \.self) { metric in metricField(metric) } }
    }
    private func metricField(_ metric: InBodyMetric) -> some View {
        HStack {
            VStack(alignment: .leading) {
                Text(metric.label)
                if let range = draft.ranges[metric] {
                    Text("Reference: \(range.lower.formatted())–\(range.upper.formatted()) \(metric.unit)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            TextField("—", text: Binding(get: { fieldText[metric] ?? "" }, set: { fieldText[metric] = $0; draft.uncertainMetrics.remove(metric) }))
                .multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation)
                .frame(maxWidth: 90)
                .accessibilityLabel(metric.label)
                .accessibilityIdentifier("inbody-metric-\(metric.rawValue)")
            Text(metric.unit).foregroundStyle(.secondary)
        }
    }
    private func gradePicker(_ title: LocalizedStringKey, grade: Binding<InBodyGrade?>) -> some View {
        Picker(title, selection: grade) {
            Text("Not Recorded").tag(Optional<InBodyGrade>.none)
            Text("Below").tag(Optional(InBodyGrade.below))
            Text("Standard").tag(Optional(InBodyGrade.standard))
            Text("Above").tag(Optional(InBodyGrade.above))
        }
    }
    private func gradeFields(_ title: LocalizedStringKey, grades: Binding<[InBodyRegion: InBodyGrade]>) -> some View {
        ForEach(InBodyRegion.allCases, id: \.self) { region in
            Picker(selection: Binding(get: { grades.wrappedValue[region] }, set: { grades.wrappedValue[region] = $0 })) {
                Text("Not Recorded").tag(Optional<InBodyGrade>.none)
                Text("Below").tag(Optional(InBodyGrade.below))
                Text("Standard").tag(Optional(InBodyGrade.standard))
                Text("Above").tag(Optional(InBodyGrade.above))
            } label: { HStack { Text(title); Text(region.label) } }
        }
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
        reports = [first] + found.dropFirst().filter { $0.isHistorical && $0.isValid() }
        selectedHistory = []; draft = first
        date = first.date ?? Date(); dateConfirmed = first.date != nil; fieldText = first.values.mapValues { $0.formatted(.number.grouping(.never)) }; stage = .review
    }
    private func validateDraft() -> Bool {
        guard dateConfirmed else { message = String(localized: "Confirm the measurement date from your report."); return false }
        draft.date = date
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
        var sample = InBodyMeasurement(date: nil)
        sample.date = Calendar.current.date(byAdding: .day, value: -1, to: Date())
        sample.values = [.weight: 70.2, .skeletalMuscleMass: 32.1, .bodyFatPercentage: 17.8, .leanBodyMass: 57.7, .bodyMassIndex: 23.2, .bodyFatMass: 12.5, .score: 82]
        sample.muscleGrades = [.rightArm: .below, .leftArm: .above, .trunk: .standard, .rightLeg: .standard, .leftLeg: .standard]
        sample.fatGrades = [.rightArm: .below, .leftArm: .standard, .trunk: .above, .rightLeg: .standard, .leftLeg: .standard]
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
