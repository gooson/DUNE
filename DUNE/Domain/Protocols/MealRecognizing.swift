import Foundation

protocol MealRecognizing: Sendable {
    func recognizeFoods(imageData: Data) async throws -> [MealPhotoCandidate]
    func recognizeLabel(imageData: Data) async throws -> MealLabelDraft
    func recognizeBarcodes(imageData: Data) async throws -> [String]
}
