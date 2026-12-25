import CoreGraphics
import Foundation

/// One page at a time. Nothing in this parser depends on the app's display language.
struct InBodyReportParser: Sendable {
    struct Box: Sendable {
        let text: String
        let bounds: CGRect  // Normalized Vision coordinates with origin at the bottom left.
        var confidence: Float = 1
    }

    private struct Row {
        var text: String
        var uncertain: Bool
    }

    func parse(boxes: [Box]) -> [InBodyMeasurement] {
        let ordered = boxes.prefix(1200).filter {
            $0.bounds.midY.isFinite && $0.bounds.midX.isFinite && $0.bounds.height > 0
        }.sorted { $0.bounds.midY > $1.bounds.midY }
        var rows: [[Box]] = []
        for box in ordered {
            if let anchor = rows.last?.first,
               abs(anchor.bounds.midY - box.bounds.midY) <= min(anchor.bounds.height, box.bounds.height) * 0.55 {
                rows[rows.count - 1].append(box)
            } else {
                rows.append([box])
            }
        }
        let lines = rows.map { $0.sorted { $0.bounds.minX < $1.bounds.minX } }
        // Detect the sidebar from repeated metric labels. Do not split a single-column
        // report, or the identity/header row which spans both columns.
        let markers = ordered.filter { box in
            box.bounds.minX > 0.5 && Self.labels.fields(in: Self.normalize(box.text)).contains {
                [.targetWeight, .weightControl, .fatControl, .muscleControl, .visceralFatLevel,
                 .recommendedCalorieIntake, .basalMetabolicRate, .score].contains($0.0)
            }
        }
        let separator = markers.map(\.bounds.minX).sorted().dropFirst(markers.count / 2).first
        let columns: [[[Box]]]
        if let separator, markers.filter({ abs($0.bounds.minX - separator) < 0.04 }).count >= 3 {
            let start = markers.first?.bounds.midY ?? 0
            func sidebar(_ box: Box) -> Bool {
                box.bounds.midY <= start + box.bounds.height && box.bounds.minX >= separator - 0.03
            }
            columns = [lines.map { $0.filter { !sidebar($0) } }, lines.map { $0.filter(sidebar) }]
        } else {
            columns = [lines]
        }
        var pageRows: [Row] = []
        for column in columns {
            let groups = column.filter { !$0.isEmpty }
            for (index, boxes) in groups.enumerated() {
                let text = boxes.map(\.text).joined(separator: " ")
                let normalized = Self.normalize(text)
                let uncertain = boxes.contains {
                    $0.confidence < 0.6 && $0.text.contains(/[0-9]/) &&
                    !Self.normalize($0.text).contains(/^\s*\(?\s*[0-9.,]+\s*[~〜-]\s*[0-9.,]+\s*\)?\s*$/)
                }
                pageRows.append(Row(text: text, uncertain: uncertain))
                // Some forms place height, age and sex in the row under the labels.
                if let header = normalized.firstMatch(of: /([0-9]{2,3}(?:[.,][0-9]+)?)\s*cm\s+([0-9]{1,3})\s+(male|female|남성|여성|男|女)/) {
                    pageRows.append(Row(text: "Height \(header.1) Age \(header.2)", uncertain: true))
                    // A low-confidence timestamp must not hide a separately read profile.
                    if !uncertain || boxes.contains(where: {
                        $0.confidence >= 0.6 && Self.normalize($0.text) == header.3
                    }) {
                        pageRows.append(Row(text: "Sex \(header.3)", uncertain: false))
                    }
                }
                // The score and BMI graph value may sit on their own baseline. Only
                // link a single candidate directly below its label and require review.
                guard index > 0, let previous = groups[index - 1].first, let box = boxes.first,
                      previous.bounds.midY - box.bounds.midY < max(previous.bounds.height, box.bounds.height) * 2.5
                else { continue }
                let prior = Self.labels.fields(in: Self.normalize(previous.text)).first?.0
                if prior == .score, normalized.contains(#/[0-9]+\s*/\s*100/#) {
                    pageRows.append(Row(text: "InBody Score " + text, uncertain: true))
                }
                if prior == .bodyMassIndex, let value = boxes.last,
                   value.bounds.minX > previous.bounds.maxX,
                   Self.normalize(value.text).wholeMatch(of: /[0-9]+[.,][0-9]+/) != nil {
                    pageRows.append(Row(text: "BMI " + value.text, uncertain: true))
                }
            }
            // A history title only applies to its own column.
            pageRows.append(Row(text: "", uncertain: false))
        }
        var records = parse(pageRows)
        if let current = records.first, !current.isHistorical {
            applyGraphReadings(boxes: ordered, to: &records[0])
            applySidebarReadings(boxes: ordered, to: &records[0])
            applyDiagramGrades(boxes: ordered, to: &records[0])
        }
        return records
    }

    // Use the aligned composition labels to isolate the table from the sidebar
    // and the graph. The printed value and its reference interval share a cell.
    func compositionBounds(boxes: [Box]) -> CGRect? {
        let labels = boxes.compactMap { box -> (InBodyMetric, CGRect)? in
            let fields = Self.labels.fields(in: Self.normalize(box.text))
            guard fields.count == 1, let (metric, _) = fields.first,
                  [.totalBodyWater, .protein, .minerals, .bodyFatMass].contains(metric) else { return nil }
            return (metric, box.bounds)
        }
        guard let water = labels.first(where: { $0.0 == .totalBodyWater })?.1,
              let lower = labels.first(where: {
                  $0.0 != .totalBodyWater && abs($0.1.minX - water.minX) < 0.05 &&
                  water.midY - $0.1.midY > 0.01 && water.midY - $0.1.midY < 0.10
        }) else { return nil }
        let left = max(0, min(water.minX, lower.1.minX) - 0.025)
        let top = min(1, water.maxY + 0.01)
        let bottom = max(0, water.midY - 0.085)
        return CGRect(x: left, y: bottom, width: min(0.35, 1 - left), height: top - bottom)
    }

    func applyCompositionReadings(boxes: [Box], to result: inout InBodyMeasurement) {
        guard let reading = parse(boxes: boxes).first, !reading.isHistorical else { return }
        for metric in [InBodyMetric.protein, .bodyFatMass] {
            guard let value = reading[metric] else { continue }
            if let existing = result[metric], existing != value {
                result.uncertainMetrics.insert(metric)
                continue
            }
            result[metric] = value
            if let range = reading.ranges[metric] { result.ranges[metric] = range }
            if reading.uncertainMetrics.contains(metric) { result.uncertainMetrics.insert(metric) }
        }
    }

    // The sidebar prints the reading under the heading, to the left of the scale.
    private func applySidebarReadings(boxes: [Box], to result: inout InBodyMeasurement) {
        for heading in boxes {
            guard let (metric, suffix) = Self.labels.fields(in: Self.normalize(heading.text)).first,
                  metric == .waistHipRatio || metric == .visceralFatLevel,
                  result[metric] == nil, !suffix.contains(/[0-9]/) else { continue }
            let candidates = boxes.filter {
                let offset = heading.bounds.midY - $0.bounds.midY
                return offset > 0 && offset < 0.04 && $0.bounds.midX >= heading.bounds.minX &&
                    $0.bounds.midX < heading.bounds.minX + 0.12 &&
                    Self.normalize($0.text).wholeMatch(of: /[0-9]+(?:[.,][0-9]+)?/) != nil
            }
            guard candidates.count == 1, let box = candidates.first,
                  let value = Double(Self.normalize(box.text).replacing(",", with: ".")), metric.accepts(value) else { continue }
            result[metric] = value
            if box.confidence < 0.6 { result.uncertainMetrics.insert(metric) }
        }
    }

    // The graph scale sits above the bar. The printed result is on a separate
    // baseline, often prefixed by a fragment of the bar recognized as a dash.
    private func applyGraphReadings(boxes: [Box], to result: inout InBodyMeasurement) {
        for label in boxes {
            let fields = Self.labels.fields(in: Self.normalize(label.text))
            guard let (metric, suffix) = fields.first, fields.count == 1,
                  [.bodyMassIndex, .bodyFatPercentage, .skeletalMuscleMass, .bodyFatMass].contains(metric),
                  !suffix.contains(/[0-9]/) else { continue }
            let nearby = boxes.filter {
                $0.bounds.minX > label.bounds.maxX && $0.bounds.minX < label.bounds.minX + 0.58 &&
                abs($0.bounds.midY - label.bounds.midY) < label.bounds.height * 1.6
            }
            // A table cell containing a value and two range bounds is not a graph.
            guard !nearby.contains(where: { $0.text.contains(/[~〜]/) }) else { continue }
            let ticks = nearby.filter { $0.bounds.midY >= label.bounds.midY - label.bounds.height * 0.25 }
            guard ticks.flatMap({ $0.text.matches(of: /[0-9]+(?:[.,][0-9]+)?/) }).count >= 3 else { continue }
            let readings = nearby.compactMap { box -> (Double, Float)? in
                guard label.bounds.midY - box.bounds.midY > label.bounds.height * 0.45,
                      let match = Self.normalize(box.text).wholeMatch(of: /\s*[-•·]?\s*([0-9]+[.,][0-9]+)\s*%?\s*/),
                      let value = Self.number(match.1), metric.accepts(value) else { return nil }
                return (value, box.confidence)
            }
            guard readings.count == 1, let (value, confidence) = readings.first else {
                if result[metric] != nil { result.uncertainMetrics.insert(metric) }
                continue
            }
            let existing = result[metric]
            if let existing, existing != value, !result.uncertainMetrics.contains(metric) {
                result.uncertainMetrics.insert(metric)
                continue
            }
            result[metric] = value
            if confidence < 0.6 || label.confidence < 0.6 || existing != nil && existing != value {
                result.uncertainMetrics.insert(metric)
            }
        }
    }

    private struct DiagramPanels {
        let muscle: CGRect
        let fat: CGRect
    }

    private static func diagramPanels(_ boxes: [Box]) -> DiagramPanels? {
        let muscleHeaders = boxes.filter {
            Self.normalize($0.text).contains(/부위별\s*근육|s[eoa]gmental (lean|muscle)|部位別筋肉|节段肌肉/)
        }
        let fatHeaders = boxes.filter {
            Self.normalize($0.text).contains(/부위별\s*(체)?지방|s[eoa]gmental fat|部位別脂肪|节段脂肪/)
        }
        for muscle in muscleHeaders {
            guard let fat = fatHeaders.first(where: {
                $0.bounds.minX > muscle.bounds.minX + 0.12 &&
                abs($0.bounds.midY - muscle.bounds.midY) < 0.035
            }) else { continue }
            let spacing = fat.bounds.minX - muscle.bounds.minX
            let left = max(0, muscle.bounds.minX - spacing * 0.22)
            let split = fat.bounds.minX - spacing * 0.12
            let right = min(1, fat.bounds.minX + spacing)
            let top = min(1, max(muscle.bounds.maxY, fat.bounds.maxY) + 0.012)
            let bottom = max(0, min(muscle.bounds.midY, fat.bounds.midY) - 0.23)
            return DiagramPanels(
                muscle: CGRect(x: left, y: bottom, width: split - left, height: top - bottom),
                fat: CGRect(x: split, y: bottom, width: right - split, height: top - bottom)
            )
        }
        return nil
    }

    func diagramBounds(boxes: [Box]) -> CGRect? {
        guard let panels = Self.diagramPanels(boxes) else { return nil }
        return panels.muscle.union(panels.fat)
    }

    // Printed side markers fix the orientation of each diagram. Assign cells
    // independently using their positions; missing cells must not shift the map.
    func applyDiagramGrades(boxes: [Box], enhanced: [Box] = [], to result: inout InBodyMeasurement) {
        guard let panels = Self.diagramPanels(boxes) else { return }
        let readings = boxes + enhanced
        for (panel, muscle) in [(panels.muscle, true), (panels.fat, false)] {
            let cells = readings.filter { panel.contains(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY)) }
            let sides = cells.compactMap { box -> (Box, Bool)? in
                let label = Self.normalize(box.text).trimmingCharacters(in: .whitespacesAndNewlines)
                if label.wholeMatch(of: /왼(쪽)?|left|左/) != nil { return (box, true) }
                if label.wholeMatch(of: /오른(쪽)?|right|右/) != nil { return (box, false) }
                return nil
            }
            guard let left = sides.min(by: { $0.0.bounds.midX < $1.0.bounds.midX }),
                  let right = sides.max(by: { $0.0.bounds.midX < $1.0.bounds.midX }),
                  left.1 != right.1,
                  right.0.bounds.midX - left.0.bounds.midX > panel.width * 0.45,
                  abs(left.0.bounds.midY - right.0.bounds.midY) < 0.035 else { continue }
            let centerX = (left.0.bounds.midX + right.0.bounds.midX) / 2
            let centerY = (left.0.bounds.midY + right.0.bounds.midY) / 2
            let span = right.0.bounds.midX - left.0.bounds.midX
            var original: [InBodyRegion: Set<InBodyGrade>] = [:]
            var magnified: [InBodyRegion: Set<InBodyGrade>] = [:]
            var confident: Set<InBodyRegion> = []
            for (index, cell) in readings.enumerated() where cell.confidence >= 0.3 {
                guard panel.contains(CGPoint(x: cell.bounds.midX, y: cell.bounds.midY)) else { continue }
                let label = Self.normalize(cell.text).trimmingCharacters(in: .whitespacesAndNewlines)
                guard let grade = Self.diagramGrade(label) else { continue }
                let dx = cell.bounds.midX - centerX
                let dy = cell.bounds.midY - centerY
                let region: InBodyRegion
                if abs(dy) <= 0.018 {
                    guard abs(dx) <= span * 0.25 else { continue }
                    region = .trunk
                } else {
                    guard abs(dx) >= span * 0.12, abs(dx) <= span * 0.59, abs(dy) <= 0.12 else { continue }
                    let leftSide = dx < 0 ? left.1 : right.1
                    region = dy > 0 ? (leftSide ? .leftArm : .rightArm) : (leftSide ? .leftLeg : .rightLeg)
                }
                if index < boxes.count {
                    original[region, default: []].insert(grade)
                } else {
                    magnified[region, default: []].insert(grade)
                }
                if cell.confidence >= 0.6 { confident.insert(region) }
            }
            for region in InBodyRegion.allCases {
                let first = original[region] ?? []
                let second = magnified[region] ?? []
                let grades = first.union(second)
                // Faint labels must agree across both reads of the same body region.
                guard grades.count == 1, confident.contains(region) || first == second else { continue }
                if muscle { result.muscleGrades[region] = grades.first }
                else { result.fatGrades[region] = grades.first }
            }
        }
    }

    private static func diagramGrade(_ text: String) -> InBodyGrade? {
        guard text.wholeMatch(of: /표준\s*(이하|미만|이상|초과)?|정상|부족|과다|under|below|low|over|above|high|standard|normal|標準|标准|正常|低い|少ない|偏低|低于标准|高い|多い|偏高|高于标准/) != nil
        else { return nil }
        return grade(text)
    }

    struct ObesityAssessment {
        let bounds: CGRect
        let bmi: CGRect
        let bodyFat: CGRect
        let prefersKorean: Bool
    }

    // Vision can omit the "t" in the English heading on InBody270 reports.
    private static func hasObesityHeading(_ line: String) -> Bool {
        line.contains(/비만\s*평가|obesit?y evaluation|肥満評価|肥胖评估|肥胖評估/)
    }

    func obesityAssessment(boxes: [Box]) -> ObesityAssessment? {
        guard let heading = boxes.first(where: {
            Self.hasObesityHeading(Self.normalize($0.text))
        }) else { return nil }
        let options = boxes.filter {
            $0.bounds.minX >= heading.bounds.minX - 0.025 &&
            $0.bounds.minX < heading.bounds.minX + 0.10 &&
            $0.bounds.midY < heading.bounds.midY &&
            heading.bounds.midY - $0.bounds.midY < 0.10
        }
        guard let bmi = options.first(where: {
            Self.normalize($0.text).contains(/^b\s*m\s*i\b/)
        }), let fat = options.first(where: {
            Self.normalize($0.text).contains(/^체\s*지\s*방\s*률|^percent\s*body\s*fat|^body\s*fat\s*percentage|^体脂肪率|^体脂率|^體脂率/)
        }), bmi.bounds.midY > fat.bounds.midY else { return nil }
        let left = max(0, heading.bounds.minX - 0.015)
        let bottom = max(0, fat.bounds.minY - 0.016)
        let top = min(1, heading.bounds.maxY + 0.012)
        return ObesityAssessment(
            bounds: CGRect(x: left, y: bottom, width: 1 - left, height: top - bottom),
            bmi: bmi.bounds, bodyFat: fat.bounds,
            prefersKorean: heading.text.contains(/비만/)
        )
    }

    static func obesityOptions(in text: String) -> [(Range<String.Index>, InBodyGrade)] {
        text.matches(of: /(?i)심한\s*과체중|경도\s*비만|저체중|과체중|표준|정상|비만|severely\s*overweight|underweight|overweight|obese|obesity|standard|normal|低体重|標準|肥満|低體重|正常|超重|肥胖/).map { match in
            let label = normalize(String(match.0))
            let value: InBodyGrade
            if label.contains(/저체중|underweight|低体重|低體重/) { value = .below }
            else if label.contains(/표준|정상|standard|normal|標準|正常/) { value = .standard }
            else { value = .above }
            return (match.range, value)
        }
    }

    func hasAssessmentSections(text: String) -> Bool {
        text.prefix(64_000).split(whereSeparator: \.isNewline).contains {
            let line = Self.normalize(String($0))
            return Self.hasObesityHeading(line) ||
                line.contains(/부위별\s*(근육|체?지방)|segmental (lean|muscle|fat)|部位別(筋肉|脂肪)|节段(肌肉|脂肪)/)
        }
    }

    func parse(text: String) -> [InBodyMeasurement] {
        parse(text.prefix(64_000).split(whereSeparator: \.isNewline).prefix(500).map {
            Row(text: String($0), uncertain: false)
        })
    }

    private func parse(_ rows: [Row]) -> [InBodyMeasurement] {
        var result = InBodyMeasurement()
        var history = History()
        var inHistory = false
        var segment: Segment?
        for row in rows {
            let text = Self.normalize(row.text)
            guard !text.isEmpty else { inHistory = false; segment = nil; continue }
            if !row.uncertain {
                parseTables(text, into: &result)
                parseSegments(text, section: &segment, into: &result)
            }
            if text.contains(/신체\s*변화|체성분\s*변화|체성분\s*변동|체성분\s*이력|body composition history|体成分の推移|体成分履歴|体成分变化|身體成分歷史|historial de composicion/) {
                inHistory = true
                continue
            }
            let fields = Self.labels.fields(in: text)
            if inHistory {
                if !row.uncertain { history.read(text, fields: fields) }
                continue
            }
            if !row.uncertain {
                if result.deviceModel == nil,
                   let model = text.firstMatch(of: /inbody\s*([a-z]?[0-9]{1,3}[a-z]{0,2})\b/) {
                    result.deviceModel = "InBody" + model.1.uppercased()
                }
                if text.contains(/성별|性別|性别|\b(sex|gender|sexo|sexe|geschlecht)\b/) {
                    if text.contains(/여성|여자|女|\b(female|mujer|femme|weiblich|f)\b/) {
                        result.sex = "female"
                    } else if text.contains(/남성|남자|男|\b(male|hombre|homme|mannlich|m)\b/) {
                        result.sex = "male"
                    }
                }
            }
            // Preserve a readable timestamp for review even when Vision has low confidence.
            if (result.date == nil || (result.uncertainDate == true && !row.uncertain)),
               !text.contains(/birth|생년|生年月|出生/), let stamp = Self.timestamp(text) {
                result.date = stamp
                result.uncertainDate = row.uncertain ? true : nil
            }

            for (metric, field) in fields {
                if !row.uncertain, Self.obesityOptions(in: text).count <= 1, let grade = Self.grade(field) {
                    if metric == .bodyMassIndex { result.bmiGrade = grade }
                    if metric == .bodyFatPercentage { result.bodyFatGrade = grade }
                }
                guard let reading = Self.reading(field, metric: metric) else { continue }
                if let existing = result[metric], existing != reading.value {
                    result.uncertainMetrics.insert(metric)
                    continue
                }
                result[metric] = reading.value
                if let range = reading.range { result.ranges[metric] = range }
                if row.uncertain { result.uncertainMetrics.insert(metric) }
            }
        }
        var records = history.records(before: result.date)
        if result.values.keys.contains(where: { $0 != .age }) { records.insert(result, at: 0) }
        return records
    }

    private static func normalize(_ text: String) -> String {
        String(text.prefix(1024))
            .folding(options: [.widthInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
            .replacing(/[−–—]/, with: "-")
            .replacing(/\s+/, with: " ")
    }

    // Match whole Latin words, preferring the longest label (e.g. target weight before weight).
    // A right-hand column label terminates a field even when Vision returns one long line.
    private struct Labels<Key: Hashable & Sendable>: Sendable {
        let regex: NSRegularExpression?
        let keys: [String: Key]

        init(_ aliases: [Key: String]) {
            var alternatives: [String] = []
            var lookup: [String: Key] = [:]
            for (key, labels) in aliases {
                for label in labels.split(separator: "|") {
                    let words = InBodyReportParser.normalize(String(label)).split(separator: " ")
                    alternatives.append(words.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: #"\s*"#))
                    lookup[words.joined()] = key
                }
            }
            let patterns = alternatives.sorted { $0.count > $1.count }.joined(separator: "|")
            regex = try? NSRegularExpression(pattern: "(?<![a-z])(?:" + patterns + ")(?![a-z])")
            keys = lookup
        }

        func fields(in text: String) -> [(Key, String)] {
            let string = text as NSString
            let matches = regex?.matches(in: text, range: NSRange(location: 0, length: string.length)) ?? []
            var result: [(Key, String)] = []
            for (index, match) in matches.enumerated() {
                let label = string.substring(with: match.range).replacing(" ", with: "")
                guard let key = keys[label] else { continue }
                let start = NSMaxRange(match.range)
                let end = index + 1 < matches.count ? matches[index + 1].range.location : string.length
                result.append((key, string.substring(with: NSRange(location: start, length: end - start))))
            }
            return result
        }
    }

    private static let labels = Labels<InBodyMetric>([
        .weight: "체중|몸무게|weight|体重|體重|peso|poids|gewicht|peso corporal",
        .bodyFatPercentage: "체지방률|체지방율|percent body fat|body fat percentage|body fat %|pbf|体脂肪率|体脂率|體脂肪率|體脂率|porcentaje de grasa corporal|percentual de gordura corporal|taux de graisse corporelle|korperfettanteil",
        .leanBodyMass: "제지방량|제지방|lean body mass|fat free mass|fat-free mass|ffm|lbm|除脂肪量|除脂肪体重|去脂体重|去脂體重|masa libre de grasa|masse maigre|fettfreie masse",
        .skeletalMuscleMass: "골격근량|골격근|skeletal muscle mass|smm|骨格筋量|骨骼肌量|骨骼肌|masa muscular esqueletica|massa muscular esqueletica|masse musculaire squelettique|skelettmuskelmasse",
        .bodyMassIndex: "체질량 지수|신체질량 지수|body mass index|bmi|体重指数|身体质量指数|體重指數|imc|korpermasseindex",
        .height: "신장|키|height|身長|身高|altura|estatura|taille|große|korpergroße",
        .bodyFatMass: "체지방량|body fat mass|bfm|体脂肪量|体脂肪重量|體脂肪量|脂肪量|masa grasa corporal|masse grasse|korperfettmasse",
        .totalBodyWater: "체수분|총 체수분|total body water|tbw|体水分量|身体水分|身體水分|agua corporal total|eau corporelle totale",
        .protein: "단백질|protein|proteins|タンパク質|たんぱく質|蛋白质|蛋白質|proteina|proteinas|proteines",
        .minerals: "무기질|minerals|mineral|ミネラル|无机盐|無機鹽|礦物質|minerales|mineraux",
        .score: "인바디 점수|inbody score|inbody点数|inbody分数|inbody評分|inbody得分|puntuacion inbody|score inbody",
        .waistHipRatio: "복부 지방률|허리엉덩이비|waist hip ratio|waist-hip ratio|whr|ウエストヒップ比|腰臀比",
        .visceralFatLevel: "내장지방 레벨|내장지방 수준|visceral fat level|内臓脂肪レベル|内脏脂肪等级|內臟脂肪等級",
        .obesityDegree: "비만도|obesity degree|degree of obesity|肥満度|肥胖度",
        .basalMetabolicRate: "기초 대사량|basal metabolic rate|bmr|基礎代謝量|基础代谢率|基礎代謝率|tasa metabolica basal",
        .recommendedCalorieIntake: "권장 섭취 열량|권장 섭취 칼로리|recommended calorie intake|recommended energy intake|推奨エネルギー摂取量|建议热量摄入|建議熱量攝取",
        .targetWeight: "적정 체중|목표 체중|target weight|ideal weight|適正体重|目标体重|目標體重|peso objetivo",
        .weightControl: "체중 조절|weight control|体重調節|体重控制|體重控制|control de peso",
        .fatControl: "지방 조절|체지방 조절|fat control|脂肪調節|脂肪控制|control de grasa",
        .muscleControl: "근육 조절|muscle control|筋肉調節|肌肉控制|control muscular",
        .age: "나이|연령|age|年齢|年龄|年齡|edad|idade|alter"
    ])

    // MARK: - Values and reference intervals

    private static func number(_ text: Substring) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return Double(trimmed.replacing(",", with: ".").replacing(" ", with: ""))
    }

    private static func reading(_ field: String, metric: InBodyMetric) -> (value: Double, range: InBodyReferenceRange?)? {
        var text = field.replacing(#/kg\s*/\s*m\s*[2²]?/#, with: "")
        if metric == .score { text = text.replacing(#/\s*/\s*100(?![0-9])/#, with: "") }
        if metric.unit == "kcal" {
            text = text.replacing(/([0-9]),([0-9]{3})\b/) { $0.1 + $0.2 }
        }
        // Never import a pound/inch measurement, a percent as kg or an interval bound as the actual reading.
        guard !text.contains(/lbs?|pounds?|feet|inches|′|″|kJ|kj|[0-9]['"]/),
              !text.contains("kg") || metric.unit == "kg",
              !text.contains("%") || metric.unit == "%",
              !text.contains("cm") || metric == .height,
              !text.contains("kcal") || metric.unit == "kcal"
        else { return nil }

        var range: InBodyReferenceRange?
        if let bounds = text.firstMatch(of: /([0-9]+(?:[.,][0-9]+)?)\s*(?:-|~|〜|to)\s*([0-9]+(?:[.,][0-9]+)?)/) {
            if let lower = number(bounds.1), let upper = number(bounds.2) {
                let candidate = InBodyReferenceRange(lower: lower, upper: upper)
                if candidate.isValid(for: metric) { range = candidate }
            }
            text.removeSubrange(bounds.range)
        }
        let matches = text.matches(of: /[+-]?\s*[0-9]+(?:[.,][0-9]+)?/)
        guard matches.count == 1, let match = matches.first, let value = number(match.0), metric.accepts(value) else {
            return nil
        }
        return (value, range)
    }

    // MARK: - Examination dates and printed history

    private static func timestamp(_ text: String) -> Date? {
        let days = text.matches(of: #/\b((?:19|20)?[0-9]{2})[./年-]\s*([0-9]{1,2})[./月-]\s*([0-9]{1,2})日?/#)
        let times = text.matches(of: /([0-9]{1,2}):([0-9]{2})(?::[0-9]{2})?/)
        guard days.count == 1, times.count == 1, let day = days.first, let time = times.first,
              let year = Int(day.1), let month = Int(day.2), let date = Int(day.3),
              var hour = Int(time.1), let minute = Int(time.2) else { return nil }
        if text.contains(/\bpm\b|오후|午後/) && hour < 12 { hour += 12 }
        if text.contains(/\bam\b|오전|午前/) && hour == 12 { hour = 0 }
        let calendar = Calendar(identifier: .gregorian)
        let components = DateComponents(year: year < 100 ? 2000 + year : year, month: month, day: date,
                                        hour: hour, minute: minute)
        guard components.isValidDate(in: calendar), let stamp = calendar.date(from: components), stamp <= Date() else {
            return nil
        }
        return stamp
    }

    private struct History {
        var rows: [InBodyMetric: [Double]] = [:]
        var days: [String] = []
        var times: [String] = []
        var entries: [InBodyMeasurement] = []

        mutating func read(_ text: String, fields: [(InBodyMetric, String)]) {
            if let date = timestamp(text), fields.count >= 3 {
                var entry = InBodyMeasurement(date: date, isHistorical: true)
                for (metric, field) in fields where InBodyMeasurement.historyMetrics.contains(metric) {
                    entry[metric] = reading(field, metric: metric)?.value
                }
                if entry.isValid() { entries.append(entry) }
                return
            }
            let dates = text.matches(of: #/\b(?:19|20)?[0-9]{2}[./-][0-9]{1,2}[./-][0-9]{1,2}\b/#)
            let clock = text.matches(of: /\b[0-9]{1,2}:[0-9]{2}\b/)
            if !dates.isEmpty || !clock.isEmpty {
                days.append(contentsOf: dates.map { String($0.0) })
                times.append(contentsOf: clock.map { String($0.0) })
                return
            }
            for (metric, field) in fields where InBodyMeasurement.historyMetrics.contains(metric) {
                guard !field.contains(/lbs?|pounds?|~|-/), !field.contains("%") || metric == .bodyFatPercentage else { continue }
                let numbers = field.matches(of: /[0-9]+(?:[.,][0-9]+)?/)
                let values = numbers.compactMap { number($0.0) }
                if !values.isEmpty, values.count == numbers.count, values.allSatisfy(metric.accepts) {
                    rows[metric] = values
                }
            }
        }

        /// Do not shift columns over missing OCR cells. A partial row cannot safely identify a measurement.
        func records(before current: Date?) -> [InBodyMeasurement] {
            var records = entries
            if !days.isEmpty, days.count == times.count, rows.count == 3, rows.values.allSatisfy({ $0.count == days.count }) {
                for index in days.indices {
                    guard let date = timestamp(days[index] + " " + times[index]) else { continue }
                    let record = InBodyMeasurement(date: date, values: rows.mapValues { $0[index] }, isHistorical: true)
                    if record.isValid() { records.append(record) }
                }
            }
            var seen = Set<Date>()
            return records.filter {
                guard let date = $0.date, date < (current ?? .distantFuture) else { return false }
                return seen.insert(date).inserted
            }
        }
    }

    // MARK: - Printed assessments and auxiliary tables

    private enum Segment {
        case muscle, fat
    }

    private static let regions = Labels<InBodyRegion>([
        .rightArm: "오른팔|오른쪽 팔|right arm|右腕|右臂|右上肢",
        .leftArm: "왼팔|왼쪽 팔|left arm|左腕|左臂|左上肢",
        .trunk: "몸통|체간|trunk|体幹|躯干|軀幹",
        .rightLeg: "오른다리|오른쪽 다리|right leg|右脚|右腿|右下肢",
        .leftLeg: "왼다리|왼쪽 다리|left leg|左脚|左腿|左下肢"
    ])

    private static func grade(_ text: String) -> InBodyGrade? {
        let below = text.contains(/표준\s*(이하|미만)|부족|\b(under|below|low)\b|低い|少ない|偏低|低于标准/)
        let above = text.contains(/표준\s*(이상|초과)|과다|\b(over|above|high)\b|高い|多い|偏高|高于标准/)
        if below && above { return nil }
        if below { return .below }
        if above { return .above }
        if text.contains(/표준|정상|\b(standard|normal)\b|標準|标准|正常/) { return .standard }
        return nil
    }

    private func parseSegments(_ text: String, section: inout Segment?, into result: inout InBodyMeasurement) {
        let muscle = text.contains(/부위별\s*근육|segmental (lean|muscle)|部位別筋肉|节段肌肉/)
        let fat = text.contains(/부위별\s*(체)?지방|segmental fat|部位別脂肪|节段脂肪/)
        if muscle || fat { section = muscle && fat ? nil : (muscle ? .muscle : .fat) }
        for (region, field) in Self.regions.fields(in: text) {
            guard let grade = Self.grade(field) else { continue }
            let explicitMuscle = field.contains(/근육|muscle|lean|筋肉|肌肉/)
            let explicitFat = field.contains(/지방|fat|脂肪/)
            guard !explicitMuscle || !explicitFat else { continue }
            if explicitMuscle || (!explicitFat && section == .muscle) {
                result.muscleGrades[region] = grade
            } else if explicitFat || section == .fat {
                result.fatGrades[region] = grade
            }
        }
    }

    private static let activities = Labels<String>([
        "walking": "걷기|walking|ウォーキング|步行", "yoga": "요가|yoga|ヨガ|瑜伽",
        "stretching": "스트레칭|stretching|ストレッチ|拉伸", "tableTennis": "탁구|table tennis|卓球|乒乓球",
        "bowling": "볼링|bowling|ボウリング|保龄球", "golf": "골프|golf|ゴルフ|高尔夫",
        "pilates": "필라테스|pilates|ピラティス|普拉提", "badminton": "배드민턴|badminton|バドミントン|羽毛球",
        "cycling": "자전거|cycling|bicycling|サイクリング|骑车", "hiking": "등산|hiking|登山",
        "tennis": "테니스|tennis|テニス|网球", "basketball": "농구|basketball|バスケットボール|篮球",
        "soccer": "축구|soccer|サッカー|足球", "aerobics": "에어로빅|aerobics|エアロビクス|有氧运动",
        "swimming": "수영|swimming|水泳|游泳", "jogging": "조깅|jogging|ジョギング|慢跑",
        "stairs": "계단 오르기|climbing stairs|stair climbing|階段昇降|爬楼梯", "squash": "스쿼시|squash|スカッシュ|壁球",
        "jumpRope": "줄넘기|jump rope|jumping rope|縄跳び|跳绳", "running": "달리기|running|ランニング|跑步",
        "gateball": "게이트볼|gateball|gate ball|ゲートボール|门球",
        "boxing": "복싱|권투|boxing|ボクシング|拳击",
        "kendo": "검도|kendo|剣道|剑道",
        "racquetball": "라켓볼|라케트볼|racquetball|racketball|ラケットボール|短柄墙球",
        "taekwondo": "태권도|taekwondo|tae kwon do|テコンドー|跆拳道"
    ])

    private func parseTables(_ text: String, into result: inout InBodyMeasurement) {
        if let frequency = text.firstMatch(of: /\b(20|100)\s*khz/), let hz = Int(frequency.1) {
            let cells = text[frequency.range.upperBound...].matches(of: /[+-]?[0-9]+(?:[.,][0-9]+)?/)
            // InBody270 prints the columns in RA, LA, TR, RL, LL order.
            if cells.count == InBodyRegion.allCases.count {
                for (region, cell) in zip(InBodyRegion.allCases, cells) {
                    guard let value = Self.number(cell.0), (1...2000).contains(value) else { continue }
                    result.impedance[InBodyMeasurement.impedanceKey(frequency: hz, region: region)] = value
                }
            }
        }
        for (key, field) in Self.activities.fields(in: text) {
            guard let match = field.prefixMatch(of: /[ :()|]*([0-9]{1,4})\b/),
                  let value = Self.number(match.1), (1...2000).contains(value) else { continue }
            result.exerciseCalories[key] = value
        }
    }
}

/// Parses the InBody app's CSV export by header, including quoted fields and
/// the compact local measurement timestamp used by the Korean export.
struct InBodyCSVParser: Sendable {
    enum ParseError: Error { case unreadable, invalidHeader, invalidRow, tooManyRecords }

    private enum Column {
        case date, device, metric(InBodyMetric), extra(InBodyCSVMetric)
        case muscle(InBodyRegion), fat(InBodyRegion), waterRatio(InBodyRegion)
    }

    func parse(_ data: Data, timeZone: TimeZone = .current, now: Date = Date()) throws -> [InBodyMeasurement] {
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16) else {
            throw ParseError.unreadable
        }
        let rows = try csvRows(text.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}")))
        guard let header = rows.first, header.count > 1 else { throw ParseError.invalidHeader }
        let columns = header.map(column)
        guard columns.contains(where: { if case .date? = $0 { true } else { false } }),
              columns.contains(where: { if case .metric? = $0 { true } else { false } }) else { throw ParseError.invalidHeader }
        guard rows.count <= 10_001 else { throw ParseError.tooManyRecords }
        let formatters = ["yyyyMMddHHmmss", "yyyyMMddHHmm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"].map { pattern in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = timeZone
            formatter.dateFormat = pattern
            formatter.isLenient = false
            return formatter
        }
        var records: [Double: InBodyMeasurement] = [:]
        for row in rows.dropFirst() {
            guard row.count == header.count else { throw ParseError.invalidRow }
            var record = InBodyMeasurement()
            for (index, value) in row.enumerated() {
                guard let column = columns[index] else { continue }
                let field = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !field.isEmpty, field != "-", field != "—" else { continue }
                switch column {
                case .date:
                    record.date = formatters.lazy.compactMap { formatter in
                        formatter.date(from: field).flatMap { formatter.string(from: $0) == field ? $0 : nil }
                    }.first
                case .device:
                    let suffix = field.lowercased().hasPrefix("inbody") ? String(field.dropFirst(6)).trimmingCharacters(in: .whitespaces) : field
                    let model = "InBody" + suffix.uppercased()
                    if model.wholeMatch(of: /InBody ?[A-Za-z]?[0-9]{1,3}[A-Za-z]{0,2}/) != nil { record.deviceModel = model }
                default:
                    guard let number = Double(field), number.isFinite else { throw ParseError.invalidRow }
                    switch column {
                    case .metric(let metric): record[metric] = number
                    case .extra(let metric): record.csvValues = (record.csvValues ?? [:]).merging([metric: number]) { _, new in new }
                    case .muscle(let region): record.regionalMuscleMass = (record.regionalMuscleMass ?? [:]).merging([region: number]) { _, new in new }
                    case .fat(let region): record.regionalFatMass = (record.regionalFatMass ?? [:]).merging([region: number]) { _, new in new }
                    case .waterRatio(let region): record.regionalWaterRatio = (record.regionalWaterRatio ?? [:]).merging([region: number]) { _, new in new }
                    case .date, .device: break
                    }
                }
            }
            if let weight = record[.weight], let fat = record[.bodyFatMass], weight > fat {
                // Fat-free mass is available from these two measurements. The
                // export's muscle mass column has a different meaning.
                if record[.leanBodyMass] == nil { record[.leanBodyMass] = ((weight - fat) * 1000).rounded() / 1000 }
            }
            guard let date = record.date, record.isValid(at: now) else { throw ParseError.invalidRow }
            records[floor(date.timeIntervalSince1970 / 60)] = record
        }
        guard !records.isEmpty else { throw ParseError.invalidRow }
        return records.values.sorted { ($0.date ?? .distantPast) > ($1.date ?? .distantPast) }
    }

    private func column(_ raw: String) -> Column? {
        let key = raw.components(separatedBy: "(")[0].lowercased()
            .filter { $0.isLetter || $0.isNumber }
        switch key {
        case "날짜", "검사일시", "측정일시", "date", "datetime", "testdatetime", "測定日時": return .date
        case "측정장비", "device", "devicemodel", "測定機器": return .device
        case "체중", "weight", "体重": return .metric(.weight)
        case "골격근량", "skeletalmusclemass", "骨格筋量", "smm": return .metric(.skeletalMuscleMass)
        case "제지방량", "leanbodymass", "fatfreemass", "除脂肪量": return .metric(.leanBodyMass)
        case "체지방량", "bodyfatmass", "体脂肪量": return .metric(.bodyFatMass)
        case "bmi": return .metric(.bodyMassIndex)
        case "체지방률", "percentbodyfat", "bodyfatpercentage", "体脂肪率", "pbf": return .metric(.bodyFatPercentage)
        case "기초대사량", "basalmetabolicrate", "bmr", "基礎代謝量": return .metric(.basalMetabolicRate)
        case "인바디점수", "inbodyscore", "インボディ点数": return .metric(.score)
        case "복부지방률", "waisthipratio", "whr": return .metric(.waistHipRatio)
        case "내장지방레벨", "visceralfatlevel", "内臓脂肪レベル": return .metric(.visceralFatLevel)
        case "체수분", "totalbodywater", "体水分量", "tbw": return .metric(.totalBodyWater)
        case "단백질", "protein", "タンパク質": return .metric(.protein)
        case "무기질", "minerals", "ミネラル": return .metric(.minerals)
        case "키", "신장", "height", "身長": return .metric(.height)
        case "근육량", "musclemass", "筋肉量": return .extra(.muscleMass)
        case "인바디나이", "inbodyage", "bodyage": return .extra(.bodyAge)
        case "허리둘레", "waistcircumference": return .extra(.waistCircumference)
        case "내장지방단면적", "visceralfatarea": return .extra(.visceralFatArea)
        case "세포내수분", "intracellularwater", "icw": return .extra(.intracellularWater)
        case "세포외수분", "extracellularwater", "ecw": return .extra(.extracellularWater)
        case "세포외수분비", "extracellularwaterratio", "ecwtbw": return .extra(.extracellularWaterRatio)
        case "상체하체", "upperlowerbalance": return .extra(.upperLowerBalance)
        case "상체좌우", "upperleftrightbalance": return .extra(.upperLeftRightBalance)
        case "하체좌우", "lowerleftrightbalance": return .extra(.lowerLeftRightBalance)
        case "다리근육레벨", "legmusclelevel": return .extra(.legMuscleLevel)
        case "다리근육량", "legmusclemass": return .extra(.legMuscleMass)
        case "골무기질량", "bonemineralmass": return .extra(.boneMineralMass)
        case "체세포량", "bodycellmass": return .extra(.bodyCellMass)
        case "smi", "skeletalmuscleindex": return .extra(.skeletalMuscleIndex)
        case "전신위상각", "wholebodyphaseangle", "phaseangle": return .extra(.wholeBodyPhaseAngle)
        default: break
        }
        let regions: [(InBodyRegion, [String])] = [(.rightArm, ["오른팔", "rightarm", "右腕"]),
            (.leftArm, ["왼팔", "leftarm", "左腕"]), (.trunk, ["몸통", "trunk", "体幹"]),
            (.rightLeg, ["오른다리", "rightleg", "右脚"]), (.leftLeg, ["왼다리", "leftleg", "左脚"])]
        for (region, aliases) in regions {
            for alias in aliases where key.hasPrefix(alias) {
                switch String(key.dropFirst(alias.count)) {
                case "근육량", "musclemass", "leanmass", "筋肉量": return .muscle(region)
                case "체지방", "체지방량", "bodyfat", "fatmass", "体脂肪量": return .fat(region)
                case "세포외수분비", "extracellularwaterratio", "ecwtbw": return .waterRatio(region)
                default: break
                }
            }
        }
        return nil
    }

    private func csvRows(_ text: String) throws -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], field = ""
        var quoted = false, closedQuote = false
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            text.formIndex(after: &index)
            if quoted {
                if character == "\"" {
                    if index < text.endIndex, text[index] == "\"" {
                        field.append("\""); text.formIndex(after: &index)
                    } else { quoted = false; closedQuote = true }
                } else { field.append(character) }
            } else if character == "," {
                row.append(field); field = ""; closedQuote = false
            } else if character.isNewline {
                row.append(field)
                if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
                row = []; field = ""; closedQuote = false
            } else if character == "\"", field.isEmpty, !closedQuote {
                quoted = true
            } else {
                guard !closedQuote else { throw ParseError.invalidRow }
                field.append(character)
            }
        }
        guard !quoted else { throw ParseError.invalidRow }
        row.append(field)
        if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
        return rows
    }
}
