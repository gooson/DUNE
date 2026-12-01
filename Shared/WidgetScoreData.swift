import Foundation

struct WidgetMetricSnapshot: Equatable, Sendable {
    let score: Int?
    let statusRaw: String?
    let message: String?
    var date: Date? = nil
}

struct WidgetDailyScore: Equatable, Sendable {
    let date: Date
    let score: Int?
}

struct WidgetScoreHistoryEntry: Codable, Equatable, Sendable {
    let metricRaw: String
    let date: Date
    let score: Int
}

/// Data shared between the main app and the widget extension via an App Group file.
struct WidgetScoreData: Codable, Sendable {
    enum StorageError: Error {
        case containerUnavailable
    }
    var conditionScore: Int?
    var conditionStatusRaw: String?
    var conditionMessage: String?

    var readinessScore: Int?
    var readinessStatusRaw: String?
    var readinessMessage: String?

    var wellnessScore: Int?
    var wellnessStatusRaw: String?
    var wellnessMessage: String?

    var updatedAt: Date

    // Optional fields preserve decoding of snapshots written before per-metric dates existed.
    // The file write date is never evidence that a particular metric was evaluated that day.
    var conditionDate: Date? = nil
    var readinessDate: Date? = nil
    var wellnessDate: Date? = nil
    var scoreHistory: [WidgetScoreHistoryEntry]? = nil
    var metricLatestDates: [String: Date]? = nil
    var metricInvalidatedAt: [String: Date]? = nil

    func metric(_ kind: WidgetSurfaceMetric) -> WidgetMetricSnapshot {
        switch kind {
        case .condition:
            WidgetMetricSnapshot(score: conditionScore, statusRaw: conditionStatusRaw, message: conditionMessage, date: conditionDate)
        case .readiness:
            WidgetMetricSnapshot(score: readinessScore, statusRaw: readinessStatusRaw, message: readinessMessage, date: readinessDate)
        case .wellness:
            WidgetMetricSnapshot(score: wellnessScore, statusRaw: wellnessStatusRaw, message: wellnessMessage, date: wellnessDate)
        }
    }

    /// Today's lowest score wins. Otherwise use the freshest dated value, then stable metric order.
    func focusMetric(at now: Date, calendar: Calendar = .current) -> WidgetSurfaceMetric? {
        let available = WidgetSurfaceMetric.allCases.filter { metric($0).score != nil }
        let today = available.filter { kind in
            metric(kind).date.map { $0 <= now && calendar.isDate($0, inSameDayAs: now) } ?? false
        }
        if !today.isEmpty {
            return today.dropFirst().reduce(today[0]) { best, candidate in
                (metric(candidate).score ?? 100) < (metric(best).score ?? 100) ? candidate : best
            }
        }
        let dated = available.filter { metric($0).date.map { $0 <= now } ?? false }
        guard let first = dated.first else { return available.first }
        return dated.dropFirst().reduce(first) { best, candidate in
            (metric(candidate).date ?? .distantPast) > (metric(best).date ?? .distantPast) ? candidate : best
        }
    }

    /// Seven calendar days, oldest-first. Missing days remain empty, including before first use.
    func rollingHistory(
        for kind: WidgetSurfaceMetric,
        endingAt now: Date,
        calendar: Calendar = .current
    ) -> [WidgetDailyScore] {
        let today = calendar.startOfDay(for: now)
        var entries = (scoreHistory ?? []).filter { $0.metricRaw == kind.rawValue }
        let current = metric(kind)
        if let score = current.score, let date = current.date {
            entries.append(WidgetScoreHistoryEntry(metricRaw: kind.rawValue, date: date, score: score))
        }
        return (-6...0).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let latest = entries
                .filter { $0.date <= now && calendar.isDate($0.date, inSameDayAs: date) }
                .reduce(nil as WidgetScoreHistoryEntry?) { best, entry in
                    guard let best else { return entry }
                    return entry.date >= best.date ? entry : best
                }
            return WidgetDailyScore(date: date, score: latest?.score)
        }
    }

    func dailyChange(
        for kind: WidgetSurfaceMetric,
        referenceDate now: Date,
        calendar: Calendar = .current
    ) -> Int? {
        guard let date = metric(kind).date,
              date <= now, calendar.isDate(date, inSameDayAs: now) else { return nil }
        let history = rollingHistory(for: kind, endingAt: now, calendar: calendar)
        guard history.count == 7, let today = history[6].score, let yesterday = history[5].score else {
            return nil
        }
        return today - yesterday
    }

    mutating func updateMetric(
        _ kind: WidgetSurfaceMetric,
        snapshot: WidgetMetricSnapshot,
        now: Date,
        sourceReadStartedAt: Date? = nil,
        calendar: Calendar = .current
    ) {
        if let invalidatedAt = metricInvalidatedAt?[kind.rawValue],
           let sourceReadStartedAt, sourceReadStartedAt <= invalidatedAt { return }
        if let invalidatedAt = metricInvalidatedAt?[kind.rawValue], snapshot.score != nil {
            // A delayed result computed before permission invalidation cannot restore private data.
            guard let date = snapshot.date, date > invalidatedAt else { return }
        }
        let previous = metric(kind)
        let latestDate = [previous.date, metricLatestDates?[kind.rawValue]].compactMap { $0 }.max()
        if let latestDate {
            var dates = metricLatestDates ?? [:]
            dates[kind.rawValue] = latestDate
            metricLatestDates = dates
        }
        var entries = scoreHistory ?? []
        if snapshot.score == nil {
            setMetric(kind, snapshot: snapshot)
            // Temporary unavailability invalidates today's observation, not earlier valid days.
            entries.removeAll {
                $0.metricRaw == kind.rawValue && calendar.isDate($0.date, inSameDayAs: now)
            }
        } else {
            let isCurrent = latestDate.map { latest in snapshot.date.map { $0 >= latest } ?? false } ?? true
            if isCurrent {
                setMetric(kind, snapshot: snapshot)
                if let date = snapshot.date {
                    var dates = metricLatestDates ?? [:]
                    dates[kind.rawValue] = date
                    metricLatestDates = dates
                }
            }
            if let score = snapshot.score, let date = snapshot.date,
               isCurrent || !calendar.isDate(date, inSameDayAs: now) {
                let newestOnDay = entries.filter {
                    $0.metricRaw == kind.rawValue && calendar.isDate($0.date, inSameDayAs: date)
                }.map(\.date).max()
                // Old deliveries may fill historical holes, but never replace a newer observation.
                if newestOnDay.map({ date >= $0 }) ?? true {
                    entries.removeAll {
                        $0.metricRaw == kind.rawValue && calendar.isDate($0.date, inSameDayAs: date)
                    }
                    entries.append(WidgetScoreHistoryEntry(metricRaw: kind.rawValue, date: date, score: score))
                }
            }
        }

        let today = calendar.startOfDay(for: now)
        let oldest = calendar.date(byAdding: .day, value: -6, to: today) ?? today
        var bounded: [WidgetScoreHistoryEntry] = []
        // Rebucket by the current calendar after timezone changes; keep at most one value per metric/day.
        for entry in entries.sorted(by: { $0.date < $1.date }) {
            guard entry.date >= oldest, entry.date <= now,
                  WidgetSurfaceMetric(rawValue: entry.metricRaw) != nil else { continue }
            bounded.removeAll {
                $0.metricRaw == entry.metricRaw && calendar.isDate($0.date, inSameDayAs: entry.date)
            }
            bounded.append(entry)
        }
        scoreHistory = bounded
        updatedAt = now
    }

    /// Permission changes invalidate derived scores as well as their visible history.
    mutating func invalidateMetrics(_ kinds: [WidgetSurfaceMetric], now: Date) {
        var barriers = metricInvalidatedAt ?? [:]
        for kind in kinds {
            setMetric(kind, snapshot: WidgetMetricSnapshot(score: nil, statusRaw: nil, message: nil))
            scoreHistory?.removeAll { $0.metricRaw == kind.rawValue }
            metricLatestDates?.removeValue(forKey: kind.rawValue)
            barriers[kind.rawValue] = max(barriers[kind.rawValue] ?? .distantPast, now)
        }
        metricInvalidatedAt = barriers
        updatedAt = now
    }

    private mutating func setMetric(_ kind: WidgetSurfaceMetric, snapshot: WidgetMetricSnapshot) {
        let date = snapshot.score == nil ? nil : snapshot.date
        switch kind {
        case .condition:
            conditionScore = snapshot.score
            conditionStatusRaw = snapshot.score == nil ? nil : snapshot.statusRaw
            conditionMessage = snapshot.score == nil ? nil : snapshot.message
            conditionDate = date
        case .readiness:
            readinessScore = snapshot.score
            readinessStatusRaw = snapshot.score == nil ? nil : snapshot.statusRaw
            readinessMessage = snapshot.score == nil ? nil : snapshot.message
            readinessDate = date
        case .wellness:
            wellnessScore = snapshot.score
            wellnessStatusRaw = snapshot.score == nil ? nil : snapshot.statusRaw
            wellnessMessage = snapshot.score == nil ? nil : snapshot.message
            wellnessDate = date
        }

    }

    enum CodingKeys: String, CodingKey {
        case conditionScore, conditionStatusRaw, conditionMessage
        case readinessScore, readinessStatusRaw, readinessMessage
        case wellnessScore, wellnessStatusRaw, wellnessMessage
        case updatedAt
        case conditionDate, readinessDate, wellnessDate, scoreHistory
        case metricLatestDates, metricInvalidatedAt
    }

    static let userDefaultsKey = "com.raftel.dailve.widget_score_data"
    static let appGroupID = "group.com.raftel.dailve"
    static let fileName = "widget-score-data.json"

    private static func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }

    private static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }

    static func sharedContainerURL(
        containerURLProvider: (String) -> URL? = {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
        }
    ) -> URL? {
        containerURLProvider(appGroupID)
    }

    static func sharedFileURL(
        containerURLProvider: (String) -> URL? = {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
        }
    ) -> URL? {
        sharedContainerURL(containerURLProvider: containerURLProvider)?
            .appendingPathComponent(fileName, isDirectory: false)
    }

    static func sharedDefaults(
        containerURLProvider: (String) -> URL? = {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
        },
        userDefaultsProvider: (String) -> UserDefaults? = {
            UserDefaults(suiteName: $0)
        }
    ) -> UserDefaults? {
        guard containerURLProvider(appGroupID) != nil else { return nil }
        return userDefaultsProvider(appGroupID)
    }

    static func loadSharedData(
        containerURLProvider: (String) -> URL? = {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
        },
        userDefaultsProvider: (String) -> UserDefaults? = {
            UserDefaults(suiteName: $0)
        }
    ) -> WidgetScoreData? {
        let decoder = makeDecoder()

        if let fileURL = sharedFileURL(containerURLProvider: containerURLProvider),
           let jsonData = try? Data(contentsOf: fileURL) {
            if let data = try? decoder.decode(WidgetScoreData.self, from: jsonData) {
                return data
            }
            try? FileManager.default.removeItem(at: fileURL)
        }

        guard let defaults = sharedDefaults(
            containerURLProvider: containerURLProvider,
            userDefaultsProvider: userDefaultsProvider
        ) else {
            return nil
        }
        guard let legacyData = defaults.data(forKey: userDefaultsKey) else { return nil }
        guard let decoded = try? decoder.decode(WidgetScoreData.self, from: legacyData) else {
            defaults.removeObject(forKey: userDefaultsKey)
            return nil
        }

        if let fileURL = sharedFileURL(containerURLProvider: containerURLProvider),
           let encoded = try? makeEncoder().encode(decoded),
           (try? encoded.write(to: fileURL, options: .atomic)) != nil {
            defaults.removeObject(forKey: userDefaultsKey)
        }

        return decoded
    }

    static func saveSharedData(
        _ data: WidgetScoreData,
        containerURLProvider: (String) -> URL? = {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
        }
    ) throws {
        guard let fileURL = sharedFileURL(containerURLProvider: containerURLProvider) else {
            throw StorageError.containerUnavailable
        }
        try makeEncoder().encode(data).write(to: fileURL, options: .atomic)
    }
}
