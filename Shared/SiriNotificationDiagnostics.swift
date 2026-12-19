import Foundation
import StoreKit
import UserNotifications

/// Only a verified sandbox transaction enables diagnostics on installed apps.
enum SiriDiagnosticGate {
    static func allows(
        verifiedSandbox: Bool, bundleMatches: Bool, debugBuild: Bool,
        simulator: Bool, arguments: [String]
    ) -> Bool {
        if debugBuild { return simulator && arguments.contains("--uitesting-siri-diagnostics") }
        return verifiedSandbox && bundleMatches
    }

    static func isAvailable() async -> Bool {
        #if DEBUG
        #if targetEnvironment(simulator)
        return allows(verifiedSandbox: false, bundleMatches: false, debugBuild: true,
                      simulator: true, arguments: ProcessInfo.processInfo.arguments)
        #else
        return false
        #endif
        #else
        do {
            guard case .verified(let transaction) = try await AppTransaction.shared else { return false }
            var bundleIDs = [Bundle.main.bundleIdentifier].compactMap { $0 }
            #if os(watchOS)
            // A bundled Watch app can receive the signed companion's app transaction.
            if let companion = Bundle.main.object(forInfoDictionaryKey: "WKCompanionAppBundleIdentifier") as? String {
                bundleIDs.append(companion)
            }
            #endif
            return allows(verifiedSandbox: transaction.environment == .sandbox,
                          bundleMatches: bundleIDs.contains(transaction.bundleID),
                          debugBuild: false, simulator: false, arguments: [])
        } catch {
            // Missing or unverifiable installation evidence must close the gate.
            return false
        }
        #endif
    }
}

enum SiriDiagnosticTarget: String, Codable, CaseIterable, Sendable, Hashable { case phone, watch }
enum SiriDiagnosticLevel: String, Codable, CaseIterable, Sendable, Hashable { case active, timeSensitive }
enum SiriDiagnosticDelay: Int, Codable, CaseIterable, Sendable, Hashable {
    case immediate = 0, tenSeconds = 10, twentySeconds = 20
}
enum SiriDiagnosticForeground: String, Codable, CaseIterable, Sendable, Hashable { case normal, soundOnly, hidden }

struct SiriDiagnosticOptions: Codable, Equatable, Sendable {
    var level: SiriDiagnosticLevel = .active
    var sound = true
    var delay: SiriDiagnosticDelay = .tenSeconds
    var foreground: SiriDiagnosticForeground = .normal
}

enum SiriDiagnosticSetting: String, Codable, Sendable {
    case enabled, disabled, notSupported, unknown, notDetermined

    static func notification(_ setting: UNNotificationSetting) -> Self {
        switch setting {
        case .enabled: .enabled
        case .disabled: .disabled
        case .notSupported: .notSupported
        @unknown default: .unknown
        }
    }

    #if !os(watchOS)
    static func alertStyle(_ style: UNAlertStyle) -> Self {
        switch style {
        case .none: .disabled
        case .banner, .alert: .enabled
        @unknown default: .unknown
        }
    }
    #endif

    static func authorization(_ status: UNAuthorizationStatus) -> Self {
        switch status {
        case .authorized, .provisional, .ephemeral: .enabled
        case .denied: .disabled
        case .notDetermined: .notDetermined
        @unknown default: .unknown
        }
    }
}

struct SiriDiagnosticSettings: Codable, Equatable, Sendable {
    var authorization: SiriDiagnosticSetting
    var announcement: SiriDiagnosticSetting
    var lockScreen: SiriDiagnosticSetting
    var notificationCenter: SiriDiagnosticSetting
    var alert: SiriDiagnosticSetting
    var sound: SiriDiagnosticSetting
    var timeSensitive: SiriDiagnosticSetting

    static func read(_ settings: UNNotificationSettings) -> Self {
        #if os(watchOS)
        let lockScreen: SiriDiagnosticSetting = .notSupported
        let alert = SiriDiagnosticSetting.notification(settings.alertSetting)
        #else
        let lockScreen = SiriDiagnosticSetting.notification(settings.lockScreenSetting)
        let alert = SiriDiagnosticSetting.alertStyle(settings.alertStyle)
        #endif
        return Self(
            authorization: .authorization(settings.authorizationStatus),
            announcement: .notification(settings.announcementSetting),
            lockScreen: lockScreen,
            notificationCenter: .notification(settings.notificationCenterSetting),
            alert: alert,
            sound: .notification(settings.soundSetting),
            timeSensitive: .notification(settings.timeSensitiveSetting)
        )
    }
}

enum SiriDiagnosticCommand: Codable, Sendable, Equatable {
    case settings
    case schedule(id: UUID, options: SiriDiagnosticOptions)
    case cancel(id: UUID)
    case clear
    case requestAuthorization
}

enum SiriDiagnosticError: String, Codable, Sendable {
    case unavailable, invalidRequest, busy, authorizationDenied, authorizationRequired
    case timeSensitiveDisabled, schedulingFailed, authorizationFailed
}

struct SiriDiagnosticReply: Codable, Equatable, Sendable {
    var settings: SiriDiagnosticSettings?
    var scheduledAt: Date?
    var error: SiriDiagnosticError?

    init(settings: SiriDiagnosticSettings? = nil, scheduledAt: Date? = nil, error: SiriDiagnosticError? = nil) {
        self.settings = settings
        self.scheduledAt = scheduledAt
        self.error = error
    }
}

/// Namespace and foreground metadata are separate from the regular notification inbox.
enum SiriDiagnosticNotification {
    static let prefix = "dune.siri-diagnostic."
    static let category = "DUNE_SIRI_DIAGNOSTIC"
    static let foregroundKey = "siriDiagnosticForeground"

    static func identifier(for id: UUID) -> String { prefix + id.uuidString.lowercased() }

    static func owns(_ identifier: String) -> Bool {
        guard identifier.hasPrefix(prefix) else { return false }
        return UUID(uuidString: String(identifier.dropFirst(prefix.count))) != nil
    }

    static func content(options: SiriDiagnosticOptions) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Running Split Test")
        content.body = String(localized: "3 km reached. Last kilometer: 5 minutes 12 seconds.")
        content.categoryIdentifier = category
        content.sound = options.sound ? .default : nil
        content.interruptionLevel = options.level == .timeSensitive ? .timeSensitive : .active
        content.userInfo = [foregroundKey: options.foreground.rawValue]
        return content
    }

    static func presentation(for content: UNNotificationContent) -> UNNotificationPresentationOptions {
        guard content.categoryIdentifier == category,
              let raw = content.userInfo[foregroundKey] as? String,
              let mode = SiriDiagnosticForeground(rawValue: raw) else { return [] }
        switch mode {
        case .normal: return content.sound == nil ? [.banner, .list] : [.banner, .list, .sound]
        case .soundOnly: return content.sound == nil ? [] : [.sound]
        case .hidden: return []
        }
    }
}

/// Small adapter boundary keeps OS notification objects out of service state tests.
@MainActor
protocol SiriDiagnosticNotificationCenter {
    func settings() async -> SiriDiagnosticSettings
    func pendingIdentifiers() async -> [String]
    func deliveredIdentifiers() async -> [String]
    func requestAuthorization() async throws -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePending(_ identifiers: [String])
    func removeDelivered(_ identifiers: [String])
}

@MainActor
private final class SystemSiriDiagnosticNotificationCenter: SiriDiagnosticNotificationCenter {
    private let center = UNUserNotificationCenter.current()

    func settings() async -> SiriDiagnosticSettings {
        SiriDiagnosticSettings.read(await center.notificationSettings())
    }
    func pendingIdentifiers() async -> [String] {
        await center.pendingNotificationRequests().map(\.identifier)
    }
    func deliveredIdentifiers() async -> [String] {
        await center.deliveredNotifications().map(\.request.identifier)
    }
    func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound])
    }
    func add(_ request: UNNotificationRequest) async throws { try await center.add(request) }
    func removePending(_ identifiers: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
    }
    func removeDelivered(_ identifiers: [String]) {
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }
}

@MainActor
final class SiriDiagnosticNotificationService {
    static let shared = SiriDiagnosticNotificationService()
    nonisolated static let messageKey = "siriDiagnosticCommand"
    nonisolated static let replyKey = "siriDiagnosticReply"

    private let center: any SiriDiagnosticNotificationCenter
    private let gate: @MainActor () async -> Bool
    private var handlingCommand = false
    // Bound duplicate protection also covers an immediate request already delivered/dismissed.
    private var acceptedIDs: [UUID] = []

    init(
        center: (any SiriDiagnosticNotificationCenter)? = nil,
        gate: @escaping @MainActor () async -> Bool = { await SiriDiagnosticGate.isAvailable() }
    ) {
        self.center = center ?? SystemSiriDiagnosticNotificationCenter()
        self.gate = gate
    }

    func handle(_ command: SiriDiagnosticCommand) async -> SiriDiagnosticReply {
        guard !handlingCommand else { return SiriDiagnosticReply(error: .busy) }
        handlingCommand = true
        let result: SiriDiagnosticReply
        if await gate() {
            result = await execute(command)
        } else {
            result = SiriDiagnosticReply(error: .unavailable)
        }
        handlingCommand = false
        return result
    }

    private func execute(_ command: SiriDiagnosticCommand) async -> SiriDiagnosticReply {
        switch command {
        case .settings:
            return SiriDiagnosticReply(settings: await settings())
        case .requestAuthorization:
            do {
                let granted = try await center.requestAuthorization()
                return SiriDiagnosticReply(settings: await settings(), error: granted ? nil : .authorizationDenied)
            } catch {
                return SiriDiagnosticReply(settings: await settings(), error: .authorizationFailed)
            }
        case .schedule(let id, let options):
            return await schedule(id: id, options: options)
        case .cancel(let id):
            center.removePending([SiriDiagnosticNotification.identifier(for: id)])
            return SiriDiagnosticReply(settings: await settings())
        case .clear:
            let pending = await center.pendingIdentifiers().filter(SiriDiagnosticNotification.owns)
            center.removePending(pending)
            let delivered = await center.deliveredIdentifiers().filter(SiriDiagnosticNotification.owns)
            // Include pending IDs even if delivery races the cancellation or its readback.
            center.removeDelivered(Array(Set(pending + delivered)))
            return SiriDiagnosticReply(settings: await settings())
        }
    }

    private func settings() async -> SiriDiagnosticSettings {
        await center.settings()
    }

    private func schedule(id: UUID, options: SiriDiagnosticOptions) async -> SiriDiagnosticReply {
        let current = await settings()
        guard current.authorization == .enabled else {
            return SiriDiagnosticReply(settings: current, error: current.authorization == .notDetermined ? .authorizationRequired : .authorizationDenied)
        }
        guard options.level != .timeSensitive || current.timeSensitive == .enabled else {
            return SiriDiagnosticReply(settings: current, error: .timeSensitiveDisabled)
        }
        let pending = await center.pendingIdentifiers()
        let delivered = await center.deliveredIdentifiers()
        guard !acceptedIDs.contains(id),
              !pending.contains(where: SiriDiagnosticNotification.owns),
              !delivered.contains(SiriDiagnosticNotification.identifier(for: id)) else {
            return SiriDiagnosticReply(settings: current, error: .busy)
        }
        let trigger: UNTimeIntervalNotificationTrigger? = options.delay == .immediate ? nil :
            UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(options.delay.rawValue), repeats: false)
        let scheduledAt = Date().addingTimeInterval(TimeInterval(options.delay.rawValue))
        let request = UNNotificationRequest(
            identifier: SiriDiagnosticNotification.identifier(for: id),
            content: SiriDiagnosticNotification.content(options: options), trigger: trigger
        )
        do {
            try await center.add(request)
            acceptedIDs.append(id)
            acceptedIDs = Array(acceptedIDs.suffix(100))
            return SiriDiagnosticReply(settings: current, scheduledAt: scheduledAt)
        } catch {
            return SiriDiagnosticReply(settings: current, error: .schedulingFailed)
        }
    }
}
