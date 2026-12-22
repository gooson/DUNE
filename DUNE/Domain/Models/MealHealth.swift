#if os(iOS)
import Foundation

/// The HealthKit object's identity belongs to the source, independent of local meal IDs.
struct MealHealthSource: Sendable, Equatable, Identifiable {
    let id: UUID
    let name: String
    let bundleIdentifier: String
    var version: String?
    var device: String?
    var syncIdentifier: String?
    var syncVersion: Int64?
    var productType: String?
    var operatingSystem: String?
    var deviceIdentifier: String?
}

struct MealHealthFood: Sendable, Identifiable {
    let id: UUID
    let name: String?
    let date: Date
    let nutrients: MealNutrients
    let source: MealHealthSource
    let samples: [MealHealthSource]

    /// Suggest review only. Similar time, name and values never transfer ownership.
    func resembles(_ record: MealRecord) -> Bool {
        guard abs(date.timeIntervalSince(record.consumedAt)) <= 120 else { return false }
        return record.items.contains {
            resembles(name: $0.name, nutrients: $0.consumedNutrients)
        }
    }

    func resembles(_ other: MealHealthFood) -> Bool {
        id != other.id && source.bundleIdentifier != other.source.bundleIdentifier
            && abs(date.timeIntervalSince(other.date)) <= 120
            && resembles(name: other.name, nutrients: other.nutrients)
    }

    private func resembles(name otherName: String?, nutrients other: MealNutrients) -> Bool {
        let first = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let second = otherName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bothNamed = !first.isEmpty && !second.isEmpty
        if bothNamed && first.localizedCaseInsensitiveCompare(second) != .orderedSame { return false }
        let pairs = [
            (nutrients.energyKcal, other.energyKcal), (nutrients.carbohydratesG, other.carbohydratesG),
            (nutrients.proteinG, other.proteinG), (nutrients.fatG, other.fatG),
            (nutrients.fiberG, other.fiberG), (nutrients.sugarG, other.sugarG),
            (nutrients.sodiumMG, other.sodiumMG), (nutrients.saturatedFatG, other.saturatedFatG)
        ]
        var matches = 0
        for case let (lhs?, rhs?) in pairs {
            guard lhs.isFinite, rhs.isFinite, abs(lhs - rhs) <= max(0.01, rhs * 0.02) else { return false }
            if lhs > 0 && rhs > 0 { matches += 1 }
        }
        return matches >= (bothNamed ? 1 : 2)
    }
}

struct MealGlucoseReading: Sendable, Identifiable {
    let id: UUID
    let date: Date
    let value: Double
    let unit: String
    let source: MealHealthSource
}

enum MealHealthError: Error, Equatable {
    case unavailable
    case partialAuthorization
    case invalidRecord
    case unsupportedUnit
}
#endif
