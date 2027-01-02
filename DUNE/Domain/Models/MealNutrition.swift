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
    var gramsPerPiece: Double? = nil
    var isEstimated = false
    var hasAbsoluteNutrients: Bool? = nil
    var requiresBasisConfirmation: Bool? = nil
    var importedEvidence: MealSourceEvidence? = nil

    // Older records omit both keys. A name-only photo still needs the same editor on reopen.
    var recognizedFood: Bool? = nil
    var nutritionReferenceName: String? = nil

    var isRecognizedFood: Bool { recognizedFood == true }

    // An imported quantity snapshot is not a reference food that can be reused.
    var isReusable: Bool { hasAbsoluteNutrients != true && importedEvidence == nil }

    var supportsPieces: Bool {
        unit == .grams && isReusable
    }

    var pieceCount: Double? {
        guard let weight = gramsPerPiece, weight.isFinite, weight > 0,
              let quantity, quantity.isFinite, quantity > 0 else { return nil }
        let count = quantity / weight
        let rounded = (count * 2).rounded() / 2
        return rounded >= 0.5 && abs(count - rounded) < 0.000001 ? rounded : nil
    }

    func withPieces(_ count: Double, grams weight: Double) -> Self? {
        guard unit == .grams, isReusable, weight.isFinite, weight > 0, weight <= 100_000,
              count.isFinite, count >= 0.5, count * 2 == (count * 2).rounded() else { return nil }
        var updated = self
        updated.gramsPerPiece = weight
        updated.quantity = count * weight
        guard let total = updated.quantity, total.isFinite, total > 0, total <= 100_000,
              updated.pieceCount != nil, updated.consumedNutrients.isValid else { return nil }
        return updated
    }

    func addingPieces(from other: Self, allowLegacy: Bool = false) -> Self? {
        guard supportsPieces, let sourceID, sourceID == other.sourceID,
              !isEstimated, !other.isEstimated, let quantity, let otherQuantity = other.quantity else { return nil }
        let legacyWeight = allowLegacy && name.contains("빵") ? packageAmount : nil
        guard (gramsPerPiece == nil) == (other.gramsPerPiece == nil),
              let weight = gramsPerPiece ?? legacyWeight,
              weight == (other.gramsPerPiece ?? legacyWeight),
              gramsPerPiece != nil || quantity == weight,
              other.gramsPerPiece != nil || otherQuantity == weight else { return nil }
        var reference = other
        reference.id = id
        reference.quantity = quantity
        reference.gramsPerPiece = gramsPerPiece
        guard reference == self else { return nil }
        return withPieces((pieceCount ?? 1) + (other.pieceCount ?? 1), grams: weight)
    }

    var consumedNutrients: MealNutrients {
        if hasAbsoluteNutrients == true { return basisNutrients }
        guard let quantity, quantity > 0, basisAmount > 0 else { return MealNutrients() }
        return basisNutrients.scaled(by: quantity / basisAmount)
    }

    var isValid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            (nutritionReferenceName.map { isRecognizedFood && !$0.isEmpty && $0.count <= 160 } ?? true) &&
            name.count <= 160 && requiresBasisConfirmation != true && basisAmount.isFinite && basisAmount > 0 && basisAmount <= 100_000 &&
            (quantity.map { $0.isFinite && $0 > 0 && $0 <= 100_000 } ?? true) &&
            (servingAmount.map { $0.isFinite && $0 > 0 && $0 <= 100_000 } ?? true) &&
            (packageAmount.map { $0.isFinite && $0 > 0 && $0 <= 100_000 } ?? true) &&
            (gramsPerPiece == nil || (unit == .grams && isReusable && pieceCount != nil && (gramsPerPiece ?? 0) <= 100_000)) &&
            basisNutrients.isValid && consumedNutrients.isValid
    }

    var favoriteKey: String {
        if isRecognizedFood {
            let keyName = name.trimmingCharacters(in: .whitespacesAndNewlines)
            return "recognized|\(keyName.utf8.count):\(keyName)|\(sourceID ?? nutritionReferenceName ?? source)|\(unit.rawValue)"
        }
        return sourceID ?? "\(name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current))|\(unit.rawValue)|\(source)"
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
    var hasExplicitPortions: Bool? = nil

    var nutrients: MealNutrients { .sum(items.map(\.consumedNutrients)) }

    func repeatDraft(at date: Date) -> MealRecord? {
        guard importedHealthID == nil, !items.isEmpty, items.allSatisfy(\.isReusable) else { return nil }
        return MealRecord(consumedAt: date, kind: kind, items: items.map { $0.newItem() },
                          hasExplicitPortions: hasExplicitPortions)
    }

    /// Only unmarked records can offer the legacy conversion. A user may have
    /// deliberately entered the same number of grams several times.
    func legacyBreadGroup(for item: MealItem) -> (combined: MealItem, ids: Set<UUID>)? {
        guard importedHealthID == nil, hasExplicitPortions != true, item.gramsPerPiece == nil,
              item.name.contains("빵"), let weight = item.packageAmount, weight == item.quantity,
              let first = items.first(where: { $0.addingPieces(from: item, allowLegacy: true) != nil }),
              first.id == item.id else { return nil }
        var ids: Set<UUID> = [item.id]
        for candidate in items where candidate.id != item.id {
            if item.addingPieces(from: candidate, allowLegacy: true) != nil { ids.insert(candidate.id) }
        }
        guard ids.count > 1, let combined = item.withPieces(Double(ids.count), grams: weight) else { return nil }
        return (combined, ids)
    }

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

struct MealHistory: Sendable {
    struct Day: Identifiable, Sendable {
        let id: Date
        let records: [MealRecord]
        let summary: MealNutritionSummary
    }

    let days: [Day]

    init(records: [MealRecord], endingOn date: Date, count: Int, calendar: Calendar = .current) {
        let grouped = Dictionary(grouping: records) { calendar.startOfDay(for: $0.consumedAt) }
        let end = calendar.startOfDay(for: date)
        days = (0..<count).reversed().compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: -offset, to: end) else { return nil }
            let day = calendar.startOfDay(for: date)
            let meals = grouped[day, default: []]
            return Day(id: day, records: meals, summary: MealNutritionSummary(records: meals, calendar: calendar))
        }
    }

    func average(_ key: KeyPath<MealNutrients, Double?>) -> (value: Double?, count: Int) {
        let values = days.compactMap { $0.summary.nutrients[keyPath: key] }
        guard !values.isEmpty else { return (nil, 0) }
        return (values.reduce(0, +) / Double(values.count), values.count)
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
