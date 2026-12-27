import CoreMotion
import Foundation

/// CMPedometer-backed motion tracking for steps/cadence/pace/floors.
final class MotionTrackingService: MotionTrackingServiceProtocol, @unchecked Sendable {
    private let pedometer = CMPedometer()
    private let lock = NSLock()

    private var trackingStartDate: Date?
    private var baseline = MotionTrackingSnapshot.empty
    private var _latestSnapshot: MotionTrackingSnapshot = .empty

    var latestSnapshot: MotionTrackingSnapshot {
        lock.withLock { _latestSnapshot }
    }

    @MainActor
    func startTracking(from startDate: Date) async throws {
        try Task.checkCancellation()
        guard CMPedometer.isStepCountingAvailable() else {
            throw MotionTrackingError.notAvailable
        }

        let authStatus = CMPedometer.authorizationStatus()
        guard authStatus != .denied, authStatus != .restricted else {
            throw MotionTrackingError.notAuthorized
        }

        lock.withLock {
            trackingStartDate = startDate
            baseline = _latestSnapshot
        }

        pedometer.startUpdates(from: startDate) { [weak self] data, error in
            guard let self else { return }
            if let error {
                AppLogger.healthKit.warning("[Motion] Pedometer update failed: \(error.localizedDescription)")
                return
            }
            guard let data else { return }
            let snapshot = Self.makeSnapshot(from: data)
            self.lock.withLock {
                guard self.trackingStartDate == startDate else { return }
                self.append(snapshot)
            }
        }
    }

    @MainActor
    func pauseTracking() {
        lock.withLock { trackingStartDate = nil }
        pedometer.stopUpdates()
    }

    @MainActor
    func intervalSnapshot(from startDate: Date, to endDate: Date) async -> MotionTrackingSnapshot? {
        guard endDate > startDate, CMPedometer.isStepCountingAvailable(),
              CMPedometer.authorizationStatus() == .authorized else { return nil }
        // An independent query cannot replace the next live interval's callbacks.
        // Finishing the stream makes any callback after the deadline a no-op.
        let reader = CMPedometer()
        let (stream, continuation) = AsyncStream<MotionTrackingSnapshot>.makeStream()
        let deadline = Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            continuation.finish()
        }
        defer {
            deadline.cancel()
            withExtendedLifetime(reader) {}
        }
        reader.queryPedometerData(from: startDate, to: endDate) { data, error in
            if let data, error == nil { continuation.yield(Self.makeSnapshot(from: data)) }
            continuation.finish()
        }
        var iterator = stream.makeAsyncIterator()
        return await iterator.next()
    }

    @MainActor
    func stopTracking(at endDate: Date) async -> MotionTrackingSnapshot {
        let startDate = lock.withLock { trackingStartDate }
        pauseTracking()

        guard let startDate, endDate >= startDate else {
            return latestSnapshot
        }

        let finalSnapshot = await intervalSnapshot(from: startDate, to: endDate)
        guard let finalSnapshot else {
            return latestSnapshot
        }

        return lock.withLock {
            append(finalSnapshot)
            return _latestSnapshot
        }
    }
}

private extension MotionTrackingService {
    /// CMPedometer totals restart at each boundary. Only add the frozen prefix once.
    /// Caller holds the lock.
    func append(_ sample: MotionTrackingSnapshot) {
        let cumulative = MotionTrackingSnapshot(
            stepCount: min(200_000, baseline.stepCount + sample.stepCount),
            distanceMeters: sample.distanceMeters.map { (baseline.distanceMeters ?? 0) + $0 },
            currentPaceSecondsPerKm: sample.currentPaceSecondsPerKm,
            averagePaceSecondsPerKm: sample.averagePaceSecondsPerKm,
            cadenceStepsPerMinute: sample.cadenceStepsPerMinute,
            floorsAscended: sample.floorsAscended.map { (baseline.floorsAscended ?? 0) + $0 },
            distanceEndDate: sample.distanceEndDate
        )
        _latestSnapshot = Self.merge(base: _latestSnapshot, incoming: cumulative)
    }

    static func makeSnapshot(from data: CMPedometerData) -> MotionTrackingSnapshot {
        let steps = min(200_000, max(0, data.numberOfSteps.intValue))

        let distanceMeters: Double? = {
            guard let value = data.distance?.doubleValue,
                  (0..<500_000).contains(value) else { return nil }
            return value
        }()

        let currentPaceSecondsPerKm: Double? = {
            guard let value = data.currentPace?.doubleValue else { return nil }
            let secPerKm = value * 1000.0
            guard secPerKm > 30, secPerKm.isFinite, secPerKm < 7_200 else { return nil }
            return secPerKm
        }()

        let averagePaceSecondsPerKm: Double? = {
            guard let value = data.averageActivePace?.doubleValue else { return nil }
            let secPerKm = value * 1000.0
            guard secPerKm > 30, secPerKm.isFinite, secPerKm < 7_200 else { return nil }
            return secPerKm
        }()

        let cadenceStepsPerMinute: Double? = {
            guard let value = data.currentCadence?.doubleValue else { return nil }
            let cadence = value * 60.0
            guard cadence > 20, cadence.isFinite, cadence < 300 else { return nil }
            return cadence
        }()

        let floorsAscended: Double? = {
            guard let value = data.floorsAscended?.doubleValue,
                  value >= 0, value.isFinite, value < 20_000 else { return nil }
            return value
        }()

        return MotionTrackingSnapshot(
            stepCount: steps,
            distanceMeters: distanceMeters,
            currentPaceSecondsPerKm: currentPaceSecondsPerKm,
            averagePaceSecondsPerKm: averagePaceSecondsPerKm,
            cadenceStepsPerMinute: cadenceStepsPerMinute,
            floorsAscended: floorsAscended,
            distanceEndDate: distanceMeters == nil ? nil : data.endDate
        )
    }

    static func merge(base: MotionTrackingSnapshot, incoming: MotionTrackingSnapshot) -> MotionTrackingSnapshot {
        let distance = if let incomingDate = incoming.distanceEndDate,
                          incomingDate >= (base.distanceEndDate ?? .distantPast) {
            incoming
        } else {
            base
        }
        return MotionTrackingSnapshot(
            stepCount: max(base.stepCount, incoming.stepCount),
            distanceMeters: distance.distanceMeters,
            currentPaceSecondsPerKm: incoming.currentPaceSecondsPerKm ?? base.currentPaceSecondsPerKm,
            averagePaceSecondsPerKm: incoming.averagePaceSecondsPerKm ?? base.averagePaceSecondsPerKm,
            cadenceStepsPerMinute: incoming.cadenceStepsPerMinute ?? base.cadenceStepsPerMinute,
            floorsAscended: incoming.floorsAscended ?? base.floorsAscended,
            distanceEndDate: distance.distanceEndDate
        )
    }
}
