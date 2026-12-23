import Foundation

/// Shared Presentation DTO for workout list items.
/// Used by both `ExerciseView` (full) and `ExerciseListSection` (compact) via `UnifiedWorkoutRow`.
struct ExerciseListItem: Identifiable {
    let id: String
    let type: String
    let localizedType: String?
    let activityType: WorkoutActivityType
    let duration: TimeInterval
    let calories: Double?
    let distance: Double?
    let date: Date
    let source: Source
    let completedSets: [WorkoutSet]
    let exerciseDefinitionID: String?
    let isLinkedToHealthKit: Bool
    let linkedWorkoutID: String?
    let primaryMuscles: [MuscleGroup]
    let equipment: Equipment?

    // Rich data for HealthKit workouts
    let heartRateAvg: Double?
    let averagePace: Double?
    let elevationAscended: Double?
    let milestoneDistance: MilestoneDistance?
    let isPersonalRecord: Bool
    let personalRecordTypes: [PersonalRecordType]

    /// The original WorkoutSummary for navigation to detail view (HealthKit-only items).
    let workoutSummary: WorkoutSummary?

    init(
        id: String, type: String, localizedType: String? = nil,
        activityType: WorkoutActivityType = .other,
        duration: TimeInterval,
        calories: Double?, distance: Double?, date: Date,
        source: Source, completedSets: [WorkoutSet] = [],
        exerciseDefinitionID: String? = nil,
        isLinkedToHealthKit: Bool = false,
        linkedWorkoutID: String? = nil,
        primaryMuscles: [MuscleGroup] = [],
        equipment: Equipment? = nil,
        heartRateAvg: Double? = nil,
        averagePace: Double? = nil,
        elevationAscended: Double? = nil,
        milestoneDistance: MilestoneDistance? = nil,
        isPersonalRecord: Bool = false,
        personalRecordTypes: [PersonalRecordType] = [],
        workoutSummary: WorkoutSummary? = nil
    ) {
        self.id = id
        self.type = type
        self.localizedType = localizedType
        self.activityType = activityType
        self.duration = duration
        self.calories = calories
        self.distance = distance
        self.date = date
        self.source = source
        self.completedSets = completedSets
        self.exerciseDefinitionID = exerciseDefinitionID
        self.isLinkedToHealthKit = isLinkedToHealthKit
        self.linkedWorkoutID = linkedWorkoutID
        self.primaryMuscles = primaryMuscles
        self.equipment = equipment
        self.heartRateAvg = heartRateAvg
        self.averagePace = averagePace
        self.elevationAscended = elevationAscended
        self.milestoneDistance = milestoneDistance
        self.isPersonalRecord = isPersonalRecord
        self.personalRecordTypes = personalRecordTypes
        self.workoutSummary = workoutSummary
    }

    enum Source {
        case healthKit
        case manual
    }

    /// Resolved display name with localization priority:
    /// 1. localizedType (exercise library/custom HealthKit title)
    /// 2. activityType.displayName (WorkoutActivityType Korean name) — unless `.other`
    /// 3. type (raw string) — final fallback
    var displayName: String {
        if source == .healthKit,
           let corrected = WorkoutTypeCorrectionStore.shared.correctedTitle(for: id) {
            return WorkoutActivityType.localizedDisplayName(
                forStoredTitle: corrected, preferredActivity: activityType
            ) ?? corrected
        }
        if let localized = localizedType, !localized.isEmpty {
            return localized
        }
        if let localized = WorkoutActivityType.localizedDisplayName(
            forStoredTitle: type, preferredActivity: activityType
        ) {
            return localized
        }
        if activityType != .other {
            return activityType.displayName
        }
        return type
    }

    /// Preserve a distinct custom/manual title, without repeating a generic storage code.
    var secondaryDisplayName: String? {
        guard source == .manual, let localizedType, !localizedType.isEmpty,
              localizedType != type,
              WorkoutActivityType.localizedDisplayName(
                forStoredTitle: type, preferredActivity: activityType
              ) == nil else { return nil }
        return type
    }

    var formattedDuration: String {
        let safeDuration = (duration.isFinite && duration >= 0) ? duration : 0
        let minutes = Int(safeDuration / 60)
        return String(localized: "\(minutes.formattedWithSeparator) min")
    }

    var setSummary: String? {
        completedSets.setSummary()
    }

    /// Identifies the same exercise as its visible row moves between HealthKit and local history.
    struct Selection: Equatable {
        let id: String
        let source: Source
        let healthID: String?
        let recordID: UUID?

        init(_ item: ExerciseListItem) {
            id = item.id
            source = item.source
            healthID = source == .healthKit ? id : item.linkedWorkoutID
            recordID = source == .manual ? UUID(uuidString: id) : item.workoutSummary?.strengthArchive?.recordID
        }

        func resolve(in items: [ExerciseListItem]) -> ExerciseListItem? {
            if let exact = items.first(where: { $0.id == id && $0.source == source }) { return exact }
            guard let healthID, !healthID.isEmpty else { return nil }
            let matches = items.filter { candidate in
                guard candidate.source != source else { return false }
                let other = Selection(candidate)
                return other.healthID == healthID && (recordID == nil || other.recordID == nil || other.recordID == recordID)
            }
            return matches.count == 1 ? matches[0] : nil
        }
    }

    /// Reward history uses the HealthKit workout ID or a `manual-UUID` fallback.
    /// Never match by date or activity type: those can belong to another session.
    func matchingRewardEvents(in events: [WorkoutRewardEvent]) -> [WorkoutRewardEvent] {
        var workoutIDs: Set<String> = [id]
        if source == .manual {
            workoutIDs.insert("manual-\(id)")
            if let linkedWorkoutID, !linkedWorkoutID.isEmpty {
                workoutIDs.insert(linkedWorkoutID)
            }
        }
        return events.filter { workoutIDs.contains($0.workoutID) }
    }

    var validHeartRateAvg: Int? {
        guard let heartRateAvg, heartRateAvg.isFinite, (20...300).contains(heartRateAvg) else {
            return nil
        }
        return Int(heartRateAvg.rounded())
    }

    // MARK: - Factory Methods

    /// Resolve the activity without materializing completed sets or other row data.
    static func manualActivityType(for record: ExerciseRecord, definition: ExerciseDefinition?) -> WorkoutActivityType {
        if let resolved = definition?.resolvedActivityType, resolved != .other { return resolved }
        return WorkoutActivityType(rawValue: record.exerciseType)
            ?? record.exerciseDefinitionID.flatMap { WorkoutActivityType(rawValue: $0) ?? WorkoutActivityType.infer(from: $0) }
            ?? WorkoutActivityType.infer(from: record.exerciseType)
            ?? .other
    }

    /// Creates an `ExerciseListItem` from a manual `ExerciseRecord`.
    /// Single source of truth for the record→DTO mapping — used by both ExerciseViewModel and ExerciseListSection.
    static func fromManualRecord(
        _ record: ExerciseRecord,
        library: ExerciseLibraryQuerying
    ) -> ExerciseListItem {
        let definition = record.exerciseDefinitionID.flatMap {
            library.exercise(byID: $0)
        }
        let localizedName = definition?.localizedName
        let activityType = manualActivityType(for: record, definition: definition)
        let hasHKLink = record.healthKitWorkoutID.map { !$0.isEmpty } ?? false
        return ExerciseListItem(
            id: record.id.uuidString,
            type: record.exerciseType,
            localizedType: localizedName,
            activityType: activityType,
            duration: record.duration,
            calories: record.bestCalories,
            distance: record.distance,
            date: record.date,
            source: .manual,
            completedSets: record.completedSets,
            exerciseDefinitionID: record.exerciseDefinitionID,
            isLinkedToHealthKit: hasHKLink,
            linkedWorkoutID: record.healthKitWorkoutID,
            primaryMuscles: record.primaryMuscles,
            equipment: definition?.equipment
        )
    }

    /// Creates an `ExerciseListItem` from a HealthKit `WorkoutSummary`.
    static func fromWorkoutSummary(_ workout: WorkoutSummary) -> ExerciseListItem {
        ExerciseListItem(
            id: workout.id,
            type: workout.type,
            localizedType: workout.localizedTitle,
            activityType: workout.activityType,
            duration: workout.duration,
            calories: workout.calories,
            distance: workout.distance,
            date: workout.date,
            source: .healthKit,
            completedSets: workout.strengthArchive?.displaySets() ?? [],
            exerciseDefinitionID: workout.strengthArchive?.exerciseDefinitionID,
            heartRateAvg: workout.heartRateAvg,
            averagePace: workout.averagePace,
            elevationAscended: workout.elevationAscended,
            milestoneDistance: workout.milestoneDistance,
            isPersonalRecord: workout.isPersonalRecord,
            personalRecordTypes: workout.personalRecordTypes,
            workoutSummary: workout
        )
    }
}
