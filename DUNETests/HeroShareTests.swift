import CoreImage
import Foundation
import SwiftUI
import Testing
import UIKit
@testable import DUNE

@Suite("Hero share snapshots and artwork")
@MainActor
struct HeroShareTests {
    private let day = Date(timeIntervalSince1970: 1_700_000_000)

    @Test("Valid zero values can be shared and empty habits cannot")
    func habitsBounds() {
        #expect(HeroShareSnapshot.habits(completed: 3, total: 0, day: day) == nil)
        #expect(HeroShareSnapshot.habits(completed: 0, total: 5, day: day)?.value == 0)
        #expect(HeroShareSnapshot.habits(completed: 9, total: 5, day: day)?.value == 5)
    }

    @Test("Energy retains the estimate day and separates discontinuous points")
    func privacySafeEnergyTrend() throws {
        let estimate = TodayEnergyEstimate(points: [
            .init(date: day, percent: 80, segment: 0),
            .init(date: day.addingTimeInterval(60), percent: 60, segment: 0),
            .init(date: day.addingTimeInterval(120), percent: 0, segment: 1),
        ])
        let snapshot = try #require(HeroShareSnapshot.energy(estimate, day: day, isExample: true))
        #expect(snapshot.value == 0)
        #expect(snapshot.date == day)
        #expect(snapshot.isExample)
        #expect(snapshot.evidence == .trend([
            .init(position: 0, value: 80, segment: 0),
            .init(position: 0.5, value: 60, segment: 0),
            .init(position: 1, value: 0, segment: 1),
        ]))
        #expect(HeroShareSnapshot.energy(.init(points: []), day: day) == nil)
    }

    @Test("Condition omits a later day and leaves a missing day open")
    func conditionCalendarGap() {
        let calendar = Calendar(identifier: .gregorian)
        let prior = day.addingTimeInterval(-2 * 86_400)
        let later = day.addingTimeInterval(86_400)
        let snapshot = HeroShareSnapshot.condition(
            .init(score: 80, date: day),
            recent: [.init(score: 42, date: prior), .init(score: 99, date: later)], calendar: calendar
        )
        #expect(snapshot.evidence == .trend([
            .init(position: 4.0 / 6, value: 42, segment: 0),
            .init(position: 1, value: 80, segment: 1),
        ]))
    }

    @Test("Wellness contains component names for present values only")
    func wellnessAvailableComponents() {
        let snapshot = HeroShareSnapshot.wellness(.init(score: 40, conditionScore: 0, postureScore: 90))
        #expect(snapshot.evidence == .components([.condition, .posture]))
    }

    @Test("Readiness keeps the calibration state and omits unavailable baseline inputs")
    func readinessDuringCalibration() {
        let readiness = TrainingReadiness(score: 67, components: .init(hrvScore: 50, rhrScore: 50, sleepScore: 88,
                                                                       fatigueScore: 70, trendBonus: 0),
                                           isCalibrating: true, evaluationDate: day)
        let snapshot = HeroShareSnapshot.readiness(readiness, sleepAvailable: true, recoveryAvailable: false)
        #expect(snapshot.isCalibrating)
        #expect(snapshot.evidence == .components([.sleep]))
        #expect(snapshot.date == day)
    }

    @Test("Feed and story keep exact dimensions and QR requires opt in", arguments: HeroShareFormat.allCases)
    func renderDimensionsAndQR(_ format: HeroShareFormat) throws {
        let snapshot = try #require(HeroShareSnapshot.habits(completed: 4, total: 5, day: day))
        let image = try #require(HeroShareRenderer.render(snapshot, format: format, theme: .redBreath,
                                                          scheme: .dark, showsDate: false, locale: Locale(identifier: "ko_KR")))
        let cgImage = try #require(image.cgImage)
        #expect(cgImage.width == 1080)
        #expect(cgImage.height == (format == .feed ? 1350 : 1920))
        let detector = try #require(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                               options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        let qr = detector.features(in: CIImage(cgImage: cgImage)).compactMap { $0 as? CIQRCodeFeature }
        #expect(qr.isEmpty)
        let optedIn = try #require(HeroShareRenderer.render(snapshot, format: format, theme: .redBreath,
                                                            scheme: .dark, showsDate: false, locale: Locale(identifier: "ko_KR"),
                                                            showsQR: true)?.cgImage)
        let visibleQR = detector.features(in: CIImage(cgImage: optedIn)).compactMap { $0 as? CIQRCodeFeature }
        #expect(visibleQR.map(\.messageString) == [HeroShareRenderer.storeURL])
    }

    @Test("Date and selected theme change the rendered poster")
    func exportUsesDateAndTheme() throws {
        let snapshot = HeroShareSnapshot.condition(.init(score: 80, date: day))
        let locale = Locale(identifier: "en_US")
        let original = try #require(HeroShareRenderer.render(snapshot, format: .feed, theme: .desertWarm,
                                                              scheme: .light, showsDate: false, locale: locale)?.pngData())
        let dated = try #require(HeroShareRenderer.render(snapshot, format: .feed, theme: .desertWarm,
                                                           scheme: .light, showsDate: true, locale: locale)?.pngData())
        let ocean = try #require(HeroShareRenderer.render(snapshot, format: .feed, theme: .oceanCool,
                                                           scheme: .light, showsDate: false, locale: locale)?.pngData())
        #expect(original != dated)
        #expect(original != ocean)
    }

    @Test("Timeline event times are omitted until the user opts in")
    func eventTimesChangeRenderedContent() throws {
        let snapshot = HeroShareSnapshot(metric: .timeline, value: 2, total: nil, date: day,
                                         evidence: .timeline([
                                            .init(title: "Sleep", symbol: "bed.double.fill", time: day),
                                            .init(title: "Workout", symbol: "figure.run", time: nil),
                                         ]))
        #expect(snapshot.hasEventTimes)
        let locale = Locale(identifier: "en_US")
        let hidden = try #require(HeroShareRenderer.render(snapshot, format: .feed, theme: .redBreath,
                                                            scheme: .dark, showsDate: false, locale: locale)?.pngData())
        let visible = try #require(HeroShareRenderer.render(snapshot, format: .feed, theme: .redBreath,
                                                             scheme: .dark, showsDate: false, locale: locale,
                                                             showsEventTimes: true)?.pngData())
        #expect(hidden != visible)
    }

    @Test("Timeline disclosure choices change export independently")
    func timelinePrivacyChoices() throws {
        let snapshot = HeroShareSnapshot(metric: .timeline, value: 1, total: nil, date: day,
                                         evidence: .timeline([
                                            .init(title: "Workout", symbol: "figure.run", time: day,
                                                  privateName: "Evening run", source: "Apple Health", durationSeconds: 1800),
                                         ]))
        let locale = Locale(identifier: "en_US")
        func png(names: Bool = false, sources: Bool = false, times: Bool = false) throws -> Data {
            try #require(HeroShareRenderer.render(snapshot, format: .feed, theme: .redBreath,
                                                  scheme: .dark, showsDate: false, locale: locale,
                                                  showsEventTimes: times, showsNames: names,
                                                  showsSources: sources)?.pngData())
        }
        let hidden = try png()
        #expect(try hidden != png(names: true))
        #expect(try hidden != png(sources: true))
        #expect(try hidden != png(times: true))
    }

    @Test("Insight workout names and sources stay opt in")
    func insightPrivacyChoices() throws {
        var snapshot = HeroShareSnapshot(metric: .insight, value: 30, total: nil, date: day,
                                         evidence: .facts([]), unit: "min")
        snapshot.insightWorkouts = [.init(title: "Workout", symbol: "figure.run", time: day,
                                         privateName: "Evening run", source: "Apple Health", durationSeconds: 1800)]
        let locale = Locale(identifier: "en_US")
        func png(names: Bool = false, sources: Bool = false) throws -> Data {
            try #require(HeroShareRenderer.render(snapshot, format: .feed, theme: .redBreath,
                                                  scheme: .dark, showsDate: false, locale: locale,
                                                  showsNames: names, showsSources: sources)?.pngData())
        }
        let hidden = try png()
        #expect(try hidden != png(names: true))
        #expect(try hidden != png(sources: true))
    }

    @Test("Each new share evidence layout exports both fixed sizes")
    func newEvidenceFormats() throws {
        let snapshots = [
            HeroShareSnapshot(metric: .insight, value: 50, total: nil, date: day,
                              evidence: .facts([.init(title: "Workout", value: "50 min")]), unit: "min"),
            HeroShareSnapshot(metric: .timeline, value: 1, total: nil, date: day,
                              evidence: .timeline([.init(title: "Sleep", symbol: "moon", time: nil)])),
            HeroShareSnapshot(metric: .recovery, value: 420, total: nil, date: day,
                              evidence: .bars([420, nil, 360]), displayValue: "7h"),
            HeroShareSnapshot(metric: .workoutLoad, value: 0, total: nil, date: day,
                              evidence: .range(lower: 20, upper: 50, maximum: 80, value: 0), unit: "pts"),
            HeroShareSnapshot(metric: .tonightSleep, value: 78, total: 100, date: day,
                              evidence: .meter(value: 78)),
            HeroShareSnapshot(metric: .bodyAge, value: 38, total: nil, date: day,
                              evidence: .facts([.init(title: "Observation", value: "14 days")]), unit: "years"),
        ]
        for snapshot in snapshots {
            for format in HeroShareFormat.allCases {
                let image = try #require(HeroShareRenderer.render(snapshot, format: format, theme: .redBreath,
                                                                  scheme: .dark, showsDate: false,
                                                                  locale: Locale(identifier: "en_US")))
                #expect(image.cgImage?.width == 1080)
                #expect(image.cgImage?.height == (format == .feed ? 1350 : 1920))
            }
        }
    }
}
