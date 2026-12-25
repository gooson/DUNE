import Foundation

/// The catalog ID includes the release. Persist the selected food and nutrient
/// values in the meal so replacing a catalog never changes a prior meal.
struct FoodCatalogEntry: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let name: String
    let brand: String?
    let basisAmount: Double
    let basisUnit: MealQuantityUnit
    let servingAmount: Double?
    let nutrients: MealNutrients
    let source: String
    let release: String
    let gtin: String?
    let sourceID: String
    let preparation: String?
    let method: String?
    let packageAmount: Double?
    let reportNumber: String?
    let rawServing: String?
    let rawWeight: String?

    /// Canonicalizes common Korean variants in both the index and the query.
    /// Original names and brand spellings stay intact in the selected record.
    static func searchKey(_ text: String) -> String {
        let folded = text.precomposedStringWithCanonicalMapping.lowercased()
        let key = String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
        return key.replacingOccurrences(of: "계란", with: "달걀")
            .replacingOccurrences(of: "프라이", with: "후라이")
    }
}

struct RecentMealFood: Identifiable {
    let item: MealItem
    let consumedAt: Date
    var id: UUID { item.id }

    func matches(_ query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        if trimmed.allSatisfy(\.isNumber) { return false }
        let key = FoodCatalogEntry.searchKey(trimmed)
        guard !key.isEmpty else { return false }
        let name = FoodCatalogEntry.searchKey(item.name)
        let source = FoodCatalogEntry.searchKey(item.source)
        return (source + name).contains(key) || (name + source).contains(key)
    }
}

enum FoodCatalogPack: String, CaseIterable, Codable, Sendable {
    case processedKR = "food-products"
    case foundationUS = "food-us"
}
