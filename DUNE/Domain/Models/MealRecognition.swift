import Foundation

struct MealPhotoCandidate: Sendable, Equatable, Identifiable {
    let name: String
    let evidence: String
    let estimatedGrams: Double?
    let id: UUID

    init(name: String, evidence: String, estimatedGrams: Double?, id: UUID = UUID()) {
        self.name = name
        self.evidence = evidence
        self.estimatedGrams = estimatedGrams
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
