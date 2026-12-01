import Foundation

/// Routes shared by the widget extension and the iOS app.
enum WidgetLinkDestination: Equatable, Sendable {
    case today
    case score(WidgetSurfaceMetric, week: Bool)
    case plan
    case preparePlan(id: UUID, day: String)

    var url: URL {
        var components = URLComponents()
        components.scheme = "dune"
        components.host = "widget"
        switch self {
        case .today:
            components.path = "/today"
        case .score(let metric, let week):
            components.path = "/score/\(metric.rawValue)"
            if week { components.queryItems = [URLQueryItem(name: "period", value: "week")] }
        case .plan:
            components.path = "/plan"
        case .preparePlan(let id, let day):
            components.path = "/prepare/\(id.uuidString.lowercased())"
            components.queryItems = [URLQueryItem(name: "day", value: day)]
        }
        // Each case constructs a valid URL with fixed components.
        return components.url!
    }

    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "dune",
              components.host?.lowercased() == "widget",
              components.user == nil,
              components.password == nil,
              components.port == nil,
              components.fragment == nil else { return nil }

        let query = components.queryItems ?? []
        switch components.path {
        case "/today" where query.isEmpty:
            self = .today
        case "/plan" where query.isEmpty:
            self = .plan
        default:
            let segments = components.path.split(separator: "/", omittingEmptySubsequences: false)
            if segments.count == 3, segments[0].isEmpty, segments[1] == "prepare",
               let id = UUID(uuidString: String(segments[2])),
               query.count == 1, query[0].name == "day",
               let day = query[0].value, Self.isValidDayKey(day) {
                self = .preparePlan(id: id, day: day)
                return
            }
            guard segments.count == 3,
                  segments[0].isEmpty,
                  segments[1] == "score",
                  let metric = WidgetSurfaceMetric(rawValue: String(segments[2])) else { return nil }
            if query.isEmpty {
                self = .score(metric, week: false)
            } else if query.count == 1, query[0].name == "period", query[0].value == "week" {
                self = .score(metric, week: true)
            } else {
                return nil
            }
        }
    }

    private static func isValidDayKey(_ key: String) -> Bool {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              parts[0].count == 4,
              parts[1].count >= 1, parts[1].count <= 2,
              parts[2].count >= 1, parts[2].count <= 2,
              !parts[1].hasPrefix("0"), !parts[2].hasPrefix("0"),
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              year >= 2000, year <= 9999 else { return false }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = DateComponents(year: year, month: month, day: day)
        guard let date = calendar.date(from: components) else { return false }
        let resolved = calendar.dateComponents([.year, .month, .day], from: date)
        return resolved.year == year && resolved.month == month && resolved.day == day
    }
}
