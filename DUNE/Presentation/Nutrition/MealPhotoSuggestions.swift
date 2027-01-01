import Foundation

/// Only an explicit choice carries nutrition into the editor. Nothing from the
/// user's history is sent to the recognition model or written to the catalog.
struct MealPhotoSuggestions {
    let candidate: MealPhotoCandidate
    let queries: [String]
    private let categories: [String]
    private let clues: [String]
    private let broadPastry: Bool

    init(_ candidate: MealPhotoCandidate) {
        self.candidate = candidate
        let names = [candidate.name, candidate.catalogQuery].compactMap { $0 }.map(FoodCatalogEntry.searchKey)
        if candidate.isReceiptItem {
            // A menu line is literal, not a description of possible fillings.
            // For example, "치즈프라이" should not search for every cheese product.
            var terms = names
            let words = candidate.name.split(whereSeparator: \.isWhitespace)
            if words.count >= 3 {
                terms.append(FoodCatalogEntry.searchKey(words.dropFirst().joined()))
            }
            categories = terms
            queries = terms
            clues = []
            broadPastry = false
            return
        }
        let evidence = FoodCatalogEntry.searchKey(candidate.evidence)
        var categories = names
        var clues: [String] = []
        func mentions(_ words: [String]) -> Bool { words.contains { evidence.contains($0) } }
        // Broad labels may be returned in English even with a localized prompt.
        if names.contains(where: ["tart", "tarts", "tartlet", "타르트", "タルト"].contains) {
            categories.insert("타르트", at: 0)
            if mentions(["노란", "노랑", "커스터드", "커스타드", "yellow", "custard", "黄色", "カスタード"]) {
                clues.append("에그타르트")
            }
        }
        broadPastry = names.contains(where: [
            "pastry", "pastries", "페이스트리", "ペストリー", "pie", "pies", "파이", "パイ"
        ].contains)
        if broadPastry {
            categories += ["페이스트리", "파이"]
            if mentions(["크럼블", "부서", "소보로", "crumb", "クランブル"]) { clues += ["크럼블", "소보로"] }
            if mentions(["사과", "apple", "りんご"]) { clues.append("사과파이") }
        }
        for (word, variants) in [("초코", ["초콜릿", "초코", "chocolate", "チョコ"]),
                                 ("크림", ["크림", "cream", "クリーム"]), ("치즈", ["치즈", "cheese", "チーズ"]),
                                 ("딸기", ["딸기", "strawberry", "いちご"]), ("깨", ["참깨", "sesame", "ごま"])]
            where mentions(variants) { clues.append(word) }

        let tokens = candidate.evidence.split { !$0.isLetter }.map { FoodCatalogEntry.searchKey(String($0)) }
        let queryClues = clues
        clues += tokens.filter { $0.count >= 2 && !categories.contains($0) }
        var seen = Set<String>()
        self.categories = categories.filter { !$0.isEmpty && seen.insert($0).inserted }
        self.clues = clues
        seen.removeAll()
        queries = Array((self.categories + queryClues).filter { seen.insert($0).inserted }.prefix(6))
    }

    func ranked(history: [MealItem], catalog: [MealItem]) -> [MealItem] {
        var seen = Set<String>()
        var scored: [(item: MealItem, score: Int)] = []
        for (index, item) in (history + catalog).enumerated() where item.isReusable && item.isValid {
            let name = FoodCatalogEntry.searchKey(item.name)
            let matches = categories.contains { term in
                if candidate.isReceiptItem {
                    // Korean catalog names often start with a category, e.g.
                    // "버거 치즈 버거". Do not match "치즈버거 피자".
                    return name == term || (term.count > 1 && name.hasSuffix(term))
                }
                if term == "pie" || term == "pies" { return name.hasSuffix(term) }
                if term == "파이" {
                    return name.hasSuffix(term) || (name.hasPrefix("파이만주") && name.dropFirst(4).contains(term))
                }
                return name == term || (term.count > 1 && name.contains(term))
            }
            guard matches, seen.insert(name).inserted else { continue }
            let clue = clues.contains { name.contains($0) }
            // A generic pastry alone does not imply any particular filling or brand.
            if broadPastry && !clue && index >= history.count && !categories.contains(name) { continue }
            let exactMenu = candidate.isReceiptItem && name == categories.first
            let score = (clue || exactMenu ? 8 : 0) + (index < history.count ? 4 : 0) + (categories.contains(name) ? 2 : 0)
            scored.append((item, score))
        }
        return scored.sorted { $0.score > $1.score }.prefix(3).map { suggestion(for: $0.item) }
    }

    private func suggestion(for food: MealItem) -> MealItem {
        var item = food.newItem()
        item.isEstimated = true
        item.quantity = item.unit == candidate.unit ? candidate.estimatedAmount : nil
        item.gramsPerPiece = nil
        if item.quantity == nil, let weight = food.gramsPerPiece, let count = candidate.pieceCount,
           let estimated = item.withPieces(Double(count), grams: weight) {
            return estimated
        }
        return item
    }

    @concurrent
    static func load(_ candidates: [MealPhotoCandidate], history: [MealItem],
                     catalog: FoodCatalogStore = .shared) async throws -> [UUID: [MealItem]] {
        var cache: [String: [MealItem]] = [:]
        var result: [UUID: [MealItem]] = [:]
        for candidate in candidates {
            let search = MealPhotoSuggestions(candidate)
            var matches: [MealItem] = []
            for query in search.queries {
                try Task.checkCancellation()
                if cache[query] == nil {
                    let entries = (try? await catalog.search(query, limit: 24)) ?? []
                    cache[query] = entries.map { entry in
                        var food = MealItem.fromCatalog(entry)
                        // Serving and package weights can cover multiple pieces.
                        if let serving = entry.rawServing?.lowercased().trimmingCharacters(in: .whitespaces),
                           ["1개", "1 piece", "1 pc", "1個"].contains(serving), entry.basisUnit == .grams,
                           let weight = entry.servingAmount {
                            food = food.withPieces(1, grams: weight) ?? food
                        }
                        return food
                    }
                }
                matches += cache[query] ?? []
            }
            result[candidate.id] = search.ranked(history: history, catalog: matches)
        }
        try Task.checkCancellation()
        return result
    }
}
