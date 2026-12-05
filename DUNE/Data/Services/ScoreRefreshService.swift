import Foundation
import Observation
import SwiftData
import OSLog

/// Service that persists hourly score snapshots and exposes live sparkline data
/// for hero cards across all tabs.
///
/// Hooks into `AppRefreshCoordinating.makeRefreshStream()` to capture scores
/// when HealthKit data changes, and persists hourly snapshots to SwiftData.
@Observable
@MainActor
final class ScoreRefreshService {
    /// Rolling 24h window duration in seconds. Shared by sparklines, detail views, and chart helpers.
    static let rollingWindowSeconds: TimeInterval = 24 * 60 * 60

    // MARK: - Published State

    private(set) var conditionSparkline: HourlySparklineData = .empty
    private(set) var wellnessSparkline: HourlySparklineData = .empty
    private(set) var readinessSparkline: HourlySparklineData = .empty

    private(set) var lastRefreshedAt: Date?

    // MARK: - Dependencies

    private let canWriteSnapshots: Bool
    private let context: ModelContext

    // MARK: - Internal State

    private var listenTask: Task<Void, Never>?
    private var sparklineReloadTask: Task<Void, Never>?

    // MARK: - Init

    init(modelContainer: ModelContainer, canWriteSnapshots: Bool = true) {
        self.canWriteSnapshots = canWriteSnapshots
        self.context = ModelContext(modelContainer)
    }

    // MARK: - Public API

    /// Start listening to refresh stream. Call once at app launch.
    func startListening(to coordinator: AppRefreshCoordinating) {
        listenTask?.cancel()
        listenTask = Task { [weak self] in
            for await _ in await coordinator.makeRefreshStream() {
                guard !Task.isCancelled else { return }
                await self?.loadTodaySparklines()
            }
        }
    }

    /// Record a score snapshot for the current hour.
    /// Multiple callers may invoke this with partial data (e.g. only conditionScore);
    /// the upsert merges non-nil fields into the existing row.
    func recordSnapshot(
        conditionScore: Int?,
        wellnessScore: Int?,
        readinessScore: Int?,
        hrvValue: Double? = nil,
        rhrValue: Double? = nil,
        sleepScore: Double? = nil,
        stressScore: Int? = nil
    ) async {
        guard canWriteSnapshots else { return }
        let now = Date()
        let hourDate = HourlyScoreSnapshot.hourTruncated(now)

        // Clamp score values to valid 0-100 range before persisting
        let clampedCondition = conditionScore.map { Double(min(max($0, 0), 100)) }
        let clampedWellness = wellnessScore.map { Double(min(max($0, 0), 100)) }
        let clampedReadiness = readinessScore.map { Double(min(max($0, 0), 100)) }
        let clampedHRV = hrvValue.flatMap { $0.isFinite && $0 >= 0 && $0 <= 500 ? $0 : nil }
        let clampedRHR = rhrValue.flatMap { $0.isFinite && $0 >= 20 && $0 <= 300 ? $0 : nil }
        let clampedSleep = sleepScore.flatMap { $0.isFinite && $0 >= 0 && $0 <= 100 ? $0 : nil }
        let clampedStress = stressScore.map { Double(min(max($0, 0), 100)) }

        // Upsert: range predicate spanning the full hour (DST/rounding safe)
        let calendar = Calendar.current
        let hourEnd = calendar.date(byAdding: .hour, value: 1, to: hourDate) ?? hourDate
        var descriptor = FetchDescriptor<HourlyScoreSnapshot>(
            predicate: #Predicate { $0.date >= hourDate && $0.date < hourEnd }
        )
        descriptor.fetchLimit = 1

        let existing = try? context.fetch(descriptor).first

        if let existing {
            // Only mutate fields that actually changed to avoid unnecessary
            // CloudKit sync (dirty record → sync → remote change notification → loop).
            var changed = false
            if let v = clampedCondition, existing.conditionScore != v {
                existing.conditionScore = v; changed = true
            }
            if let v = clampedWellness, existing.wellnessScore != v {
                existing.wellnessScore = v; changed = true
            }
            if let v = clampedReadiness, existing.readinessScore != v {
                existing.readinessScore = v; changed = true
            }
            if let v = clampedHRV, existing.hrvValue != v {
                existing.hrvValue = v; changed = true
            }
            if let v = clampedRHR, existing.rhrValue != v {
                existing.rhrValue = v; changed = true
            }
            if let v = clampedSleep, existing.sleepScore != v {
                existing.sleepScore = v; changed = true
            }
            if let v = clampedStress, existing.stressScore != v {
                existing.stressScore = v; changed = true
            }
            guard changed else {
                lastRefreshedAt = now
                scheduleSparklineReload()
                return
            }
            existing.createdAt = now
        } else {
            // All fields nil means nothing to record — skip insert entirely.
            guard clampedCondition != nil || clampedWellness != nil || clampedReadiness != nil
                    || clampedHRV != nil || clampedRHR != nil || clampedSleep != nil
                    || clampedStress != nil else {
                return
            }
            let snap = HourlyScoreSnapshot(
                date: hourDate,
                conditionScore: clampedCondition,
                wellnessScore: clampedWellness,
                readinessScore: clampedReadiness,
                hrvValue: clampedHRV,
                rhrValue: clampedRHR,
                sleepScore: clampedSleep,
                stressScore: clampedStress
            )
            context.insert(snap)
        }

        do {
            try context.save()
            AppLogger.data.info("[ScoreRefreshService] Saved hourly snapshot at \(hourDate)")
        } catch {
            AppLogger.data.error("[ScoreRefreshService] Failed to save hourly snapshot: \(error.localizedDescription)")
        }

        lastRefreshedAt = now
        scheduleSparklineReload()
    }

    /// Invalidate all condition history visible in the day detail chart after
    /// the HealthKit read window changes. Older archival snapshots stay intact.
    @discardableResult
    func invalidateVisibleConditionHistory() async -> Bool {
        guard canWriteSnapshots else { return false }
        let cutoff = TimePeriod.day.dateRange(offset: -TimePeriod.day.scrollBufferPeriods).start
        sparklineReloadTask?.cancel()
        conditionSparkline = .empty
        do {
            let descriptor = FetchDescriptor<HourlyScoreSnapshot>(
                predicate: #Predicate {
                    $0.date >= cutoff &&
                        ($0.conditionScore != nil || $0.hrvValue != nil || $0.rhrValue != nil)
                }
            )
            let snapshots = try context.fetch(descriptor)
            for snapshot in snapshots {
                snapshot.conditionScore = nil
                snapshot.hrvValue = nil
                snapshot.rhrValue = nil
            }
            if !snapshots.isEmpty {
                try context.save()
            }
            await loadTodaySparklines()
            return true
        } catch {
            AppLogger.data.error("[ScoreRefreshService] Failed to invalidate condition history: \(error.localizedDescription)")
            return false
        }
    }

    /// Clear an earlier score for this hour when readiness evidence disappears.
    func invalidateCurrentReadinessSnapshot() async {
        guard canWriteSnapshots else { return }
        let hourDate = HourlyScoreSnapshot.hourTruncated(Date())
        let hourEnd = Calendar.current.date(byAdding: .hour, value: 1, to: hourDate) ?? hourDate
        do {
            let descriptor = FetchDescriptor<HourlyScoreSnapshot>(
                predicate: #Predicate { $0.date >= hourDate && $0.date < hourEnd }
            )
            if let snapshot = try context.fetch(descriptor).first,
               snapshot.readinessScore != nil {
                snapshot.readinessScore = nil
                try context.save()
            }
            await loadTodaySparklines()
        } catch {
            AppLogger.data.error("[ScoreRefreshService] Failed to clear readiness: \(error.localizedDescription)")
        }
    }

    /// Debounced sparkline reload — coalesces multiple rapid recordSnapshot calls
    /// (from Dashboard, Wellness, Activity VMs) into a single fetch.
    private func scheduleSparklineReload() {
        sparklineReloadTask?.cancel()
        sparklineReloadTask = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            await loadTodaySparklines()
        }
    }

    /// Load rolling 24-hour sparkline data from persisted snapshots.
    /// At the start of a new day, yesterday's data provides continuity.
    func loadTodaySparklines() async {
        let now = Date()
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: now)
        let twentyFourHoursAgo = now.addingTimeInterval(-Self.rollingWindowSeconds)

        guard let snapshots = try? context.fetch(rolling24hDescriptor(from: twentyFourHoursAgo)),
              !snapshots.isEmpty else {
            conditionSparkline = .empty
            wellnessSparkline = .empty
            readinessSparkline = .empty
            return
        }

        let hasYesterday = snapshots.first.map { $0.date < startOfDay } ?? false

        conditionSparkline = buildSparkline(from: snapshots, keyPath: \.conditionScore, includesYesterday: hasYesterday)
        wellnessSparkline = buildSparkline(from: snapshots, keyPath: \.wellnessScore, includesYesterday: hasYesterday)
        readinessSparkline = buildSparkline(from: snapshots, keyPath: \.readinessScore, includesYesterday: hasYesterday)
    }

    /// Fetch hourly snapshots for a specific date (for detail view drill-down).
    func fetchSnapshots(for date: Date) async -> [HourlyScoreSnapshot] {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: date)
        guard let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else { return [] }

        var descriptor = FetchDescriptor<HourlyScoreSnapshot>(
            predicate: #Predicate { $0.date >= startOfDay && $0.date < endOfDay },
            sortBy: [SortDescriptor(\.date)]
        )
        descriptor.fetchLimit = 24

        return (try? context.fetch(descriptor)) ?? []
    }

    /// Fetch hourly snapshots for the rolling 24h window (now - 24h to now).
    /// Used by wellness/readiness detail views for day-period hourly charts.
    func fetchRolling24hSnapshots() async -> [HourlyScoreSnapshot] {
        await fetchRollingSnapshots(hoursBack: 24)
    }

    /// Fetch hourly snapshots for a rolling time window (now - hoursBack to now).
    func fetchRollingSnapshots(hoursBack: Int) async -> [HourlyScoreSnapshot] {
        let clampedHours = max(1, hoursBack)
        let startDate = Date().addingTimeInterval(-TimeInterval(clampedHours) * 60 * 60)
        let fetchLimit = max(48, clampedHours * 2)
        return (try? context.fetch(rollingDescriptor(from: startDate, fetchLimit: fetchLimit))) ?? []
    }

    /// Return recorded condition values for the detail chart's scrollable history.
    func fetchConditionSnapshots(from start: Date, to end: Date) async -> [(date: Date, score: Double)] {
        let descriptor = FetchDescriptor<HourlyScoreSnapshot>(
            predicate: #Predicate { $0.date >= start && $0.date <= end && $0.conditionScore != nil },
            sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)]
        )
        do {
            return try context.fetch(descriptor).compactMap { snapshot in
                snapshot.conditionScore.map { (date: snapshot.date, score: $0) }
            }
        } catch {
            AppLogger.data.error("[ScoreRefreshService] Failed to fetch condition history: \(error.localizedDescription)")
            return []
        }
    }

    /// Historical condition history uses a half-open physical time range. For
    /// duplicate timestamps, the last created row supplies the recorded value.
    func fetchConditionHistory(from start: Date, to end: Date) async throws -> [(date: Date, score: Double)] {
        guard start < end else { return [] }
        let descriptor = FetchDescriptor<HourlyScoreSnapshot>(
            predicate: #Predicate { $0.date >= start && $0.date < end && $0.conditionScore != nil },
            sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)]
        )
        var result: [(date: Date, score: Double)] = []
        for snapshot in try context.fetch(descriptor) {
            guard let score = snapshot.conditionScore, score.isFinite, (0...100).contains(score) else { continue }
            if result.last?.date == snapshot.date {
                result[result.count - 1] = (snapshot.date, score)
            } else {
                result.append((snapshot.date, score))
            }
        }
        return result
    }

    /// Fetch snapshots that have a non-nil stressScore within the given date range.
    /// Used by CumulativeStressDetailViewModel for chart data.
    func fetchStressSnapshots(from start: Date, to end: Date) async -> [HourlyScoreSnapshot] {
        var descriptor = FetchDescriptor<HourlyScoreSnapshot>(
            predicate: #Predicate { $0.date >= start && $0.date < end && $0.stressScore != nil },
            sortBy: [SortDescriptor(\.date)]
        )
        descriptor.fetchLimit = 2000 // generous limit for 30d × ~24h
        return (try? context.fetch(descriptor)) ?? []
    }

    enum StressHistoryError: Error, Equatable {
        case invalidDateRange
    }

    /// Fetch a complete, validated stress series for a half-open time range.
    /// Date slices limit normal per-fetch work without imposing a physical row cap.
    /// Duplicate rows in one absolute hour use the newest row update, then the higher score.
    /// `createdAt` is not a stress-specific measurement timestamp.
    func fetchStressHistory(
        from start: Date,
        to end: Date,
        calendar: Calendar = .current
    ) async throws -> [(date: Date, score: Double)] {
        guard start.timeIntervalSinceReferenceDate.isFinite,
              end.timeIntervalSinceReferenceDate.isFinite,
              start < end else {
            throw StressHistoryError.invalidDateRange
        }

        let maximumSliceDuration: TimeInterval = 31 * 24 * 60 * 60
        var latestByHour: [Date: (createdAt: Date, score: Double)] = [:]
        var sliceStart = start

        while sliceStart < end {
            try Task.checkCancellation()
            let sliceEnd = min(end, sliceStart.addingTimeInterval(maximumSliceDuration))
            guard sliceEnd > sliceStart else { throw StressHistoryError.invalidDateRange }
            let queryStart = sliceStart
            let descriptor = FetchDescriptor<HourlyScoreSnapshot>(
                predicate: #Predicate {
                    $0.date >= queryStart && $0.date < sliceEnd && $0.stressScore != nil
                }
            )
            let snapshots: [HourlyScoreSnapshot]
            do {
                snapshots = try context.fetch(descriptor)
            } catch {
                AppLogger.data.error("[ScoreRefreshService] Failed to fetch stress history: \(error.localizedDescription, privacy: .private)")
                throw error
            }
            try Task.checkCancellation()

            for snapshot in snapshots {
                guard let score = snapshot.stressScore,
                      score.isFinite, (0...100).contains(score),
                      let hour = calendar.dateInterval(of: .hour, for: snapshot.date)?.start else {
                    continue
                }
                let createdAt = snapshot.createdAt
                if let prior = latestByHour[hour],
                   prior.createdAt > createdAt ||
                    (prior.createdAt == createdAt && prior.score >= score) {
                    continue
                }
                latestByHour[hour] = (createdAt: createdAt, score: score)
            }

            sliceStart = sliceEnd
            if sliceStart < end {
                try Task.checkCancellation()
                await Task.yield()
            }
        }
        try Task.checkCancellation()
        return latestByHour.sorted { $0.key < $1.key }.map { (date: $0.key, score: $0.value.score) }
    }

    /// Remove a stale same-hour stress value when measured evidence is unavailable.
    func invalidateCurrentStressSnapshot() async {
        guard canWriteSnapshots else { return }
        let hourDate = HourlyScoreSnapshot.hourTruncated(Date())
        let hourEnd = Calendar.current.date(byAdding: .hour, value: 1, to: hourDate) ?? hourDate
        do {
            let descriptor = FetchDescriptor<HourlyScoreSnapshot>(
                predicate: #Predicate { $0.date >= hourDate && $0.date < hourEnd }
            )
            if let snapshot = try context.fetch(descriptor).first,
               snapshot.stressScore != nil {
                snapshot.stressScore = nil
                try context.save()
            }
        } catch {
            AppLogger.data.error("[ScoreRefreshService] Failed to clear stress: \(error.localizedDescription)")
        }
    }

    // MARK: - Private

    private func rollingDescriptor(from startDate: Date, fetchLimit: Int) -> FetchDescriptor<HourlyScoreSnapshot> {
        var descriptor = FetchDescriptor<HourlyScoreSnapshot>(
            predicate: #Predicate { $0.date >= startDate },
            sortBy: [SortDescriptor(\.date)]
        )
        descriptor.fetchLimit = max(1, fetchLimit)
        return descriptor
    }

    private func rolling24hDescriptor(from startDate: Date) -> FetchDescriptor<HourlyScoreSnapshot> {
        rollingDescriptor(from: startDate, fetchLimit: 48)
    }

    private func buildSparkline(
        from snapshots: [HourlyScoreSnapshot],
        keyPath: KeyPath<HourlyScoreSnapshot, Double?>,
        includesYesterday: Bool
    ) -> HourlySparklineData {
        let calendar = Calendar.current
        let raw: [(date: Date, hour: Int, score: Double)] = snapshots.compactMap { snap in
            guard let score = snap[keyPath: keyPath] else { return nil }
            let hour = calendar.component(.hour, from: snap.date)
            return (date: snap.date, hour: hour, score: score)
        }
        let indexed: [HourlySparklineData.HourlyPoint] = raw.enumerated().map { idx, pair in
            HourlySparklineData.HourlyPoint(index: idx, date: pair.date, hour: pair.hour, score: pair.score)
        }

        guard let last = indexed.last else { return .empty }
        let previous = indexed.count >= 2 ? indexed[indexed.count - 2].score : nil

        return HourlySparklineData(
            points: indexed,
            currentScore: last.score,
            previousScore: previous,
            includesYesterday: includesYesterday
        )
    }
}
