import Foundation
import Testing
@testable import DUNE

@Suite("Meal label and barcode recognition")
struct MealRecognitionTests {
    private let parser = MealNutritionLabelParser()

    @Test("Korean package header reads explicit amounts preserving an absent value")
    func koreanLabel() {
        let label = parser.parse(text: """
        샘플 플레인 요거트
        총 내용량당 150 g
        열량 120 kcal
        탄수화물 12 g 4%
        단백질 6 g
        지방 5 g
        당류 0 g
        나트륨 85 mg 4%
        """)
        #expect(label.basis == .package)
        #expect(label.basisAmount == 150)
        #expect(label.basisUnit == .grams)
        #expect(label.productName == "샘플 플레인 요거트")
        #expect(label.nutrients.energyKcal == 120)
        #expect(label.nutrients.carbohydratesG == 12)
        #expect(label.nutrients.proteinG == 6)
        #expect(label.nutrients.fatG == 5)
        #expect(label.nutrients.sugarG == 0)
        #expect(label.nutrients.sodiumMG == 85)
        #expect(label.nutrients.fiberG == nil)
    }

    @Test("100 mL label remains a volume basis and converts explicit units")
    func volume() throws {
        let label = parser.parse(text: """
        per 100 mL
        Energy 418.4 kJ
        Total carbohydrate 10 g
        Protein 0.5 g
        Saturated fat 200 mg
        Sodium 0.12 g
        Total sugars 5 g
        """)
        #expect(label.basis == .per100ml)
        #expect(label.basisAmount == 100)
        #expect(label.basisUnit == .milliliters)
        let energy = try #require(label.nutrients.energyKcal)
        #expect(abs(energy - 100) < 0.001)
        #expect(label.nutrients.saturatedFatG == 0.2)
        #expect(label.nutrients.fatG == nil)
        #expect(label.nutrients.sodiumMG == 120)
        #expect(label.nutrients.sugarG == 5)
    }

    @Test("A net weight does not silently become the nutrition basis")
    func unspecifiedBasis() {
        let label = parser.parse(text: """
        총 내용량 150 g
        단백질 12 g
        지방 20%
        """)
        #expect(label.basis == .unknown)
        #expect(label.basisAmount == nil)
        #expect(label.nutrients.proteinG == 12)
        #expect(label.nutrients.fatG == nil)
    }

    @Test("A multi-column label with incompatible denominators remains unfilled")
    func mixedBasis() {
        let label = parser.parse(text: """
        Net weight 150 g
        per 100 g | per serving
        Calories 120 kcal 180 kcal
        Protein 4 g 6 g
        """)
        #expect(label.basis == .unknown)
        #expect(!label.nutrients.hasKnownValue)
        #expect(!label.recognizedText.isEmpty)
    }

    @Test("Uncertain numeric values, conflicting rows and added sugar do not fill nutrients")
    func uncertainAmounts() {
        let label = parser.parse(text: """
        100g당
        지방 -5 g
        단백질 6 g 9 g
        나트륨 20mg
        나트륨 30mg
        Added Sugars 4 g
        """)
        #expect(label.basis == .per100g)
        #expect(label.nutrients.fatG == nil)
        #expect(label.nutrients.proteinG == nil)
        #expect(label.nutrients.sodiumMG == nil)
        #expect(label.nutrients.sugarG == nil)
    }

    @Test("Valid GTIN identifiers normalize without losing leading zeros", arguments: [
        ("8801234567893", "08801234567893"),
        ("036000291452", "00036000291452"),
        ("96385074", "00000096385074"),
        ("0036000291452", "00036000291452")
    ])
    func validGTIN(input: String, canonical: String) {
        #expect(MealGTIN.normalized(input) == canonical)
    }

    @Test("Invalid check digit, nonnumeric payload and invalid length are rejected", arguments: [
        "8801234567894", "https://example.com", "12345", "９６３８５０７４", "00000000"
    ])
    func invalidGTIN(input: String) {
        #expect(MealGTIN.normalized(input) == nil)
    }

    @Test("Recognition rejects malformed image data")
    func invalidImages() async {
        let recognizer = MealImageRecognizer()
        await #expect(throws: MealRecognitionError.self) {
            try await recognizer.recognizeLabel(imageData: Data())
        }
        await #expect(throws: MealRecognitionError.self) {
            try await recognizer.recognizeBarcodes(imageData: Data())
        }
    }
}

@Suite("Photo recognition and review")
struct MealPhotoSuggestionTests {
    @Test func invalidNamesAndUnsafePortions() throws {
        for invalid in [" ", "타입", "TYPE", "Unknown", "—"] {
            #expect(MealPhotoCandidate.recognized(name: invalid, evidence: "", position: "",
                                                  pieceCount: nil, estimatedGrams: nil) == nil)
        }
        let candidate = try #require(MealPhotoCandidate.recognized(
            name: " Rice ", evidence: " grains ", position: " center ", pieceCount: 101, estimatedGrams: .nan
        ))
        #expect(candidate.name == "Rice")
        #expect(candidate.position == "center")
        #expect(candidate.evidence == "grains")
        #expect(candidate.pieceCount == nil)
        #expect(candidate.estimatedGrams == nil)
    }

    @Test func rankedCandidatesDoNotTransferPreviousPortions() throws {
        let photo = MealPhotoCandidate(name: "타르트", evidence: "노란 속", estimatedGrams: nil, pieceCount: 2)
        let prior = try #require(MealItem.manual(name: "에그 타르트").withPieces(4, grams: 55))
        var generic = MealItem.manual(name: "타르트")
        generic.quantity = 360
        generic.packageAmount = 360
        generic.servingAmount = 90
        let options = MealPhotoSuggestions(photo).ranked(
            history: [generic, prior, .manual(name: "피자")],
            catalog: [.manual(name: "에그타르트"), .manual(name: "호두타르트"), .manual(name: "딸기타르트")]
        )
        #expect(options.map(\.name) == ["에그 타르트", "타르트", "호두타르트"])
        #expect(options[0].id != prior.id)
        #expect(options[0].quantity == 110)
        #expect(options[0].pieceCount == 2)
        #expect(options[1].quantity == nil)
        #expect(options.allSatisfy { $0.isEstimated })
        let measured = MealPhotoCandidate(name: "타르트", evidence: "", estimatedGrams: 127, pieceCount: 2)
        let result = try #require(MealPhotoSuggestions(measured).ranked(history: [prior], catalog: []).first)
        #expect(result.quantity == 127)
        #expect(result.gramsPerPiece == nil)
    }

    @Test func distinctPiecesAndHiddenFillings() {
        let photo = MealPhotoCandidate(name: "pastry", evidence: "flaky crust", estimatedGrams: nil, pieceCount: 1)
        let plain = MealItem.manual(name: "페이스트리")
        let options = MealPhotoSuggestions(photo).ranked(history: [], catalog: [
            .manual(name: "파인애플"), .manual(name: "파이/만주 사과파이"), plain
        ])
        #expect(options.map(\.name) == [plain.name])
        #expect(MealPhotoSuggestions(photo).ranked(history: [], catalog: []).isEmpty)
    }

    @Test func genericPieNeedsEvidenceForSpecificFillings() {
        let catalog = ["사과파이", "미트파이", "파인애플", "pierogi", "파이"].map { MealItem.manual(name: $0) }
        for name in ["파이", "pie"] {
            let plain = MealPhotoCandidate(name: name, evidence: "갈색 껍질", estimatedGrams: nil)
            let apple = MealPhotoCandidate(name: name, evidence: "사과 조각", estimatedGrams: nil)
            #expect(MealPhotoSuggestions(plain).ranked(history: [], catalog: catalog).map(\.name) == ["파이"])
            #expect(MealPhotoSuggestions(apple).ranked(history: [], catalog: catalog).map(\.name) == ["사과파이", "파이"])
        }
    }

    @MainActor
    @Test func frequentlyConfirmedFoodsRankAheadOfRecentOneOffs() throws {
        let store = try MealStore(inMemory: true)
        let first = MealItem.manual(name: "치킨파이")
        let second = MealItem.manual(name: "미트파이")
        for (index, items) in [[first], [first.newItem()], [second, second.newItem()]].enumerated() {
            try store.save(MealRecord(consumedAt: .now.addingTimeInterval(Double(index - 4) * 60),
                                      kind: .lunch, items: items))
        }
        let history = try store.photoHistory()
        #expect(history.map(\.name) == [first.name, second.name])
        let photo = MealPhotoCandidate(name: "페이스트리", evidence: "", estimatedGrams: nil)
        #expect(MealPhotoSuggestions(photo).ranked(history: history, catalog: []).first?.name == first.name)
    }
}
