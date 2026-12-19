import Foundation

/// Canonical units are independent of both the reported language and the app locale.
enum InBodyMetric: String, CaseIterable, Codable, Sendable {
    case weight, bodyFatPercentage, leanBodyMass, skeletalMuscleMass, bodyMassIndex, height
    case bodyFatMass, totalBodyWater, protein, minerals, score
    case waistHipRatio, visceralFatLevel, obesityDegree, basalMetabolicRate, recommendedCalorieIntake
    case targetWeight, weightControl, fatControl, muscleControl, age

    var validRange: ClosedRange<Double> {
        switch self {
        case .weight: 0.1...499.9
        case .bodyFatPercentage: 0...100
        case .leanBodyMass, .targetWeight: 1...500
        case .skeletalMuscleMass: 0.1...299.9
        case .bodyMassIndex: 1...100
        case .height: 30...270
        case .bodyFatMass, .totalBodyWater, .protein, .minerals: 0...500
        case .score: 0...200
        case .waistHipRatio: 0...3
        case .visceralFatLevel: 1...50
        case .obesityDegree: 1...500
        case .basalMetabolicRate: 1...9000
        case .recommendedCalorieIntake: 1...15000
        case .weightControl, .fatControl, .muscleControl: -500...500
        case .age: 1...120
        }
    }

    func accepts(_ value: Double) -> Bool {
        value.isFinite && validRange.contains(value) && (self != .age || value == value.rounded())
    }

    var unit: String {
        switch self {
        case .bodyFatPercentage, .obesityDegree: "%"
        case .bodyMassIndex: "kg/m²"
        case .height: "cm"
        case .totalBodyWater: "L"
        case .basalMetabolicRate, .recommendedCalorieIntake: "kcal"
        case .waistHipRatio, .score, .visceralFatLevel, .age: ""
        default: "kg"
        }
    }
}

enum InBodyRegion: String, CaseIterable, Codable, Sendable {
    case rightArm, leftArm, trunk, rightLeg, leftLeg
}

enum InBodyGrade: String, CaseIterable, Codable, Sendable {
    case below, standard, above
}

enum InBodyImportSource: String, Codable, CaseIterable, Sendable {
    case camera, photo, pdf, manual
}

struct InBodyReferenceRange: Codable, Sendable, Equatable {
    var lower: Double
    var upper: Double

    func isValid(for metric: InBodyMetric) -> Bool {
        lower < upper && metric.accepts(lower) && metric.accepts(upper)
    }
}

/// Only reviewed, structured measurements leave the import flow. No raw page text, names or IDs.
struct InBodyMeasurement: Codable, Sendable, Equatable {
    var date: Date?
    var values: [InBodyMetric: Double] = [:]
    var ranges: [InBodyMetric: InBodyReferenceRange] = [:]
    var muscleGrades: [InBodyRegion: InBodyGrade] = [:]
    var fatGrades: [InBodyRegion: InBodyGrade] = [:]
    var bmiGrade: InBodyGrade?
    var bodyFatGrade: InBodyGrade?
    var sex: String?
    var deviceModel: String?
    var impedance: [String: Double] = [:]
    var exerciseCalories: [String: Double] = [:]
    var isHistorical = false
    var uncertainMetrics: Set<InBodyMetric> = []

    static let historyMetrics: Set<InBodyMetric> = [.weight, .skeletalMuscleMass, .bodyFatPercentage]
    static let exercises = [
        "walking", "yoga", "stretching", "tableTennis", "bowling", "golf", "pilates", "badminton",
        "cycling", "hiking", "tennis", "basketball", "soccer", "aerobics", "swimming", "jogging",
        "stairs", "squash", "jumpRope", "running", "gateball", "boxing", "kendo", "racquetball", "taekwondo"
    ]
    static let frequencies = [20, 100]

    static func impedanceKey(frequency: Int, region: InBodyRegion) -> String {
        "\(frequency).\(region.rawValue)"
    }

    private static let impedanceKeys = Set(frequencies.flatMap { frequency in
        InBodyRegion.allCases.map { impedanceKey(frequency: frequency, region: $0) }
    })

    subscript(metric: InBodyMetric) -> Double? {
        get { values[metric] }
        set { values[metric] = newValue }
    }

    func isValid(at now: Date = Date()) -> Bool {
        guard let date, date.timeIntervalSince1970 >= 0, date <= now,
              uncertainMetrics.isEmpty, values.keys.contains(where: { $0 != .age }),
              values.allSatisfy({ $0.key.accepts($0.value) }),
              ranges.allSatisfy({ $0.value.isValid(for: $0.key) }),
              sex == nil || sex == "male" || sex == "female",
              impedance.allSatisfy({ Self.impedanceKeys.contains($0.key) && (1...2000).contains($0.value) }),
              exerciseCalories.allSatisfy({ Self.exercises.contains($0.key) && (1...2000).contains($0.value) })
        else { return false }

        if let deviceModel, deviceModel.wholeMatch(of: /InBody ?[A-Za-z]?[0-9]{1,3}[A-Za-z]{0,2}/) == nil {
            return false
        }
        if let weight = self[.weight] {
            for metric in [InBodyMetric.leanBodyMass, .skeletalMuscleMass, .bodyFatMass] {
                if let mass = self[metric], mass > weight { return false }
            }
        }
        if let muscle = self[.skeletalMuscleMass], let lean = self[.leanBodyMass], muscle > lean {
            return false
        }
        if isHistorical {
            return Set(values.keys) == Self.historyMetrics && ranges.isEmpty && muscleGrades.isEmpty
                && fatGrades.isEmpty && bmiGrade == nil && bodyFatGrade == nil && sex == nil
                && deviceModel == nil && impedance.isEmpty && exerciseCalories.isEmpty
        }
        return true
    }
}
