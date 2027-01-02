import SwiftUI

extension MealKind {
    var title: String {
        switch self {
        case .breakfast: String(localized: "Breakfast")
        case .lunch: String(localized: "Lunch")
        case .dinner: String(localized: "Dinner")
        case .snack: String(localized: "Snack")
        }
    }

    static func at(_ date: Date, calendar: Calendar = .current) -> Self {
        switch calendar.component(.hour, from: date) {
        case 5..<11: .breakfast
        case 11..<15: .lunch
        case 17..<22: .dinner
        default: .snack
        }
    }
}

extension MealItem {
    var displayName: String {
        isRecognizedFood || sourceID == nil ? name : MealDisplay.name(name)
    }

    static func fromCatalog(_ entry: FoodCatalogEntry, preserving item: MealItem? = nil) -> Self {
        MealItem(id: item?.id ?? UUID(), name: entry.name,
                 quantity: item?.unit == entry.basisUnit ? item?.quantity : nil,
                 unit: entry.basisUnit, basisAmount: entry.basisAmount,
                 basisNutrients: entry.nutrients,
                 source: [entry.source, entry.brand ?? entry.preparation].compactMap { $0 }.joined(separator: " · "),
                 sourceID: entry.id, sourceRelease: entry.release,
                 servingAmount: entry.servingAmount, packageAmount: entry.packageAmount,
                 isEstimated: true)
    }

    static func manual(name: String = "") -> Self {
        MealItem(name: name, quantity: nil, unit: .grams, basisAmount: 100,
                 basisNutrients: MealNutrients(), source: String(localized: "Manual entry"))
    }

    static func fromLabel(_ label: MealLabelDraft) -> Self {
        MealItem(name: label.productName ?? "", quantity: nil, unit: label.basisUnit ?? .grams,
                 basisAmount: label.basisAmount ?? 100, basisNutrients: label.nutrients,
                 source: String(localized: "Package label"),
                 servingAmount: label.basis == .serving ? label.basisAmount : nil,
                 packageAmount: label.basis == .package ? label.basisAmount : nil, isEstimated: true,
                 requiresBasisConfirmation: label.basisAmount == nil ? true : nil)
    }

    static func fromPhoto(_ candidate: MealPhotoCandidate) -> Self {
        MealItem(name: candidate.recordedName, quantity: candidate.estimatedAmount, unit: candidate.unit, basisAmount: 100,
                 basisNutrients: MealNutrients(), source: String(localized: "Photo candidate"),
                 isEstimated: true, recognizedFood: true)
    }

    /// Transfer the reference snapshot, never the other meal's identity or consumed amount.
    func linkingNutrition(from food: Self, usePhotoEstimate: Bool = false) -> Self {
        guard isRecognizedFood, food.isReusable, food.isValid, food.basisNutrients.hasKnownValue else { return self }
        var linked = food
        linked.id = id
        linked.name = name
        linked.recognizedFood = true
        linked.nutritionReferenceName = food.nutritionReferenceName ?? food.displayName
        linked.isEstimated = true
        linked.quantity = unit == food.unit ? quantity : nil
        linked.gramsPerPiece = sourceID != nil && sourceID == food.sourceID && unit == food.unit ? gramsPerPiece : nil
        if usePhotoEstimate, quantity == nil, food.gramsPerPiece != nil, food.pieceCount != nil {
            linked.quantity = food.quantity
            linked.gramsPerPiece = food.gramsPerPiece
        }
        return linked
    }

    func unlinkingNutrition() -> Self {
        guard isRecognizedFood else { return self }
        return MealItem(id: id, name: name, quantity: quantity, unit: unit, basisAmount: 100,
                        basisNutrients: MealNutrients(), source: String(localized: "Photo candidate"),
                        isEstimated: true, recognizedFood: true)
    }
}

extension MealPhotoCandidate {
    // Only receipt parsing supplies a validated menu line as evidence.
    var recordedName: String { isReceiptItem && !evidence.isEmpty ? evidence : name }
}

enum MealDisplay {
    static func name(_ name: String) -> String {
        let words = name.split(separator: " ")
        return words.count == 2 && words[0] == words[1] ? String(words[0]) : name
    }

    static func amount(_ item: MealItem) -> String {
        guard let quantity = item.quantity else { return "—" }
        let total = "\(value(quantity)) \(item.unit.symbol)"
        guard let count = item.pieceCount else { return total }
        return String(localized: "\(value(count)) pcs") + " · " + total
    }

    static func value(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(0...1)))
    }

    static func energy(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(self.value(value)) kcal"
    }
}

struct MealMacroSummary: View {
    let summary: MealNutritionSummary
    private let colors: [Color] = [.orange, .teal, .purple]

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: MealDisplay.value(summary.nutrients.energyKcal))
                    .font(DS.Typography.heroScore)
                    .monospacedDigit()
                    .accessibilityIdentifier("meal-summary-energy")
                Text("kcal").foregroundStyle(.secondary)
                Spacer()
                Text("Recorded intake").font(.caption).foregroundStyle(.secondary)
            }
            let values = [summary.nutrients.carbohydratesG, summary.nutrients.proteinG, summary.nutrients.fatG]
            let total = values.compactMap { $0 }.reduce(0, +)
            if total > 0 {
                GeometryReader { geometry in
                    HStack(spacing: 2) {
                        ForEach(values.indices, id: \.self) { index in
                            if let value = values[index], value > 0 {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(colors[index])
                                    .frame(width: max(0, (geometry.size.width - 4) * value / total))
                            }
                        }
                    }
                }
                .frame(height: 9)
                .accessibilityHidden(true)
            }
            HStack(alignment: .top, spacing: DS.Spacing.sm) {
                macro("Carbohydrates", values[0], color: colors[0])
                macro("Protein", values[1], color: colors[1])
                macro("Fat", values[2], color: colors[2])
            }
            if summary.incompleteItems > 0 {
                Label("Some nutrition values are missing.", systemImage: "info.circle")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("meal-summary-partial")
            }
        }
    }

    private func macro(_ title: LocalizedStringKey, _ value: Double?, color: Color) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(verbatim: value == nil ? "—" : "\(MealDisplay.value(value)) g")
                .font(.subheadline.weight(.semibold)).monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
