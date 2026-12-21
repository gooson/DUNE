import Foundation
import Testing
#if os(iOS)
import UIKit
#endif
@testable import DUNE

@Suite("InBodyReportParser")
struct InBodyReportParserTests {
    private let parser = InBodyReportParser()

    @Test("Reads equivalent labels, irrespective of the phone language", arguments: [
        "체중 70.2kg 골격근량 32.1kg 체지방률 17.8%",
        "Weight (kg) 70.2 Skeletal Muscle Mass (kg) 32.1 Percent Body Fat (%) 17.8",
        "体重 ７０．２kg 骨格筋量 ３２．１kg 体脂肪率 １７．８％",
        "体重 70.2kg 骨骼肌量 32.1kg 体脂率 17.8%",
        "體重 70.2kg 骨骼肌量 32.1kg 體脂肪率 17.8%",
        "Peso 70,2kg Masa muscular esquelética 32,1kg Porcentaje de grasa corporal 17,8%",
        "Poids 70,2kg Masse musculaire squelettique 32,1kg Taux de graisse corporelle 17,8%",
        "Gewicht 70,2kg Skelettmuskelmasse 32,1kg Körperfettanteil 17,8%"
    ])
    func multilingual(text: String) throws {
        let record = try #require(parser.parse(text: text).first)
        #expect(record.values == [.weight: 70.2, .skeletalMuscleMass: 32.1, .bodyFatPercentage: 17.8])
        #expect(record[.leanBodyMass] == nil)
        #expect(record.date == nil)
    }

    @Test("Parses the report and discards all identifying text")
    func structuredReport() throws {
        let page = """
        InBody270
        ID 987654321 Name SAMPLE
        2024.05.03 08:40
        성별 여성 신장 174 cm 나이 37
        체수분 (L) 42.4 (38.0 ~ 45.0) 인바디 점수 82 / 100
        단백질 11.4 kg 무기질 3.9 kg
        체중 70.2 (57.5–77.8) 적정체중 69.2
        골격근량 32.1 체지방량 12.5
        제지방량 57.7 체지방률 17.8% 표준 이상
        BMI (kg/m²) 23.2 표준
        복부지방률 0.83 내장지방 레벨 6 비만도 105%
        기초대사량 1,616 kcal 권장 섭취 열량 2,370 kcal
        체중조절 -1.0 지방조절 −1.5 근육조절 +0.5
        부위별 근육 분석
        오른팔 표준 이상 왼팔 표준
        부위별 체지방 분석
        몸통 표준 이하
        20 kHz 326.8 328.5 26.4 287.5 289.9
        걷기 104 요가 112 달리기 351
        """
        let record = try #require(parser.parse(text: page).first)
        #expect(record.isValid())
        #expect(record.values.count == InBodyMetric.allCases.count)
        #expect(record.deviceModel == "InBody270")
        #expect(record.sex == "female")
        #expect(record[.score] == 82)
        #expect(record[.bodyFatMass] == 12.5)
        #expect(record[.bodyFatPercentage] == 17.8)
        #expect(record[.leanBodyMass] == 57.7)
        #expect(record[.basalMetabolicRate] == 1616)
        #expect(record[.fatControl] == -1.5)
        #expect(record[.muscleControl] == 0.5)
        #expect(record.ranges[.weight] == .init(lower: 57.5, upper: 77.8))
        #expect(record.ranges[.totalBodyWater] == .init(lower: 38, upper: 45))
        #expect(record.bmiGrade == .standard)
        #expect(record.bodyFatGrade == .above)
        #expect(record.muscleGrades == [.rightArm: .above, .leftArm: .standard])
        #expect(record.fatGrades == [.trunk: .below])
        #expect(record.impedance["20.trunk"] == 26.4)
        #expect(record.exerciseCalories == ["walking": 104, "yoga": 112, "running": 351])
        let data = try JSONEncoder().encode(record)
        let stored = String(decoding: data, as: UTF8.self)
        #expect(!stored.contains("987654321"))
        #expect(!stored.contains("SAMPLE"))
        #expect(try JSONDecoder().decode(InBodyMeasurement.self, from: data) == record)
    }

    @Test("Sorts split Vision boxes and marks low confidence and conflicting readings")
    func geometry() throws {
        let record = try #require(parser.parse(boxes: [
            .init(text: "SMM", bounds: CGRect(x: 0, y: 0.2, width: 0.2, height: 0.04)),
            .init(text: "30.0", bounds: CGRect(x: 0.3, y: 0.201, width: 0.1, height: 0.04), confidence: 0.3),
            .init(text: "70.2", bounds: CGRect(x: 0.4, y: 0.8, width: 0.1, height: 0.04)),
            .init(text: "Weight", bounds: CGRect(x: 0.1, y: 0.798, width: 0.2, height: 0.04)),
            .init(text: "Weight 71", bounds: CGRect(x: 0.1, y: 0.6, width: 0.3, height: 0.04))
        ]).first)
        #expect(record[.weight] == 70.2)
        #expect(record[.skeletalMuscleMass] == 30)
        #expect(record.uncertainMetrics == [.weight, .skeletalMuscleMass])
        #expect(!record.isValid())
    }

    @Test("Separates two columns, reads stacked headings and retains aligned history boxes")
    func reportColumns() throws {
        let rows: [[(Double, String)]] = [
            [(0.1, "174 cm 35 Female 2024.12.10 12:00")],
            [(0.2, "Weight 70.2"), (0.65, "InBody Score")],
            [(0.2, "Minerals 3.5"), (0.73, "82 / 100")],
            [(0.2, "BMI"), (0.65, "Target Weight 69")],
            [(0.4, "23.2"), (0.65, "Muscle Control +0.5")],
            [(0.1, "Body Composition History")],
            [(0.1, "Weight"), (0.2, "72.0"), (0.3, "71.4"), (0.65, "Basal Metabolic Rate 1616")],
            [(0.1, "SMM"), (0.2, "31.0"), (0.3, "31.5")],
            [(0.1, "PBF"), (0.2, "20.0"), (0.3, "19.2")],
            [(0.2, "24.03.03"), (0.3, "24.04.03")],
            [(0.2, "08:40"), (0.3, "08:40")]
        ]
        let records = parser.parse(boxes: boxes(for: rows))
        try #require(records.count == 3)
        let current = records[0]
        #expect(current[.minerals] == 3.5)
        #expect(current[.score] == 82)
        #expect(current[.age] == 35)
        #expect(current[.height] == 174)
        #expect(current.sex == "female")
        #expect(current[.bodyMassIndex] == 23.2)
        #expect(current[.basalMetabolicRate] == 1616)
        #expect(current.uncertainMetrics == [.score, .age, .height, .bodyMassIndex])
        #expect(records[1][.weight] == 72.0)
        #expect(records[2][.bodyFatPercentage] == 19.2)
    }

    @Test("Reads paired segment diagrams only with explicit orientation and complete geometry")
    func diagrams() throws {
        let rows: [[(Double, String)]] = [
            [(0.1, "Weight 75 kg")],
            [(0.1, "Segmental Lean Analysis"), (0.38, "Segmental Fat Analysis")],
            [(0.1, "Below"), (0.2, "Above"), (0.4, "Below"), (0.5, "Normal")],
            [(0.05, "Right"), (0.15, "Normal"), (0.25, "Left"), (0.35, "Right"), (0.45, "Above"), (0.55, "Left")],
            [(0.1, "Normal"), (0.2, "Above"), (0.4, "Above"), (0.5, "Normal")]
        ]
        let page = boxes(for: rows)
        let current = try #require(parser.parse(boxes: page).first)
        #expect(current.muscleGrades[.rightArm] == .below)
        #expect(current.muscleGrades[.leftArm] == .above)
        #expect(current.fatGrades[.trunk] == .above)
        #expect(current.fatGrades[.leftLeg] == .standard)
        #expect(parser.parse(boxes: Array(page.dropLast())).first?.muscleGrades.isEmpty == true)
    }

    @Test("Exercise tables use shared activity keys across languages")
    func activities() throws {
        let current = try #require(parser.parse(text: "Weight 70\n게이트볼 109 Boxing 212 剣道 205 라켓볼 254 テコンドー 291").first)
        #expect(current.exerciseCalories == ["gateball": 109, "boxing": 212, "kendo": 205, "racquetball": 254, "taekwondo": 291])
        #expect(Set(current.exerciseCalories.keys).isSubset(of: InBodyMeasurement.exercises))
    }

    private func boxes(for rows: [[(Double, String)]]) -> [InBodyReportParser.Box] {
        rows.enumerated().flatMap { row, columns in
            columns.map { x, text in
                InBodyReportParser.Box(text: text, bounds: CGRect(x: x, y: 0.95 - Double(row) * 0.04, width: 0.08, height: 0.02))
            }
        }
    }

    @Test("Reads only complete aligned history columns, excluding the current date")
    func history() throws {
        let page = """
        2024-05-03 08:40
        Weight 70.2
        Body Composition History
        Weight (kg) 72.0 71.4 70.2
        SMM (kg) 31.0 31.5 32.1
        PBF (%) 20.0 19.2 17.8
        24.03.03 24.04.03 24.05.03
        08:40 08:40 08:40
        """
        let records = parser.parse(text: page)
        try #require(records.count == 3)
        #expect(!records[0].isHistorical)
        #expect(records[1].isHistorical && records[1].isValid())
        #expect(records[1].values == [.weight: 72, .skeletalMuscleMass: 31, .bodyFatPercentage: 20])
        #expect(records[2][.weight] == 71.4)
        #expect(parser.parse(text: page.replacing("31.5 ", with: "")).count == 1)
        #expect(parser.parse(text: page.replacing("08:40 ", with: "")).count == 1)
    }

    @Test("Rejects incompatible units, isolated ranges, impossible results and unlabelled numbers", arguments: [
        "", "123456 Name", "Age 37", "PBF 105%", "체중 -4 kg", "Weight 150 lbs", "Weight (57.5 - 77.8)",
        "Body Fat Mass 12%", "Percent body fat 15 kg", "SMM 32.1 33.2", "Height 5'11", "Weight 500kg"
    ])
    func rejectsAmbiguousValues(text: String) {
        #expect(parser.parse(text: text).isEmpty)
    }

    @Test("Does not supply a time or silently normalize an invalid date", arguments: [
        "2024.02.30 12:30", "2024-05-01", "2024.01.01 29:10", "2099-12-31 12:00"
    ])
    func invalidDate(stamp: String) throws {
        let record = try #require(parser.parse(text: stamp + "\nBMI 22.1").first)
        #expect(record.date == nil)
        #expect(!record.isValid())
    }

    @Test("Validates metric bounds and rejects nonfinite, inconsistent and unresolved values")
    func validation() {
        let now = Date()
        for metric in InBodyMetric.allCases {
            #expect(metric.accepts(metric.validRange.lowerBound))
            #expect(metric.accepts(metric.validRange.upperBound))
            #expect(!metric.accepts(.infinity))
            #expect(!metric.accepts(.nan))
        }
        #expect(!InBodyMetric.age.accepts(13.5))
        #expect(!InBodyMeasurement().isValid())
        #expect(!InBodyMeasurement(date: now, values: [.age: 42]).isValid())
        #expect(!InBodyMeasurement(date: now.addingTimeInterval(1), values: [.weight: 70]).isValid(at: now))
        var record = InBodyMeasurement(date: now, values: [.bodyFatPercentage: 0, .weight: 70])
        #expect(record.isValid(at: now))
        record[.bodyFatMass] = 71
        #expect(!record.isValid())
        record[.bodyFatMass] = nil
        record[.leanBodyMass] = 45
        record[.skeletalMuscleMass] = 48
        #expect(!record.isValid())
        record[.leanBodyMass] = nil
        record.uncertainMetrics.insert(.weight)
        #expect(!record.isValid())
        record.uncertainMetrics.removeAll()
        record.isHistorical = true
        #expect(record.isValid())
        record[.score] = 92
        #expect(!record.isValid())
    }

    #if os(iOS)
    @MainActor
    @Test("Bounds report preview decoding to the requested pixel size")
    func previewThumbnail() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1600), format: format)
        let data = renderer.pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2400, height: 1600))
        }
        let image = try #require(InBodyReportRecognizer.thumbnail(from: data, maxEdge: 1400))
        #expect(image.width == 1400)
        #expect(abs(image.height - 933) <= 1)
        #expect(InBodyReportRecognizer.thumbnail(from: Data(), maxEdge: 1400) == nil)
    }

    @Test("Rejects invalid files and excessive page counts before decoding them")
    func invalidFiles() async {
        let recognizer = InBodyReportRecognizer()
        await #expect(throws: InBodyReportRecognizer.RecognitionError.invalidDocument) {
            try await recognizer.recognizePDF(data: Data())
        }
        await #expect(throws: InBodyReportRecognizer.RecognitionError.exceedsLimit) {
            try await recognizer.recognize(images: Array(repeating: Data(), count: InBodyReportRecognizer.maxPages + 1))
        }
    }

    @MainActor
    @Test("Extracts exact digits from a synthetic text PDF")
    func pdfText() async throws {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 500, height: 700))
        let data = renderer.pdfData { page in
            page.beginPage()
            let rows = ["2024.10.05 07:30", "Weight 68.5 kg", "SMM 30.8 kg", "PBF 17.8 %"]
            for (index, row) in rows.enumerated() {
                (row as NSString).draw(at: CGPoint(x: 20, y: 20 + index * 40), withAttributes: [.font: UIFont.systemFont(ofSize: 18)])
            }
        }
        let result = try await InBodyReportRecognizer().recognizePDF(data: data)
        let record = try #require(result.first)
        #expect(record.isValid())
        #expect(record[.weight] == 68.5)
        #expect(record[.skeletalMuscleMass] == 30.8)
        #expect(record[.bodyFatPercentage] == 17.8)
    }
    #endif
}
