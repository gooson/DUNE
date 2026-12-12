import Foundation
import Testing
import UIKit
@testable import DUNE

@Suite("Workout share editions")
@MainActor
struct CardioEditionTests {
    private let session = CardioAtlasSession(
        id: "private", activityType: .running, date: Date(timeIntervalSince1970: 1_700_000_000),
        duration: 1_200, distanceMeters: 4_000
    )

    @Test func onlySelectedMetricsAreIncluded() {
        let metrics = CardioShareMetrics(heartRate: 145, weather: "4 °C").resolved(for: session, linkedWorkout: nil)
        var options = CardioEditionOptions()
        #expect(options.publishedMetrics(metrics) == CardioShareMetrics(pace: 300, weather: "4 °C"))
        options.weather = false
        options.pace = false
        options.heart = true
        #expect(options.publishedMetrics(metrics) == CardioShareMetrics(heartRate: 145))
    }

    @Test func missingMeasurementsStayMissing() {
        #expect(CardioShareMetrics(pace: .nan, heartRate: .infinity) == CardioShareMetrics())
        #expect(CardioShareMetrics.recordedWeather(temperature: .infinity, condition: 0) == nil)
        #expect(CardioShareMetrics.recordedWeather(temperature: nil, condition: 3) == WeatherConditionType.partlyCloudy.label)
        #expect(CardioShareMetrics.recordedWeather(temperature: 0, condition: nil) == "0 °C")
        let noDistance = CardioAtlasSession(
            id: "empty", activityType: .running, date: session.date, duration: 1_200, distanceMeters: 0
        )
        #expect(CardioShareMetrics().resolved(for: noDistance, linkedWorkout: nil) == CardioShareMetrics())
    }

    @Test func trimsBothEndsOnlyAfterConsent() throws {
        let route = (0...10).compactMap { i in
            WorkoutRoutePoint(latitude: 37 + Double(i) / 1_000, longitude: 127,
                              timestamp: session.date.addingTimeInterval(Double(i * 30)))
        }
        let place = try #require(WorkoutPlace(latitude: 37, longitude: 127, name: "Secret", source: .manual))
        let source = WorkoutLocationPayload(route: route, place: place)
        var options = CardioEditionOptions()
        #expect(options.publishedLocation(source) == WorkoutLocationPayload())
        options.location = true
        let result = options.publishedLocation(source)
        #expect(result.route.map(\.latitude) == route[3...7].map(\.latitude))
        #expect(result.place == place)
        #expect(options.publishedLocation(WorkoutLocationPayload(route: Array(route.prefix(5)))).route.isEmpty)
        #expect(source.route.count == 11)
    }

    @Test func rendersBothPrintsInEachPaletteWithoutLocation() async throws {
        var unique = Set<Data>()
        for layout in [CardioShareLayout.record, .poster] {
            for theme in [AppTheme.desertWarm, .contourAtlas] {
                let input = CardioEditionPreview.Input(
                    session: session, metrics: CardioShareMetrics(pace: 300, heartRate: 145, weather: "4 °C"),
                    layout: layout, theme: theme, location: WorkoutLocationPayload()
                )
                let map = try await CardioEditionMap.snapshot(location: input.location, layout: layout, theme: theme)
                #expect(map == nil)
                let image = try #require(CardioEditionPreview.render(input, map: map, locale: Locale(identifier: "ko")))
                #expect(image.cgImage?.width == 1_080)
                #expect(image.cgImage?.height == 1_800)
                let data = try #require(image.pngData())
                unique.insert(data)
            }
        }
        #expect(unique.count == 4)
    }
}
