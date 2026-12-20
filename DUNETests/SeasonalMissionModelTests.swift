import Foundation
import Testing
@testable import DUNE

private actor SeasonalEvidenceStub: SeasonalMissionEvidenceFetching {
    private(set) var calls = 0
    private(set) var latestEnd: Date?
    private var result: SeasonalMissionSourceEvidence
    init(_ result: SeasonalMissionSourceEvidence = SeasonalMissionSourceEvidence()) { self.result = result }
    func setResult(_ result: SeasonalMissionSourceEvidence) { self.result = result }
    func fetch(start: Date, end: Date, request: SeasonalMissionEvidenceRequest) async -> SeasonalMissionSourceEvidence {
        calls += 1
        latestEnd = end
        return result
    }
}

@Suite("SeasonalMissionModel")
@MainActor
struct SeasonalMissionModelTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0)!
        return value
    }
    private func date(_ year: Int = 2027, day: Int = 1, hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: year, month: 1, day: day, hour: hour))!
    }
    private func catalog(metric: SeasonalMissionMetric = .workoutMinutes) -> SeasonalMissionCatalog {
        let text = SeasonalMissionText(en: "Fixture", ko: "검증", ja: "検証")
        return SeasonalMissionCatalog(definitions: [SeasonalMissionDefinition(
            id: "fixture", regionCode: nil, title: text, badgeTitle: text, sourceURL: "https://example.com",
            goals: [.init(metric: metric, target: 20)], assetName: "fixture", missionText: text,
            recurrence: .init(kind: .fixed, month: 1, day: 1)
        )])
    }
    private func record(at date: Date, duration: Double = 1_800) -> ExerciseRecord {
        ExerciseRecord(date: date, exerciseType: "running", duration: duration)
    }

    @Test("Prelaunch refresh never reads HealthKit or earns historical mock editions")
    func prelaunch() async throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let stub = SeasonalEvidenceStub()
        let model = SeasonalMissionModel(catalog: catalog(), store: .init(defaults: defaults), evidenceService: stub,
                                         tombstones: .init(defaults: defaults), calendar: calendar, now: date(2026))
        await model.refresh(localRecords: [record(at: date(2026, hour: 8))], canLoadHealthKitData: true, now: date(2026))
        #expect(await stub.calls == 0)
        #expect(model.awards.isEmpty)
        #expect(model.featuredOccurrence?.year == 2027)
    }

    @Test("Unavailable evidence stays checking; valid empty evidence reports zero")
    func availability() async throws {
        for available in [false, true] {
            let name = "SeasonalMissionModelTests.\(UUID())"
            let defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let stub = SeasonalEvidenceStub(.init(workouts: available ? [] : nil))
            let model = SeasonalMissionModel(catalog: catalog(), store: .init(defaults: defaults), evidenceService: stub,
                                             tombstones: .init(defaults: defaults), calendar: calendar, now: date())
            await model.refresh(localRecords: [], canLoadHealthKitData: true, now: date())
            let occurrence = try #require(model.occurrences(year: 2027).first)
            #expect(model.status(for: occurrence) == (available ? .active : .checking))
            #expect(model.progressByID[occurrence.id]?.value == (available ? 0 : nil))
            #expect(model.awards.isEmpty)
        }
    }

    @Test("Local completion works without HealthKit and persists an immutable snapshot")
    func localAward() async throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SeasonalMissionStore(defaults: defaults)
        let stub = SeasonalEvidenceStub()
        let model = SeasonalMissionModel(catalog: catalog(), store: store, evidenceService: stub,
                                         tombstones: .init(defaults: defaults), calendar: calendar, now: date())
        await model.refresh(localRecords: [record(at: date(hour: 8))], canLoadHealthKitData: false, now: date())
        let first = try #require(model.awards["fixture:2027"])
        #expect(first.value == 30)
        #expect(await stub.calls == 0)
        await model.refresh(localRecords: [], canLoadHealthKitData: false, now: date(day: 2))
        #expect(model.awards["fixture:2027"] == first)
        #expect(try SeasonalMissionStore(defaults: defaults).load().awards["fixture:2027"] == first)
        let updated = SeasonalMissionModel(catalog: .init(definitions: []), store: store, evidenceService: stub,
                                           tombstones: .init(defaults: defaults), calendar: calendar, now: date(2028))
        let historical = try #require(updated.occurrences(year: 2027).first)
        #expect(historical == first.occurrenceSnapshot)
        #expect(updated.status(for: historical) == .earned)
    }

    @Test("Future sessions and deleted records cannot award a mission")
    func invalidEvidence() async throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let tombstones = DeletedWorkoutTombstoneStore(defaults: defaults)
        let deleted = record(at: date(hour: 8))
        tombstones.recordDeletion(recordID: deleted.id)
        let model = SeasonalMissionModel(catalog: catalog(), store: .init(defaults: defaults), evidenceService: SeasonalEvidenceStub(),
                                         tombstones: tombstones, calendar: calendar, now: date())
        await model.refresh(localRecords: [deleted, record(at: date(hour: 13)), record(at: date(hour: 11), duration: 7_200)],
                            canLoadHealthKitData: false, now: date())
        #expect(model.awards.isEmpty)
    }

    @Test("Late receipt is accepted only before the seven-day exclusive deadline")
    func lateReceipt() async throws {
        for day in [8, 9] {
            let name = "SeasonalMissionModelTests.\(UUID())"
            let defaults = try #require(UserDefaults(suiteName: name))
            defer { defaults.removePersistentDomain(forName: name) }
            let stub = SeasonalEvidenceStub()
            let model = SeasonalMissionModel(catalog: catalog(), store: .init(defaults: defaults), evidenceService: stub,
                                             tombstones: .init(defaults: defaults), calendar: calendar, now: date(day: day))
            await model.refresh(localRecords: [record(at: date(hour: 8))], canLoadHealthKitData: false, now: date(day: day))
            #expect(model.awards.isEmpty == (day == 9))
        }
    }

    @Test("Rapid HealthKit refresh notices newly synchronized evidence")
    func healthRefresh() async throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let stub = SeasonalEvidenceStub(.init(workouts: []))
        let model = SeasonalMissionModel(catalog: catalog(), store: .init(defaults: defaults), evidenceService: stub,
                                         tombstones: .init(defaults: defaults), calendar: calendar, now: date())
        await model.refresh(localRecords: [], canLoadHealthKitData: true, now: date())
        let synced = WorkoutSummary(id: "synced", type: "Running", activityType: .running,
            duration: 1_800, calories: nil, distance: 2_000, date: date(hour: 8), isFromThisApp: false)
        await stub.setResult(.init(workouts: [synced]))
        let later = date().addingTimeInterval(1)
        await model.refresh(localRecords: [], canLoadHealthKitData: true, now: later)
        #expect(await stub.calls == 2)
        #expect(model.awards.count == 1)
        #expect(await stub.latestEnd == later)
    }

    @Test("Linked HealthKit mirrors count once and enrich the local distance")
    func linkedDedup() async throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let local = record(at: date(hour: 8), duration: 600)
        local.healthKitWorkoutID = "linked-session"
        local.distance = 0.5
        let remote = WorkoutSummary(id: "linked-session", type: "Running", activityType: .running,
            duration: 600, calories: nil, distance: 1_200, date: date(hour: 8), isFromThisApp: true)
        let stub = SeasonalEvidenceStub(.init(workouts: [remote]))
        let model = SeasonalMissionModel(catalog: catalog(), store: .init(defaults: defaults), evidenceService: stub,
            tombstones: .init(defaults: defaults), calendar: calendar, now: date())
        await model.refresh(localRecords: [local], canLoadHealthKitData: true, now: date())
        #expect(model.progressByID["fixture:2027"]?.value == 10)
        #expect(model.awards.isEmpty)
        let distanceModel = SeasonalMissionModel(catalog: catalog(metric: .workoutMeters), store: .init(defaults: defaults),
            evidenceService: stub, tombstones: .init(defaults: defaults), calendar: calendar, now: date())
        await distanceModel.refresh(localRecords: [local], canLoadHealthKitData: true, now: date())
        #expect(distanceModel.awards["fixture:2027"]?.value == 1_200)
    }

    @Test("Unlinked adjacent local and Watch workouts remain distinct")
    func adjacentWorkouts() async throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let local = record(at: date(hour: 8), duration: 60)
        let remote = WorkoutSummary(id: "adjacent-watch", type: "Running", activityType: .running,
            duration: 60, calories: nil, distance: 100, date: date(hour: 8).addingTimeInterval(60), isFromThisApp: true)
        let model = SeasonalMissionModel(catalog: catalog(), store: .init(defaults: defaults),
            evidenceService: SeasonalEvidenceStub(.init(workouts: [remote])),
            tombstones: .init(defaults: defaults), calendar: calendar, now: date())
        await model.refresh(localRecords: [local], canLoadHealthKitData: true, now: date())
        #expect(model.progressByID["fixture:2027"]?.value == 2)
    }

    @Test("Watch prioritizes an actionable current event over an older late-sync window")
    func currentWatchMission() throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let text = SeasonalMissionText(en: "Fixture", ko: "검증", ja: "検証")
        let current = SeasonalMissionDefinition(id: "current", regionCode: nil, title: text, badgeTitle: text,
            sourceURL: "https://example.com", goals: [.init(metric: .workoutMinutes, target: 20)],
            assetName: "fixture", missionText: text, recurrence: .init(kind: .fixed, month: 1, day: 2))
        let events = SeasonalMissionCatalog(definitions: catalog().definitions + [current])
        let now = date(day: 2)
        let model = SeasonalMissionModel(catalog: events, store: .init(defaults: defaults),
            evidenceService: SeasonalEvidenceStub(), tombstones: .init(defaults: defaults), calendar: calendar, now: now)
        let snapshot = WatchSeasonalMissionSnapshot.make(from: model)
        #expect(snapshot.event?.id == "current:2027")
        #expect(snapshot.canStartWorkout(at: now))
    }

    @Test("Watch snapshots render the issued annual artwork within the transport limit")
    func annualWatchArtwork() throws {
        let name = "SeasonalMissionModelTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SeasonalMissionStore(defaults: defaults)
        let firstModel = SeasonalMissionModel(store: store, evidenceService: SeasonalEvidenceStub(),
            tombstones: .init(defaults: defaults), calendar: calendar, now: date(2027))
        let nextModel = SeasonalMissionModel(store: store, evidenceService: SeasonalEvidenceStub(),
            tombstones: .init(defaults: defaults), calendar: calendar, now: date(2028))
        let first = try #require(WatchSeasonalMissionSnapshot.make(from: firstModel).event?.artworkData)
        let next = try #require(WatchSeasonalMissionSnapshot.make(from: nextModel).event?.artworkData)
        #expect(first.count <= 48_000)
        #expect(next.count <= 48_000)
        #expect(first != next)
    }

}
