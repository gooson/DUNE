import Foundation
import Testing
@testable import DUNE

@Suite("SeasonalMissionCatalog")
struct SeasonalMissionCatalogTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Asia/Seoul")!
        return value
    }

    @Test("Approved catalog has all localized entries and unique asset identities")
    func completeCatalog() {
        let definitions = SeasonalMissionCatalog.shared.definitions
        #expect(definitions.count == 72)
        #expect(definitions.filter { $0.regionCode == nil }.count == 13)
        #expect(Set(definitions.map(\.id)).count == 72)
        for definition in definitions {
            #expect(definition.assetName == "SeasonalMission-\(definition.id)")
            #expect(!definition.title.en.isEmpty && !definition.title.ko.isEmpty && !definition.title.ja.isEmpty)
            #expect(!definition.badgeTitle.en.isEmpty && !definition.missionText.ja.isEmpty)
        }
    }

    @Test("Every 2027 anchor and approved multi-day window is preserved")
    func approvedDates() throws {
        let expected: [String: String] = [
            "new-year": "2027-01-01",
            "sleep-day": "2027-03-18",
            "sport-peace": "2027-04-06",
            "earth-day": "2027-04-22",
            "dance-day": "2027-04-29",
            "running-day": "2027-06-02",
            "bicycle-day": "2027-06-03",
            "yoga-day": "2027-06-21",
            "parks-day": "2027-08-21",
            "heart-day": "2027-09-29",
            "walking-day": "2027-10-03",
            "mental-health-day": "2027-10-10",
            "meditation-day": "2027-12-21",
            "ae-national": "2027-12-02",
            "ar-national": "2027-05-25",
            "at-national": "2027-10-26",
            "au-national": "2027-01-26",
            "br-national": "2027-09-07",
            "ca-national": "2027-07-01",
            "ch-national": "2027-08-01",
            "cl-national": "2027-09-18",
            "cn-fitness": "2027-08-08",
            "cn-national": "2027-10-01",
            "co-national": "2027-07-20",
            "de-national": "2027-10-03",
            "eg-national": "2027-07-23",
            "es-national": "2027-10-12",
            "fi-national": "2027-12-06",
            "fr-national": "2027-07-14",
            "uk-scotland": "2027-11-30",
            "gr-national": "2027-03-25",
            "id-national": "2027-08-17",
            "ie-national": "2027-03-17",
            "in-republic": "2027-01-26",
            "in-independence": "2027-08-15",
            "it-national": "2027-06-02",
            "jp-foundation": "2027-02-11",
            "jp-greenery": "2027-05-04",
            "jp-marine": "2027-07-19",
            "jp-mountain": "2027-08-11",
            "jp-sports": "2027-10-11",
            "ke-national": "2027-12-12",
            "kr-newyear": "2027-02-06",
            "kr-march": "2027-03-01",
            "kr-children": "2027-05-05",
            "kr-liberation": "2027-08-15",
            "kr-harvest": "2027-09-14",
            "kr-foundation": "2027-10-03",
            "kr-hangeul": "2027-10-09",
            "kr-sports": "2027-10-15",
            "mx-national": "2027-09-16",
            "my-national": "2027-08-31",
            "nl-national": "2027-04-27",
            "no-national": "2027-05-17",
            "nz-national": "2027-02-06",
            "pe-national": "2027-07-28",
            "ph-national": "2027-06-12",
            "pl-national": "2027-05-03",
            "pt-national": "2027-06-10",
            "sa-national": "2027-09-23",
            "se-national": "2027-06-06",
            "sg-national": "2027-08-09",
            "th-songkran": "2027-04-13",
            "th-national": "2027-12-05",
            "tr-national": "2027-10-29",
            "tw-national": "2027-10-10",
            "us-memorial": "2027-05-31",
            "us-independence": "2027-07-04",
            "us-veterans": "2027-11-11",
            "us-thanksgiving": "2027-11-25",
            "vn-national": "2027-09-02",
            "za-national": "2027-04-27",
        ]
        let occurrences = SeasonalMissionCatalog.shared.occurrences(year: 2027, calendar: calendar)
        #expect(occurrences.count == 72)
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        for occurrence in occurrences {
            #expect(formatter.string(from: occurrence.start) == expected[occurrence.definition.id])
            #expect(occurrence.id == "\(occurrence.definition.id):2027")
            let days = calendar.dateComponents([.day], from: occurrence.start, to: occurrence.end).day
            let expectedDays = ["new-year": 31, "sleep-day": 3, "parks-day": 5, "kr-newyear": 3,
                                "kr-harvest": 3, "th-songkran": 3][occurrence.definition.id] ?? 1
            #expect(days == expectedDays)
        }
    }

    @Test("Production never publishes 2026 and organizer dates remain unpublished")
    func publicationBoundary() {
        #expect(SeasonalMissionCatalog.shared.occurrences(year: 2026).isEmpty)
        let future = SeasonalMissionCatalog.shared.occurrences(year: 2028, calendar: calendar)
        #expect(future.count == 69)
        #expect(!future.contains { $0.definition.id == "sleep-day" })
        #expect(Set(future.map(\.id)).isDisjoint(with: Set(SeasonalMissionCatalog.shared.occurrences(year: 2027).map(\.id))))
    }

    @Test("Weekday rules change correctly next year")
    func nextYearWeekdays() throws {
        let expected = ["running-day": (6, 7), "walking-day": (10, 1), "jp-marine": (7, 17),
                        "jp-sports": (10, 9), "us-memorial": (5, 29), "us-thanksgiving": (11, 23)]
        for (id, date) in expected {
            let occurrence = try #require(SeasonalMissionCatalog.shared.occurrences(year: 2028, calendar: calendar)
                .first { $0.definition.id == id })
            #expect(calendar.component(.month, from: occurrence.start) == date.0)
            #expect(calendar.component(.day, from: occurrence.start) == date.1)
        }
    }

    @Test("Invalid dates and missing fifth weekday do not normalize into another month")
    func invalidDate() {
        #expect(SeasonalMissionRecurrence(kind: .fixed, month: 2, day: 29).interval(year: 2027, calendar: calendar) == nil)
        #expect(SeasonalMissionRecurrence(kind: .fixed, month: 2, day: 29).interval(year: 2028, calendar: calendar) != nil)
        #expect(SeasonalMissionRecurrence(kind: .weekday, month: 2, weekday: 2, ordinal: 5).interval(year: 2027, calendar: calendar) == nil)
        #expect(SeasonalMissionRecurrence(kind: .fixed, month: 13, day: 1).interval(year: 2027, calendar: calendar) == nil)
    }

    @Test("Event days follow timezone DST boundaries instead of fixed seconds")
    func daylightSaving() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let interval = try #require(SeasonalMissionRecurrence(kind: .fixed, month: 3, day: 14)
            .interval(year: 2027, calendar: local))
        #expect(interval.duration == 23 * 3600)
    }

    @Test("Korean lunar day is resolved independently of the display timezone")
    func lunarAcrossTimezones() throws {
        let rule = SeasonalMissionRecurrence(kind: .lunar, month: 1, day: 1, startOffsetDays: -1,
            durationDays: 3, confirmedDates: ["2027": "2027-02-07"])
        #expect(rule.interval(year: 2028, calendar: calendar) == nil)
        for identifier in ["Asia/Seoul", "America/Los_Angeles", "Pacific/Auckland"] {
            var local = calendar
            local.timeZone = TimeZone(identifier: identifier)!
            let interval = try #require(rule.interval(year: 2027, calendar: local))
            #expect(local.component(.month, from: interval.start) == 2)
            #expect(local.component(.day, from: interval.start) == 6)
        }
    }

    @Test("Late receipt accepts seven calendar days and excludes its closing instant")
    func gracePeriod() throws {
        let occurrence = try #require(SeasonalMissionCatalog.shared.occurrences(year: 2027, calendar: calendar).first)
        let deadline = try #require(calendar.date(byAdding: .day, value: 7, to: occurrence.end))
        #expect(!occurrence.isEligibleForAward(at: occurrence.start.addingTimeInterval(-1), calendar: calendar))
        #expect(occurrence.isEligibleForAward(at: occurrence.start, calendar: calendar))
        #expect(occurrence.isEligibleForAward(at: deadline.addingTimeInterval(-1), calendar: calendar))
        #expect(!occurrence.isEligibleForAward(at: deadline, calendar: calendar))
    }

    @Test("Mission windows fit the evidence lookback including late receipts")
    func boundedRecurrence() {
        let valid = SeasonalMissionRecurrence(kind: .fixed, month: 1, day: 1, durationDays: 38)
        let tooLong = SeasonalMissionRecurrence(kind: .fixed, month: 1, day: 1, durationDays: 39)
        #expect(valid.interval(year: 2027, calendar: calendar) != nil)
        #expect(tooLong.interval(year: 2027, calendar: calendar) == nil)
    }

    @Test("Artwork recipes are stable and successive editions differ in each treatment")
    func artworkIdentity() {
        let initial = SeasonalMissionArtwork(eventID: "kr-sports", year: 2027)
        let next = SeasonalMissionArtwork(eventID: "kr-sports", year: 2028)
        #expect(initial == SeasonalMissionArtwork(eventID: "kr-sports", year: 2027))
        #expect(initial == SeasonalMissionArtwork(eventID: "kr-sports", year: 2027, version: 1))
        #expect(initial == SeasonalMissionArtwork(eventID: "kr-sports", year: 2027, version: 99))
        #expect(initial.seed != next.seed)
        #expect(initial.frameVariant != next.frameVariant)
        #expect(initial.paletteVariant != next.paletteVariant)
        #expect(initial.surfaceVariant != next.surfaceVariant)
        #expect(initial.compositionVariant != next.compositionVariant)
        #expect(initial.seed != SeasonalMissionArtwork(eventID: "jp-sports", year: 2027).seed)
        let annualArt = SeasonalMissionCatalog.shared.definitions.map { SeasonalMissionArtwork(eventID: $0.id, year: 2028) }
        #expect(Set(annualArt.map(\.frameVariant)).count == 6)
        #expect(Set(annualArt.map(\.paletteVariant)).count == 7)
        #expect(Set(annualArt.map(\.surfaceVariant)).count == 4)
        #expect(Set(annualArt.map(\.compositionVariant)).count == 5)
    }
}
