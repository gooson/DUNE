import Foundation

enum CardioShareLayout: String, Hashable {
    case record, poster
}

/// Only workout-time measurements are eligible for publication.
struct CardioShareMetrics: Equatable {
    var pace: Double?
    var heartRate: Double?
    var weather: String?

    init(pace: Double? = nil, heartRate: Double? = nil, weather: String? = nil) {
        self.pace = pace.flatMap { (0.5...86_400).contains($0) ? $0 : nil }
        self.heartRate = heartRate.flatMap { (1...300).contains($0) ? $0 : nil }
        self.weather = weather
    }

    func resolved(for session: CardioAtlasSession, linkedWorkout: WorkoutSummary?) -> Self {
        let derivedPace = session.distanceMeters.flatMap { meters in
            meters.isFinite && meters > 0 ? session.duration * 1_000 / meters : nil
        }
        return Self(
            pace: pace ?? derivedPace, heartRate: heartRate,
            weather: weather ?? Self.recordedWeather(
                temperature: linkedWorkout?.weatherTemperature, condition: linkedWorkout?.weatherCondition
            )
        )
    }

    static func recordedWeather(temperature: Double?, condition: Int?) -> String? {
        let degrees = temperature.flatMap { value in
            (-100...100).contains(value) ? value.formatted(.number.precision(.fractionLength(0))) + " °C" : nil
        }
        // HealthKit uses 0 for no condition. Avoid the generic “Weather” fallback.
        let sky = condition.flatMap { code -> String? in
            switch code {
            case 3: WeatherConditionType.partlyCloudy.label
            case 7: WeatherConditionType.haze.label
            case 14, 19, 20: WeatherConditionType.sleet.label
            case 1...6, 8, 9, 12, 15...18, 21...24: weatherConditionLabel(for: code)
            default: nil
            }
        }
        let parts = [degrees, sky].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct CardioEditionOptions {
    var theme = AppTheme.desertWarm
    var weather = true
    var pace = true
    var heart = true
    var place = true
    var route = true

    func publishedMetrics(_ source: CardioShareMetrics) -> CardioShareMetrics {
        CardioShareMetrics(
            pace: pace ? source.pace : nil, heartRate: heart ? source.heartRate : nil,
            weather: weather ? source.weather : nil
        )
    }

    func publishedLocation(_ source: WorkoutLocationPayload) -> WorkoutLocationPayload {
        let trimmed = route ? source.shareLocation(showPlace: true, trimDistanceMeters: 300) : source
        return selection(from: trimmed)
    }

    func selection(from trimmed: WorkoutLocationPayload) -> WorkoutLocationPayload {
        var selection = trimmed
        if !route { selection.route = [] }
        if !place || selection.place?.name.isEmpty == true { selection.place = nil }
        return selection
    }
}
