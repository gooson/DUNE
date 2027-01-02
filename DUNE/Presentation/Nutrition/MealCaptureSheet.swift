#if os(iOS)
import AVFoundation
import PhotosUI
import SwiftUI
import UIKit

enum MealCaptureMode: Sendable {
    case food, label, barcode

    var title: LocalizedStringKey {
        switch self {
        case .food: "Meal Photo"
        case .label: "Nutrition Label"
        case .barcode: "Barcode"
        }
    }
}

enum MealCaptureResult: Sendable {
    case foods([MealPhotoCandidate])
    case label(MealLabelDraft)
    case barcodes([String])
}

/// Only the current meal editor holds the compressed review image. It is never
/// included in a meal record, favorite, catalog entry or HealthKit write.
struct MealCaptureReview {
    let result: MealCaptureResult
    let choices: [UUID: MealItem]
    let previewData: Data
    var opensSingleEditor = false
}

struct MealItemCaptureContext {
    enum Content {
        case candidate(MealPhotoCandidate)
        case label(String)
    }

    let previewData: Data
    let content: Content
}

enum MealCaptureAction: Equatable {
    case library, camera
    #if DEBUG
    case fixture
    #endif
}

/// Hold the first choice until SwiftUI finishes dismissing the source sheet.
struct MealCaptureHandoff {
    private(set) var mode: MealCaptureMode = .food
    private var pending: MealCaptureAction?

    mutating func select(_ action: MealCaptureAction, for mode: MealCaptureMode) {
        guard pending == nil else { return }
        self.mode = mode
        pending = action
    }

    mutating func take() -> MealCaptureAction? {
        defer { pending = nil }
        return pending
    }
}

private enum MealImageSource {
    case photo(PhotosPickerItem)
    case camera(Data)
}

private struct MealImageRequest: Identifiable {
    let id = UUID()
    let source: MealImageSource
}

/// The editor stays mounted while the source, system picker and review take turns.
struct MealCaptureFlow: ViewModifier {
    @Binding var mode: MealCaptureMode?
    let store: MealStore
    let remainingItems: Int
    let onResult: (MealCaptureReview) -> Void

    @State private var handoff = MealCaptureHandoff()
    @State private var action: MealCaptureAction?
    // Retakes replace the same input without presenting another review or retaining the first JPEG.
    @State private var request: MealImageRequest?
    @State private var showReview = false
    @State private var failure: LocalizedStringKey?
    @State private var pendingResult: MealCaptureReview?

    func body(content: Content) -> some View {
        content
            .sheet(item: $mode, onDismiss: {
                failure = nil
                action = handoff.take()
            }) { current in
                MealSourceSheet(mode: current, failure: failure) { choice in
                    handoff.select(choice, for: current)
                    mode = nil
                }
            }
            .modifier(MealMediaPicker(action: $action, mode: handoff.mode) { source in
                request = MealImageRequest(source: source)
                showReview = true
            } onCameraFailure: { message in
                failure = message
                mode = handoff.mode
            })
            .sheet(isPresented: $showReview, onDismiss: {
                request = nil
                if let pendingResult {
                    self.pendingResult = nil
                    onResult(pendingResult)
                }
            }) {
                MealCaptureSheet(mode: handoff.mode, store: store, remainingItems: remainingItems, request: $request) {
                    pendingResult = $0
                }
            }
    }
}

private struct MealMediaPicker: ViewModifier {
    @Binding var action: MealCaptureAction?
    let mode: MealCaptureMode
    let onImage: (MealImageSource) -> Void
    let onCameraFailure: (LocalizedStringKey) -> Void
    @State private var pickerItem: PhotosPickerItem?
    @State private var showLibrary = false
    @State private var showCamera = false
    @State private var cameraData: Data?

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $showLibrary, selection: $pickerItem, matching: .images)
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                pickerItem = nil
                onImage(.photo(item))
            }
            .fullScreenCover(isPresented: $showCamera, onDismiss: {
                if let cameraData {
                    self.cameraData = nil
                    onImage(.camera(cameraData))
                }
            }) {
                MealCameraPicker { data in
                    cameraData = data
                    showCamera = false
                }
                .ignoresSafeArea()
            }
            .task(id: action) {
                guard let action else { return }
                switch action {
                case .library:
                    showLibrary = true
                case .camera:
                    await prepareCamera()
                #if DEBUG
                case .fixture:
                    onImage(.camera(MealCaptureFixture.image(for: mode)))
                #endif
                }
                if !Task.isCancelled { self.action = nil }
            }
    }

    private func prepareCamera() async {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            onCameraFailure("Camera is unavailable. Choose a photo instead.")
            return
        }
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        let granted = status == .notDetermined
            ? await AVCaptureDevice.requestAccess(for: .video)
            : status == .authorized
        guard !Task.isCancelled else { return }
        if granted {
            showCamera = true
        } else {
            onCameraFailure("Camera access is disabled. Choose a photo instead.")
        }
    }
}

private struct MealSourceSheet: View {
    let mode: MealCaptureMode
    let failure: LocalizedStringKey?
    let choose: (MealCaptureAction) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTheme) private var theme
    @State private var height: CGFloat = 196

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                HStack {
                    Text(mode.title)
                        .font(.title3.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("meal-capture-source-title")
                    Spacer()
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.circle)
                        .controlSize(.large)
                        .tint(.primary)
                        .accessibilityIdentifier("meal-capture-cancel")
                }
                if let failure {
                    Text(failure)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("meal-capture-error")
                }
                MealSourceTiles(choose: choose)
                #if DEBUG
                if ProcessInfo.processInfo.arguments.contains("--uitesting"),
                   ProcessInfo.processInfo.arguments.contains("--ui-test-meal-capture") {
                    Button { choose(.fixture) } label: { Text(verbatim: "Use synthetic test photo") }
                        .accessibilityIdentifier("meal-capture-fixture")
                }
                #endif
            }
            .padding(DS.Spacing.lg)
            .padding(.top, DS.Spacing.sm)
            .onGeometryChange(for: CGFloat.self) { $0.size.height.rounded(.up) } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDragIndicator(.visible)
        .presentationDetents([.height(height)])
        .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        .presentationBackground {
            Color(uiColor: .systemBackground).overlay(theme.accentColor.opacity(0.09))
        }
    }
}

private struct MealSourceTiles: View {
    let choose: (MealCaptureAction) -> Void
    @Environment(\.appTheme) private var theme

    var body: some View {
        HStack(spacing: DS.Spacing.md) {
            tile("Choose Photo", icon: "photo.on.rectangle", action: .library)
                .accessibilityIdentifier("meal-capture-photo")
            tile("Take Photo", icon: "camera", action: .camera)
                .accessibilityIdentifier("meal-capture-camera")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ title: LocalizedStringKey, icon: String, action: MealCaptureAction) -> some View {
        Button { choose(action) } label: {
            VStack(spacing: DS.Spacing.sm) {
                Image(systemName: icon)
                    .symbolVariant(.fill)
                    .symbolRenderingMode(.hierarchical)
                    .font(.largeTitle)
                    .foregroundStyle(theme.accentColor)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(DS.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 104, maxHeight: .infinity)
            .background(theme.accentColor.opacity(0.15), in: RoundedRectangle(cornerRadius: DS.Radius.xl))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct MealCaptureSheet: View {
    let mode: MealCaptureMode
    private let store: MealStore
    private let remainingItems: Int
    private let recognizer: any MealRecognizing
    let onResult: (MealCaptureReview) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var action: MealCaptureAction?
    @Binding private var request: MealImageRequest?
    @State private var preview: UIImage?
    @State private var previewData: Data?
    @State private var result: MealCaptureResult?
    @State private var failure: LocalizedStringKey?
    @State private var busy = true
    @State private var suggestions: [UUID: [MealItem]] = [:]
    @State private var expanded = Set<UUID>()
    @State private var choices: [UUID: MealItem] = [:]
    @State private var excluded = Set<UUID>()

    init(mode: MealCaptureMode, store: MealStore, remainingItems: Int,
         request: Binding<MealImageRequest?>,
         recognizer: any MealRecognizing = MealImageRecognizer(),
         onResult: @escaping (MealCaptureReview) -> Void) {
        _request = request
        self.mode = mode
        self.store = store
        self.remainingItems = remainingItems
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        self.recognizer = arguments.contains("--uitesting") && arguments.contains("--ui-test-meal-capture")
            ? MealCaptureFixture(
                unavailable: arguments.contains("--ui-test-meal-capture-unavailable"),
                unknownBasis: arguments.contains("--ui-test-meal-capture-unknown-basis")
            )
            : recognizer
        #else
        self.recognizer = recognizer
        #endif
        self.onResult = onResult
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.lg) {
                    if let preview {
                        Image(uiImage: preview)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 260)
                            .clipShape(RoundedRectangle(cornerRadius: DS.Radius.lg))
                            .accessibilityLabel("Selected photo")
                    }
                    if busy {
                        ProgressView("Analyzing photo")
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("meal-capture-progress")
                    }
                    if let failure {
                        Text(failure)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("meal-capture-error")
                    }
                    if let result, let previewData {
                        review(result)
                        let selection = selectedResult(result)
                        if case .foods(let foods) = result,
                           foods.count - excluded.count > remainingItems {
                            Text("A meal can have up to 100 foods. Deselect some items to continue.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            guard let selection else { return }
                            onResult(MealCaptureReview(result: selection, choices: choices, previewData: previewData))
                            dismiss()
                        } label: {
                            Text("Review Results").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(selection == nil)
                        .accessibilityIdentifier("meal-capture-review")
                    }
                    MealSourceTiles { action = $0 }
                        .disabled(busy)
                    if failure != nil {
                        Button("Back to meal") { dismiss() }
                            .accessibilityIdentifier("meal-capture-return-search")
                    }
                }
                .padding(DS.Spacing.lg)
            }
            .background { SheetWaveBackground() }
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        request = nil
                        dismiss()
                    }
                        .accessibilityIdentifier("meal-capture-cancel")
                }
            }
        }
        .modifier(MealMediaPicker(action: $action, mode: mode, onImage: begin) { message in
            failure = message
        })
        .task(id: request?.id) {
            if let request { await process(request) }
        }
    }

    private func selectedResult(_ result: MealCaptureResult) -> MealCaptureResult? {
        guard case .foods(let candidates) = result else { return result }
        let included = candidates.filter { !excluded.contains($0.id) }
        guard !included.isEmpty else { return nil }
        if included.count > remainingItems { return nil }
        return .foods(included)
    }

    @ViewBuilder
    private func review(_ result: MealCaptureResult) -> some View {
        switch result {
        case .foods(let candidates):
            Group {
                if candidates.first?.isReceiptItem == true {
                    Text("Select what you ate. Skip options already included in a dish.")
                } else {
                    Text("Confirm each food and portion.")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            ForEach(Array(candidates.enumerated()), id: \.element.id) { index, candidate in
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    inclusionButton(candidate, index: index)
                    if !excluded.contains(candidate.id), let options = suggestions[candidate.id], !options.isEmpty {
                        let isOpen = expanded.contains(candidate.id)
                        Button {
                            if isOpen { expanded.remove(candidate.id) }
                            else { expanded.insert(candidate.id) }
                        } label: {
                            HStack {
                                if let choice = choices[candidate.id] {
                                    Image(systemName: "checkmark.circle.fill")
                                    Text(verbatim: choice.displayName)
                                } else {
                                    Text("Nutrition suggestions")
                                }
                                Spacer()
                                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                                    .font(.caption)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier(candidate.isReceiptItem ? "meal-receipt-options-\(index)" : "meal-photo-options-\(index)")
                        if isOpen {
                            Text("Link nutrition only. The food name stays the same.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(Array(options.enumerated()), id: \.element.id) { option, food in
                                suggestionButton(food, for: candidate, row: index, index: option)
                            }
                        }
                    }
                }
                .padding(.vertical, DS.Spacing.xs)
                Divider()
            }
        case .label(let label):
            Text("Compare the recognized text with the package.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(label.recognizedText)
                .font(.caption)
                .textSelection(.enabled)
        case .barcodes(let codes):
            ForEach(codes, id: \.self) { code in
                Text(code).font(.headline.monospacedDigit())
            }
        }
    }

    private func inclusionButton(_ candidate: MealPhotoCandidate, index: Int) -> some View {
        let included = !excluded.contains(candidate.id)
        return Button {
            if included {
                excluded.insert(candidate.id)
                expanded.remove(candidate.id)
            } else {
                excluded.remove(candidate.id)
            }
        } label: {
            HStack(spacing: DS.Spacing.md) {
                MealPhotoDetails(candidate: candidate)
                    .multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: included ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(included ? .isSelected : [])
        .accessibilityIdentifier(candidate.isReceiptItem ? "meal-receipt-item-\(index)" : "meal-photo-item-\(index)")
    }

    private func suggestionButton(_ food: MealItem, for candidate: MealPhotoCandidate, row: Int, index: Int) -> some View {
        let selected = choices[candidate.id]?.id == food.id
        return Button {
            choices[candidate.id] = selected ? nil : food
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(verbatim: food.displayName).font(.subheadline.weight(.medium))
                    Text(verbatim: food.source).font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: MealDisplay.energy(food.basisNutrients.energyKcal))
                        .font(.caption)
                    Text("Per \(MealDisplay.value(food.basisAmount)) \(food.unit.symbol)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(.tint)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(candidate.isReceiptItem ? "meal-receipt-option-\(row)-\(index)" : "meal-photo-option-\(row)-\(index)")
    }

    private func begin(_ source: MealImageSource) {
        excluded = []
        expanded = []
        choices = [:]
        suggestions = [:]
        result = nil
        failure = nil
        preview = nil
        previewData = nil
        busy = true
        request = MealImageRequest(source: source)
    }

    private func process(_ capture: MealImageRequest) async {
        do {
            let data: Data
            switch capture.source {
            case .photo(let item):
                guard let loaded = try await item.loadTransferable(type: Data.self) else {
                    throw MealRecognitionError.invalidImage
                }
                data = loaded
            case .camera(let imageData):
                data = imageData
            }
            try Task.checkCancellation()
            guard request?.id == capture.id,
                  let image = InBodyReportRecognizer.thumbnail(from: data, maxEdge: 1800) else {
                throw MealRecognitionError.invalidImage
            }
            let sourcePreview = UIImage(cgImage: image)
            guard let compressed = sourcePreview.jpegData(compressionQuality: 0.85) else {
                throw MealRecognitionError.invalidImage
            }
            preview = sourcePreview
            previewData = compressed

            let recognition: MealCaptureResult
            switch mode {
            case .food:
                let candidates = try await recognizer.recognizeFoods(imageData: data)
                try Task.checkCancellation()
                guard request?.id == capture.id else { return }
                if candidates.count == 1, remainingItems > 0 {
                    onResult(MealCaptureReview(result: .foods(candidates), choices: [:],
                                               previewData: compressed, opensSingleEditor: true))
                    dismiss()
                    return
                }
                let history = ((try? store.photoHistory()) ?? []) + ((try? store.favorites()) ?? [])
                let options = try await MealPhotoSuggestions.load(candidates, history: history)
                guard request?.id == capture.id else { return }
                suggestions = options
                recognition = .foods(candidates)
            case .label: recognition = .label(try await recognizer.recognizeLabel(imageData: data))
            case .barcode: recognition = .barcodes(try await recognizer.recognizeBarcodes(imageData: data))
            }
            try Task.checkCancellation()
            guard request?.id == capture.id else { return }
            result = recognition
            busy = false
        } catch {
            guard !Task.isCancelled, request?.id == capture.id else { return }
            failure = errorMessage(error)
            busy = false
        }
    }

    private func errorMessage(_ error: Error) -> LocalizedStringKey {
        switch error {
        case MealRecognitionError.unavailable:
            "Meal photo analysis is unavailable on this device. Choose food from search or enter it manually."
        case MealRecognitionError.invalidImage:
            "Could not read the photo. Choose another image."
        default:
            switch mode {
            case .food: "Could not identify the food. Choose another photo or enter it manually."
            case .label: "Could not read the nutrition label. Choose another photo or enter it manually."
            case .barcode: "Could not read a valid barcode. Choose another photo or search for the product."
            }
        }
    }

}

private func estimatedAmount(_ value: Double, unit: MealQuantityUnit) -> Text {
    switch unit {
    case .grams: Text("Estimated amount: \(value.formatted()) g")
    case .milliliters: Text("Estimated amount: \(value.formatted()) mL")
    }
}

struct MealPhotoDetails: View {
    let candidate: MealPhotoCandidate

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            if !candidate.position.isEmpty {
                Text(verbatim: candidate.position).font(.caption.weight(.medium)).foregroundStyle(.secondary)
            }
            Text(verbatim: candidate.name).font(.headline)
            if !candidate.evidence.isEmpty {
                Text(verbatim: candidate.evidence)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("meal-item-review-evidence")
            }
            HStack {
                if let count = candidate.pieceCount {
                    Text("\(count.formatted()) pcs")
                        .accessibilityIdentifier("meal-photo-count")
                }
                if let amount = candidate.estimatedAmount {
                    estimatedAmount(amount, unit: candidate.unit)
                } else {
                    Text("Amount unknown")
                }
            }
            .font(.caption)
        }
    }
}

private struct MealCameraPicker: UIViewControllerRepresentable {
    let completion: (Data?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    @MainActor
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let completion: (Data?) -> Void

        init(completion: @escaping (Data?) -> Void) { self.completion = completion }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            completion((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            completion(nil)
        }
    }
}

#if DEBUG
/// Synthetic data for UI interaction tests. No Photo Library, camera or model
/// invocation is needed to exercise the production review and save controls.
private struct MealCaptureFixture: MealRecognizing {
    let unavailable: Bool
    let unknownBasis: Bool

    func recognizeFoods(imageData: Data) async throws -> [MealPhotoCandidate] {
        if unavailable { throw MealRecognitionError.unavailable }
        if ProcessInfo.processInfo.arguments.contains("--ui-test-meal-single-receipt") {
            return MealReceiptParser().parse(rows: Self.singleReceipt.components(separatedBy: "\n")) ?? []
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-test-meal-receipt") {
            return MealReceiptParser().parse(rows: Self.receipt.components(separatedBy: "\n")) ?? []
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-test-meal-multiple-foods") {
            return [
                MealPhotoCandidate(name: "타르트", evidence: "노란색 필링", estimatedAmount: nil),
                MealPhotoCandidate(name: "닭백숙", evidence: "", estimatedAmount: nil)
            ]
        }
        if ProcessInfo.processInfo.arguments.contains("--ui-test-meal-suggestions") {
            return [MealPhotoCandidate(name: "타르트", evidence: "노란색 필링", estimatedAmount: nil,
                                       position: "왼쪽 위", pieceCount: 2)]
        }
        return [MealPhotoCandidate(name: "Synthetic rice", evidence: "Synthetic grain photo", estimatedAmount: nil)]
    }

    func recognizeLabel(imageData: Data) async throws -> MealLabelDraft {
        MealNutritionLabelParser().parse(text: unknownBasis ? Self.labelWithoutBasis : Self.label)
    }

    func recognizeBarcodes(imageData: Data) async throws -> [String] {
        ["8801234567893"]
    }

    private static let singleReceipt = """
    영수증
    누룽지 토종닭백숙 (넉넉한누룽지죽) 10,000원
    주문금액
    """

    private static let receipt = """
    영수증
    더 치즈버거 200g 세트           12,000원
    닥터페퍼 제로 355ml                     0원
    체다 치즈                                500원
    주문금액                             12,500원
    """

    private static let label = """
    Sample yogurt
    Serving size 150 g
    Calories 120 kcal
    Carbohydrate 12 g
    Protein 6 g
    Fat 5 g
    """

    private static var labelWithoutBasis: String {
        label.replacingOccurrences(of: "Serving size 150 g\n", with: "")
    }

    @MainActor
    static func image(for mode: MealCaptureMode) -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 640, height: 420)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 640, height: 420))
            let title: String
            switch mode {
            case .food:
                let arguments = ProcessInfo.processInfo.arguments
                if arguments.contains("--ui-test-meal-single-receipt") {
                    title = singleReceipt
                } else {
                    title = arguments.contains("--ui-test-meal-receipt") ? receipt : "Synthetic meal photograph"
                }
            case .label:
                title = ProcessInfo.processInfo.arguments.contains("--ui-test-meal-capture-unknown-basis")
                    ? labelWithoutBasis : label
            case .barcode: title = "Synthetic EAN-13 test\n8801234567893"
            }
            (title as NSString).draw(in: CGRect(x: 32, y: 32, width: 576, height: 356),
                                     withAttributes: [.font: UIFont.systemFont(ofSize: 26), .foregroundColor: UIColor.black])
        }
        return image.jpegData(compressionQuality: 0.9) ?? Data()
    }
}
#endif
#endif
