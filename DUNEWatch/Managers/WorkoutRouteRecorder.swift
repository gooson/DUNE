import CoreLocation
import Foundation
import HealthKit
import OSLog

@MainActor
protocol WorkoutRouteLocationProviding: AnyObject {
    var delegate: CLLocationManagerDelegate? { get set }
    var authorizationStatus: CLAuthorizationStatus { get }
    var desiredAccuracy: CLLocationAccuracy { get set }
    var distanceFilter: CLLocationDistance { get set }
    var allowsBackgroundLocationUpdates: Bool { get set }
    var location: CLLocation? { get }
    func requestWhenInUseAuthorization()
    func requestLocation()
    func startUpdatingLocation()
    func stopUpdatingLocation()
}

extension CLLocationManager: WorkoutRouteLocationProviding {}

/// Collects real Watch GPS points only. HealthKit remains the source of workout distance.
@MainActor
final class WorkoutRouteRecorder: NSObject, CLLocationManagerDelegate {
    enum RouteStatus { case waiting, unavailable, recording }
    var onRouteStatus: ((RouteStatus) -> Void)?
    static let finalPlaceWaitSeconds: TimeInterval = 3
    private let locationManager: any WorkoutRouteLocationProviding
    private(set) var points: [WorkoutRoutePoint] = []
    private(set) var elevationProfile = WatchElevationProfile()
    var onElevationUpdate: ((WatchElevationProfile) -> Void)?
    private(set) var capturedPlace: WorkoutPlace?
    private(set) var isRecording = false
    private(set) var isPaused = false
    private var acceptsSamplesFrom: Date?
    private var previousPoint: WorkoutRoutePoint?
    private var isUpdatingLocation = false
    private var capturesPlaceOnly = false
    private let initialPlaceRetryDelay: Duration
    private var placeRetryTask: Task<Void, Never>?
    private var latestPlaceSample: Date?
    private var finalPlaceCompletion: AsyncStream<Void>.Continuation?

    init(locationManager: any WorkoutRouteLocationProviding = CLLocationManager(),
         initialPlaceRetryDelay: Duration = .seconds(30)) {
        self.locationManager = locationManager
        self.initialPlaceRetryDelay = initialPlaceRetryDelay
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10
        locationManager.allowsBackgroundLocationUpdates = true
        if let manager = locationManager as? CLLocationManager {
            manager.activityType = .fitness
        }
    }

    static func shouldRecord(mode: WorkoutMode) -> Bool {
        if case .cardio(_, let isOutdoor) = mode { return isOutdoor }
        return false
    }

    static func shouldCapturePlace(mode: WorkoutMode) -> Bool {
        if case .cardio(_, let isOutdoor) = mode { return !isOutdoor }
        return false
    }

    func start(at date: Date, capturesPlaceOnly: Bool = false, latestPlaceSample: Date? = nil) {
        cancel()
        self.capturesPlaceOnly = capturesPlaceOnly
        self.latestPlaceSample = latestPlaceSample
        locationManager.desiredAccuracy = capturesPlaceOnly ? kCLLocationAccuracyHundredMeters : kCLLocationAccuracyBest
        locationManager.distanceFilter = capturesPlaceOnly ? kCLDistanceFilterNone : 10
        locationManager.allowsBackgroundLocationUpdates = !capturesPlaceOnly
        points = []
        elevationProfile = WatchElevationProfile()
        acceptsSamplesFrom = date
        isRecording = true
        applyAuthorization(locationManager.authorizationStatus, requestsPermission: true)
    }

    func pause(at date: Date) {
        guard isRecording else { return }
        isPaused = true
        previousPoint = nil
        elevationProfile.breakSegment()
        stopUpdates()
    }

    func resume(at date: Date) {
        guard isRecording, isPaused else { return }
        isPaused = false
        acceptsSamplesFrom = date
        previousPoint = nil
        elevationProfile.breakSegment()
        applyAuthorization(locationManager.authorizationStatus, requestsPermission: false)
    }

    func stop() -> [WorkoutRoutePoint] {
        isRecording = false
        isPaused = false
        acceptsSamplesFrom = nil
        latestPlaceSample = nil
        previousPoint = nil
        stopUpdates()
        return WorkoutLocationPayload.normalizedRoute(points)
    }

    /// Each newly started recorder owns a separate outdoor leg, even across short indoor breaks.
    func finishEnvironment(at date: Date, appendingTo previous: inout [WorkoutRoutePoint]) -> Bool {
        let points = stop().filter { $0.timestamp <= date }
        guard !WorkoutRouteSaveJob.segments(points).isEmpty else { return false }
        previous = WorkoutLocationPayload.normalizedRoute(previous + points)
        return true
    }

    private nonisolated struct Checkpoint: Codable, Sendable {
        let start: Date
        let points: [WorkoutRoutePoint]
    }

    // Coordinates do not belong in UserDefaults. Retain only the bounded, closed outdoor legs
    // in a protected, non-backed-up cache until the workout summary is dismissed.
    private nonisolated static let checkpointQueue = DispatchQueue(label: "com.raftel.dailve.watch.route-checkpoint", qos: .utility)
    private nonisolated static var checkpointURL: URL { URL.cachesDirectory.appending(path: "watch-outdoor-legs.json") }

    static func checkpoint(_ points: [WorkoutRoutePoint], for start: Date) {
        checkpointQueue.async {
            do {
                let data = try JSONEncoder().encode(Checkpoint(start: start, points: points))
                try data.write(to: checkpointURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            } catch {
                Logger(subsystem: "com.raftel.dailve", category: "WatchWorkoutRoute")
                    .warning("Could not checkpoint outdoor route for recovery")
            }
        }
    }

    static func restoreCheckpoint(for start: Date) -> [WorkoutRoutePoint] {
        guard let data = checkpointQueue.sync(execute: { try? Data(contentsOf: checkpointURL) }),
              let saved = try? JSONDecoder().decode(Checkpoint.self, from: data),
              saved.start == start else { return [] }
        return WorkoutLocationPayload.normalizedRoute(saved.points)
    }

    static func clearCheckpoint() {
        checkpointQueue.async { try? FileManager.default.removeItem(at: checkpointURL) }
    }

    func cancel() {
        _ = stop()
        points = []
        capturedPlace = nil
    }

    private func stopUpdates() {
        placeRetryTask?.cancel()
        placeRetryTask = nil
        finalPlaceCompletion?.finish()
        finalPlaceCompletion = nil
        locationManager.stopUpdatingLocation()
        isUpdatingLocation = false
    }

    private func applyAuthorization(_ status: CLAuthorizationStatus, requestsPermission: Bool) {
        guard isRecording, !isPaused else { return }
        switch status {
        case .authorizedAlways, .authorizedWhenInUse:
            guard !isUpdatingLocation else { return }
            isUpdatingLocation = true
            if capturesPlaceOnly {
                if latestPlaceSample == nil { schedulePlaceRetries() }
                locationManager.requestLocation()
            } else {
                onRouteStatus?(.waiting)
                locationManager.startUpdatingLocation()
            }
        case .notDetermined:
            if requestsPermission { locationManager.requestWhenInUseAuthorization() }
        default:
            previousPoint = nil
            onRouteStatus?(.unavailable)
            stopUpdates()
        }
    }

    private func schedulePlaceRetries() {
        // A one-shot request can fail, return an unusable fix, or never call back.
        // Space out attempts while the workout is active and still needs its first pin.
        placeRetryTask = Task { [weak self, initialPlaceRetryDelay] in
            var delay = initialPlaceRetryDelay
            for _ in 0..<5 {
                do { try await Task.sleep(for: delay) } catch { return }
                guard !Task.isCancelled, let self else { return }
                let status = locationManager.authorizationStatus
                guard status == .authorizedWhenInUse || status == .authorizedAlways else {
                    stopUpdates()
                    return
                }
                locationManager.stopUpdatingLocation()
                locationManager.requestLocation()
                delay *= 2
            }
        }
    }

    /// Allow late delivery of a workout fix while keeping its measurement tied to the end time.
    func capturePlaceAtWorkoutEnd(
        workoutStartedAt start: Date, endedAt end: Date, timeout: Duration = .seconds(finalPlaceWaitSeconds)
    ) async -> WorkoutPlace? {
        if let capturedPlace { return capturedPlace }
        let deadline = end.addingTimeInterval(Self.finalPlaceWaitSeconds)
        let wait = min(timeout, .seconds(deadline.timeIntervalSinceNow))
        let status = locationManager.authorizationStatus
        guard !Task.isCancelled, start <= end, wait > .zero,
              status == .authorizedAlways || status == .authorizedWhenInUse else { return nil }

        self.start(at: max(start, end.addingTimeInterval(-15)), capturesPlaceOnly: true, latestPlaceSample: end)
        defer { _ = stop() }
        if capturedPlace == nil, let cached = locationManager.location {
            receive([cached], at: Date())
        }
        if let capturedPlace { return capturedPlace }
        // A newly measured response can be timestamped just after the end button was pressed.
        // Apply the same one-second clock tolerance as live samples, only to the requested fix.
        latestPlaceSample = end.addingTimeInterval(1)
        let (stream, completion) = AsyncStream<Void>.makeStream()
        finalPlaceCompletion = completion
        let timeoutTask = Task {
            do { try await Task.sleep(for: wait) } catch { return }
            completion.finish()
        }
        defer { timeoutTask.cancel() }
        var iterator = stream.makeAsyncIterator()
        _ = await iterator.next()
        return capturedPlace
    }

    /// Internal entry point allows deterministic lifecycle/sensor validation without GPS hardware.
    func receive(_ locations: [CLLocation], at now: Date) {
        guard isRecording, !isPaused, isUpdatingLocation, let acceptsSamplesFrom else { return }
        for location in locations {
            guard location.timestamp >= acceptsSamplesFrom,
                  location.timestamp <= (latestPlaceSample ?? .distantFuture),
                  location.timestamp <= now.addingTimeInterval(1),
                  now.timeIntervalSince(location.timestamp) <= 15,
                  location.horizontalAccuracy >= 0,
                  (capturesPlaceOnly ? location.horizontalAccuracy <= 100 : location.horizontalAccuracy < 20),
                  var point = WorkoutRoutePoint(
                    latitude: location.coordinate.latitude, longitude: location.coordinate.longitude,
                    timestamp: location.timestamp,
                    altitude: location.verticalAccuracy >= 0 && location.verticalAccuracy <= 20 && location.altitude.isFinite
                        ? location.altitude : nil,
                    horizontalAccuracy: location.horizontalAccuracy
                  ) else {
                    previousPoint = nil
                    elevationProfile.breakSegment()
                    continue
                  }
            if capturesPlaceOnly {
                capturedPlace = WorkoutPlace(latitude: point.latitude, longitude: point.longitude,
                                             name: "", source: .gps)
                _ = stop()
                return
            }
            point.startsNewSegment = previousPoint == nil
            if let previousPoint {
                let interval = point.timestamp.timeIntervalSince(previousPoint.timestamp)
                guard interval > 0 else { continue }
                point.startsNewSegment = interval > 30 || previousPoint.distance(to: point) >= 100
            }
            points.append(point)
            if !point.startsNewSegment { onRouteStatus?(.recording) }
            elevationProfile.observe(altitude: point.altitude, at: point.timestamp, beginsSegment: point.startsNewSegment)
            onElevationUpdate?(elevationProfile)
            previousPoint = point
            if points.count > WorkoutLocationPayload.maxRoutePoints {
                points = WorkoutLocationPayload.normalizedRoute(points, limit: WorkoutLocationPayload.maxRoutePoints / 2)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor [weak self] in self?.receive(locations, at: Date()) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in self?.authorizationChanged(status) }
    }

    func authorizationChanged(_ status: CLAuthorizationStatus) {
        applyAuthorization(status, requestsPermission: false)
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in self?.previousPoint = nil }
    }
}

@MainActor
protocol WorkoutRouteSegmentWriting: AnyObject {
    func write(_ points: [WorkoutRoutePoint]) async throws
    func cancel()
}

/// One-shot bridge for HK callbacks, including cancellation before registration and late callbacks.
/// The callback retains only this small gate; completion clears its continuation immediately.
final class WorkoutRouteCallbackGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, any Error>?
    private var result: Result<Void, any Error>?

    @discardableResult
    func register(_ continuation: CheckedContinuation<Void, any Error>) -> Bool {
        let completed: Result<Void, any Error>? = lock.withLock {
            if let result { return result }
            self.continuation = continuation
            return nil
        }
        if let completed {
            continuation.resume(with: completed)
            return false
        }
        return true
    }

    func resolve(_ result: Result<Void, any Error>) {
        let pending: CheckedContinuation<Void, any Error>? = lock.withLock {
            guard self.result == nil else { return nil }
            self.result = result
            let pending = continuation
            continuation = nil
            return pending
        }
        pending?.resume(with: result)
    }

    func cancel() { resolve(.failure(CancellationError())) }
}

/// Writes one distinct HK route per continuous segment, after the workout itself is saved.
@MainActor
final class HealthKitWorkoutRouteSegmentWriter: WorkoutRouteSegmentWriting {
    private let store: HKHealthStore
    private let workout: HKWorkout
    private var activeBuilder: HKWorkoutRouteBuilder?
    private var pendingCallback: WorkoutRouteCallbackGate?

    init(store: HKHealthStore, workout: HKWorkout) {
        self.store = store
        self.workout = workout
    }

    func write(_ points: [WorkoutRoutePoint]) async throws {
        try Task.checkCancellation()
        guard store.authorizationStatus(for: HKSeriesType.workoutRoute()) == .sharingAuthorized else { return }
        let locations = points.filter { $0.timestamp >= workout.startDate && $0.timestamp <= workout.endDate }.map {
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude),
                       altitude: $0.altitude ?? 0, horizontalAccuracy: $0.horizontalAccuracy ?? 10,
                       verticalAccuracy: $0.altitude == nil ? -1 : 10, timestamp: $0.timestamp)
        }
        guard locations.count >= 2 else { return }
        let builder = HKWorkoutRouteBuilder(healthStore: store, device: .local())
        activeBuilder = builder
        defer {
            activeBuilder?.discard()
            activeBuilder = nil
        }
        try await awaitCallback { completion in
            builder.insertRouteData(locations) { success, error in
                if let error { completion(.failure(error)) }
                else if success { completion(.success(())) }
                else { completion(.failure(RouteWriteError.missingResult)) }
            }
        }
        try Task.checkCancellation()
        let workout = workout
        try await awaitCallback { completion in
            builder.finishRoute(with: workout, metadata: nil) { route, error in
                if let error { completion(.failure(error)) }
                else if route != nil { completion(.success(())) }
                else { completion(.failure(RouteWriteError.missingResult)) }
            }
        }
        activeBuilder = nil
    }

    private func awaitCallback(
        _ operation: (@escaping @Sendable (Result<Void, any Error>) -> Void) -> Void
    ) async throws {
        let gate = WorkoutRouteCallbackGate()
        pendingCallback = gate
        defer { pendingCallback = nil }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                guard gate.register(continuation) else { return }
                guard !Task.isCancelled else { gate.cancel(); return }
                operation { result in gate.resolve(result) }
            }
        } onCancel: {
            gate.cancel()
        }
    }

    func cancel() {
        pendingCallback?.cancel()
        pendingCallback = nil
        let builder = activeBuilder
        activeBuilder = nil
        builder?.discard()
    }

    private enum RouteWriteError: Error { case missingResult }
}

/// Optional route enrichment has its own deadline; it never holds up workout finalization.
@MainActor
final class WorkoutRouteSaveJob {
    private static let logger = Logger(subsystem: "com.raftel.dailve", category: "WatchWorkoutRoute")
    private let writer: any WorkoutRouteSegmentWriting
    private let segments: [[WorkoutRoutePoint]]
    private let onCompletion: @MainActor () -> Void
    private var operationTask: Task<Void, Never>?
    private var timeoutTask: Task<Void, Never>?
    private(set) var isFinished = false

    init(points: [WorkoutRoutePoint], writer: any WorkoutRouteSegmentWriting,
         onCompletion: @escaping @MainActor () -> Void) {
        self.segments = Self.segments(points)
        self.writer = writer
        self.onCompletion = onCompletion
    }

    static func segments(_ points: [WorkoutRoutePoint]) -> [[WorkoutRoutePoint]] {
        var segments: [[WorkoutRoutePoint]] = []
        for point in WorkoutLocationPayload.normalizedRoute(points) {
            if point.startsNewSegment || segments.isEmpty { segments.append([]) }
            segments[segments.count - 1].append(point)
        }
        return segments.filter { $0.count >= 2 }
    }

    func start(timeout: TimeInterval = 5) {
        guard operationTask == nil, !isFinished else { return }
        let writer = writer
        operationTask = Task { @MainActor [weak self, writer] in
            do {
                var index = 0
                // Do not retain the job (or its remaining segments) across an external await.
                while let segment = self?.segment(at: index) {
                    try Task.checkCancellation()
                    try await writer.write(segment)
                    index += 1
                }
            } catch {
                Self.logger.warning("Workout saved; optional Watch route write failed: \(error.localizedDescription, privacy: .public)")
            }
            self?.finish()
        }
        timeoutTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(timeout))
            guard !Task.isCancelled else { return }
            self?.finish()
        }
    }

    func cancel() { finish() }

    private func segment(at index: Int) -> [WorkoutRoutePoint]? {
        guard !isFinished, segments.indices.contains(index) else { return nil }
        return segments[index]
    }

    private func finish() {
        guard !isFinished else { return }
        isFinished = true
        operationTask?.cancel()
        operationTask = nil
        timeoutTask?.cancel()
        timeoutTask = nil
        writer.cancel()
        onCompletion()
    }
}
