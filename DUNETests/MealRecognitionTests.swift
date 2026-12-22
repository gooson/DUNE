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
