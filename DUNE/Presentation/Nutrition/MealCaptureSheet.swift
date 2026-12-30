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
}

struct MealItemCaptureContext {
    enum Content {
        case candidate(MealPhotoCandidate)
        case label(String)
    }

    let previewData: Data
    let content: Content
}

struct MealCaptureSheet: View {
    let mode: MealCaptureMode
    private let store: MealStore
    private let recognizer: any MealRecognizing
    let onResult: (MealCaptureReview) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pickerItem: PhotosPickerItem?
    @State private var request: CaptureRequest?
    @State private var cameraPresented = false
    @State private var preview: UIImage?
    @State private var previewData: Data?
    @State private var result: MealCaptureResult?
    @State private var failure: LocalizedStringKey?
    @State private var busy = false
    @State private var suggestions: [UUID: [MealItem]] = [:]
    @State private var expanded = Set<UUID>()
    @State private var choices: [UUID: MealItem] = [:]

    private enum Source {
        case photo(PhotosPickerItem)
        case camera(Data)
    }

    private struct CaptureRequest {
        let id = UUID()
        let source: Source
    }

    init(mode: MealCaptureMode, store: MealStore, recognizer: any MealRecognizing = MealImageRecognizer(),
         onResult: @escaping (MealCaptureReview) -> Void) {
        self.mode = mode
        self.store = store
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
                        Button {
                            onResult(MealCaptureReview(result: result, choices: choices, previewData: previewData))
                            dismiss()
                        } label: {
                            Text("Review Results").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("meal-capture-review")
                    }
                    PhotosPicker(selection: $pickerItem, matching: .images) {
                        Label("Choose Photo", systemImage: "photo.on.rectangle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("meal-capture-photo")
                    Button {
                        prepareCamera()
                    } label: {
                        Label("Take Photo", systemImage: "camera")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("meal-capture-camera")

                    #if DEBUG
                    if ProcessInfo.processInfo.arguments.contains("--uitesting"),
                       ProcessInfo.processInfo.arguments.contains("--ui-test-meal-capture") {
                        Button {
                            begin(.camera(MealCaptureFixture.image(for: mode)))
                        } label: {
                            Text(verbatim: "Use synthetic test photo")
                        }
                        .accessibilityIdentifier("meal-capture-fixture")
                    }
                    #endif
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
                    Button("Cancel") { dismiss() }
                        .accessibilityIdentifier("meal-capture-cancel")
                }
            }
        }
        .onChange(of: pickerItem) { _, item in
            if let item {
                begin(.photo(item))
                pickerItem = nil
            }
        }
        .fullScreenCover(isPresented: $cameraPresented) {
            MealCameraPicker { data in
                cameraPresented = false
                if let data { begin(.camera(data)) }
            }
            .ignoresSafeArea()
        }
        .task(id: request?.id) {
            guard let request else { return }
            await process(request)
        }
    }

    @ViewBuilder
    private func review(_ result: MealCaptureResult) -> some View {
        switch result {
        case .foods(let candidates):
            Text("Confirm each food and portion.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            ForEach(candidates) { candidate in
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    MealPhotoDetails(candidate: candidate)
                    if let options = suggestions[candidate.id], !options.isEmpty {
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
                                    Text("Suggested foods")
                                }
                                Spacer()
                                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                                    .font(.caption)
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("meal-photo-options")
                        if isOpen {
                            ForEach(Array(options.enumerated()), id: \.element.id) { index, food in
                                suggestionButton(food, for: candidate, index: index)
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

    private func suggestionButton(_ food: MealItem, for candidate: MealPhotoCandidate, index: Int) -> some View {
        let selected = choices[candidate.id]?.id == food.id
        return Button {
            choices[candidate.id] = selected ? nil : food
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(verbatim: food.displayName).font(.subheadline.weight(.medium))
                    Text(verbatim: food.source).font(.caption).foregroundStyle(.secondary)
                    if let grams = food.quantity {
                        Text("Estimated amount: \(grams.formatted()) g").font(.caption)
                    }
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
        .accessibilityIdentifier("meal-photo-option-\(index)")
    }

    private func begin(_ source: Source) {
        expanded = []
        choices = [:]
        suggestions = [:]
        result = nil
        failure = nil
        preview = nil
        previewData = nil
        busy = true
        request = CaptureRequest(source: source)
    }

    private func process(_ capture: CaptureRequest) async {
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

    private func prepareCamera() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            failure = "Camera is unavailable. Choose a photo instead."
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraPresented = true
        case .notDetermined:
            Task {
                if await AVCaptureDevice.requestAccess(for: .video) {
                    cameraPresented = true
                } else {
                    failure = "Camera access is disabled. Choose a photo instead."
                }
            }
        default:
            failure = "Camera access is disabled. Choose a photo instead."
        }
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
                if let grams = candidate.estimatedGrams {
                    Text("Estimated amount: \(grams.formatted()) g")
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
        if ProcessInfo.processInfo.arguments.contains("--ui-test-meal-suggestions") {
            return [MealPhotoCandidate(name: "타르트", evidence: "노란색 필링", estimatedGrams: nil,
                                       position: "왼쪽 위", pieceCount: 2)]
        }
        return [MealPhotoCandidate(name: "Synthetic rice", evidence: "Synthetic grain photo", estimatedGrams: nil)]
    }

    func recognizeLabel(imageData: Data) async throws -> MealLabelDraft {
        MealNutritionLabelParser().parse(text: unknownBasis ? Self.labelWithoutBasis : Self.label)
    }

    func recognizeBarcodes(imageData: Data) async throws -> [String] {
        ["8801234567893"]
    }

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
            case .food: title = "Synthetic meal photograph"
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
