import Testing
import Foundation
@testable import DUNE

@Suite("WidgetScoreData")
struct WidgetScoreDataTests {

    private var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func emptyData(at date: Date) -> WidgetScoreData {
        WidgetScoreData(
            conditionScore: nil, conditionStatusRaw: nil, conditionMessage: nil,
            readinessScore: nil, readinessStatusRaw: nil, readinessMessage: nil,
            wellnessScore: nil, wellnessStatusRaw: nil, wellnessMessage: nil,
            updatedAt: date
        )
    }

    private func snapshot(_ score: Int?, at date: Date?) -> WidgetMetricSnapshot {
        WidgetMetricSnapshot(score: score, statusRaw: nil, message: nil, date: date)
    }

    @Test("Old serialized scores retain unknown metric dates")
    func legacyDatesAreUnknown() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let data = try decoder.decode(WidgetScoreData.self, from: Data(
            #"{"conditionScore":82,"readinessScore":45,"updatedAt":1796126400}"#.utf8
        ))
        #expect(data.metric(.condition).date == nil)
        #expect(data.metric(.readiness).date == nil)
        #expect(data.scoreHistory == nil)
        #expect(data.rollingHistory(for: .condition, endingAt: data.updatedAt).allSatisfy { $0.score == nil })
        #expect(data.dailyChange(for: .condition, referenceDate: data.updatedAt) == nil)
    }

    @Test("Today's lowest available score wins over lower stale and unknown scores")
    func mixedDatesFocus() {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        data.updateMetric(.condition, snapshot: snapshot(10, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
        data.updateMetric(.readiness, snapshot: snapshot(70, at: now), now: now, calendar: utcCalendar)
        data.updateMetric(.wellness, snapshot: snapshot(60, at: now), now: now, calendar: utcCalendar)
        #expect(data.focusMetric(at: now, calendar: utcCalendar) == .wellness)
        // Model a legacy snapshot, which has no metric date.
        data.conditionScore = 1
        data.conditionDate = nil
        #expect(data.focusMetric(at: now, calendar: utcCalendar) == .wellness)
    }

    @Test("Focus uses freshest stale metric and stable ordering for ties and legacy dates")
    func staleFocusAndTies() {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        #expect(data.focusMetric(at: now, calendar: utcCalendar) == nil)
        data.updateMetric(.condition, snapshot: snapshot(20, at: now.addingTimeInterval(-172_800)), now: now, calendar: utcCalendar)
        data.updateMetric(.readiness, snapshot: snapshot(80, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
        #expect(data.focusMetric(at: now, calendar: utcCalendar) == .readiness)
        data.updateMetric(.wellness, snapshot: snapshot(80, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
        #expect(data.focusMetric(at: now, calendar: utcCalendar) == .readiness)
        for kind in WidgetSurfaceMetric.allCases {
            data.updateMetric(kind, snapshot: snapshot(50, at: now), now: now, calendar: utcCalendar)
        }
        #expect(data.focusMetric(at: now, calendar: utcCalendar) == .condition)
        data = emptyData(at: now)
        for kind in WidgetSurfaceMetric.allCases {
            data.updateMetric(kind, snapshot: snapshot(50, at: nil), now: now, calendar: utcCalendar)
        }
        #expect(data.focusMetric(at: now, calendar: utcCalendar) == .condition)
    }

    @Test("Seven-day history preserves holes and replaces the same day")
    func historyHolesAndReplacement() {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        data.updateMetric(.condition, snapshot: snapshot(40, at: now.addingTimeInterval(-172_800)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(60, at: now.addingTimeInterval(-60)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(70, at: now), now: now, calendar: utcCalendar)
        let history = data.rollingHistory(for: .condition, endingAt: now, calendar: utcCalendar)
        #expect(history.map(\.score) == [nil, nil, nil, nil, 40, nil, 70])
        #expect(data.scoreHistory?.count == 2)
        #expect(data.dailyChange(for: .condition, referenceDate: now, calendar: utcCalendar) == nil)
        data.updateMetric(.condition, snapshot: snapshot(65, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
        #expect(data.conditionDate == now)
        #expect(data.dailyChange(for: .condition, referenceDate: now, calendar: utcCalendar) == 5)
        data.updateMetric(.condition, snapshot: snapshot(70, at: now), now: now, calendar: utcCalendar)
        #expect(data.dailyChange(for: .condition, referenceDate: now, calendar: utcCalendar) == 5)
    }

    @Test("Midnight rolls history and omits change until today's score exists")
    func midnightRollover() {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        data.updateMetric(.condition, snapshot: snapshot(65, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(70, at: now), now: now, calendar: utcCalendar)
        let tomorrow = now.addingTimeInterval(86_400)
        #expect(data.rollingHistory(for: .condition, endingAt: tomorrow, calendar: utcCalendar).last?.score == nil)
        #expect(data.dailyChange(for: .condition, referenceDate: tomorrow, calendar: utcCalendar) == nil)
    }

    @Test("History is bounded to seven calendar days for each metric")
    func historyBounded() {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        for offset in -20...0 {
            let date = now.addingTimeInterval(Double(offset) * 86_400)
            for kind in WidgetSurfaceMetric.allCases {
                data.updateMetric(kind, snapshot: snapshot(70, at: date), now: date, calendar: utcCalendar)
            }
        }
        #expect(data.scoreHistory?.count == 21)
        for kind in WidgetSurfaceMetric.allCases {
            #expect(data.rollingHistory(for: kind, endingAt: now, calendar: utcCalendar).compactMap(\.score).count == 7)
        }
    }

    @Test("Unavailable scores clear today's slot but retain earlier history and other metrics")
    func unavailableRetainsPriorHistory() {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        data.updateMetric(.condition, snapshot: snapshot(50, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(60, at: now), now: now, calendar: utcCalendar)
        data.updateMetric(.readiness, snapshot: snapshot(80, at: now), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(nil, at: now), now: now, calendar: utcCalendar)
        #expect(data.metric(.condition).date == nil)
        #expect(data.conditionScore == nil)
        #expect(data.rollingHistory(for: .condition, endingAt: now, calendar: utcCalendar).map(\.score) == [nil, nil, nil, nil, nil, 50, nil])
        #expect(data.dailyChange(for: .condition, referenceDate: now, calendar: utcCalendar) == nil)
        #expect(data.readinessScore == 80)
        #expect(data.readinessDate == now)
    }

    @Test("Privacy invalidation clears affected histories and rejects pre-invalidation delayed results")
    func privacyInvalidation() throws {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        for kind in WidgetSurfaceMetric.allCases {
            data.updateMetric(kind, snapshot: snapshot(50, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
            data.updateMetric(kind, snapshot: snapshot(60, at: now), now: now, calendar: utcCalendar)
        }
        data.invalidateMetrics([.condition], now: now)
        #expect(data.conditionScore == nil)
        #expect(data.conditionDate == nil)
        #expect(data.rollingHistory(for: .condition, endingAt: now, calendar: utcCalendar).allSatisfy { $0.score == nil })
        #expect(data.readinessScore == 60)
        #expect(data.wellnessScore == 60)
        data.invalidateMetrics(WidgetSurfaceMetric.allCases, now: now)
        // The privacy barrier survives app relaunch and shared-file round trips.
        data = try JSONDecoder().decode(WidgetScoreData.self, from: JSONEncoder().encode(data))
        for kind in WidgetSurfaceMetric.allCases {
            data.updateMetric(kind, snapshot: snapshot(60, at: now), now: now.addingTimeInterval(60), calendar: utcCalendar)
            data.updateMetric(kind, snapshot: snapshot(60, at: nil), now: now.addingTimeInterval(60), calendar: utcCalendar)
            #expect(data.metric(kind).score == nil)
            #expect(data.rollingHistory(for: kind, endingAt: now, calendar: utcCalendar).allSatisfy { $0.score == nil })
        }
        let refreshed = now.addingTimeInterval(60)
        data.updateMetric(.condition, snapshot: snapshot(75, at: refreshed), now: refreshed, calendar: utcCalendar)
        #expect(data.conditionScore == 75)
        #expect(data.conditionDate == refreshed)
    }

    @Test("Delayed older snapshots preserve the newest score, date, and same-day history")
    func outOfOrderSnapshots() {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        data.updateMetric(.condition, snapshot: snapshot(80, at: now), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(20, at: now.addingTimeInterval(-60)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(30, at: now.addingTimeInterval(-86_400)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(10, at: now.addingTimeInterval(-86_460)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(1, at: nil), now: now, calendar: utcCalendar)
        #expect(data.conditionScore == 80)
        #expect(data.conditionDate == now)
        #expect(data.rollingHistory(for: .condition, endingAt: now, calendar: utcCalendar).map(\.score) == [nil, nil, nil, nil, nil, 30, 80])
        #expect(data.dailyChange(for: .condition, referenceDate: now, calendar: utcCalendar) == 50)
        data.updateMetric(.condition, snapshot: snapshot(nil, at: nil), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(20, at: now.addingTimeInterval(-60)), now: now, calendar: utcCalendar)
        #expect(data.conditionScore == nil)
        #expect(data.rollingHistory(for: .condition, endingAt: now, calendar: utcCalendar).last?.score == nil)
    }

    @Test("Computations using pre-change inputs cannot restore scores even with a new evaluation date")
    func deferredComputationAfterAccessChange() {
        let changedAt = Date(timeIntervalSince1970: 1_796_126_400)
        let oldRead = changedAt.addingTimeInterval(-60)
        let newRead = changedAt.addingTimeInterval(30)
        let evaluated = changedAt.addingTimeInterval(60)
        var data = emptyData(at: changedAt)
        data.invalidateMetrics(WidgetSurfaceMetric.allCases, now: changedAt)
        for kind in WidgetSurfaceMetric.allCases {
            data.updateMetric(kind, snapshot: snapshot(60, at: evaluated), now: evaluated,
                              sourceReadStartedAt: oldRead, calendar: utcCalendar)
            #expect(data.metric(kind).score == nil)
            data.updateMetric(kind, snapshot: snapshot(75, at: evaluated), now: evaluated,
                              sourceReadStartedAt: newRead, calendar: utcCalendar)
            #expect(data.metric(kind).score == 75)
            // A failed older request also must not erase the successful post-change result.
            data.updateMetric(kind, snapshot: snapshot(nil, at: nil), now: evaluated,
                              sourceReadStartedAt: oldRead, calendar: utcCalendar)
            #expect(data.metric(kind).score == 75)
        }
    }

    @Test("Day windows use calendar arithmetic over both DST transitions", arguments: [3, 11])
    func historyAcrossDST(month: Int) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: month, day: month == 3 ? 9 : 2, hour: 12)))
        var data = emptyData(at: now)
        for offset in -6...0 {
            let date = try #require(calendar.date(byAdding: .day, value: offset, to: now))
            data.updateMetric(.condition, snapshot: snapshot(70 + offset, at: date), now: now, calendar: calendar)
        }
        let history = data.rollingHistory(for: .condition, endingAt: now, calendar: calendar)
        #expect(history.map(\.score) == [64, 65, 66, 67, 68, 69, 70])
        #expect(history.allSatisfy { calendar.component(.hour, from: $0.date) == 0 })
        #expect(data.dailyChange(for: .condition, referenceDate: now, calendar: calendar) == 1)
        #expect(zip(history, history.dropFirst()).contains { $1.date.timeIntervalSince($0.date) != 86_400 })
    }

    @Test("Timezone changes rebucket actual timestamps without duplicating days")
    func timezoneRebucket() throws {
        let now = try #require(utcCalendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 2)))
        var data = emptyData(at: now)
        data.updateMetric(.condition, snapshot: snapshot(60, at: now.addingTimeInterval(-4 * 3_600)), now: now, calendar: utcCalendar)
        data.updateMetric(.condition, snapshot: snapshot(70, at: now), now: now, calendar: utcCalendar)
        var calendar = utcCalendar
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let history = data.rollingHistory(for: .condition, endingAt: now, calendar: calendar)
        #expect(history.compactMap(\.score) == [70])
        #expect(data.dailyChange(for: .condition, referenceDate: now, calendar: calendar) == nil)
        data.updateMetric(.readiness, snapshot: snapshot(80, at: now), now: now, calendar: calendar)
        #expect(data.scoreHistory?.filter { $0.metricRaw == "condition" }.count == 1)
    }

    @Test("Metric dates and history survive file serialization")
    func datedHistoryRoundTrip() throws {
        let now = Date(timeIntervalSince1970: 1_796_126_400)
        var data = emptyData(at: now)
        data.updateMetric(.condition, snapshot: snapshot(70, at: now), now: now, calendar: utcCalendar)
        let decoded = try JSONDecoder().decode(WidgetScoreData.self, from: JSONEncoder().encode(data))
        #expect(decoded.conditionDate == now)
        #expect(decoded.readinessDate == nil)
        #expect(decoded.scoreHistory == data.scoreHistory)
    }

    @Test("Writer preserves each score's evaluation date and the condition fallback date")
    @MainActor
    func writerSourceDates() {
        let old = Date(timeIntervalSince1970: 1_796_000_000)
        let evaluated = old.addingTimeInterval(3_600)
        let detail = ConditionScoreDetail(
            todayHRV: 50, baselineHRV: 45, zScore: 0, stdDev: 0.1,
            effectiveStdDev: 0.1, daysInBaseline: 7, todayDate: old,
            rawScore: 70, evaluationDate: evaluated
        )
        #expect(WidgetDataWriter.conditionSnapshot(ConditionScore(score: 70, date: old)).date == old)
        #expect(WidgetDataWriter.conditionSnapshot(ConditionScore(score: 70, date: old, detail: detail)).date == evaluated)
        let readiness = TrainingReadiness(
            score: 70,
            components: .init(hrvScore: 70, rhrScore: 70, sleepScore: 70, fatigueScore: 70, trendBonus: 0),
            evaluationDate: evaluated
        )
        #expect(WidgetDataWriter.readinessSnapshot(readiness).date == evaluated)
        #expect(WidgetDataWriter.wellnessSnapshot(WellnessScore(score: 70, evaluationDate: evaluated)).date == evaluated)
        #expect(WidgetDataWriter.conditionSnapshot(nil).date == nil)
        #expect(WidgetDataWriter.readinessSnapshot(nil).date == nil)
        #expect(WidgetDataWriter.wellnessSnapshot(nil).date == nil)
    }

    @Test("Codable round-trip preserves all fields")
    func codableRoundTrip() throws {
        let original = WidgetScoreData(
            conditionScore: 82,
            conditionStatusRaw: "good",
            conditionMessage: "Solid recovery",
            readinessScore: 75,
            readinessStatusRaw: "moderate",
            readinessMessage: "Normal training is fine",
            wellnessScore: 68,
            wellnessStatusRaw: "fair",
            wellnessMessage: "Sleep needs attention",
            updatedAt: Date(timeIntervalSince1970: 1_709_640_000)
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        let data = try encoder.encode(original)
        let decoded = try decoder.decode(WidgetScoreData.self, from: data)

        #expect(decoded.conditionScore == 82)
        #expect(decoded.conditionStatusRaw == "good")
        #expect(decoded.conditionMessage == "Solid recovery")
        #expect(decoded.readinessScore == 75)
        #expect(decoded.readinessStatusRaw == "moderate")
        #expect(decoded.readinessMessage == "Normal training is fine")
        #expect(decoded.wellnessScore == 68)
        #expect(decoded.wellnessStatusRaw == "fair")
        #expect(decoded.wellnessMessage == "Sleep needs attention")
        #expect(decoded.updatedAt == Date(timeIntervalSince1970: 1_709_640_000))
    }

    @Test("Codable round-trip with all nil scores")
    func codableRoundTripNils() throws {
        let original = WidgetScoreData(
            conditionScore: nil,
            conditionStatusRaw: nil,
            conditionMessage: nil,
            readinessScore: nil,
            readinessStatusRaw: nil,
            readinessMessage: nil,
            wellnessScore: nil,
            wellnessStatusRaw: nil,
            wellnessMessage: nil,
            updatedAt: Date(timeIntervalSince1970: 1_709_640_000)
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970

        let data = try encoder.encode(original)
        let decoded = try decoder.decode(WidgetScoreData.self, from: data)

        #expect(decoded.conditionScore == nil)
        #expect(decoded.readinessScore == nil)
        #expect(decoded.wellnessScore == nil)
    }

    @Test("Partial scores preserve existing values")
    func partialScorePreservation() throws {
        let data = WidgetScoreData(
            conditionScore: 82,
            conditionStatusRaw: "good",
            conditionMessage: "test",
            readinessScore: nil,
            readinessStatusRaw: nil,
            readinessMessage: nil,
            wellnessScore: 90,
            wellnessStatusRaw: "excellent",
            wellnessMessage: "great",
            updatedAt: Date()
        )

        #expect(data.conditionScore == 82)
        #expect(data.readinessScore == nil)
        #expect(data.wellnessScore == 90)
    }

    @Test("Configured metric selects its own score, status, and message")
    func metricSelection() {
        let data = WidgetScoreData(
            conditionScore: 82, conditionStatusRaw: "good", conditionMessage: "Condition detail",
            readinessScore: 45, readinessStatusRaw: "light", readinessMessage: "Readiness detail",
            wellnessScore: 63, wellnessStatusRaw: "fair", wellnessMessage: "Wellness detail",
            updatedAt: .now
        )

        #expect(data.metric(.condition) == WidgetMetricSnapshot(
            score: 82, statusRaw: "good", message: "Condition detail"
        ))
        #expect(data.metric(.readiness) == WidgetMetricSnapshot(
            score: 45, statusRaw: "light", message: "Readiness detail"
        ))
        #expect(data.metric(.wellness) == WidgetMetricSnapshot(
            score: 63, statusRaw: "fair", message: "Wellness detail"
        ))
    }

    @Test("Unavailable configured metric does not borrow another score")
    func unavailableMetricSelection() {
        let data = WidgetScoreData(
            conditionScore: 82, conditionStatusRaw: "good", conditionMessage: "Condition detail",
            readinessScore: nil, readinessStatusRaw: nil, readinessMessage: nil,
            wellnessScore: nil, wellnessStatusRaw: nil, wellnessMessage: nil,
            updatedAt: .now
        )

        #expect(data.metric(.readiness) == WidgetMetricSnapshot(
            score: nil, statusRaw: nil, message: nil
        ))
        #expect(data.metric(.wellness) == WidgetMetricSnapshot(
            score: nil, statusRaw: nil, message: nil
        ))
    }

    @Test("App group ID is correct")
    func appGroupID() {
        #expect(WidgetScoreData.appGroupID == "group.com.raftel.dailve")
    }

    @Test("UserDefaults key is stable")
    func userDefaultsKey() {
        #expect(WidgetScoreData.userDefaultsKey == "com.raftel.dailve.widget_score_data")
    }

    @Test("Shared file URL is nil when app group container is unavailable")
    func sharedFileURLRequiresContainer() {
        let fileURL = WidgetScoreData.sharedFileURL(
            containerURLProvider: { _ in nil }
        )

        #expect(fileURL == nil)
    }

    @Test("Saving without an app group container reports failure")
    func saveWithoutContainerThrows() {
        #expect(throws: WidgetScoreData.StorageError.self) {
            try WidgetScoreData.saveSharedData(emptyData(at: .now), containerURLProvider: { _ in nil })
        }
    }

    @Test("Shared file URL resolves inside app group container")
    func sharedFileURLResolvesInsideContainer() {
        let containerURL = URL(fileURLWithPath: "/tmp/widget-group", isDirectory: true)
        let fileURL = WidgetScoreData.sharedFileURL(
            containerURLProvider: { _ in containerURL }
        )

        #expect(fileURL != nil)
        #expect(fileURL?.deletingLastPathComponent() == containerURL)
        #expect(fileURL?.lastPathComponent == WidgetScoreData.fileName)
    }

    @Test("loadSharedData migrates legacy defaults into file storage")
    func loadSharedDataMigratesLegacyDefaultsIntoFile() throws {
        let suiteName = "WidgetScoreDataTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let containerURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: containerURL) }

        let legacy = WidgetScoreData(
            conditionScore: 81,
            conditionStatusRaw: "good",
            conditionMessage: "Migrated",
            readinessScore: 72,
            readinessStatusRaw: "moderate",
            readinessMessage: "Steady",
            wellnessScore: 68,
            wellnessStatusRaw: "fair",
            wellnessMessage: "Needs rest",
            updatedAt: Date(timeIntervalSince1970: 1_709_640_000)
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        defaults.set(try encoder.encode(legacy), forKey: WidgetScoreData.userDefaultsKey)

        let loaded = WidgetScoreData.loadSharedData(
            containerURLProvider: { _ in containerURL },
            userDefaultsProvider: { _ in defaults }
        )
        let fileURL = try #require(WidgetScoreData.sharedFileURL(
            containerURLProvider: { _ in containerURL }
        ))

        #expect(loaded?.conditionScore == legacy.conditionScore)
        #expect(loaded?.updatedAt == legacy.updatedAt)
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        #expect(defaults.data(forKey: WidgetScoreData.userDefaultsKey) == nil)
    }

    @Test("loadSharedData prefers file storage without touching legacy defaults")
    func loadSharedDataPrefersFileWithoutLegacyLookup() throws {
        let suiteName = "WidgetScoreDataTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let containerURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: containerURL) }

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970

        let fileData = WidgetScoreData(
            conditionScore: 95,
            conditionStatusRaw: "excellent",
            conditionMessage: "From file",
            readinessScore: nil,
            readinessStatusRaw: nil,
            readinessMessage: nil,
            wellnessScore: nil,
            wellnessStatusRaw: nil,
            wellnessMessage: nil,
            updatedAt: Date(timeIntervalSince1970: 1_709_640_100)
        )
        let legacyData = WidgetScoreData(
            conditionScore: 10,
            conditionStatusRaw: "poor",
            conditionMessage: "Legacy",
            readinessScore: nil,
            readinessStatusRaw: nil,
            readinessMessage: nil,
            wellnessScore: nil,
            wellnessStatusRaw: nil,
            wellnessMessage: nil,
            updatedAt: Date(timeIntervalSince1970: 1_709_640_000)
        )

        let fileURL = try #require(WidgetScoreData.sharedFileURL(
            containerURLProvider: { _ in containerURL }
        ))
        try encoder.encode(fileData).write(to: fileURL, options: .atomic)
        defaults.set(try encoder.encode(legacyData), forKey: WidgetScoreData.userDefaultsKey)

        var didQueryLegacyDefaults = false
        let loaded = WidgetScoreData.loadSharedData(
            containerURLProvider: { _ in containerURL },
            userDefaultsProvider: { _ in
                didQueryLegacyDefaults = true
                return defaults
            }
        )

        #expect(loaded?.conditionScore == fileData.conditionScore)
        #expect(loaded?.updatedAt == fileData.updatedAt)
        #expect(didQueryLegacyDefaults == false)
        #expect(defaults.data(forKey: WidgetScoreData.userDefaultsKey) != nil)
    }

    @Test("saveSharedData writes a decodable shared file")
    func saveSharedDataWritesDecodableFile() throws {
        let containerURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: containerURL) }

        let original = WidgetScoreData(
            conditionScore: 77,
            conditionStatusRaw: "good",
            conditionMessage: "Saved",
            readinessScore: 71,
            readinessStatusRaw: "moderate",
            readinessMessage: "Okay",
            wellnessScore: 69,
            wellnessStatusRaw: "fair",
            wellnessMessage: "Decent",
            updatedAt: Date(timeIntervalSince1970: 1_709_640_200)
        )

        try WidgetScoreData.saveSharedData(
            original,
            containerURLProvider: { _ in containerURL }
        )

        let fileURL = try #require(WidgetScoreData.sharedFileURL(
            containerURLProvider: { _ in containerURL }
        ))
        let savedData = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let decoded = try decoder.decode(WidgetScoreData.self, from: savedData)

        #expect(decoded.conditionScore == original.conditionScore)
        #expect(decoded.updatedAt == original.updatedAt)
    }
}
