import Foundation

/// Immutable, bounded achievement facts shared by the phone and Watch.
struct CelebrationSnapshot: Codable, Hashable, Sendable {
    enum Kind: String, Codable, Sendable { case goals, steps, water, personalRecord, milestone, badge, level }
    enum Unit: String, Codable, Sendable {
        case steps, milliliters, kilometers, meters, kilograms, seconds, secondsPerKilometer
        case kilocalories, minutes, points, level, count

        fileprivate var maximum: Double {
            switch self {
            case .steps: 200_000
            case .milliliters: 100_000
            case .kilometers: 10_000
            case .meters: 10_000_000
            case .kilograms: 1_000_000
            case .seconds: 604_800
            case .secondsPerKilometer: 3_600
            case .kilocalories: 100_000
            case .minutes: 10_080
            case .points, .count: 1_000_000_000
            case .level: 1_000_000
            }
        }
    }
    enum ReferenceKind: String, Codable, Sendable { case goal, previous }
    struct Metric: Codable, Hashable, Sendable {
        let label: String
        let value: Double
        let unit: Unit
        let reference: Double?
        let referenceKind: ReferenceKind?

        init(label: String, value: Double, unit: Unit, reference: Double? = nil, referenceKind: ReferenceKind? = nil) {
            self.label = label
            self.value = value
            self.unit = unit
            self.reference = reference
            self.referenceKind = referenceKind
        }

        var isValid: Bool {
            guard !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, label.count <= 120,
                  value.isFinite, value >= 0, value <= unit.maximum,
                  (reference == nil) == (referenceKind == nil) else { return false }
            if let reference { return reference.isFinite && reference > 0 && reference <= unit.maximum }
            return true
        }
    }

    static let openActionIdentifier = "dune-celebration-open"
    static let userInfoKey = "celebrationSnapshot"
    static let maximumEncodedBytes = 8_192
    let version: Int
    let id: String
    let occurredAt: Date
    let kind: Kind
    let title: String
    let subtitle: String?
    let workoutID: String?
    let metrics: [Metric]

    init(id: String, occurredAt: Date, kind: Kind, title: String, subtitle: String? = nil,
         workoutID: String? = nil, metrics: [Metric]) {
        version = 1
        self.id = id
        self.occurredAt = occurredAt
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.workoutID = workoutID
        self.metrics = metrics
    }

    var isValid: Bool {
        let fieldsValid = version == 1 && !id.isEmpty && id.count <= 256
            && occurredAt.timeIntervalSince1970.isFinite
            && occurredAt.timeIntervalSince1970 >= 0 && occurredAt.timeIntervalSince1970 <= 32_503_680_000
            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.count <= 200
            && (subtitle?.count ?? 0) <= 500
            && (workoutID.map { !$0.isEmpty && $0.count <= 256 } ?? true)
            && metrics.count <= 6 && (kind == .badge || !metrics.isEmpty)
            && metrics.allSatisfy(\.isValid)
        guard fieldsValid else { return false }
        switch kind {
        case .steps, .water, .goals:
            let expected: Set<Unit> = switch kind {
            case .steps: [.steps]
            case .water: [.milliliters]
            default: [.steps, .milliliters]
            }
            return metrics.count == expected.count && Set(metrics.map(\.unit)) == expected
                && metrics.allSatisfy { metric in
                    guard metric.referenceKind == .goal, let goal = metric.reference else { return false }
                    return metric.value >= goal
                }
        case .personalRecord, .milestone, .badge, .level:
            return true
        }
    }

    func encoded() -> Data? {
        guard isValid, let data = try? JSONEncoder().encode(self), data.count <= Self.maximumEncodedBytes else { return nil }
        return data
    }

    static func decode(userInfo: [AnyHashable: Any]) -> Self? {
        let data: Data?
        if let encoded = userInfo[userInfoKey] as? String {
            guard encoded.utf8.count <= ((maximumEncodedBytes + 2) / 3) * 4 else { return nil }
            data = Data(base64Encoded: encoded)
        } else {
            data = userInfo[userInfoKey] as? Data
        }
        guard let data, data.count <= maximumEncodedBytes,
              let snapshot = try? JSONDecoder().decode(Self.self, from: data), snapshot.isValid else { return nil }
        return snapshot
    }
}
