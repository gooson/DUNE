import Foundation

/// iPhone FTMS observation for the exact Watch stair workout that requested it.
struct WatchFitnessMachineWorkout: Codable, Sendable, Equatable {
    static let messageKey = "fitnessMachineWorkout"
    static let reconnectKey = "fitnessMachineReconnect"
    static let freshnessInterval: TimeInterval = 15
    /// Date transported through Unix Double and JSON Date can differ by one floating-point step.
    static let sessionTimestampTolerance: TimeInterval = 0.000_001

    enum ConnectionState: String, Codable, Sendable {
        case connecting, connected, disconnected, unavailable
    }

    enum FloorStatus: String, Codable, Sendable {
        case current, last, awaiting
    }

    let startedAt: Date
    let updatedAt: Date
    let state: ConnectionState
    let floorStatus: FloorStatus
    let floors: Double?
    var floorsReceivedAt: Date? = nil

    func isValid(at now: Date) -> Bool {
        guard startedAt <= updatedAt, updatedAt <= now.addingTimeInterval(5) else { return false }
        switch floorStatus {
        case .awaiting: return floors == nil
        case .current, .last: return floors.map { $0.isFinite && $0 >= 0 } ?? false
        }
    }

    func isCurrent(for workoutStartedAt: Date, at now: Date) -> Bool {
        Self.isSameSession(startedAt, workoutStartedAt) && isValid(at: now)
    }

    static func isSameSession(_ first: Date, _ second: Date) -> Bool {
        abs(first.timeIntervalSince(second)) <= sessionTimestampTolerance
    }

    func shouldReplace(_ previous: Self?, at now: Date) -> Bool {
        guard isValid(at: now) else { return false }
        guard let previous else { return true }
        return startedAt.timeIntervalSince(previous.startedAt) > Self.sessionTimestampTolerance
            || (Self.isSameSession(startedAt, previous.startedAt) && updatedAt > previous.updatedAt)
    }

    func displayFloorStatus(at now: Date) -> FloorStatus {
        if floorStatus == .current, now.timeIntervalSince(updatedAt) > Self.freshnessInterval { return .last }
        return floorStatus
    }

    func measuredFloors(at end: Date) -> Double? {
        guard state == .connected, floorStatus == .current, let floorsReceivedAt,
              floorsReceivedAt >= startedAt,
              (0...10).contains(end.timeIntervalSince(floorsReceivedAt)) else { return nil }
        return StairMachineFloorCount.validMeasurement(floors)
    }
}

struct WatchFitnessMachineReconnectRequest: Codable, Sendable {
    let startedAt: Date
}

/// Transient running feedback for the phone currently playing audio into headphones.
struct WatchRunningVoiceCue: Codable, Sendable {
    static let messageKey = "runningVoiceCue"
    static let cancelKey = "cancelRunningVoiceCue"
    static let acceptedKey = "runningVoiceCueAccepted"
    static let lifetime: TimeInterval = 4
    private static let clockSkewAllowance: TimeInterval = 1
    static let cancellationLifetime = lifetime + clockSkewAllowance

    let id: UUID
    let text: String
    let language: String
    let volume: Float
    let sentAt: Date
    let recording: RunningVoiceRecording?

    init(id: UUID, text: String, language: String, volume: Float, sentAt: Date,
         recording: RunningVoiceRecording? = nil) {
        self.id = id
        self.text = text
        self.language = language
        self.volume = volume
        self.sentAt = sentAt
        self.recording = recording
    }

    func canPlay(at now: Date) -> Bool {
        let age = now.timeIntervalSince(sentAt)
        return (-Self.clockSkewAllowance...Self.lifetime).contains(age) && !text.isEmpty && text.utf8.count <= 512
            && ["en-US", "ko-KR", "ja-JP"].contains(language) && volume > 0 && volume <= 1
            && (recording == nil || (language == "ko-KR" && recording?.clipIDs != nil))
    }
}

struct WatchRunningVoiceCancellations {
    private var expirations: [UUID: Date] = [:]

    mutating func record(_ id: UUID, at now: Date) {
        expirations = expirations.filter { $0.value > now }
        expirations[id] = now.addingTimeInterval(WatchRunningVoiceCue.cancellationLifetime)
    }

    func contains(_ id: UUID, at now: Date) -> Bool {
        expirations[id].map { $0 > now } ?? false
    }
}

/// Workout state sent from iPhone to Watch for live session UI.
struct WatchWorkoutState: Codable, Sendable {
    let exerciseName: String
    let exerciseID: String
    let currentSet: Int
    let totalSets: Int
    let targetWeight: Double?
    let targetReps: Int?
    let isActive: Bool
}

/// Workout payload sent from Watch to iPhone for persistence.
struct WatchWorkoutUpdate: Codable, Sendable {
    var recordID: UUID?
    var cardio: WatchCardioDetails?
    let exerciseID: String
    let exerciseName: String
    var completedSets: [WatchSetData]
    let startTime: Date
    let endTime: Date?
    var heartRateSamples: [WatchHeartRateSample]
    var rpe: Int?
    var healthKitWorkoutID: String?
    var calories: Double?
    var calorieSourceRaw: String?
    var plannedSetCount: Int?
    var effortSourceRaw: String?

    init(exerciseID: String, exerciseName: String, completedSets: [WatchSetData], startTime: Date,
         endTime: Date?, heartRateSamples: [WatchHeartRateSample], rpe: Int? = nil,
         healthKitWorkoutID: String? = nil, calories: Double? = nil, calorieSourceRaw: String? = nil,
         plannedSetCount: Int? = nil, effortSourceRaw: String? = nil, recordID: UUID? = nil) {
        self.recordID = recordID
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.completedSets = completedSets
        self.startTime = startTime
        self.endTime = endTime
        self.heartRateSamples = heartRateSamples
        self.rpe = rpe
        self.healthKitWorkoutID = healthKitWorkoutID
        self.calories = calories
        self.calorieSourceRaw = calorieSourceRaw
        self.plannedSetCount = plannedSetCount
        self.effortSourceRaw = effortSourceRaw
    }

    private enum CodingKeys: String, CodingKey {
        case exerciseID, exerciseName, completedSets, startTime, endTime
        case heartRateSamples, rpe, healthKitWorkoutID, calories, calorieSourceRaw
        case plannedSetCount, effortSourceRaw, recordID, cardio
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        cardio = try values.decodeIfPresent(WatchCardioDetails.self, forKey: .cardio)
        recordID = try values.decodeIfPresent(UUID.self, forKey: .recordID)
        exerciseID = try values.decode(String.self, forKey: .exerciseID)
        exerciseName = try values.decode(String.self, forKey: .exerciseName)
        completedSets = try values.decode([WatchSetData].self, forKey: .completedSets)
        startTime = try values.decode(Date.self, forKey: .startTime)
        endTime = try values.decodeIfPresent(Date.self, forKey: .endTime)
        heartRateSamples = try values.decode([WatchHeartRateSample].self, forKey: .heartRateSamples)
        rpe = try values.decodeIfPresent(Int.self, forKey: .rpe)
        healthKitWorkoutID = try values.decodeIfPresent(String.self, forKey: .healthKitWorkoutID)
        calories = try values.decodeIfPresent(Double.self, forKey: .calories)
        calorieSourceRaw = try values.decodeIfPresent(String.self, forKey: .calorieSourceRaw)
        plannedSetCount = try values.decodeIfPresent(Int.self, forKey: .plannedSetCount)
        effortSourceRaw = try values.decodeIfPresent(String.self, forKey: .effortSourceRaw)
    }
}

struct WatchCardioDetails: Codable, Sendable {
    let distance: Double?
    let steps: Int?
    let pace: Double?
    let floors: Double?
    let averageLevel: Double?
    let maximumLevel: Int?
    let levelChanges: [CardioMachineLevelChange]
    let autoIntensity: Double?
    var isIndoor: Bool?
    var place: WorkoutPlace?
    var treadmillIncline: TreadmillIncline? = nil
    var elevationGainMeters: Double? = nil
    var stairFloorEstimate: Int? = nil
    var stairFloorCorrection: StairMachineFloorCorrection? = nil
    var environmentSegments: [CardioEnvironmentSegment]? = nil
}

struct WatchSetData: Codable, Sendable {
    var id: UUID?
    var distance: Double?
    var intensity: Int?
    let setNumber: Int
    let weight: Double?
    let reps: Int?
    let duration: TimeInterval?
    var restDuration: TimeInterval?
    let isCompleted: Bool
    var rpe: Double?
    var plannedReps: Int?
    var rpeSourceRaw: String?
    var setTypeRaw: String?

    init(setNumber: Int, weight: Double?, reps: Int?, duration: TimeInterval?,
         restDuration: TimeInterval?, isCompleted: Bool, rpe: Double? = nil,
         plannedReps: Int? = nil, rpeSourceRaw: String? = nil, setTypeRaw: String? = nil,
         id: UUID? = nil, distance: Double? = nil, intensity: Int? = nil) {
        self.id = id
        self.distance = distance
        self.intensity = intensity
        self.setNumber = setNumber
        self.weight = weight
        self.reps = reps
        self.duration = duration
        self.restDuration = restDuration
        self.isCompleted = isCompleted
        self.rpe = rpe
        self.plannedReps = plannedReps
        self.rpeSourceRaw = rpeSourceRaw
        self.setTypeRaw = setTypeRaw
    }

    private enum CodingKeys: String, CodingKey {
        case id, distance, intensity, setNumber, weight, reps, duration, restDuration, isCompleted, rpe
        case plannedReps, rpeSourceRaw, setTypeRaw
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(UUID.self, forKey: .id)
        distance = try values.decodeIfPresent(Double.self, forKey: .distance)
        intensity = try values.decodeIfPresent(Int.self, forKey: .intensity)
        setNumber = try values.decode(Int.self, forKey: .setNumber)
        weight = try values.decodeIfPresent(Double.self, forKey: .weight)
        reps = try values.decodeIfPresent(Int.self, forKey: .reps)
        duration = try values.decodeIfPresent(TimeInterval.self, forKey: .duration)
        restDuration = try values.decodeIfPresent(TimeInterval.self, forKey: .restDuration)
        isCompleted = try values.decode(Bool.self, forKey: .isCompleted)
        rpe = try values.decodeIfPresent(Double.self, forKey: .rpe)
        plannedReps = try values.decodeIfPresent(Int.self, forKey: .plannedReps)
        rpeSourceRaw = try values.decodeIfPresent(String.self, forKey: .rpeSourceRaw)
        setTypeRaw = try values.decodeIfPresent(String.self, forKey: .setTypeRaw)
    }
}

struct WatchHeartRateSample: Codable, Sendable {
    let bpm: Double
    let timestamp: Date
}

/// Compact per-set strength procedure snapshot used for Quick Start replay.
struct WatchProcedureSetSnapshot: Codable, Sendable, Hashable {
    let setNumber: Int
    let weight: Double?
    let reps: Int?
    let plannedReps: Int?
    let rpe: Double?
    let rpeSourceRaw: String?
    let setTypeRaw: String?
    let plannedSetCount: Int?

    init(setNumber: Int, weight: Double?, reps: Int?, plannedReps: Int? = nil,
         rpe: Double? = nil, rpeSourceRaw: String? = nil, setTypeRaw: String? = nil,
         plannedSetCount: Int? = nil) {
        self.setNumber = setNumber
        self.weight = weight
        self.reps = reps
        self.plannedReps = plannedReps
        self.rpe = rpe
        self.rpeSourceRaw = rpeSourceRaw
        self.setTypeRaw = setTypeRaw
        self.plannedSetCount = plannedSetCount
    }

    private enum CodingKeys: String, CodingKey {
        case setNumber, weight, reps, plannedReps, rpe, rpeSourceRaw, setTypeRaw, plannedSetCount
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        setNumber = try values.decode(Int.self, forKey: .setNumber)
        weight = try values.decodeIfPresent(Double.self, forKey: .weight)
        reps = try values.decodeIfPresent(Int.self, forKey: .reps)
        plannedReps = try values.decodeIfPresent(Int.self, forKey: .plannedReps)
        rpe = try values.decodeIfPresent(Double.self, forKey: .rpe)
        rpeSourceRaw = try values.decodeIfPresent(String.self, forKey: .rpeSourceRaw)
        setTypeRaw = try values.decodeIfPresent(String.self, forKey: .setTypeRaw)
        plannedSetCount = try values.decodeIfPresent(Int.self, forKey: .plannedSetCount)
    }
}

/// Compact exercise metadata used by Watch UI.
struct WatchExerciseInfo: Codable, Sendable {
    let id: String
    let name: String
    let inputType: String
    let defaultSets: Int
    let defaultReps: Int?
    let defaultWeightKg: Double?
    let isPreferred: Bool
    let lastUsedAt: Date?
    let usageCount: Int
    let equipment: String?
    let cardioSecondaryUnit: String?
    let aliases: [String]?
    let procedureSets: [WatchProcedureSetSnapshot]?
    let procedureUpdatedAt: Date?
    let progressionIncrementKg: Double?
    let metValue: Double?
    let exerciseNote: String?

    init(
        id: String,
        name: String,
        inputType: String,
        defaultSets: Int,
        defaultReps: Int?,
        defaultWeightKg: Double?,
        isPreferred: Bool = false,
        lastUsedAt: Date? = nil,
        usageCount: Int = 0,
        equipment: String?,
        cardioSecondaryUnit: String?,
        aliases: [String]? = nil,
        procedureSets: [WatchProcedureSetSnapshot]? = nil,
        procedureUpdatedAt: Date? = nil,
        progressionIncrementKg: Double? = nil,
        metValue: Double? = nil,
        exerciseNote: String? = nil
    ) {
        self.id = id
        self.name = name
        self.inputType = inputType
        self.defaultSets = defaultSets
        self.defaultReps = defaultReps
        self.defaultWeightKg = defaultWeightKg
        self.isPreferred = isPreferred
        self.lastUsedAt = lastUsedAt
        self.usageCount = usageCount
        self.equipment = equipment
        self.cardioSecondaryUnit = cardioSecondaryUnit
        self.aliases = aliases
        self.procedureSets = procedureSets
        self.procedureUpdatedAt = procedureUpdatedAt
        self.progressionIncrementKg = progressionIncrementKg
        self.metValue = metValue
        self.exerciseNote = exerciseNote
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case name
        case inputType
        case defaultSets
        case defaultReps
        case defaultWeightKg
        case isPreferred
        case lastUsedAt
        case usageCount
        case equipment
        case cardioSecondaryUnit
        case aliases
        case procedureSets
        case procedureUpdatedAt
        case progressionIncrementKg
        case metValue
        case exerciseNote
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        inputType = try container.decode(String.self, forKey: .inputType)
        defaultSets = try container.decode(Int.self, forKey: .defaultSets)
        defaultReps = try container.decodeIfPresent(Int.self, forKey: .defaultReps)
        defaultWeightKg = try container.decodeIfPresent(Double.self, forKey: .defaultWeightKg)
        isPreferred = try container.decodeIfPresent(Bool.self, forKey: .isPreferred) ?? false
        lastUsedAt = try container.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        usageCount = try container.decodeIfPresent(Int.self, forKey: .usageCount) ?? 0
        equipment = try container.decodeIfPresent(String.self, forKey: .equipment)
        cardioSecondaryUnit = try container.decodeIfPresent(String.self, forKey: .cardioSecondaryUnit)
        aliases = try container.decodeIfPresent([String].self, forKey: .aliases)
        procedureSets = try container.decodeIfPresent([WatchProcedureSetSnapshot].self, forKey: .procedureSets)
        procedureUpdatedAt = try container.decodeIfPresent(Date.self, forKey: .procedureUpdatedAt)
        progressionIncrementKg = try container.decodeIfPresent(Double.self, forKey: .progressionIncrementKg)
        metValue = try container.decodeIfPresent(Double.self, forKey: .metValue)
        exerciseNote = try container.decodeIfPresent(String.self, forKey: .exerciseNote)
    }

    var withoutExerciseNote: WatchExerciseInfo {
        WatchExerciseInfo(
            id: id, name: name, inputType: inputType, defaultSets: defaultSets,
            defaultReps: defaultReps, defaultWeightKg: defaultWeightKg,
            isPreferred: isPreferred, lastUsedAt: lastUsedAt, usageCount: usageCount,
            equipment: equipment, cardioSecondaryUnit: cardioSecondaryUnit,
            aliases: aliases, procedureSets: procedureSets, procedureUpdatedAt: procedureUpdatedAt,
            progressionIncrementKg: progressionIncrementKg, metValue: metValue
        )
    }
}

/// Daily posture monitoring summary sent from Watch to iPhone via WatchConnectivity.
struct DailyPostureSummary: Sendable, Codable, Equatable {
    let sedentaryMinutes: Int
    let walkingMinutes: Int
    let averageGaitScore: Int?
    let stretchRemindersTriggered: Int
    let date: Date
    /// Whether posture monitoring is enabled on Watch. Defaults to `true` for backward compatibility.
    let isMonitoringEnabled: Bool

    init(
        sedentaryMinutes: Int,
        walkingMinutes: Int,
        averageGaitScore: Int?,
        stretchRemindersTriggered: Int,
        date: Date,
        isMonitoringEnabled: Bool = true
    ) {
        self.sedentaryMinutes = sedentaryMinutes
        self.walkingMinutes = walkingMinutes
        self.averageGaitScore = averageGaitScore
        self.stretchRemindersTriggered = stretchRemindersTriggered
        self.date = date
        self.isMonitoringEnabled = isMonitoringEnabled
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sedentaryMinutes = try container.decode(Int.self, forKey: .sedentaryMinutes)
        walkingMinutes = try container.decode(Int.self, forKey: .walkingMinutes)
        averageGaitScore = try container.decodeIfPresent(Int.self, forKey: .averageGaitScore)
        stretchRemindersTriggered = try container.decode(Int.self, forKey: .stretchRemindersTriggered)
        date = try container.decode(Date.self, forKey: .date)
        isMonitoringEnabled = try container.decodeIfPresent(Bool.self, forKey: .isMonitoringEnabled) ?? true
    }

    /// Whether all data counters are zero (no activity detected — likely watch not worn).
    var hasNoActivityData: Bool {
        sedentaryMinutes == 0 && walkingMinutes == 0 && stretchRemindersTriggered == 0 && averageGaitScore == nil
    }
}

/// Shared minute-formatting utility for posture UI components (Watch + iOS).
enum PostureFormatting {
    static func formatMinutes(_ minutes: Int) -> String {
        if minutes < 60 {
            return String(localized: "\(minutes)min")
        }
        let hours = minutes / 60
        let mins = minutes % 60
        if mins == 0 {
            return String(localized: "\(hours)h")
        }
        return String(localized: "\(hours)h \(mins)min")
    }
}

/// Lightweight workout template payload sent from iPhone to Watch.
/// Used as a fallback sync path when CloudKit template propagation is delayed/disabled.
struct WatchWorkoutTemplateInfo: Codable, Sendable {
    let id: UUID
    let name: String
    let entries: [TemplateEntry]
    let updatedAt: Date
}

enum IntakeConnectivityKey {
    static let refresh = "intakeRefreshV1"
    static let command = "intakeCommandV1"
    static let receipt = "intakeReceiptV1"
    static let snapshot = "intakeSnapshotV1"
}

struct IntakeCommand: Codable, Equatable, Sendable {
    enum Action: String, Codable, Sendable { case create, delete, saveFavorite }

    var id = UUID()
    let action: Action
    var record: IntakeRecord?
    var favorite: CoffeeFavorite?
}

struct IntakeSnapshot: Codable, Equatable, Sendable {
    let ledgerID: UUID
    let revision: Int
    let generatedAt: Date
    let start: Date
    let end: Date
    let records: [IntakeRecord]
    let goals: [IntakeGoalChange]
    let coffeeFavorites: [CoffeeFavorite]?
    /// At most one older entry per kind, kept separate from the two days of totals.
    let recentRecords: [IntakeRecord]?

    init(ledger: IntakeLedger, now: Date, calendar: Calendar = .current) {
        ledgerID = ledger.id
        revision = ledger.revision
        coffeeFavorites = ledger.coffeeFavorites
        generatedAt = now
        let day = calendar.startOfDay(for: now)
        let windowStart = calendar.date(byAdding: .day, value: -1, to: day) ?? day
        let windowEnd = calendar.date(byAdding: .day, value: 1, to: day) ?? now
        start = windowStart
        end = windowEnd
        records = ledger.records.values.filter { $0.consumedAt >= windowStart && $0.consumedAt < windowEnd }
            .sorted { $0.id.uuidString < $1.id.uuidString }
        let older = ledger.records.values.lazy.filter { $0.consumedAt < windowStart }
        let recent = IntakeKind.allCases.compactMap {
            IntakeRecord.mostRecent(kind: $0, in: older, excluding: ledger.deleted)
        }
        recentRecords = recent.isEmpty ? nil : recent
        let first = ledger.goalChanges.last(where: { $0.date < windowStart })
        goals = (first.map { [$0] } ?? []) + ledger.goalChanges.filter { $0.date >= windowStart && $0.date < windowEnd }
    }

    func covers(_ day: Date, calendar: Calendar = .current) -> Bool {
        let dayStart = calendar.startOfDay(for: day)
        return dayStart >= start && dayStart < end
    }

    func recentRecord(kind: IntakeKind, excluding pendingIDs: Set<UUID> = []) -> IntakeRecord? {
        // Legacy snapshots still contain the full two-day window.
        IntakeRecord.mostRecent(kind: kind, in: records, excluding: pendingIDs)
            ?? IntakeRecord.mostRecent(kind: kind, in: recentRecords ?? [], excluding: pendingIDs)
    }

    func shouldReplace(_ current: IntakeSnapshot?) -> Bool {
        guard let current else { return true }
        guard ledgerID == current.ledgerID else { return generatedAt >= current.generatedAt }
        return (revision, generatedAt) >= (current.revision, current.generatedAt)
    }
}

struct IntakeReceipt: Codable, Equatable, Sendable {
    let commandID: UUID
    let snapshot: IntakeSnapshot?
}

enum IntakeDelivery: Equatable, Sendable {
    case waiting
    case delivered
    case failed
    case review
}

extension IntakeLedger {
    mutating func receive(_ command: IntakeCommand, now: Date) throws {
        guard !processedCommands.contains(command.id) else { return }
        switch command.action {
        case .create:
            guard var record = command.record, record.source == .watch else { throw IntakeError.invalidRecord }
            try record.validate(now: now, allowance: 300)
            record.inclusion = .included
            record.reviewAgainst = nil
            insert(record)
        case .delete:
            guard let record = command.record, record.source == .watch else { throw IntakeError.invalidRecord }
            if let existing = records[record.id], existing.source != .watch {
                throw IntakeError.invalidRecord
            }
            remove(id: record.id)
        case .saveFavorite:
            guard let favorite = command.favorite else { throw IntakeError.invalidRecord }
            try favorite.validate(now: now)
            coffeeFavorites = favorite.merging(into: coffeeFavorites ?? [])
        }
        processedCommands.insert(command.id)
    }
}
