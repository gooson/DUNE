import Foundation
import Testing
@testable import DUNE

@Suite("SeasonalMissionStore")
struct SeasonalMissionStoreTests {
    private func award(year: Int = 2027, value: Double = 30) -> SeasonalMissionAward {
        SeasonalMissionAward(occurrenceID: "fixture:\(year)", eventID: "fixture", year: year,
                             earnedAt: Date(timeIntervalSince1970: 1_800_000_000), value: value,
                             target: 20, metric: .workoutMinutes, artworkVersion: 1)
    }

    @Test("Award snapshots survive reload and never change after repeat evaluation")
    func immutableReceipt() throws {
        let name = "SeasonalMissionStoreTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SeasonalMissionStore(defaults: defaults)
        #expect(try store.record(award()))
        #expect(try !store.record(award(value: 90)))
        #expect(try SeasonalMissionStore(defaults: defaults).load().awards["fixture:2027"] == award())
        #expect(try store.record(award(year: 2028)))
        #expect(try store.load().awards.count == 2)
    }

    @Test("Corrupt state is neither deleted nor overwritten by awards or preferences")
    func corruptStatePreserved() throws {
        let name = "SeasonalMissionStoreTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let original = Data("{broken-original-data".utf8)
        defaults.set(original, forKey: SeasonalMissionStore.storageKey)
        let store = SeasonalMissionStore(defaults: defaults)
        #expect(throws: (any Error).self) { try store.record(award()) }
        #expect(throws: (any Error).self) { try store.setInterestRegions(["KR"]) }
        #expect(defaults.data(forKey: SeasonalMissionStore.storageKey) == original)
    }

    @Test("Interest changes retain all earned receipts")
    func interestsPreserveAwards() throws {
        let name = "SeasonalMissionStoreTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SeasonalMissionStore(defaults: defaults)
        try store.record(award())
        try store.setInterestRegions(["KR", "US"])
        let reloaded = try SeasonalMissionStore(defaults: defaults).load()
        #expect(reloaded.interestRegions == ["KR", "US"])
        #expect(reloaded.awards["fixture:2027"] == award())
    }

    @Test("Concurrent instances cannot duplicate or lose a receipt")
    func concurrentWrites() async throws {
        let name = "SeasonalMissionStoreTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let first = SeasonalMissionStore(defaults: defaults)
        let second = SeasonalMissionStore(defaults: defaults)
        let receipt = award()
        let inserted = try await withThrowingTaskGroup(of: Bool.self) { group in
            for index in 0..<20 {
                group.addTask { try (index.isMultiple(of: 2) ? first : second).record(receipt) }
            }
            var count = 0
            for try await didInsert in group where didInsert { count += 1 }
            return count
        }
        #expect(inserted == 1)
        #expect(try first.load().awards.count == 1)
    }

    @Test("Archive merge preserves both years and rejects a changed earned receipt")
    func archiveMerge() throws {
        let archived = try JSONEncoder().encode(SeasonalMissionStore.State(awards: ["fixture:2027": award()], interestRegions: ["KR"]))
        let local = try JSONEncoder().encode(SeasonalMissionStore.State(awards: ["fixture:2028": award(year: 2028)], interestRegions: ["US"]))
        let mergedBytes = try SeasonalMissionStore.merge(archived: archived, local: local, allowLocalOnly: true)
        let merged = try #require(mergedBytes)
        let state = try SeasonalMissionStore.decode(merged)
        #expect(state.awards.count == 2)
        #expect(state.interestRegions == ["KR", "US"])
        let conflict = try JSONEncoder().encode(SeasonalMissionStore.State(awards: ["fixture:2027": award(value: 80)]))
        #expect(throws: (any Error).self) {
            try SeasonalMissionStore.merge(archived: archived, local: conflict, allowLocalOnly: true)
        }
        #expect(throws: (any Error).self) {
            try SeasonalMissionStore.merge(archived: nil, local: local, allowLocalOnly: false)
        }
    }

    @Test("Incomplete or prelaunch awards cannot enter permanent storage")
    func invalidAward() throws {
        #expect(throws: (any Error).self) {
            try SeasonalMissionStore.validate(.init(awards: ["fixture:2027": award(value: 1)]))
        }
        #expect(throws: (any Error).self) {
            try SeasonalMissionStore.validate(.init(awards: ["fixture:2026": award(year: 2026)]))
        }
    }

    @Test("Repeated JSON keys cannot silently erase a receipt on the next write")
    func duplicateJSONMembers() {
        let data = Data(#"{"version":1,"awards":{},"awards":{},"interestRegions":[]}"#.utf8)
        #expect(throws: (any Error).self) { try SeasonalMissionStore.decode(data) }
    }

}
