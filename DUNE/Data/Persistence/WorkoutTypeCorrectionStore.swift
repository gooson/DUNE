import Foundation

/// Persists user-corrected display titles for HealthKit workout entries.
///
/// Backed entirely by `UserDefaults`, so instances do not hold mutable in-memory state.
final class WorkoutTypeCorrectionStore: @unchecked Sendable {
    static let shared = WorkoutTypeCorrectionStore()

    private let userDefaults: UserDefaults
    private let storageKey = "workout.type.corrections.v1"

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    func correctedTitle(for workoutID: String) -> String? {
        guard !workoutID.isEmpty else { return nil }
        let map = correctionMap()
        guard let raw = map[workoutID] else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    func setCorrectedTitle(_ title: String?, for workoutID: String) {
        guard !workoutID.isEmpty else { return }
        var map = correctionMap()

        if let title {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                map.removeValue(forKey: workoutID)
            } else {
                map[workoutID] = String(trimmed.prefix(100))
            }
        } else {
            map.removeValue(forKey: workoutID)
        }

        userDefaults.set(map, forKey: storageKey)
    }

    /// Backfills missing HealthKit workout title corrections from linked local records.
    /// Preserves any existing user-edited correction for the same workout ID.
    func backfillTitles(from records: [ExerciseRecord]) {
        var map = correctionMap()
        var didChange = false

        for record in records {
            guard !record.isFromHealthKit,
                  let rawWorkoutID = record.healthKitWorkoutID else {
                continue
            }

            let workoutID = rawWorkoutID.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !workoutID.isEmpty, map[workoutID] == nil else { continue }

            let title = record.exerciseType.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }

            map[workoutID] = String(title.prefix(100))
            didChange = true
        }

        if didChange {
            userDefaults.set(map, forKey: storageKey)
        }
    }

    private func correctionMap() -> [String: String] {
        userDefaults.dictionary(forKey: storageKey) as? [String: String] ?? [:]
    }
}

/// User-entered console floors for an imported HealthKit workout without a local record.
/// The HealthKit sample remains untouched; the UUID is the only lookup key.
final class ImportedStairFloorCorrectionStore: @unchecked Sendable {
    static let shared = ImportedStairFloorCorrectionStore()

    private let userDefaults: UserDefaults
    private let storageKey = "workout.imported.stair.floors.v1"

    init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    static func displayCount(
        confirmedHealthKitFloors: Double? = nil,
        measured: Double?, estimate: Int? = nil, levelEstimate: Int? = nil,
        correction: StairMachineFloorCorrection?, hasLinkedRecord: Bool = false
    ) -> StairMachineFloorCount? {
        if let measured = StairMachineFloorCount.validMeasurement(confirmedHealthKitFloors) {
            return .measured(measured)
        }
        return StairMachineFloorCount.resolve(
            measured: measured,
            estimate: estimate,
            levelEstimate: levelEstimate,
            correction: hasLinkedRecord || StairMachineFloorCount.validMeasurement(measured) == nil ? correction : nil
        )
    }

    func correction(for workoutID: String) -> StairMachineFloorCorrection? {
        guard let workoutUUID = UUID(uuidString: workoutID),
              let data = userDefaults.data(forKey: storageKey),
              let map = try? JSONDecoder().decode([String: StairMachineFloorCorrection].self, from: data),
              let correction = map[workoutUUID.uuidString], correction.isValid else { return nil }
        return correction
    }

    @discardableResult
    func setCorrection(_ correction: StairMachineFloorCorrection, for workoutID: String) -> Bool {
        guard let workoutUUID = UUID(uuidString: workoutID), correction.isValid else { return false }
        var map = userDefaults.data(forKey: storageKey)
            .flatMap { try? JSONDecoder().decode([String: StairMachineFloorCorrection].self, from: $0) } ?? [:]
        map[workoutUUID.uuidString] = correction
        guard let data = try? JSONEncoder().encode(map) else { return false }
        userDefaults.set(data, forKey: storageKey)
        return self.correction(for: workoutID) == correction
    }
}
