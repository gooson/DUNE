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

    @Test func paceIsIdenticalInSettingsAndPrint() {
        #expect(CardioEditionCard.paceValue(282) == "4:42")
        #expect(CardioEditionCard.paceValue(305.3) == "5:05")
        #expect(CardioEditionCard.paceValue(359.6) == "6:00")
    }

    @Test func onlySelectedMetricsAreIncluded() {
        let metrics = CardioShareMetrics(heartRate: 145, weather: "4 °C").resolved(for: session, linkedWorkout: nil)
        var options = CardioEditionOptions()
        #expect(options.publishedMetrics(metrics) == CardioShareMetrics(pace: 300, heartRate: 145, weather: "4 °C"))
        options.heart = false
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

    @Test func placeAndRouteAreIndependentAndTrimmedByDefault() throws {
        let route = (0...10).compactMap { i in
            WorkoutRoutePoint(latitude: 37 + Double(i) / 1_000, longitude: 127,
                              timestamp: session.date.addingTimeInterval(Double(i * 30)))
        }
        let place = try #require(WorkoutPlace(latitude: 37, longitude: 127, name: "Secret", source: .manual))
        let source = WorkoutLocationPayload(route: route, place: place)
        var options = CardioEditionOptions()
        let result = options.publishedLocation(source)
        #expect(result.route.map(\.latitude) == route[3...7].map(\.latitude))
        #expect(result.place == place)
        options.place = false
        #expect(options.publishedLocation(source).place == nil)
        #expect(options.publishedLocation(source).route == result.route)
        options.route = false
        #expect(options.publishedLocation(source) == WorkoutLocationPayload())
        options.place = true
        #expect(options.publishedLocation(source) == WorkoutLocationPayload(place: place))
        options.route = true
        #expect(options.publishedLocation(WorkoutLocationPayload(route: Array(route.prefix(5)))).route.isEmpty)
        #expect(source.route.count == 11)
    }

    @Test func mapAndPlaceNeedPublishedLocation() throws {
        let samples = (0..<4_000).compactMap { index in
            WorkoutRoutePoint(
                latitude: 37 + Double(index) / 100_000, longitude: 127,
                timestamp: session.date.addingTimeInterval(Double(index)), startsNewSegment: index == 2_000
            )
        }
        let place = try #require(WorkoutPlace(latitude: 37, longitude: 127, name: "Private Park", source: .manual))
        let source = WorkoutLocationPayload(route: samples, place: place)
        let map = UIGraphicsImageRenderer(size: CGSize(width: 80, height: 50)).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 80, height: 50))
        }
        func input(place: Bool, route: Bool) -> CardioEditionPreview.Input {
            var options = CardioEditionOptions()
            options.place = place
            options.route = route
            return CardioEditionPreview.Input(
                session: session, metrics: .init(), layout: .poster, theme: .contourAtlas,
                location: options.publishedLocation(source)
            )
        }
        func png(_ selection: CardioEditionPreview.Input, map: UIImage?) throws -> Data {
            try #require(CardioEditionPreview.render(selection, map: map, locale: Locale(identifier: "ko"))?.pngData())
        }
        let hidden = input(place: false, route: false)
        let visible = input(place: true, route: true)
        let nameOnly = input(place: true, route: false)
        let routeOnly = input(place: false, route: true)
        let points = WorkoutLocationPayload.normalizedRoute(visible.location.route, limit: 720)
        #expect(points.count == 720)
        #expect(points.filter(\.startsNewSegment).count == 2)
        #expect(!hidden.card(map: nil).spokenSummary.contains(place.name))
        #expect(visible.card(map: map).spokenSummary.contains(place.name))
        let hiddenImage = try png(hidden, map: nil)
        let offlineImage = try png(visible, map: nil)
        let unexpectedMap = try png(hidden, map: map)
        let mapped = try png(visible, map: map)
        #expect(hiddenImage == unexpectedMap)
        #expect(offlineImage != hiddenImage)
        #expect(mapped != offlineImage)
        let nameImage = try png(nameOnly, map: map)
        let routeWithoutMap = try png(routeOnly, map: nil)
        let routeImage = try png(routeOnly, map: map)
        #expect(nameImage == offlineImage)
        #expect(routeWithoutMap == hiddenImage)
        #expect(routeImage != mapped)
        #expect(routeImage != hiddenImage)
        #expect(!routeOnly.card(map: map).spokenSummary.contains(place.name))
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

    @Test func socialPosterFormatsAndHiddenDate() throws {
        let input = CardioEditionPreview.Input(
            session: session, metrics: CardioShareMetrics(pace: 300), layout: .record,
            theme: .desertWarm, location: WorkoutLocationPayload()
        )
        let locale = Locale(identifier: "en_US")
        let dayLabel = session.date.formatted(date: .abbreviated, time: .omitted)
        #expect(!input.card(map: nil, showsDate: false).spokenSummary.contains(dayLabel))
        #expect(input.card(map: nil, showsDate: true).spokenSummary.contains(dayLabel))
        for format in HeroShareFormat.allCases {
            let hidden = try #require(CardioEditionPreview.renderPoster(input, map: nil, locale: locale,
                format: format, showsDate: false, theme: .redBreath, scheme: .dark))
            let dated = try #require(CardioEditionPreview.renderPoster(input, map: nil, locale: locale,
                format: format, showsDate: true, theme: .redBreath, scheme: .dark))
            #expect(hidden.cgImage?.width == 1080)
            #expect(hidden.cgImage?.height == (format == .feed ? 1350 : 1920))
            #expect(hidden.pngData() != dated.pngData())
        }
    }
}
