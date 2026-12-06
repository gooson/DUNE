import Foundation

/// A versioned local plan. The assignments projection keeps older widget links readable.
struct WeeklyWorkoutPlan: Codable, Equatable, Sendable {
    static let storageKey = "workout.weeklyPlan.v1"
    enum MergeFailure: Error { case conflictingEntryIdentity, conflictingAdjustmentIdentity }

    struct Entry: Codable, Equatable, Identifiable, Sendable {
        var id: UUID
        var dayKey: String
        var routine: WorkoutMenuRoutine?
        var templateID: UUID?
        var isRestDay: Bool
        var completedRecordIDs: [UUID] = []
        var isDeleted = false
        var modifiedAt: Date
        var revision: UUID
        var isCompleted: Bool { !completedRecordIDs.isEmpty }

        init(id: UUID = UUID(), dayKey: String, routine: WorkoutMenuRoutine? = nil,
             templateID: UUID? = nil, isRestDay: Bool = false, modifiedAt: Date = .now) {
            self.id = id
            self.dayKey = dayKey
            self.routine = routine
            self.templateID = templateID
            self.isRestDay = isRestDay
            self.modifiedAt = modifiedAt
            revision = UUID()
        }
    }

    private(set) var entries: [Entry] = []
    var adjustments: [WorkoutPlanAdjustment] = []
    var recommendations: [String: WorkoutPlanRecommendation] = [:]

    func recommendation(for entryID: UUID) -> WorkoutPlanRecommendation? { recommendations[entryID.uuidString] }

    func activeRoutineEntryID(_ id: UUID?, expectedRoutine: WorkoutMenuRoutine) -> UUID? {
        guard let id, entries.contains(where: {
            $0.id == id && !$0.isDeleted && !$0.isRestDay && !$0.isCompleted && $0.routine == expectedRoutine
        }) else { return nil }
        return id
    }

    func activeTemplateEntryID(_ id: UUID?, expectedTemplateID: UUID? = nil) -> UUID? {
        guard let id, entries.contains(where: {
            $0.id == id && !$0.isDeleted && !$0.isRestDay && !$0.isCompleted
                && $0.templateID != nil && (expectedTemplateID == nil || $0.templateID == expectedTemplateID)
        }) else { return nil }
        return id
    }

    var assignments: [String: UUID] {
        var result: [String: UUID] = [:]
        for entry in entries.sorted(by: Self.entryOrder) where !entry.isDeleted && !entry.isRestDay && !entry.isCompleted {
            if let id = entry.templateID, result[entry.dayKey] == nil { result[entry.dayKey] = id }
        }
        return result
    }

    init() {}

    func items(on date: Date, calendar: Calendar = .current) -> [Entry] {
        let key = Self.dayKey(date, calendar: calendar)
        return entries.filter { !$0.isDeleted && $0.dayKey == key }.sorted(by: Self.entryOrder)
    }

    func pendingWorkouts(on date: Date, calendar: Calendar = .current) -> [Entry] {
        items(on: date, calendar: calendar).filter { !$0.isRestDay && !$0.isCompleted }
    }

    func isRestDay(on date: Date, calendar: Calendar = .current) -> Bool {
        let items = items(on: date, calendar: calendar)
        return !items.isEmpty && items.allSatisfy(\.isRestDay)
    }

    func templateID(on date: Date, calendar: Calendar = .current) -> UUID? {
        assignments[Self.dayKey(date, calendar: calendar)]
    }

    mutating func assign(_ templateID: UUID?, to date: Date, calendar: Calendar = .current) {
        let key = Self.dayKey(date, calendar: calendar)
        for var entry in entries where entry.dayKey == key && entry.templateID != nil && !entry.isDeleted {
            entry.isDeleted = true
            put(entry)
        }
        if let templateID { put(Entry(dayKey: key, templateID: templateID)) }
    }

    mutating func put(_ value: Entry, now: Date = .now) {
        var entry = value
        entry.modifiedAt = now
        entry.revision = UUID()
        if let index = entries.firstIndex(where: { $0.id == entry.id }) { entries[index] = entry }
        else { entries.append(entry) }
    }

    /// Whole snapshots merge per identity so an offline edit cannot erase an unrelated day.
    mutating func merge(_ incoming: Self) throws {
        // Check immutable identities before applying any entry or completion changes.
        let localEntries = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        for remote in incoming.entries {
            guard let local = localEntries[remote.id] else { continue }
            guard local.dayKey == remote.dayKey, local.templateID == remote.templateID,
                  local.isRestDay == remote.isRestDay, (local.routine == nil) == (remote.routine == nil) else {
                throw MergeFailure.conflictingEntryIdentity
            }
        }
        let localAdjustments = Dictionary(uniqueKeysWithValues: adjustments.map { ($0.id, $0) })
        for remote in incoming.adjustments {
            guard let local = localAdjustments[remote.id] else { continue }
            guard local.entryID == remote.entryID, local.baseRevision == remote.baseRevision,
                  local.originalRoutine == remote.originalRoutine, local.proposedRoutine == remote.proposedRoutine,
                  local.evaluatedAt == remote.evaluatedAt, local.expiresAt == remote.expiresAt else {
                throw MergeFailure.conflictingAdjustmentIdentity
            }
        }
        for remote in incoming.entries {
            if let index = entries.firstIndex(where: { $0.id == remote.id }) {
                let local = entries[index]
                var winner = Self.isNewer(remote.modifiedAt, remote.revision, than: local.modifiedAt, local.revision) ? remote : local
                // Completion is monotonic and survives a racing prescription edit.
                winner.isDeleted = local.isDeleted || remote.isDeleted
                winner.completedRecordIDs = Array(Set(local.completedRecordIDs + remote.completedRecordIDs)).sorted { $0.uuidString < $1.uuidString }
                entries[index] = winner
            } else { entries.append(remote) }
        }
        // A concurrent added workout wins over an explicit-rest marker without deleting the workout.
        let workingDays = Set(entries.filter { !$0.isDeleted && !$0.isRestDay }.map(\.dayKey))
        for index in entries.indices where entries[index].isRestDay && workingDays.contains(entries[index].dayKey) {
            entries[index].isDeleted = true
        }
        for remote in incoming.adjustments {
            if let index = adjustments.firstIndex(where: { $0.id == remote.id }) {
                let local = adjustments[index]
                // Accept changes the prescription; Keep leaves the base entry untouched.
                // An accepted decision is an immutable historical fact, so a concurrent Keep
                // cannot relabel its prescription as kept. Later independent entry edits still
                // win normally above, and completion IDs are never replaced by this decision.
                if local.resolution == .accepted || remote.resolution == .accepted {
                    if local.resolution != .accepted || (remote.resolution == .accepted && remote.updatedAt > local.updatedAt) {
                        adjustments[index] = remote
                    }
                } else if remote.updatedAt > local.updatedAt || (remote.updatedAt == local.updatedAt && remote.resolution.rawValue > local.resolution.rawValue) {
                    adjustments[index] = remote
                }
            } else { adjustments.append(remote) }
        }
        for (key, recommendation) in incoming.recommendations {
            if recommendations[key].map({ recommendation.evaluatedAt > $0.evaluatedAt }) ?? true {
                recommendations[key] = recommendation
            }
        }
        entries.sort { $0.id.uuidString < $1.id.uuidString }
        adjustments.sort { $0.id.uuidString < $1.id.uuidString }
    }

    private static func isNewer(_ date: Date, _ revision: UUID, than otherDate: Date, _ otherRevision: UUID) -> Bool {
        date > otherDate || (date == otherDate && revision.uuidString > otherRevision.uuidString)
    }

    private static func entryOrder(_ left: Entry, _ right: Entry) -> Bool {
        left.modifiedAt == right.modifiedAt ? left.id.uuidString < right.id.uuidString : left.modifiedAt < right.modifiedAt
    }

    static func dayKey(_ date: Date, calendar: Calendar) -> String {
        var storageCalendar = Calendar(identifier: .gregorian)
        storageCalendar.timeZone = calendar.timeZone
        let parts = storageCalendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    static func date(forDayKey key: String, timeZone: TimeZone) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...9999).contains(parts[0]), (1...12).contains(parts[1]),
              (1...31).contains(parts[2]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        guard let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              dayKey(date, calendar: calendar) == key else { return nil }
        return date
    }

    private static func isValidDayKey(_ key: String) -> Bool {
        date(forDayKey: key, timeZone: .gmt) != nil
    }

    private enum CodingKeys: String, CodingKey { case version, assignments, entries, adjustments, recommendations }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let version = try values.decodeIfPresent(Int.self, forKey: .version) ?? 1
        guard (1...2).contains(version) else { throw DecodingError.dataCorruptedError(forKey: .version, in: values, debugDescription: "Unsupported plan version") }
        if let decoded = try values.decodeIfPresent([Entry].self, forKey: .entries) {
            entries = decoded
        } else {
            let legacy = try values.decode([String: UUID].self, forKey: .assignments)
            entries = legacy.map { day, id in
                var entry = Entry(id: Self.legacyID(day: day, template: id), dayKey: day, templateID: id, modifiedAt: .distantPast)
                entry.revision = entry.id
                return entry
            }
        }
        adjustments = try values.decodeIfPresent([WorkoutPlanAdjustment].self, forKey: .adjustments) ?? []
        recommendations = try values.decodeIfPresent([String: WorkoutPlanRecommendation].self, forKey: .recommendations) ?? [:]
        guard entries.count <= 5_000, adjustments.count <= 1_000, recommendations.count <= 5_000,
              recommendations.allSatisfy({ UUID(uuidString: $0.key) != nil && $0.value.evaluatedAt.timeIntervalSince1970.isFinite }),
              Set(entries.map(\.id)).count == entries.count,
              Set(adjustments.map(\.id)).count == adjustments.count,
              adjustments.allSatisfy({ $0.evaluatedAt.timeIntervalSince1970.isFinite && $0.updatedAt.timeIntervalSince1970.isFinite
                  && $0.expiresAt > $0.evaluatedAt && $0.expiresAt.timeIntervalSince($0.evaluatedAt) <= 172_800
                  && $0.originalRoutine != $0.proposedRoutine }),
              entries.allSatisfy({ Self.isValidDayKey($0.dayKey) && $0.completedRecordIDs.count <= 100
                  && $0.modifiedAt.timeIntervalSince1970.isFinite
                  && ($0.isRestDay ? ($0.routine == nil && $0.templateID == nil) : (($0.routine == nil) != ($0.templateID == nil))) }) else {
            throw DecodingError.dataCorruptedError(forKey: .entries, in: values, debugDescription: "Invalid plan")
        }
        entries.sort { $0.id.uuidString < $1.id.uuidString }
        adjustments.sort { $0.id.uuidString < $1.id.uuidString }
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(2, forKey: .version)
        try values.encode(recommendations, forKey: .recommendations)
        try values.encode(assignments, forKey: .assignments)
        try values.encode(entries.sorted { $0.id.uuidString < $1.id.uuidString }, forKey: .entries)
        try values.encode(adjustments.sorted { $0.id.uuidString < $1.id.uuidString }, forKey: .adjustments)
    }

    /// Stable across both devices and repeated imports; never use Swift's randomized Hasher.
    private static func legacyID(day: String, template: UUID) -> UUID {
        let bytes = Array((day + template.uuidString).utf8)
        func hash(_ seed: UInt64) -> UInt64 {
            bytes.reduce(seed) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        }
        let a = hash(14_695_981_039_346_656_037)
        let b = hash(7_809_847_782_465_536_322)
        let text = String(format: "%016llx%016llx", a, b)
        let chars = Array(text)
        let uuid = [String(chars[0..<8]), String(chars[8..<12]), String(chars[12..<16]), String(chars[16..<20]), String(chars[20..<32])].joined(separator: "-")
        return UUID(uuidString: uuid)!
    }
}
