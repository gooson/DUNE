import Foundation
import Observation

@MainActor @Observable
final class CheckInStore {
    static let shared: CheckInStore = {
#if DEBUG
        if isUITestFixture {
            let url = URL.applicationSupportDirectory
                .appending(path: "CheckInUITest", directoryHint: .isDirectory)
                .appending(path: "state-v1.json")
            if ProcessInfo.processInfo.arguments.contains("--ui-briefing-checkin-reset") {
                try? FileManager.default.removeItem(at: url)
            }
            if usesRealUITestNotifications {
                return CheckInStore(url: url, notifications: SystemCheckInNotifications())
            }
            let denied = ProcessInfo.processInfo.arguments.contains("--ui-briefing-checkin-notification-denied")
            return CheckInStore(url: url, notifications: CheckInTestNotificationCenter(authorization: denied ? .denied : .authorized))
        }
#endif
        let url = URL.applicationSupportDirectory
            .appending(path: "CheckIn", directoryHint: .isDirectory)
            .appending(path: "state-v1.json")
        return CheckInStore(url: url, notifications: SystemCheckInNotifications())
    }()

    static var isUITestFixture: Bool {
#if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("--uitesting") && arguments.contains("--ui-briefing-checkin")
#else
        return false
#endif
    }

    static var usesRealUITestNotifications: Bool {
#if DEBUG
        return isUITestFixture && Bundle.main.bundleIdentifier == "com.raftel.dailve.briefingcheckinqa"
            && ProcessInfo.processInfo.arguments.contains("--ui-checkin-real-notifications")
#else
        return false
#endif
    }

    private let url: URL
    private let scheduler: CheckInNotificationScheduler
    private(set) var state = CheckInState()
    private(set) var readUnavailable = false
    private(set) var notificationStatus: CheckInNotificationStatus = .unknown
    private(set) var notificationsDenied = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var refreshRequested = false
    @ObservationIgnored private var permissionRequested = false

    var schedule: CheckInSchedule { state.schedule }

    init(url: URL, notifications: any CheckInNotificationScheduling) {
        self.url = url
        self.scheduler = CheckInNotificationScheduler(notifications: notifications)
        read()
    }

    private func read() {
        do {
            let loaded = try JSONDecoder().decode(CheckInState.self, from: Data(contentsOf: url))
            guard loaded.version == 1, loaded.schedule.isValid else { throw CheckInStorageError.unsupportedVersion }
            state = loaded
            readUnavailable = false
        } catch CocoaError.fileReadNoSuchFile {
            // A new store has no check-in state.
            state = CheckInState()
            readUnavailable = false
        } catch {
            readUnavailable = true
            notificationStatus = .unavailable
        }
    }

    func retryRead() async {
        guard readUnavailable else { return }
        read()
        if !readUnavailable {
            notificationStatus = .unknown
            await refreshSchedule()
        }
    }

    func cancelReminderWhenStorageUnavailable() async {
        guard readUnavailable else { return }
        notificationStatus = await scheduler.cancel()
    }

    func record(on day: Date, calendar: Calendar = .current) -> CheckInRecord? {
        state.records[WeeklyWorkoutPlan.dayKey(day, calendar: calendar)]
    }

    func save(_ schedule: CheckInSchedule) throws {
        guard schedule.isValid else { throw CheckInStorageError.invalidInput }
        var next = state
        next.schedule = schedule
        try commit(next)
        notificationStatus = .unknown
    }

    func saveRecord(on day: Date, status: CheckInRecord.Status, answer: CheckInAnswer?,
                    now: Date = .now, calendar: Calendar = .current) throws {
        guard calendar.isDate(day, inSameDayAs: now) || record(on: day, calendar: calendar) != nil else {
            throw CheckInStorageError.invalidInput
        }
        let key = WeeklyWorkoutPlan.dayKey(day, calendar: calendar)
        var next = state
        next.records[key] = CheckInRecord(dayKey: key, status: status,
                                         answer: status == .completed ? answer : nil, savedAt: now)
        try commit(next)
        if schedule.enabled, calendar.isDate(day, inSameDayAs: now) {
            enqueueRefresh(requestPermission: false)
        }
    }

    func refreshSchedule(requestPermission: Bool = false) async {
        guard !readUnavailable else { return }
        await enqueueRefresh(requestPermission: requestPermission).value
    }

    @discardableResult
    private func enqueueRefresh(requestPermission: Bool) -> Task<Void, Never> {
        refreshRequested = true
        permissionRequested = permissionRequested || requestPermission
        if let refreshTask { return refreshTask }

        let task = Task { @MainActor in
            while refreshRequested {
                refreshRequested = false
                let request = permissionRequested
                permissionRequested = false
                let current = schedule
                let today = Date.now
                let result = await scheduler.refresh(
                    current, requestPermission: request, recordedDay: record(on: today) == nil ? nil : today
                )
                let denied = await scheduler.authorizationDenied()
                if current == schedule && !refreshRequested {
                    notificationStatus = result
                    notificationsDenied = denied
                }
            }
            refreshTask = nil
        }
        refreshTask = task
        return task
    }

    func statusSummary(on day: Date = .now) -> String {
        if readUnavailable { return String(localized: "Check-ins unavailable") }
        if let record = record(on: day) {
            switch record.status {
            case .completed: return String(localized: "Check-in completed")
            case .skipped: return String(localized: "Skipped today")
            }
        }
        switch notificationStatus {
        case .scheduled(let next):
            return next.formatted(date: .abbreviated, time: .shortened)
        case .off: return String(localized: "Reminders off")
        case .denied, .notAuthorized: return String(localized: "No notification scheduled")
        case .unavailable: return String(localized: "Could not verify notification schedule")
        case .unknown: return String(localized: "Checking notification schedule…")
        }
    }

    private func commit(_ next: CheckInState) throws {
        guard !readUnavailable else { throw CheckInStorageError.unavailable }
        guard next != state else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        state = next
    }
}
