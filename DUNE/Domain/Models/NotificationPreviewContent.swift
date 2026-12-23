import Foundation

enum NotificationPreviewContent: Equatable, Sendable {
    case badge(WorkoutMedalArtwork)
    case metric(NotificationPreviewMetric)

    static func resolve(for item: NotificationInboxItem) -> Self? {
        if let snapshot = item.celebration, snapshot.isValid {
            if snapshot.kind == .badge {
                guard let award = item.route?.badgeAwards?.first else { return nil }
                return .badge(.award(award))
            }
            if snapshot.kind == .goals {
                return .metric(.init(value: "2 / 2", label: String(localized: "Daily Goals Reached")))
            }
            if let metric = snapshot.metrics.first {
                return .metric(.init(value: formatted(metric), label: metric.label))
            }
        }
        return item.previewMetric.map(Self.metric)
    }

    private static func formatted(_ metric: CelebrationSnapshot.Metric) -> String {
        let number = metric.value.formatted(.number.precision(.fractionLength(0...1)))
        switch metric.unit {
        case .steps, .points, .level, .count: return number
        case .milliliters: return "\(number) mL"
        case .kilometers: return "\(number) km"
        case .meters: return "\(number) m"
        case .kilograms: return "\(number) kg"
        case .kilocalories: return "\(number) kcal"
        case .minutes: return "\(number) \(String(localized: "min"))"
        case .seconds:
            return Duration.seconds(metric.value).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
        case .secondsPerKilometer:
            let seconds = Int(metric.value.rounded())
            return "\(seconds / 60)′\(String(format: "%02d", seconds % 60))″/km"
        }
    }
}
