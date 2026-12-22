import Foundation

enum IntakeKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case water
    case caffeine

    var id: Self { self }
    var unit: String { self == .water ? "mL" : "mg" }
    var presets: [Int] { self == .water ? [250, 500] : [50, 100] }
}

enum IntakeSource: String, Codable, Sendable {
    case phone
    case tablet
    case watch
}

enum IntakeInclusion: String, Codable, Sendable {
    case included
    case pending
    case excluded
}

/// A caffeine record can carry a drink volume without counting it as water.
struct CoffeeDetails: Codable, Equatable, Sendable {
    var name: String?
    var volumeML: Int?
    var includesWater: Bool

    var isValid: Bool {
        if let name {
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  name.count <= 30, name.utf8.count <= 256 else { return false }
        }
        guard let volumeML else { return !includesWater }
        return IntakeRecord.amountRange.contains(volumeML)
    }
}

struct CoffeeServing: Codable, Equatable, Sendable {
    var name: String?
    var caffeineMG: Int
    var volumeML: Int?
    var includesWater: Bool

    var details: CoffeeDetails? {
        guard name != nil || volumeML != nil || includesWater else { return nil }
        return CoffeeDetails(name: name, volumeML: volumeML, includesWater: includesWater)
    }

    /// Always scale from a full serving. Rounding a half serving twice loses odd values.
    func scaled(halfCups: Int) -> CoffeeServing? {
        let range = IntakeRecord.amountRange
        guard (1...2 * range.upperBound).contains(halfCups),
              range.contains(caffeineMG), details?.isValid != false else { return nil }
        var result = self
        result.caffeineMG = (caffeineMG * halfCups + 1) / 2
        result.volumeML = volumeML.map { ($0 * halfCups + 1) / 2 }
        guard range.contains(result.caffeineMG), result.details?.isValid != false else { return nil }
        return result
    }
}

struct CoffeeFavorite: Codable, Equatable, Sendable {
    let serving: CoffeeServing
    let updatedAt: Date

    init(_ serving: CoffeeServing, at date: Date) throws {
        var serving = serving
        serving.name = serving.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.serving = serving
        updatedAt = date
        try validate(now: date)
    }

    func validate(now: Date) throws {
        guard serving.name != nil, serving.scaled(halfCups: 2) != nil,
              updatedAt.timeIntervalSince1970.isFinite, updatedAt <= now.addingTimeInterval(300)
        else { throw IntakeError.invalidRecord }
    }

    /// Watch retries may arrive out of order. A delayed save must not overwrite a newer recipe.
    func merging(into favorites: [CoffeeFavorite]) -> [CoffeeFavorite] {
        if favorites.contains(where: { $0.serving.name == serving.name && $0.updatedAt >= updatedAt }) {
            return favorites
        }
        var result = favorites.filter { $0.serving.name != serving.name }
        result.insert(self, at: result.firstIndex { $0.updatedAt < updatedAt } ?? result.endIndex)
        return result
    }
}

struct IntakeRecord: Codable, Equatable, Identifiable, Sendable {
    static let amountRange = 1...9_999

    var id = UUID()
    var kind: IntakeKind
    var amount: Int
    var consumedAt: Date
    var source: IntakeSource
    var inclusion: IntakeInclusion = .included
    var reviewAgainst: UUID?
    var coffee: CoffeeDetails?

    static func newestFirst(_ lhs: Self, _ rhs: Self) -> Bool {
        if lhs.consumedAt != rhs.consumedAt { return lhs.consumedAt > rhs.consumedAt }
        return lhs.id.uuidString > rhs.id.uuidString
    }

    /// Coffee volume can count toward hydration, but only a water entry can seed a water repeat.
    static func mostRecent(
        kind: IntakeKind, in records: some Sequence<IntakeRecord>, excluding ignored: Set<UUID> = []
    ) -> IntakeRecord? {
        records.lazy.filter {
            $0.kind == kind && $0.inclusion == .included && !ignored.contains($0.id)
        }.min(by: newestFirst)
    }

    func validate(now: Date, allowance: TimeInterval = 0) throws {
        guard Self.amountRange.contains(amount), consumedAt.timeIntervalSince1970.isFinite,
              coffee == nil || (kind == .caffeine && coffee?.isValid == true),
              consumedAt <= now.addingTimeInterval(allowance),
              consumedAt >= Date(timeIntervalSince1970: -2_208_988_800) else {
            throw IntakeError.invalidRecord
        }
    }
}

struct IntakeGoals: Codable, Equatable, Sendable {
    var water: Int?
    var caffeine: Int?

    func validate() throws {
        guard [water, caffeine].compactMap({ $0 }).allSatisfy(IntakeRecord.amountRange.contains) else {
            throw IntakeError.invalidGoal
        }
    }
}

struct IntakeSummary: Equatable, Sendable {
    var water: Int?
    var caffeine: Int?
    var lastCaffeineAt: Date?

    /// Keep the actual ratio for text even when the glass has reached its rim.
    func waterProgress(goal: Int?) -> Double? {
        guard let water, let goal, goal > 0 else { return nil }
        return Double(water) / Double(goal)
    }

    init(records: [IntakeRecord]) {
        let included = records.filter { $0.inclusion == .included }
        let water = included.compactMap { record -> Int? in
            if record.kind == .water { return record.amount }
            return record.coffee?.includesWater == true ? record.coffee?.volumeML : nil
        }
        let caffeine = included.filter { $0.kind == .caffeine }
        self.water = water.isEmpty ? nil : water.reduce(0, +)
        self.caffeine = caffeine.isEmpty ? nil : caffeine.reduce(0) { $0 + $1.amount }
        lastCaffeineAt = caffeine.map(\.consumedAt).max()
    }
}

struct IntakeCandidatePair: Identifiable, Equatable, Sendable {
    var id: UUID { candidate.id }
    let original: IntakeRecord
    let candidate: IntakeRecord
}

struct IntakeDailyHistory: Identifiable, Equatable, Sendable {
    var id: Date { date }
    let date: Date
    let summary: IntakeSummary
    let goals: IntakeGoals
    /// Keep all entries available for review. Only included entries contribute to the summary.
    let records: [IntakeRecord]
}

enum IntakeError: Error {
    case invalidRecord
    case invalidGoal
    case missingRecord
    case invalidComparison
    case storageUnavailable
}

struct IntakeGoalChange: Codable, Equatable, Sendable {
    let date: Date
    let goals: IntakeGoals
}

struct IntakeLedger: Codable, Equatable, Sendable {
    var id = UUID()
    var revision = 0
    var records: [UUID: IntakeRecord] = [:]
    var deleted: Set<UUID> = []
    var processedCommands: Set<UUID> = []
    var goalChanges: [IntakeGoalChange] = []
    var coffeeFavorites: [CoffeeFavorite]?

    func records(on date: Date, calendar: Calendar = .current) -> [IntakeRecord] {
        records.values.filter { calendar.isDate($0.consumedAt, inSameDayAs: date) }
            .sorted(by: IntakeRecord.newestFirst)
    }

    func recentRecord(kind: IntakeKind) -> IntakeRecord? {
        IntakeRecord.mostRecent(kind: kind, in: records.values, excluding: deleted)
    }

    func dailyHistory(endingOn date: Date, days: Int, calendar: Calendar = .current) -> [IntakeDailyHistory] {
        guard days > 0,
              let first = calendar.date(byAdding: .day, value: 1 - days, to: date),
              let end = calendar.dateInterval(of: .day, for: date)?.end else { return [] }
        let start = calendar.startOfDay(for: first)
        var grouped: [Date: [IntakeRecord]] = [:]
        for record in records.values where record.consumedAt >= start && record.consumedAt < end {
            grouped[calendar.startOfDay(for: record.consumedAt), default: []].append(record)
        }

        // Walk sorted goal changes once, including goals set later on the same calendar day.
        var changes = goalChanges[...]
        var goals = IntakeGoals()
        var history: [IntakeDailyHistory] = []
        var day = start
        while day < end, let next = calendar.dateInterval(of: .day, for: day)?.end, next > day {
            while let change = changes.first, change.date < next {
                goals = changes.removeFirst().goals
            }
            let entries = (grouped[day] ?? []).sorted(by: IntakeRecord.newestFirst)
            history.append(IntakeDailyHistory(
                date: day, summary: IntakeSummary(records: entries), goals: goals, records: entries
            ))
            day = next
        }
        return history
    }

    func goals(on date: Date, calendar: Calendar = .current) -> IntakeGoals {
        let endOfDay = calendar.dateInterval(of: .day, for: date)?.end ?? date
        return goalChanges.last(where: { $0.date < endOfDay })?.goals ?? IntakeGoals()
    }

    func candidatePairs(on date: Date, calendar: Calendar = .current) -> [IntakeCandidatePair] {
        records(on: date, calendar: calendar).compactMap { candidate in
            guard candidate.inclusion == .pending,
                  let related = candidate.reviewAgainst,
                  let original = records[related] else { return nil }
            return IntakeCandidatePair(original: original, candidate: candidate)
        }
    }

    /// An unresolved water or coffee comparison can change the confirmed daily amount.
    func confirmedWaterGoal(on day: Date, now: Date, calendar: Calendar = .current) -> (value: Int, goal: Int)? {
        guard let goal = goals(on: day, calendar: calendar).water,
              IntakeRecord.amountRange.contains(goal) else { return nil }
        func contributesWater(_ record: IntakeRecord) -> Bool {
            record.kind == .water || record.coffee?.includesWater == true
        }
        guard let dayInterval = calendar.dateInterval(of: .day, for: day) else { return nil }
        var total = 0
        var hasIncludedWater = false
        for record in records.values where record.consumedAt >= dayInterval.start && record.consumedAt < dayInterval.end {
            if record.inclusion == .pending {
                if contributesWater(record) { return nil }
                if let originalID = record.reviewAgainst,
                   let original = records[originalID], contributesWater(original) { return nil }
                continue
            }
            guard record.inclusion == .included, contributesWater(record) else { continue }
            hasIncludedWater = true
            guard (try? record.validate(now: now)) != nil,
                  let amount = record.kind == .water ? record.amount : record.coffee?.volumeML,
                  IntakeRecord.amountRange.contains(amount) else { return nil }
            let result = total.addingReportingOverflow(amount)
            guard !result.overflow else { return nil }
            total = result.partialValue
        }
        return hasIncludedWater ? (total, goal) : nil
    }

    mutating func insert(_ entry: IntakeRecord, calendar: Calendar = .current) {
        guard records[entry.id] == nil, !deleted.contains(entry.id) else { return }
        let match = records(on: entry.consumedAt, calendar: calendar)
            .filter {
                $0.source != entry.source && $0.kind == entry.kind && $0.amount == entry.amount &&
                $0.inclusion == .included && abs($0.consumedAt.timeIntervalSince(entry.consumedAt)) <= 120
            }
            .min { abs($0.consumedAt.timeIntervalSince(entry.consumedAt)) <
                   abs($1.consumedAt.timeIntervalSince(entry.consumedAt)) }
        var entry = entry
        if let match {
            entry.inclusion = .pending
            entry.reviewAgainst = match.id
        }
        records[entry.id] = entry
    }

    mutating func update(_ record: IntakeRecord) {
        let affected = records.values.filter { $0.inclusion == .pending && $0.reviewAgainst == record.id }
        if records[record.id]?.inclusion != .excluded {
            records.removeValue(forKey: record.id)
            var replacement = record
            replacement.inclusion = .included
            replacement.reviewAgainst = nil
            insert(replacement)
        } else {
            records[record.id] = record
        }
        for var candidate in affected {
            guard candidate.kind != record.kind || candidate.amount != record.amount ||
                  !Calendar.current.isDate(candidate.consumedAt, inSameDayAs: record.consumedAt) ||
                  abs(candidate.consumedAt.timeIntervalSince(record.consumedAt)) > 120 else { continue }
            candidate.inclusion = .included
            candidate.reviewAgainst = nil
            records[candidate.id] = candidate
        }
    }

    mutating func remove(id: UUID) {
        records.removeValue(forKey: id)
        deleted.insert(id)
        for var candidate in records.values.filter({ $0.inclusion == .pending && $0.reviewAgainst == id }) {
            candidate.inclusion = .included
            candidate.reviewAgainst = nil
            records[candidate.id] = candidate
        }
    }

    mutating func resolve(_ pair: IntakeCandidatePair, include: Set<UUID>) throws {
        let ids: Set<UUID> = [pair.original.id, pair.candidate.id]
        guard !include.isEmpty, include.isSubset(of: ids),
              var original = records[pair.original.id], original == pair.original,
              var candidate = records[pair.candidate.id], candidate == pair.candidate,
              candidate.inclusion == .pending, candidate.reviewAgainst == original.id else {
            throw IntakeError.invalidComparison
        }
        original.inclusion = include.contains(original.id) ? .included : .excluded
        candidate.inclusion = include.contains(candidate.id) ? .included : .excluded
        records[original.id] = original
        records[candidate.id] = candidate
    }

    mutating func setGoals(_ goals: IntakeGoals, at now: Date, calendar: Calendar = .current) throws {
        try goals.validate()
        goalChanges.removeAll { calendar.isDate($0.date, inSameDayAs: now) }
        goalChanges.append(IntakeGoalChange(date: now, goals: goals))
        goalChanges.sort { $0.date < $1.date }
    }
}
