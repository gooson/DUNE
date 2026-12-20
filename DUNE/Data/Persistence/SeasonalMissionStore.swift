import Foundation

/// One envelope makes award + interest writes atomic. All instances share a mutation lock.
/// Decode failure is deliberately non-destructive: preserve the original bytes and refuse writes.
final class SeasonalMissionStore: @unchecked Sendable {
    static let shared = SeasonalMissionStore()
    private static let mutationLock = NSRecursiveLock()
    private let defaults: UserDefaults
    static var storageKey: String { (Bundle.main.bundleIdentifier ?? "com.dailve") + ".seasonalMissions.v1" }

    struct State: Codable, Equatable, Sendable {
        var version = 1
        var awards: [String: SeasonalMissionAward] = [:]
        var interestRegions: Set<String> = []
    }

    enum StorageError: Error { case invalidState, conflictingAward }

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    static func withMutationLock<T>(_ operation: () throws -> T) rethrows -> T {
        mutationLock.lock()
        defer { mutationLock.unlock() }
        return try operation()
    }

    func load() throws -> State {
        try Self.withMutationLock { try read() }
    }

    @discardableResult
    func record(_ award: SeasonalMissionAward) throws -> Bool {
        try Self.withMutationLock {
            var state = try read()
            // A previously earned snapshot wins even if source data/catalog later changes.
            guard state.awards[award.occurrenceID] == nil else { return false }
            state.awards[award.occurrenceID] = award
            try persist(state)
            return true
        }
    }

    func setInterestRegions(_ regions: Set<String>) throws {
        try Self.withMutationLock {
            var state = try read()
            state.interestRegions = regions
            try persist(state)
        }
    }

    static func decode(_ data: Data) throws -> State {
        let state = try JSONDecoder().decode(State.self, from: data)
        try validate(state)
        try rejectDuplicateMembers(data)
        return state
    }

    static func validate(_ state: State) throws {
        guard state.version == 1,
              state.interestRegions.allSatisfy({ !$0.isEmpty && $0.count <= 16
                  && $0.unicodeScalars.allSatisfy { CharacterSet.uppercaseLetters.union(.decimalDigits).union(CharacterSet(charactersIn: "-")).contains($0) } })
        else { throw StorageError.invalidState }
        for (key, award) in state.awards {
            guard key == award.occurrenceID, key == "\(award.eventID):\(award.year)",
                  !award.eventID.isEmpty, (2027...9998).contains(award.year),
                  award.earnedAt.timeIntervalSinceReferenceDate.isFinite,
                  award.value.isFinite, award.target.isFinite,
                  award.target > 0, award.value >= award.target,
                  award.artworkVersion > 0 else { throw StorageError.invalidState }
            if let snapshot = award.occurrenceSnapshot {
                guard snapshot.id == key, snapshot.definition.id == award.eventID,
                      snapshot.year == award.year, snapshot.start < snapshot.end,
                      snapshot.definition.goals.contains(where: { $0.metric == award.metric && $0.target == award.target })
                else { throw StorageError.invalidState }
            }
        }
    }

    // JSONDecoder otherwise silently selects one duplicate key, which could discard a receipt
    // on the next legitimate mutation. Validate structure after typed decoding validated syntax.
    private static func rejectDuplicateMembers(_ data: Data) throws {
        var scopes: [Set<String>] = []
        var cursor = data.startIndex
        while cursor < data.endIndex {
            let token = data[cursor]
            cursor += 1
            switch token {
            case 123: scopes.append([])
            case 125: _ = scopes.popLast()
            case 34:
                let start = cursor - 1
                while cursor < data.endIndex {
                    let byte = data[cursor]
                    cursor += 1
                    if byte == 34 { break }
                    if byte == 92 {
                        guard cursor < data.endIndex else { throw StorageError.invalidState }
                        cursor += 1
                    }
                }
                let end = cursor
                while cursor < data.endIndex, [9, 10, 13, 32].contains(data[cursor]) { cursor += 1 }
                guard cursor < data.endIndex, data[cursor] == 58, !scopes.isEmpty else { continue }
                let key = try JSONDecoder().decode(String.self, from: data[start..<end])
                guard scopes[scopes.count - 1].insert(key).inserted else { throw StorageError.invalidState }
            default: break
            }
        }
    }

    /// Archive merge is additive and never changes an already-earned receipt.
    static func merge(archived: Data?, local: Data?, allowLocalOnly: Bool) throws -> Data? {
        guard let archived else {
            if let local { _ = try decode(local) }
            guard allowLocalOnly || local == nil else { throw StorageError.conflictingAward }
            return local
        }
        var result = try decode(archived)
        guard let local else { return archived }
        let current = try decode(local)
        for (id, award) in current.awards {
            if let existing = result.awards[id] {
                guard existing == award else { throw StorageError.conflictingAward }
            } else {
                guard allowLocalOnly else { throw StorageError.conflictingAward }
                result.awards[id] = award
            }
        }
        guard allowLocalOnly || current.interestRegions.isSubset(of: result.interestRegions) else {
            throw StorageError.conflictingAward
        }
        result.interestRegions.formUnion(current.interestRegions)
        return try JSONEncoder().encode(result)
    }

    private func read() throws -> State {
        guard let raw = defaults.object(forKey: Self.storageKey) else { return State() }
        guard let data = raw as? Data else { throw StorageError.invalidState }
        return try Self.decode(data)
    }

    private func persist(_ state: State) throws {
        try Self.validate(state)
        let data = try JSONEncoder().encode(state)
        defaults.set(data, forKey: Self.storageKey)
    }
}
