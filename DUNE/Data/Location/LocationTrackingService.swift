import CoreLocation
import OSLog

/// GPS-based distance tracking using CLLocationManager.
/// Accumulates distance from successive location updates with accuracy filtering.
final class LocationTrackingService: NSObject, LocationTrackingServiceProtocol, @unchecked Sendable {
    private let logger = AppLogger.healthKit
    private let locationManager = CLLocationManager()
    private let lock = NSLock()
    private let authLock = NSLock()

    private var lastLocation: CLLocation?
    private var _totalDistanceMeters: Double = 0
    private var _totalElevationGainMeters: Double = 0
    private var isTracking = false
    private var isPaused = false
    private var _routePoints: [WorkoutRoutePoint] = []
    private var trackingStartedAt: Date?

    var routePoints: [WorkoutRoutePoint] { lock.withLock { _routePoints } }

    var hasCurrentGPSFix: Bool {
        lock.withLock {
            guard let lastLocation, isTracking, !isPaused else { return false }
            return abs(lastLocation.timestamp.timeIntervalSinceNow) < 30
        }
    }

    @MainActor
    func pauseTracking() {
        lock.withLock { isPaused = true; lastLocation = nil }
        locationManager.stopUpdatingLocation()
    }

    @MainActor
    func resumeTracking() {
        let shouldStart = lock.withLock {
            isPaused = false
            lastLocation = nil
            trackingStartedAt = Date()
            return isTracking
        }
        if shouldStart { locationManager.startUpdatingLocation() }
    }
    private var authContinuation: CheckedContinuation<CLAuthorizationStatus, Never>?

    var totalDistanceMeters: Double {
        lock.withLock { _totalDistanceMeters }
    }

    var totalElevationGainMeters: Double {
        lock.withLock { _totalElevationGainMeters }
    }

    private func storeAuthContinuation(_ continuation: CheckedContinuation<CLAuthorizationStatus, Never>) {
        authLock.withLock {
            authContinuation = continuation
        }
    }

    private func takeAuthContinuation() -> CheckedContinuation<CLAuthorizationStatus, Never>? {
        authLock.withLock {
            let pending = authContinuation
            authContinuation = nil
            return pending
        }
    }

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBest
        locationManager.distanceFilter = 10 // meters — reduces battery drain
        locationManager.activityType = .fitness
    }

    @MainActor
    func startTracking() async throws {
        try Task.checkCancellation()
        lock.withLock { isPaused = false }
        let status = locationManager.authorizationStatus
        if status == .notDetermined {
            // Wait for the actual authorization callback with 30s timeout
            let grantedStatus: CLAuthorizationStatus = await withCheckedContinuation { continuation in
                self.storeAuthContinuation(continuation)
                locationManager.requestWhenInUseAuthorization()

                // Timeout: resume with .denied after 30s if delegate hasn't fired
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled, let self else { return }
                    let pending = self.takeAuthContinuation()
                    pending?.resume(returning: .denied)
                }
            }
            guard grantedStatus == .authorizedWhenInUse || grantedStatus == .authorizedAlways else {
                throw LocationTrackingError.notAuthorized
            }
        } else {
            guard status == .authorizedWhenInUse || status == .authorizedAlways else {
                throw LocationTrackingError.notAuthorized
            }
        }

        try Task.checkCancellation()
        let shouldStart = lock.withLock {
            _routePoints = []
            // Permission may resolve after the workout paused or moved indoors.
            trackingStartedAt = Date()
            _totalDistanceMeters = 0
            _totalElevationGainMeters = 0
            lastLocation = nil
            isTracking = true
            return !isPaused
        }
        if shouldStart { locationManager.startUpdatingLocation() }
        logger.info("[Location] GPS tracking started")
    }

    @MainActor
    func stopTracking() async -> Double {
        takeAuthContinuation()?.resume(returning: .denied)
        locationManager.stopUpdatingLocation()
        let distance: Double = lock.withLock {
            isTracking = false
            isPaused = false
            lastLocation = nil
            return _totalDistanceMeters
        }
        logger.info("[Location] GPS tracking stopped. Total: \(String(format: "%.0f", distance))m")
        return distance
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationTrackingService: CLLocationManagerDelegate {
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        lock.withLock {
            guard isTracking, !isPaused else { return }
            for location in locations {
                // Filter inaccurate readings (> 20m horizontal accuracy)
                guard location.horizontalAccuracy >= 0,
                      location.horizontalAccuracy < 20,
                      let trackingStartedAt,
                      location.timestamp >= trackingStartedAt,
                      abs(location.timestamp.timeIntervalSinceNow) < 30,
                      var point = WorkoutRoutePoint(
                        latitude: location.coordinate.latitude,
                        longitude: location.coordinate.longitude,
                        timestamp: location.timestamp,
                        altitude: location.verticalAccuracy >= 0 ? location.altitude : nil,
                        horizontalAccuracy: location.horizontalAccuracy
                      ) else { lastLocation = nil; continue }

                point.startsNewSegment = lastLocation == nil
                if let last = lastLocation {
                    let interval = location.timestamp.timeIntervalSince(last.timestamp)
                    guard interval > 0 else { continue }
                    let delta = location.distance(from: last)
                    // Ignore impossibly large jumps (> 100m between updates) — GPS glitch
                    let continuous = delta.isFinite && delta >= 0 && delta < 100 && interval <= 30
                    point.startsNewSegment = !continuous
                    if continuous { _totalDistanceMeters += delta }

                    let verticalDelta = location.altitude - last.altitude
                    if continuous, verticalDelta > 0,
                       verticalDelta.isFinite,
                       verticalDelta < 25,
                       location.verticalAccuracy >= 0,
                       location.verticalAccuracy < 20 {
                        _totalElevationGainMeters += verticalDelta
                    }
                }
                _routePoints.append(point)
                if _routePoints.count > WorkoutLocationPayload.maxRoutePoints {
                    _routePoints = WorkoutLocationPayload.normalizedRoute(
                        _routePoints, limit: WorkoutLocationPayload.maxRoutePoints / 2
                    )
                }
                lastLocation = location
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        lock.withLock { lastLocation = nil }
        logger.warning("[Location] CLLocationManager error: \(error)")
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        logger.info("[Location] Authorization changed: \(status.rawValue)")

        // Resume the pending authorization continuation if waiting
        if status != .notDetermined, let continuation = takeAuthContinuation() {
            continuation.resume(returning: status)
        }
    }
}

// MARK: - Error

enum LocationTrackingError: Error, LocalizedError {
    case notAuthorized

    var errorDescription: String? {
        switch self {
        case .notAuthorized: String(localized: "Location permission is required for outdoor distance tracking.")
        }
    }
}
