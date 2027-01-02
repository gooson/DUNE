import Foundation

struct ExerciseDefinition: Codable, Identifiable, Sendable, Hashable {
    let id: String
    let name: String
    let localizedName: String
    let category: ExerciseCategory
    let inputType: ExerciseInputType
    let primaryMuscles: [MuscleGroup]
    let secondaryMuscles: [MuscleGroup]
    let equipment: Equipment
    let metValue: Double
    let aliases: [String]?
    let difficulty: String?
    let tags: [String]?
    let description: String?
    let customCategoryName: String?
    let cardioSecondaryUnit: CardioSecondaryUnit?

    /// Display-friendly category label: user category name if set, otherwise built-in display name
    var categoryDisplayName: String {
        customCategoryName ?? category.displayName
    }

    /// Resolves the best-matching `WorkoutActivityType` for this exercise.
    /// Uses name-based keyword matching first, then falls back to the category default.
    var resolvedActivityType: WorkoutActivityType {
        WorkoutActivityType.infer(from: name) ?? category.defaultActivityType
    }

    init(
        id: String,
        name: String,
        localizedName: String,
        category: ExerciseCategory,
        inputType: ExerciseInputType,
        primaryMuscles: [MuscleGroup],
        secondaryMuscles: [MuscleGroup],
        equipment: Equipment,
        metValue: Double,
        aliases: [String]? = nil,
        difficulty: String? = nil,
        tags: [String]? = nil,
        description: String? = nil,
        customCategoryName: String? = nil,
        cardioSecondaryUnit: CardioSecondaryUnit? = nil
    ) {
        self.id = id
        self.name = name
        self.localizedName = localizedName
        self.category = category
        self.inputType = inputType
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
        self.equipment = equipment
        self.metValue = metValue
        self.aliases = aliases
        self.difficulty = difficulty
        self.tags = tags
        self.description = description
        self.customCategoryName = customCategoryName
        self.cardioSecondaryUnit = cardioSecondaryUnit
    }
}

/// Shared by the phone library, custom exercises and the Watch picker.
/// Keep each name separate so a match cannot span two unrelated aliases.
struct ExerciseSearchIndex: Sendable {
    struct Query {
        let compact: String
        let initialsOnly: Bool
        let terms: [String]

        init(_ raw: String) {
            compact = normalize(raw)
            initialsOnly = !compact.isEmpty && compact.allSatisfy(\.isHangulInitialConsonant)
            let words = raw.split(whereSeparator: \.isWhitespace).map { normalize(String($0)) }
            // "암 컬" must not match every "싱글 암 … 컬" variant.
            terms = words.count > 1 && words.allSatisfy { $0.count > 1 } ? words : []
        }
    }

    private let names: [String]
    private let initials: [String]

    init(_ exercise: ExerciseDefinition) {
        self.init(names: [exercise.name, exercise.localizedName] + (exercise.aliases ?? []))
    }

    init(names: [String]) {
        self.names = names.map(Self.normalize)
        initials = self.names.map(\.hangulInitialConsonants).filter { !$0.isEmpty }
    }

    func matches(_ query: Query) -> Bool {
        guard !query.compact.isEmpty else { return false }
        let candidates = query.initialsOnly ? initials : names
        return candidates.contains { name in
            name.contains(query.compact) || (!query.terms.isEmpty && query.terms.allSatisfy { name.contains($0) })
        }
    }

    private static func normalize(_ raw: String) -> String {
        raw.precomposedStringWithCanonicalMapping
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .filter { $0.isLetter || $0.isNumber }
    }
}

private extension Character {
    var isHangulInitialConsonant: Bool {
        guard let scalar = unicodeScalars.first, unicodeScalars.count == 1 else { return false }
        return HangulInitialConsonantMatcher.initialConsonants.contains(scalar)
    }
}

private enum HangulInitialConsonantMatcher {
    static let initialConsonants = Set("ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ".unicodeScalars)
    static let table: [Character] = ["ㄱ", "ㄲ", "ㄴ", "ㄷ", "ㄸ", "ㄹ", "ㅁ", "ㅂ", "ㅃ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅉ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]
    static let hangulSyllableStart: UInt32 = 0xAC00
    static let hangulSyllableEnd: UInt32 = 0xD7A3
    static let choseongCycle: UInt32 = 588
}

private extension String {
    var hangulInitialConsonants: String {
        var result = String()

        for scalar in unicodeScalars {
            let value = scalar.value
            if HangulInitialConsonantMatcher.initialConsonants.contains(scalar) {
                result.append(Character(scalar))
                continue
            }

            guard value >= HangulInitialConsonantMatcher.hangulSyllableStart,
                  value <= HangulInitialConsonantMatcher.hangulSyllableEnd else {
                continue
            }

            let offset = value - HangulInitialConsonantMatcher.hangulSyllableStart
            let initialIndex = Int(offset / HangulInitialConsonantMatcher.choseongCycle)
            guard HangulInitialConsonantMatcher.table.indices.contains(initialIndex) else { continue }
            result.append(HangulInitialConsonantMatcher.table[initialIndex])
        }

        return result
    }
}
