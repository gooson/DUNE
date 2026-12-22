#if os(iOS)
import CoreGraphics
import Foundation
import FoundationModels
import Vision

@Generable
private struct GeneratedMealFood {
    @Guide(description: "Visible food name, not a catalog ID or nutrient value.")
    var name: String
    @Guide(description: "Short visible evidence for identifying the food.")
    var evidence: String
    @Guide(description: "Estimated mass in grams only if a readable printed amount or reliable visible scale provides a basis. Otherwise omit.")
    var estimatedGrams: Double?
}

@Generable
private struct GeneratedMealFoods {
    var foods: [GeneratedMealFood]
}

/// An ephemeral on-device recognizer. Food names and approximate amounts
/// are suggestions for the review screen; the model never returns nutrients.
struct MealImageRecognizer: MealRecognizing {
    private static let maxEdge = 2800

    @concurrent
    func recognizeFoods(imageData: Data) async throws -> [MealPhotoCandidate] {
        let model = SystemLanguageModel.default
        guard model.isAvailable, model.capabilities.contains(.vision),
              model.capabilities.contains(.guidedGeneration) else {
            throw MealRecognitionError.unavailable
        }
        let image = try decode(imageData)
        let language = Locale.current
        let instruction = model.supportsLocale(language) ? language.localizedString(forIdentifier: language.identifier) ?? "English" : "English"
        let session = LanguageModelSession(model: model)
        let response = try await session.respond(generating: GeneratedMealFoods.self) {
            """
            Answer in \(instruction). Identify each visibly distinct food in the image.
            Supply short visible evidence for each suggestion. Do not infer ingredients
            or exact recipes that are not visible. Leave estimatedGrams empty unless
            an identifiable printed quantity or reliable visible scale supports it.
            Return an empty array if no food can be identified. Never return nutrition values.
            """
            Attachment(image).label("meal")
        }
        try Task.checkCancellation()
        let candidates = response.content.foods.prefix(30).compactMap { food -> MealPhotoCandidate? in
            let name = String(food.name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
            guard !name.isEmpty else { return nil }
            let evidence = String(food.evidence.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
            let mass = food.estimatedGrams.flatMap { $0.isFinite && $0 > 0 && $0 <= 10_000 ? $0 : nil }
            return MealPhotoCandidate(name: name, evidence: evidence, estimatedGrams: mass)
        }
        guard !candidates.isEmpty else { throw MealRecognitionError.noResult }
        return candidates
    }

    @concurrent
    func recognizeLabel(imageData: Data) async throws -> MealLabelDraft {
        let image = try decode(imageData)
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let supported = try request.supportedRecognitionLanguages()
        request.recognitionLanguages = ["ko-KR", "en-US", "ja-JP"].filter { supported.contains($0) }
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        try Task.checkCancellation()

        let boxes = (request.results ?? []).prefix(800).compactMap { observation -> TextBox? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return TextBox(text: candidate.string, bounds: observation.boundingBox)
        }
        let text = rows(from: boxes).joined(separator: "\n")
        guard !text.isEmpty else { throw MealRecognitionError.noResult }
        return MealNutritionLabelParser().parse(text: text)
    }

    @concurrent
    func recognizeBarcodes(imageData: Data) async throws -> [String] {
        let image = try decode(imageData)
        let request = VNDetectBarcodesRequest()
        // UPC-A often appears as a leading-zero EAN-13.
        request.symbologies = [.ean8, .ean13, .itf14]
        try VNImageRequestHandler(cgImage: image).perform([request])
        try Task.checkCancellation()
        var identifiers = Set<String>()
        let codes = (request.results ?? []).compactMap { observation -> String? in
            guard let raw = observation.payloadStringValue,
                  let canonical = MealGTIN.normalized(raw), identifiers.insert(canonical).inserted else {
                return nil
            }
            return raw
        }
        guard !codes.isEmpty else { throw MealRecognitionError.noResult }
        return Array(codes.prefix(20))
    }

    private func decode(_ data: Data) throws -> CGImage {
        try Task.checkCancellation()
        guard let image = InBodyReportRecognizer.thumbnail(from: data, maxEdge: Self.maxEdge) else {
            throw MealRecognitionError.invalidImage
        }
        return image
    }

    private struct TextBox {
        let text: String
        let bounds: CGRect
    }

    /// Vision observations may split a label and its amount into separate boxes.
    /// Join only boxes with substantially overlapping vertical centers.
    private func rows(from boxes: [TextBox]) -> [String] {
        let sorted = boxes.sorted { $0.bounds.midY > $1.bounds.midY }
        var lines: [[TextBox]] = []
        for box in sorted {
            if let anchor = lines.last?.first,
               abs(anchor.bounds.midY - box.bounds.midY) <= min(anchor.bounds.height, box.bounds.height) * 0.4 {
                lines[lines.count - 1].append(box)
            } else {
                lines.append([box])
            }
        }
        return lines.map { line in
            line.sorted { $0.bounds.minX < $1.bounds.minX }.map(\.text).joined(separator: " ")
        }
    }
}
#endif
