import Foundation
import Testing
#if os(iOS)
import UIKit
#endif
@testable import DUNE

@Suite("InBodyReportParser")
struct InBodyReportParserTests {
    private let parser = InBodyReportParser()

    @Test("InBody CSV reads several dates, optional values and regional detail")
    func csvMultipleDates() throws {
        let csv = """
        날짜,측정장비,체중(kg),골격근량(kg),체지방량(kg),BMI(kg/m²),체지방률(%),오른팔 근육량(kg),몸통 체지방(kg),오른팔 세포외수분비,인바디나이,상체좌우
        20240102103000,270,70,31,14,23,20,2.7,6.2,0.38,42,0
        20240102183000,H20N,71,31.2,14.2,23.1,20,-,-,-,-,-
        20231230100000,970,72,32,15,24,21,2.8,6.5,0.39,43,1
        """
        let records = try InBodyCSVParser().parse(Data(("\u{FEFF}" + csv).replacingOccurrences(of: "\n", with: "\r\n").utf8), timeZone: TimeZone(secondsFromGMT: 0)!)
        #expect(records.count == 3)
        #expect(records.first?[.weight] == 71)
        #expect(records.first?[.leanBodyMass] == 56.8)
        #expect(records.first?.regionalMuscleMass == nil)
        #expect(records[1].regionalMuscleMass?[.rightArm] == 2.7)
        #expect(records[1].regionalFatMass?[.trunk] == 6.2)
        #expect(records[1].regionalWaterRatio?[.rightArm] == 0.38)
        #expect(records[1].csvValues?[.bodyAge] == 42)
        #expect(records[1].csvValues?[.upperLeftRightBalance] == 0)
        #expect(records[1].muscleGrades.isEmpty)
        #expect(records.allSatisfy { !$0.isHistorical && $0.isValid() })
    }

    @Test("CSV accepts reordered headers and quoted fields, deduplicates minutes and rejects invalid data")
    func csvHeaderAndInvalidRows() throws {
        let csv = "Weight (kg),\"Date\",Device\n70,20240102103000,270\n71,20240102103001,270"
        let records = try InBodyCSVParser().parse(Data(csv.utf8))
        #expect(records.count == 1 && records.first?[.weight] == 71)
        #expect(throws: InBodyCSVParser.ParseError.self) {
            try InBodyCSVParser().parse(Data("Date,Weight\n20240230103000,70".utf8))
        }
        #expect(throws: InBodyCSVParser.ParseError.self) {
            try InBodyCSVParser().parse(Data("Date,Weight\n20240102103000,999".utf8))
        }
    }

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

    @Test("Reads the value below graph ticks and keeps sidebar scales out of the measurement")
    func graphReadings() throws {
        func box(_ text: String, _ x: CGFloat, _ y: CGFloat, _ confidence: Float = 1) -> InBodyReportParser.Box {
            .init(text: text, bounds: CGRect(x: x, y: y - 0.006, width: 0.05, height: 0.012), confidence: confidence)
        }
        let page = [
            box("체중 73.1", 0.1, 0.8), box("제지방량 55.9 kg", 0.65, 0.78),
            box("49.8~60.9", 0.82, 0.78, 0.3),
            box("BMI", 0.03, 0.514), box("10.0", 0.15, 0.517), box("15.0 18.5 22.0 25.0", 0.23, 0.517),
            box("Body Mass Index (kg/m)", 0.03, 0.508), box("- 24.7", 0.32, 0.504, 0.3),
            box("체지방률", 0.03, 0.485), box("0.0 5.0 10.0 15.0", 0.16, 0.488),
            box("23.5", 0.36, 0.473),
            box("복부지방률", 0.65, 0.62), box("0.90", 0.68, 0.594), box("0.80 0.90", 0.84, 0.608),
            box("내장지방레벨", 0.65, 0.57), box("7", 0.7, 0.545), box("10", 0.86, 0.555)
        ]
        let record = try #require(parser.parse(boxes: page).first)
        #expect(record[.bodyMassIndex] == 24.7)
        #expect(record[.bodyFatPercentage] == 23.5)
        #expect(record[.waistHipRatio] == 0.9)
        #expect(record[.visceralFatLevel] == 7)
        #expect(record.uncertainMetrics == [.bodyMassIndex])
        let missing = try #require(parser.parse(boxes: page.filter { $0.text != "- 24.7" }).first)
        #expect(missing[.bodyMassIndex] == nil)
    }

    @Test("Finds assessment rows even when OCR drops a letter in the English heading",
          arguments: ["비만평가", "Obesity Evaluation", "obesiy Evaluation"])
    func groupedAssessmentLabels(heading: String) throws {
        let page = boxes(for: [[(0.65, heading)], [(0.65, "B M I 표준 저체중 과체중")], [(0.65, "체지방률 표준 경도비만 비만")]])
        let assessment = try #require(parser.obesityAssessment(boxes: page))
        #expect(assessment.bmi.midY > assessment.bodyFat.midY)
        #expect(assessment.prefersKorean == (heading == "비만평가"))
        #expect(parser.hasAssessmentSections(text: heading))
        #expect(parser.obesityAssessment(boxes: page.dropLast()) == nil)
    }

    @Test("Reads paired segment diagrams with explicit orientation and keeps readable parts")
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
        let partial = try #require(parser.parse(boxes: Array(page.dropLast())).first)
        #expect(partial.muscleGrades[.rightArm] == .below)
        #expect(partial.muscleGrades.count == 5)
        #expect(partial.fatGrades[.rightLeg] == .above)
        #expect(partial.fatGrades[.leftLeg] == nil)
    }

    @Test("Reads staggered Korean grade cells without shifting the left and right body regions")
    func staggeredDiagrams() throws {
        func box(_ text: String, _ x: CGFloat, _ y: CGFloat, _ confidence: Float = 1) -> InBodyReportParser.Box {
            .init(text: text, bounds: CGRect(x: x - 0.015, y: y - 0.006, width: 0.03, height: 0.012), confidence: confidence)
        }
        let page = [
            box("Weight 67 kg", 0.15, 0.90),
            box("Sogmental Lean Analysis", 0.08, 0.42), box("부위별체지방분석", 0.38, 0.421),
            box("표준 이하", 0.10, 0.36), box("표준", 0.24, 0.356),
            box("표준", 0.40, 0.365), box("표준 이상", 0.54, 0.36),
            box("왼", 0.04, 0.305), box("오른", 0.28, 0.307),
            box("표준", 0.16, 0.301), box("왼", 0.35, 0.305),
            box("오른", 0.59, 0.307), box("표준 이하", 0.47, 0.314, 0.3),
            box("표준 이상", 0.10, 0.25), box("표준", 0.24, 0.254),
            box("표준 이하", 0.40, 0.25), box("표준", 0.54, 0.255)
        ]
        var record = try #require(parser.parse(boxes: page).first)
        #expect(record.muscleGrades == [.leftArm: .below, .rightArm: .standard,
                                       .trunk: .standard, .leftLeg: .above, .rightLeg: .standard])
        #expect(record.fatGrades[.trunk] == nil)
        parser.applyDiagramGrades(boxes: page + [box("표준 이하", 0.47, 0.311)], to: &record)
        #expect(record.fatGrades == [.leftArm: .standard, .rightArm: .above,
                                    .trunk: .below, .leftLeg: .below, .rightLeg: .standard])
    }

    @Test("Faint diagram labels require matching readings in the same cell")
    func repeatedDiagramLabels() throws {
        var page = boxes(for: [
            [(0.03, "부위별근육분석"), (0.34, "부위별체지방분석")],
            [(0.06, "표준"), (0.21, "표준")],
            [(0.01, "왼"), (0.25, "오른"), (0.32, "왼"), (0.56, "오른")],
            [(0.37, "표준"), (0.52, "표준")]
        ])
        page[2].confidence = 0.5
        page[8].confidence = 0.3
        func read(_ enhanced: [InBodyReportParser.Box]) -> InBodyMeasurement {
            var record = InBodyMeasurement()
            parser.applyDiagramGrades(boxes: page, enhanced: enhanced, to: &record)
            return record
        }
        let single = read([])
        #expect(single.muscleGrades[.leftArm] == nil)
        #expect(single.fatGrades[.leftLeg] == nil)

        let arm = InBodyReportParser.Box(text: "표준", bounds: page[2].bounds.offsetBy(dx: 0.002, dy: 0.001),
                                         confidence: 0.5)
        let conflicting = InBodyReportParser.Box(text: "표준 이상", bounds: page[8].bounds, confidence: 0.3)
        let partial = read([arm, conflicting])
        #expect(partial.muscleGrades[.leftArm] == .standard)
        #expect(partial.fatGrades[.leftLeg] == nil)
        let agreed = read([arm, page[8]])
        #expect(agreed.muscleGrades[.leftArm] == .standard)
        #expect(agreed.fatGrades[.leftLeg] == .standard)

        // Overlapping boxes on opposite sides of the arm/trunk boundary must not corroborate.
        page[2] = .init(text: "표준", bounds: CGRect(x: 0.11, y: 0.81, width: 0.08, height: 0.04), confidence: 0.5)
        let trunk = InBodyReportParser.Box(text: "표준", bounds: page[2].bounds.offsetBy(dx: 0, dy: -0.02),
                                           confidence: 0.5)
        let crossed = read([trunk, page[8]])
        #expect(crossed.muscleGrades[.leftArm] == nil)
        #expect(crossed.muscleGrades[.trunk] == nil)
        #expect(crossed.fatGrades[.leftLeg] == .standard)
    }

    @Test("Unselected obesity options do not set a grade from the printed legend")
    func printedObesityOptions() throws {
        let record = try #require(parser.parse(text: "Weight 65 kg\nBMI 23.4 표준 저체중 과체중\n체지방률 21.4% 표준 경도비만 비만").first)
        #expect(record.bmiGrade == nil)
        #expect(record.bodyFatGrade == nil)
        #expect(InBodyReportParser.obesityOptions(in: "표준 경도비만 비만").map(\.1) == [.standard, .above, .above])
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

    @Test("The review shows a low-confidence printed timestamp and requires confirmation before saving")
    func uncertainExamDate() throws {
        let page: [InBodyReportParser.Box] = [
            .init(text: "검사일시", bounds: CGRect(x: 0.46, y: 0.92, width: 0.08, height: 0.012)),
            .init(text: "2024.12.25.15:44", bounds: CGRect(x: 0.46, y: 0.90, width: 0.15, height: 0.012), confidence: 0.5),
            .init(text: "체중 70.0", bounds: CGRect(x: 0.3, y: 0.7, width: 0.15, height: 0.012))
        ]
        var current = try #require(parser.parse(boxes: page).first)
        let date = try #require(current.date)
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        #expect(parts == DateComponents(year: 2024, month: 12, day: 25, hour: 15, minute: 44))
        #expect(current.uncertainDate == true)
        #expect(!current.isValid())
        let split = [
            page[0],
            InBodyReportParser.Box(text: "2024.12.25.", bounds: CGRect(x: 0.46, y: 0.90, width: 0.1, height: 0.012)),
            InBodyReportParser.Box(text: "15:44", bounds: CGRect(x: 0.57, y: 0.90, width: 0.05, height: 0.012)),
            page[2]
        ]
        let clear = try #require(parser.parse(boxes: split).first)
        #expect(clear.date == date)
        #expect(clear.isValid())
        current.uncertainDate = nil
        #expect(current.isValid())
        let encoded = try JSONEncoder().encode(current)
        #expect(try JSONDecoder().decode(InBodyMeasurement.self, from: encoded) == current)
    }

    @Test("Recovers fat mass from the graph and protein from a second reading of the table")
    func missingCompositionReadings() throws {
        func box(_ text: String, _ x: CGFloat, _ y: CGFloat) -> InBodyReportParser.Box {
            .init(text: text, bounds: CGRect(x: x, y: y, width: 0.05, height: 0.012))
        }
        let page = [
            box("체수분 (L) 40.0", 0.3, 0.82), box("무기질 (kg)", 0.3, 0.78),
            box("체지방량", 0.03, 0.61), box("40 60 80 100 160", 0.16, 0.613),
            box("• 16.4", 0.33, 0.599)
        ]
        var record = try #require(parser.parse(boxes: page).first)
        #expect(record[.bodyFatMass] == 16.4)
        #expect(record[.protein] == nil)
        #expect(parser.compositionBounds(boxes: page) != nil)
        parser.applyCompositionReadings(boxes: boxes(for: [
            [(0.1, "단백질"), (0.3, "10.8 (9.2~12.4)")],
            [(0.1, "체지방량"), (0.3, "16.4 (8.0~15.0)")]
        ]), to: &record)
        #expect(record[.protein] == 10.8)
        #expect(record.ranges[.protein] == .init(lower: 9.2, upper: 12.4))
        #expect(record.ranges[.bodyFatMass] == .init(lower: 8, upper: 15))
        #expect(record.uncertainMetrics.isEmpty)
        let missing = try #require(parser.parse(boxes: page.dropLast().map { $0 }).first)
        #expect(missing[.bodyFatMass] == nil)
        let rangeOnly = try #require(parser.parse(text: "체중 70\n단백질 (9.2~12.4)").first)
        #expect(rangeOnly[.protein] == nil)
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
    @Test("Distinguishes marked and empty printed assessment checkboxes")
    func checkedBoxes() throws {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 80), format: format)
        let image = renderer.image { output in
            let context = output.cgContext
            context.setFillColor(UIColor.white.cgColor)
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 80))
            context.setStrokeColor(UIColor.black.cgColor)
            context.setLineWidth(2)
            context.stroke(CGRect(x: 24, y: 20, width: 14, height: 14))
            context.stroke(CGRect(x: 104, y: 20, width: 14, height: 14))
            context.setLineWidth(3)
            context.move(to: CGPoint(x: 105, y: 25))
            context.addLine(to: CGPoint(x: 110, y: 31))
            context.addLine(to: CGPoint(x: 118, y: 21))
            context.strokePath()
        }
        let cgImage = try #require(image.cgImage)
        let raster = try #require(InBodyReportRecognizer.CheckboxRaster(image: cgImage))
        #expect(!raster.isChecked(wordLeft: 42, centerY: 27, lineHeight: 17))
        #expect(raster.isChecked(wordLeft: 122, centerY: 27, lineHeight: 17))
        #expect(!raster.isChecked(wordLeft: 182, centerY: 27, lineHeight: 17))
    }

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
