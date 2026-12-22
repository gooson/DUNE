import Foundation

struct MealNutrients: Codable, Equatable, Sendable {
    var energyKcal: Double? = nil
    var carbohydratesG: Double? = nil
    var proteinG: Double? = nil
    var fatG: Double? = nil
    var fiberG: Double? = nil
    var sugarG: Double? = nil
    var sodiumMG: Double? = nil
    var saturatedFatG: Double? = nil

    var values: [Double?] {
        [energyKcal, carbohydratesG, proteinG, fatG, fiberG, sugarG, sodiumMG, saturatedFatG]
    }

    var isValid: Bool {
        values.compactMap { $0 }.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1_000_000 }
    }

    var hasKnownValue: Bool { values.contains { $0 != nil } }
    var hasCompleteMacros: Bool { values.prefix(4).allSatisfy { $0 != nil } }

    func scaled(by factor: Double) -> Self {
        guard factor.isFinite, factor >= 0 else { return Self() }
        func scale(_ value: Double?) -> Double? {
            value.flatMap { number in
                let scaled = number * factor
                return scaled.isFinite ? scaled : nil
            }
        }
        return Self(energyKcal: scale(energyKcal), carbohydratesG: scale(carbohydratesG),
                    proteinG: scale(proteinG), fatG: scale(fatG), fiberG: scale(fiberG),
                    sugarG: scale(sugarG), sodiumMG: scale(sodiumMG), saturatedFatG: scale(saturatedFatG))
    }

    func retainingKnown(from other: Self) -> Self {
        Self(energyKcal: energyKcal ?? other.energyKcal, carbohydratesG: carbohydratesG ?? other.carbohydratesG,
             proteinG: proteinG ?? other.proteinG, fatG: fatG ?? other.fatG,
             fiberG: fiberG ?? other.fiberG, sugarG: sugarG ?? other.sugarG,
             sodiumMG: sodiumMG ?? other.sodiumMG, saturatedFatG: saturatedFatG ?? other.saturatedFatG)
    }

    static func sum(_ nutrients: [Self]) -> Self {
        func total(_ key: KeyPath<Self, Double?>) -> Double? {
            let values = nutrients.compactMap { $0[keyPath: key] }
            return values.isEmpty ? nil : values.reduce(0, +)
        }
        return Self(energyKcal: total(\.energyKcal), carbohydratesG: total(\.carbohydratesG),
                    proteinG: total(\.proteinG), fatG: total(\.fatG), fiberG: total(\.fiberG),
                    sugarG: total(\.sugarG), sodiumMG: total(\.sodiumMG), saturatedFatG: total(\.saturatedFatG))
    }
}

enum MealQuantityUnit: String, Codable, CaseIterable, Sendable {
    case grams, milliliters
    var symbol: String { self == .grams ? "g" : "mL" }
}

enum MealKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, dinner, snack
    var id: Self { self }
}

/// Original Health object identity and provenance, including correlation members.
struct MealSourceEvidence: Codable, Equatable, Sendable {
    let id: UUID
    let name: String
    let bundleIdentifier: String
    var version: String? = nil
    var device: String? = nil
    var syncIdentifier: String? = nil
    var syncVersion: Int64? = nil
    var productType: String? = nil
    var operatingSystem: String? = nil
    var deviceIdentifier: String? = nil
    var children: [MealSourceEvidence] = []
}

struct MealItem: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    var quantity: Double?
    var unit: MealQuantityUnit
    var basisAmount: Double
    var basisNutrients: MealNutrients
    var source: String
    var sourceID: String? = nil
    var sourceRelease: String? = nil
    var servingAmount: Double? = nil
    var packageAmount: Double? = nil
    var isEstimated = false
    var hasAbsoluteNutrients: Bool? = nil
    var requiresBasisConfirmation: Bool? = nil
    var importedEvidence: MealSourceEvidence? = nil

    // An imported quantity snapshot is not a reference food that can be reused.
    var isReusable: Bool { hasAbsoluteNutrients != true && importedEvidence == nil }

    var consumedNutrients: MealNutrients {
        if hasAbsoluteNutrients == true { return basisNutrients }
        guard let quantity, quantity > 0, basisAmount > 0 else { return MealNutrients() }
        return basisNutrients.scaled(by: quantity / basisAmount)
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            name.count <= 160 && requiresBasisConfirmation != true && basisAmount.isFinite && basisAmount > 0 && basisAmount <= 100_000 &&
            (quantity.map { $0.isFinite && $0 > 0 && $0 <= 100_000 } ?? true) &&
            (servingAmount.map { $0.isFinite && $0 > 0 && $0 <= 100_000 } ?? true) &&
            (packageAmount.map { $0.isFinite && $0 > 0 && $0 <= 100_000 } ?? true) &&
            basisNutrients.isValid && consumedNutrients.isValid
    }

    var favoriteKey: String {
        sourceID ?? "\(name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current))|\(unit.rawValue)|\(source)"
    }

    func newItem() -> Self {
        var item = self
        item.id = UUID()
        return item
    }
}

struct MealRecord: Codable, Equatable, Identifiable, Sendable {
    var id = UUID()
    var consumedAt: Date
    var kind: MealKind
    var items: [MealItem]
    var modifiedAt = Date()
    var importedHealthID: UUID? = nil

    var nutrients: MealNutrients { .sum(items.map(\.consumedNutrients)) }
    var isValid: Bool {
        consumedAt.timeIntervalSince1970.isFinite &&
        !items.isEmpty && items.count <= 100 && items.allSatisfy(\.isValid) &&
        (importedHealthID != nil || items.allSatisfy(\.isReusable)) &&
        Set(items.map(\.id)).count == items.count
    }

    var canExportToHealth: Bool {
        importedHealthID == nil && items.allSatisfy(\.isReusable) &&
        items.contains { !$0.isEstimated && $0.consumedNutrients.hasKnownValue }
    }
}

struct MealNutritionSummary: Equatable, Sendable {
    let nutrients: MealNutrients
    let meals: Int
    let items: Int
    let incompleteItems: Int
    let recordedDays: Int

    init(records: [MealRecord], calendar: Calendar = .current) {
        let items = records.flatMap(\.items)
        nutrients = .sum(items.map(\.consumedNutrients))
        meals = records.count
        self.items = items.count
        incompleteItems = items.filter { $0.quantity == nil || $0.isEstimated || !$0.consumedNutrients.hasCompleteMacros }.count
        recordedDays = Set(records.map { calendar.startOfDay(for: $0.consumedAt) }).count
    }

    static func records(_ records: [MealRecord], in interval: DateInterval) -> [MealRecord] {
        records.filter { $0.consumedAt >= interval.start && $0.consumedAt < interval.end }
    }
}

struct MealExportJob: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var previous: MealRecord?
    var target: MealRecord?
    var version: Int64
    var pending = true

    mutating func revise(to record: MealRecord?) {
        if let old = target {
            if var combined = previous {
                for oldItem in old.items {
                    if let index = combined.items.firstIndex(where: { $0.id == oldItem.id }) {
                        let known = combined.items[index].consumedNutrients.retainingKnown(from: oldItem.consumedNutrients)
                        combined.items[index].isEstimated = combined.items[index].isEstimated && oldItem.isEstimated
                        combined.items[index].hasAbsoluteNutrients = true
                        combined.items[index].basisNutrients = known
                    } else { combined.items.append(oldItem) }
                }
                previous = combined
            } else {
                previous = old
            }
        }
        target = record
        version += 1
        pending = true
    }
}
