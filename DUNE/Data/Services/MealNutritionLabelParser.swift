import Foundation

/// Reads explicit nutrient amounts and their printed denominator from OCR text.
/// Multiple incompatible columns or repeated conflicting amounts require review.
struct MealNutritionLabelParser: Sendable {
    private enum Nutrient: CaseIterable {
        case energy, carbohydrate, protein, saturatedFat, fat, fiber, sugar, sodium

        var aliases: [String] {
            switch self {
            case .energy: ["열량", "에너지", "energy", "calories", "エネルギー", "熱量"]
            case .carbohydrate: ["탄수화물", "total carbohydrate", "carbohydrate", "炭水化物"]
            case .protein: ["단백질", "protein", "たんぱく質", "タンパク質", "蛋白質"]
            case .saturatedFat: ["포화지방", "saturated fat", "飽和脂肪"]
            case .fat: ["지방", "total fat", "fat", "脂質"]
            case .fiber: ["식이섬유", "dietary fiber", "fibre", "fiber", "食物繊維"]
            case .sugar: ["당류", "total sugars", "sugars", "sugar", "糖類"]
            case .sodium: ["나트륨", "sodium", "ナトリウム"]
            }
        }

        func assign(_ value: Double?, to nutrients: inout MealNutrients) {
            switch self {
            case .energy: nutrients.energyKcal = value
            case .carbohydrate: nutrients.carbohydratesG = value
            case .protein: nutrients.proteinG = value
            case .saturatedFat: nutrients.saturatedFatG = value
            case .fat: nutrients.fatG = value
            case .fiber: nutrients.fiberG = value
            case .sugar: nutrients.sugarG = value
            case .sodium: nutrients.sodiumMG = value
            }
        }

        func converted(_ value: Double, unit: String) -> Double? {
            guard value.isFinite, value >= 0 else { return nil }
            let result: Double
            switch (self, unit) {
            case (.energy, "kcal"): result = value
            case (.energy, "kj"): result = value / 4.184
            case (.energy, _): return nil
            case (.sodium, "mg"): result = value
            case (.sodium, "g"): result = value * 1000
            case (_, "g"): result = value
            case (_, "mg"): result = value / 1000
            default: return nil
            }
            guard result.isFinite, result <= (self == .sodium ? 100_000 : 10_000) else { return nil }
            return result
        }
    }

    private static let amountPattern = #"(?<![0-9.,+\-])([0-9]+(?:\.[0-9]+)?)[ \t]*(kcal|kj|mg|ml|g)(?![a-z])"#

    func parse(text: String) -> MealLabelDraft {
        let original = String(text.prefix(12_000))
        let normalized = original.precomposedStringWithCompatibilityMapping.lowercased()
        let lines = normalized.split(whereSeparator: \.isNewline).map(String.init)
        let basis = determineBasis(lines: lines)
        var nutrients = MealNutrients()

        // When two bases are printed, associating any digit with either column
        // is unsafe. The user still has the OCR text and can transcribe values.
        if !basis.ambiguous {
            for nutrient in Nutrient.allCases {
                let values = lines.compactMap { nutrientValue(nutrient, line: $0) }
                if let value = values.first, values.allSatisfy({ abs($0 - value) < 0.01 }) {
                    nutrient.assign(value, to: &nutrients)
                }
            }
        }

        return MealLabelDraft(
            basis: basis.kind, basisAmount: basis.amount, basisUnit: basis.unit,
            nutrients: nutrients, recognizedText: original,
            productName: productName(in: original)
        )
    }

    private typealias Basis = (kind: MealLabelBasis, amount: Double?, unit: MealQuantityUnit?, ambiguous: Bool)

    private func determineBasis(lines: [String]) -> Basis {
        let text = lines.joined(separator: "\n")
        let mass100 = matches(#"(?:100\s*g\s*(?:당|あたり|当たり|기준)|per\s*100\s*g|100\s*g\s*当)"#, in: text)
        let volume100 = matches(#"(?:100\s*ml\s*(?:당|あたり|当たり|기준)|per\s*100\s*ml|100\s*ml\s*当)"#, in: text)
        let serving = matches(#"(?:1\s*회\s*(?:제공량|분|당|[0-9])|per\s*serving|serving\s*size|1\s*食(?:分|当たり|あたり))"#, in: text)
        let package = matches(#"(?:총\s*내용량\s*당|총\s*내용량\s*기준|per\s*(?:package|container)|1\s*包装(?:当たり|あたり))"#, in: text)
        if [mass100, volume100, serving, package].filter({ $0 }).count > 1 {
            return (.unknown, nil, nil, true)
        }
        if mass100 { return (.per100g, 100, .grams, false) }
        if volume100 { return (.per100ml, 100, .milliliters, false) }

        let packageHeader = lines.filter { matches(#"총\s*내용량|net\s*(?:weight|content)|内容量"#, in: $0) }
        // A Korean per-package header may explicitly show both net mass and
        // energy together. A net weight alone is not a nutrition denominator.
        let implicitPackage = packageHeader.contains { matches(#"\d\s*kcal|\d\s*kj"#, in: $0) }
        let relevant = serving ? lines.filter {
            matches(#"1\s*회\s*(?:제공량|분|당|[0-9])|serving\s*size|per\s*serving|1\s*食"#, in: $0)
        } : packageHeader

        if serving || package || implicitPackage {
            let quantities = relevant.flatMap { amounts(in: $0) }.filter { ["g", "ml"].contains($0.unit) && $0.value > 0 && $0.value <= 10_000 }
            let first = quantities.first
            let same = quantities.allSatisfy { $0.value == first?.value && $0.unit == first?.unit }
            return (serving ? .serving : .package,
                    same ? first?.value : nil,
                    same ? first.map { $0.unit == "g" ? .grams : .milliliters } : nil,
                    false)
        }
        return (.unknown, nil, nil, false)
    }

    private func nutrientValue(_ nutrient: Nutrient, line: String) -> Double? {
        for alias in nutrient.aliases {
            guard let range = line.range(of: alias) else { continue }
            // Prevent a substring ("fat", "지방") from matching a more
            // specific saturated/trans-fat row.
            if nutrient == .fat && matches(#"포화지방|트랜스지방|saturated\s*fat|trans\s*fat|飽和脂肪|トランス脂肪"#, in: line) {
                return nil
            }
            if nutrient == .sugar && matches(#"첨가당|added\s*sugars?"#, in: line) {
                return nil
            }
            let tail = String(line[range.upperBound...])
            let values = amounts(in: tail).compactMap { nutrient.converted($0.value, unit: $0.unit) }
            guard let first = values.first else { continue }
            // Reject two differing measurements belonging to separate columns.
            // Equivalent kcal/kJ or g/mg pairs may differ slightly by rounding.
            guard values.allSatisfy({ abs($0 - first) <= max(0.01, first * 0.015) }) else { return nil }
            return first
        }

        // Some Korean labels declare energy immediately after package weight
        // without printing a separate word for calories.
        if nutrient == .energy, matches(#"총\s*내용량"#, in: line),
           let energy = amounts(in: line).filter({ $0.unit == "kcal" || $0.unit == "kj" }).first {
            return nutrient.converted(energy.value, unit: energy.unit)
        }
        return nil
    }

    private func productName(in text: String) -> String? {
        guard let first = text.split(whereSeparator: \.isNewline).first else { return nil }
        let name = first.trimmingCharacters(in: .whitespacesAndNewlines)
        let folded = name.lowercased()
        guard !name.isEmpty, name.count <= 100,
              !matches(#"영양|nutrition|栄養|총\s*내용량|serving|内容量|[0-9]"#, in: folded),
              !Nutrient.allCases.contains(where: { nutrient in nutrient.aliases.contains(where: folded.contains) }) else {
            return nil
        }
        return name
    }

    private func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    private func amounts(in text: String) -> [(value: Double, unit: String)] {
        guard let regex = try? NSRegularExpression(pattern: Self.amountPattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let numberRange = Range(match.range(at: 1), in: text),
                  let unitRange = Range(match.range(at: 2), in: text),
                  let value = Double(text[numberRange]) else { return nil }
            return (value, String(text[unitRange]))
        }
    }
}
