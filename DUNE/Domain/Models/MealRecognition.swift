import Foundation

struct MealPhotoCandidate: Sendable, Equatable, Identifiable {
    let name: String
    let evidence: String
    var catalogQuery: String?
    let position: String
    let pieceCount: Int?
    let estimatedAmount: Double?
    let unit: MealQuantityUnit
    let isReceiptItem: Bool
    let id: UUID

    init(name: String, evidence: String, estimatedAmount: Double?, unit: MealQuantityUnit = .grams,
         isReceiptItem: Bool = false, position: String = "",
         pieceCount: Int? = nil, id: UUID = UUID()) {
        self.position = position
        self.pieceCount = pieceCount.flatMap { (1...100).contains($0) ? $0 : nil }
        self.name = name
        self.evidence = evidence
        self.unit = unit
        self.isReceiptItem = isReceiptItem
        self.estimatedAmount = estimatedAmount.flatMap { $0.isFinite && $0 > 0 && $0 <= 10_000 ? $0 : nil }
        self.id = id
    }
}

enum MealLabelBasis: String, Sendable, CaseIterable {
    case per100g
    case per100ml
    case serving
    case package
    case unknown
}

/// An editable transcription of a label. Values are in the stated basis,
/// and missing values remain nil until a user verifies them.
struct MealLabelDraft: Sendable {
    var basis: MealLabelBasis
    var basisAmount: Double?
    var basisUnit: MealQuantityUnit?
    var nutrients: MealNutrients
    var recognizedText: String
    var productName: String?
}

enum MealRecognitionError: Error {
    case invalidImage
    case unavailable
    case noResult
}

enum MealGTIN {
    /// Preserves leading zeroes, rejects non-GTIN formats and verifies GS1
    /// modulo-10 check digit before returning a canonical 14-digit identifier.
    static func normalized(_ input: String) -> String? {
        guard [8, 12, 13, 14].contains(input.utf8.count),
              input.utf8.allSatisfy({ (48...57).contains($0) }),
              input.utf8.contains(where: { $0 != 48 }) else { return nil }
        let digits = input.utf8.map { Int($0 - 48) }
        let sum = digits.dropLast().reversed().enumerated().reduce(0) { result, entry in
            result + entry.element * (entry.offset.isMultiple(of: 2) ? 3 : 1)
        }
        guard (10 - sum % 10) % 10 == digits.last else { return nil }
        return String(repeating: "0", count: 14 - digits.count) + input
    }
}

extension MealPhotoCandidate {
    static func recognized(
        name: String, evidence: String, position: String, pieceCount: Int?, estimatedGrams: Double?
    ) -> Self? {
        func clean(_ value: String, limit: Int) -> String {
            String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
        }
        let title = clean(name, limit: 120)
        let key = FoodCatalogEntry.searchKey(title)
        guard !key.isEmpty, !["타입", "종류", "음식", "미확인", "알수없음", "type", "food", "unknown",
                             "none", "null", "na", "不明", "タイプ"].contains(key) else { return nil }
        return Self(name: title, evidence: clean(evidence, limit: 300), estimatedAmount: estimatedGrams,
                    position: clean(position, limit: 48), pieceCount: pieceCount)
    }
}
