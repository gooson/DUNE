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
        await #expect(throws: MealRecognitionError.invalidImage) {
            try await recognizer.recognizeFoods(imageData: Data())
        }
        await #expect(throws: MealRecognitionError.self) {
            try await recognizer.recognizeLabel(imageData: Data())
        }
        await #expect(throws: MealRecognitionError.self) {
            try await recognizer.recognizeBarcodes(imageData: Data())
        }
    }
}

private func referenceFood(name: String) -> MealItem {
    var item = MealItem.manual(name: name)
    item.basisNutrients.energyKcal = 100
    return item
}

@Suite("Photo recognition and review")
struct MealPhotoSuggestionTests {
    @Test func longMenuFindsRestaurantDishInBundledCatalog() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = FoodCatalogStore(directory: directory, selectionURL: directory.appending(path: "selection.json"))
        let candidates = [true, false].map {
            MealPhotoCandidate(name: "누룽지 토종닭백숙 (넉넉한누룽지죽)", evidence: "",
                               estimatedAmount: nil, isReceiptItem: $0)
        }
        let results = try await MealPhotoSuggestions.load(candidates, history: [], catalog: store)
        for candidate in candidates {
            let suggestions = try #require(results[candidate.id])
            #expect(suggestions.map(\.name) == ["닭백숙", "누룽지", "닭죽"])
            #expect(suggestions.first?.sourceID?.contains("D405-214000000-0001") == true)
            #expect(suggestions.first?.quantity == nil)
        }
    }

    @Test func menuFallbacksRequireExactNamesAndKeepFullMenuFirst() {
        let name = "수제 진한소고기죽 (곱빼기)"
        let candidate = MealPhotoCandidate(name: name, evidence: "", estimatedAmount: nil, isReceiptItem: true)
        let search = MealPhotoSuggestions(candidate)
        let catalog = ["소고기죽", "소고기죽 피자", "버섯 소고기죽", "소고기", name].map { referenceFood(name: $0) }
        #expect(search.queries.count <= 6)
        #expect(search.ranked(history: [], catalog: catalog).map(\.name) == [name, "소고기죽"])
    }

    @Test func linkedHistoryUsesReferenceNameAndSkipsNameOnlyRecords() {
        let candidate = MealPhotoCandidate(name: "비빔밥", evidence: "", estimatedAmount: nil, isReceiptItem: true)
        var linked = referenceFood(name: "오늘의 점심")
        linked.recognizedFood = true
        linked.nutritionReferenceName = "비빔밥"
        linked.quantity = 300
        var nameOnly = MealItem.manual(name: "비빔밥")
        nameOnly.recognizedFood = true
        let search = MealPhotoSuggestions(candidate)
        #expect(search.ranked(history: [nameOnly], catalog: []).isEmpty)
        let empty = MealItem.manual(name: "비빔밥")
        #expect(search.ranked(history: [empty], catalog: [referenceFood(name: "비빔밥")]).first?.basisNutrients.energyKcal == 100)
        let options = search.ranked(history: [nameOnly, linked], catalog: [referenceFood(name: "비빔밥")])
        #expect(options.map(\.name) == ["비빔밥"])
        #expect(options.first?.quantity == nil)
    }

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
        #expect(candidate.estimatedAmount == nil)
    }

    @Test func rankedCandidatesDoNotTransferPreviousPortions() throws {
        let photo = MealPhotoCandidate(name: "타르트", evidence: "노란 속", estimatedAmount: nil, pieceCount: 2)
        let prior = try #require(referenceFood(name: "에그 타르트").withPieces(4, grams: 55))
        var generic = referenceFood(name: "타르트")
        generic.quantity = 360
        generic.packageAmount = 360
        generic.servingAmount = 90
        let options = MealPhotoSuggestions(photo).ranked(
            history: [generic, prior, referenceFood(name: "피자")],
            catalog: [referenceFood(name: "에그타르트"), referenceFood(name: "호두타르트"), referenceFood(name: "딸기타르트")]
        )
        #expect(options.map(\.name) == ["에그 타르트", "타르트", "호두타르트"])
        #expect(options[0].id != prior.id)
        #expect(options[0].quantity == 110)
        #expect(options[0].pieceCount == 2)
        #expect(options[1].quantity == nil)
        #expect(options.allSatisfy { $0.isEstimated })
        let measured = MealPhotoCandidate(name: "타르트", evidence: "", estimatedAmount: 127, pieceCount: 2)
        let result = try #require(MealPhotoSuggestions(measured).ranked(history: [prior], catalog: []).first)
        #expect(result.quantity == 127)
        #expect(result.gramsPerPiece == nil)
    }

    @Test func distinctPiecesAndHiddenFillings() {
        let photo = MealPhotoCandidate(name: "pastry", evidence: "flaky crust", estimatedAmount: nil, pieceCount: 1)
        let plain = referenceFood(name: "페이스트리")
        let options = MealPhotoSuggestions(photo).ranked(history: [], catalog: [
            referenceFood(name: "파인애플"), referenceFood(name: "파이/만주 사과파이"), plain
        ])
        #expect(options.map(\.name) == [plain.name])
        #expect(MealPhotoSuggestions(photo).ranked(history: [], catalog: []).isEmpty)
    }

    @Test func genericPieNeedsEvidenceForSpecificFillings() {
        let catalog = ["사과파이", "미트파이", "파인애플", "pierogi", "파이"].map { referenceFood(name: $0) }
        for name in ["파이", "pie"] {
            let plain = MealPhotoCandidate(name: name, evidence: "갈색 껍질", estimatedAmount: nil)
            let apple = MealPhotoCandidate(name: name, evidence: "사과 조각", estimatedAmount: nil)
            #expect(MealPhotoSuggestions(plain).ranked(history: [], catalog: catalog).map(\.name) == ["파이"])
            #expect(MealPhotoSuggestions(apple).ranked(history: [], catalog: catalog).map(\.name) == ["사과파이", "파이"])
        }
    }

    @MainActor
    @Test func frequentlyConfirmedFoodsRankAheadOfRecentOneOffs() throws {
        let store = try MealStore(inMemory: true)
        let first = referenceFood(name: "치킨파이")
        let second = referenceFood(name: "미트파이")
        for (index, items) in [[first], [first.newItem()], [second, second.newItem()]].enumerated() {
            try store.save(MealRecord(consumedAt: .now.addingTimeInterval(Double(index - 4) * 60),
                                      kind: .lunch, items: items))
        }
        let history = try store.photoHistory()
        #expect(history.map(\.name) == [first.name, second.name])
        let photo = MealPhotoCandidate(name: "페이스트리", evidence: "", estimatedAmount: nil)
        #expect(MealPhotoSuggestions(photo).ranked(history: history, catalog: []).first?.name == first.name)
    }
}

@Suite("Meal receipt recognition")
struct MealReceiptParserTests {
    let parser = MealReceiptParser()

    @Test func koreanDeliveryOrderWithMergedPrices() throws {
        let items = try #require(parser.parse(rows: [
            "과거 주문 내역 준비중", "영수증", "테스트 버거 매장", "주문번호: ABC123", "2026-01-02 12:30",
            "더 치즈버거 200g 세트 20,600원", "1/2 치즈프라이 900원", "닥터페퍼 제로 355ml 0원",
            "마일드 체다 치즈", "6,890원)", "치즈브릭", "주문금액 28,800원", "배달비 0원", "할인금액 0원",
            "카드 결제 28,800원", "배달주소 테스트", "결제완료", "주문내역 삭제"
        ]))
        #expect(items.map(\.name) == ["치즈버거", "치즈프라이", "닥터페퍼 제로", "마일드 체다 치즈", "치즈브릭"])
        guard items.count == 5 else { return }
        #expect(items.allSatisfy { $0.isReceiptItem && $0.pieceCount == nil && $0.position.isEmpty })
        #expect(items[0].evidence == "더 치즈버거 200g 세트")
        #expect(items[1].evidence == "1/2 치즈프라이")
        #expect(items.compactMap(\.estimatedAmount) == [355])
        let drink = MealItem.fromPhoto(items[2])
        #expect(drink.name == "닥터페퍼 제로 355ml")
        #expect(drink.unit == .milliliters && drink.quantity == 355)
        #expect(drink.isEstimated && !drink.basisNutrients.hasKnownValue)
        #expect(!items.contains { $0.evidence.contains("원") })
    }

    @Test func literalMenusAvoidUnrelatedProductsAndStalePortions() throws {
        let items = try #require(parser.parse(rows: [
            "주문 상세", "치즈프라이 1,000원", "주스 250 mL 2,000 원", "총 결제금액 3,000원"
        ]))
        let fries = try #require(items.first)
        let options = MealPhotoSuggestions(fries).ranked(history: [], catalog: [
            referenceFood(name: "트리플치즈프라이 피자"), referenceFood(name: "치즈"), referenceFood(name: "감자튀김 치즈 프라이")
        ])
        #expect(options.map(\.name) == ["감자튀김 치즈 프라이"])
        let juice = try #require(items.last)
        var previous = referenceFood(name: "주스")
        previous.quantity = 999
        var volume = referenceFood(name: "과일 주스")
        volume.unit = .milliliters
        let suggestions = MealPhotoSuggestions(juice).ranked(history: [previous], catalog: [volume])
        #expect(suggestions.map(\.quantity) == [nil, 250])
    }

    @Test func documentBoundariesAndUnsafeAmounts() throws {
        #expect(parser.parse(rows: ["샐러드 120 g", "단백질 12 g", "영수증"]) == nil)
        #expect(parser.parse(rows: ["메뉴판", "샐러드 5,000원", "사과 1,500원"]) == nil)
        #expect(parser.parse(rows: ["영수증", "주문번호 A123", "배달비 2,000원", "카드결제 2,000원"]) == [])
        let items = try #require(parser.parse(rows: [
            "영 수 증", "주문번호 A123", "주먹밥 120g 3,000원", "주먹밥 120g 3,000원",
            "수저 0원", "쿠폰할인 -1,000원", "우유 0ml 0원", "물 12000mL 2,000원",
            "샌드위치 2개 300g 12,000원", "커피 250ml + 우유 100ml 1,500원",
            "배달주소 테스트", "과일 8,000원", "합계 0원"
        ]))
        #expect(items.count == 6)
        #expect(Set(items.map(\.id)).count == 6)
        #expect(items.compactMap(\.estimatedAmount) == [120, 120])
        #expect(items.first?.unit == .grams)
    }

    @Test func splitCostsDoNotAdmitContactDetails() throws {
        let items = try #require(parser.parse(rows: [
            "영수증", "받는 분 테스트", "5,000원", "비빔밥", "연락처 000 1111 2222", "2,000원", "합계"
        ]))
        #expect(items.map(\.name) == ["비빔밥"])
    }

    @Test func overlappingMenuQueriesShowEachFoodOnce() throws {
        let items = try #require(parser.parse(rows: ["영수증", "마일드 체다 치즈 1,000원", "합계"]))
        let search = MealPhotoSuggestions(try #require(items.first))
        let exact = referenceFood(name: "마일드 체다 치즈")
        let options = search.ranked(history: [], catalog: [exact, exact.newItem(), referenceFood(name: "체다치즈")])
        #expect(options.map(\.name) == ["마일드 체다 치즈", "체다치즈"])
    }

    @Test func excessiveMenusAreBounded() throws {
        let rows = ["영수증"] + Array(repeating: "비빔밥 7,000원", count: 50) + ["주문금액"]
        #expect(parser.parse(rows: rows)?.count == 30)
    }
}

@Suite("Meal capture presentation")
struct MealCaptureHandoffTests {
    @Test("Closing without a choice never reopens the picker")
    func cancelled() {
        var handoff = MealCaptureHandoff()
        #expect(handoff.take() == nil)
        handoff.select(.library, for: .label)
        #expect(handoff.take() == .library)
        #expect(handoff.mode == .label)
        #expect(handoff.take() == nil)
    }

    @Test("The first tap wins until dismissal, and subsequent presentations can change mode")
    func doubleTap() {
        var handoff = MealCaptureHandoff()
        handoff.select(.camera, for: .barcode)
        handoff.select(.library, for: .food)
        #expect(handoff.mode == .barcode)
        #expect(handoff.take() == .camera)
        handoff.select(.library, for: .food)
        #expect(handoff.mode == .food)
        #expect(handoff.take() == .library)
    }
}
