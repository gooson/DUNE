import Foundation
import Testing
@testable import DUNEWatch

struct WatchCompetitionSnapshotTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func snapshot(score: Int = 420, rank: Int = 128) -> WatchCompetitionSnapshot {
        .init(generatedAt: start, record: .init(score: score, rank: rank, updatedAt: start,
                                               weekEnd: start.addingTimeInterval(2 * 86_400)))
    }

    @Test func validatesAndExpiresRanking() {
        let value = snapshot()
        #expect(value.shouldReplace(nil))
        #expect(value.isFresh(at: start))
        #expect(value.isCurrent(at: start.addingTimeInterval(90_000)))
        #expect(!value.isFresh(at: start.addingTimeInterval(90_000)))
        #expect(!value.isCurrent(at: start.addingTimeInterval(2 * 86_400)))
        #expect(!snapshot(score: 701).shouldReplace(nil))
        #expect(!snapshot(rank: 0).shouldReplace(nil))
        #expect(!value.isFresh(at: start.addingTimeInterval(-1)))
    }

    @Test func withdrawalCannotBeOverwrittenByOlderRanking() throws {
        let old = snapshot()
        let clear = WatchCompetitionSnapshot(generatedAt: start.addingTimeInterval(1), record: nil)
        #expect(clear.shouldReplace(old))
        #expect(!old.shouldReplace(clear))
        #expect(!old.canRestore(after: clear.generatedAt))
        #expect(!old.canRestore(after: old.generatedAt))
        #expect(clear.canRestore(after: clear.generatedAt))
        #expect(!clear.isCurrent(at: start.addingTimeInterval(1)))
        let data = try JSONEncoder().encode(clear)
        #expect(try JSONDecoder().decode(WatchCompetitionSnapshot.self, from: data) == clear)
    }
}
