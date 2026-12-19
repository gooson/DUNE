import Foundation
import Testing
import UserNotifications
@testable import DUNE

@Suite("SiriNotificationDiagnostics")
struct SiriNotificationDiagnosticsTests {
    @Test("Release requires verified sandbox and matching app identity")
    func releaseGate() {
        for sandbox in [true, false] {
            for matches in [true, false] {
                #expect(SiriDiagnosticGate.allows(
                    verifiedSandbox: sandbox, bundleMatches: matches, debugBuild: false,
                    simulator: true, arguments: ["--uitesting-siri-diagnostics"]
                ) == (sandbox && matches))
            }
        }
    }

    @Test("Debug only allows an explicitly requested simulator fixture")
    func debugGate() {
        #expect(!SiriDiagnosticGate.allows(verifiedSandbox: true, bundleMatches: true,
                                         debugBuild: true, simulator: true, arguments: []))
        #expect(!SiriDiagnosticGate.allows(verifiedSandbox: true, bundleMatches: true,
                                         debugBuild: true, simulator: false,
                                         arguments: ["--uitesting-siri-diagnostics"]))
        #expect(SiriDiagnosticGate.allows(verifiedSandbox: false, bundleMatches: false,
                                        debugBuild: true, simulator: true,
                                        arguments: ["--uitesting-siri-diagnostics"]))
    }

    @Test("Cleanup owns only valid diagnostic UUID identifiers")
    func identifiers() {
        let id = UUID()
        #expect(SiriDiagnosticNotification.identifier(for: id) == SiriDiagnosticNotification.identifier(for: id))
        #expect(SiriDiagnosticNotification.owns(SiriDiagnosticNotification.identifier(for: id)))
        #expect(!SiriDiagnosticNotification.owns("workout." + id.uuidString))
        #expect(!SiriDiagnosticNotification.owns(SiriDiagnosticNotification.prefix + "invalid"))
        #expect(!SiriDiagnosticNotification.owns(SiriDiagnosticNotification.prefix))
    }

    @Test("Options become synthetic notification content and isolated foreground behavior")
    func content() {
        var options = SiriDiagnosticOptions()
        let normal = SiriDiagnosticNotification.content(options: options)
        #expect(normal.interruptionLevel == .active)
        #expect(normal.sound != nil)
        #expect(normal.categoryIdentifier == SiriDiagnosticNotification.category)
        #expect(normal.userInfo.count == 1)
        #expect(SiriDiagnosticNotification.presentation(for: normal) == [.banner, .list, .sound])
        options.level = .timeSensitive
        options.foreground = .soundOnly
        let soundOnly = SiriDiagnosticNotification.content(options: options)
        #expect(soundOnly.interruptionLevel == .timeSensitive)
        #expect(SiriDiagnosticNotification.presentation(for: soundOnly) == [.sound])
        options.sound = false
        #expect(SiriDiagnosticNotification.presentation(for: SiriDiagnosticNotification.content(options: options)).isEmpty)
        options.foreground = .normal
        #expect(SiriDiagnosticNotification.presentation(for: SiriDiagnosticNotification.content(options: options)) == [.banner, .list])
        options.foreground = .hidden
        options.sound = true
        #expect(SiriDiagnosticNotification.presentation(for: SiriDiagnosticNotification.content(options: options)).isEmpty)
        #expect(SiriDiagnosticNotification.presentation(for: UNMutableNotificationContent()).isEmpty)
    }

    @Test("Settings preserve denied, not determined and unsupported distinctions")
    func settingMappings() {
        #expect(SiriDiagnosticSetting.alertStyle(.none) == .disabled)
        #expect(SiriDiagnosticSetting.alertStyle(.banner) == .enabled)
        #expect(SiriDiagnosticSetting.alertStyle(.alert) == .enabled)
        #expect(SiriDiagnosticSetting.authorization(.notDetermined) == .notDetermined)
        #expect(SiriDiagnosticSetting.authorization(.denied) == .disabled)
        #expect(SiriDiagnosticSetting.authorization(.authorized) == .enabled)
        #expect(SiriDiagnosticSetting.authorization(.provisional) == .enabled)
        #expect(SiriDiagnosticSetting.notification(.notSupported) == .notSupported)
        #expect(SiriDiagnosticSetting.notification(.disabled) == .disabled)
        #expect(SiriDiagnosticSetting.notification(.enabled) == .enabled)
    }

    @Test("Commands and replies round trip through the Watch wire contract")
    func wireContract() throws {
        let commands: [SiriDiagnosticCommand] = [.settings, .requestAuthorization, .clear,
            .cancel(id: UUID()), .schedule(id: UUID(), options: SiriDiagnosticOptions())]
        for command in commands {
            let encoded = try JSONEncoder().encode(command)
            #expect(try JSONDecoder().decode(SiriDiagnosticCommand.self, from: encoded) == command)
        }
        let reply = SiriDiagnosticReply(scheduledAt: Date(timeIntervalSince1970: 100), error: .busy)
        #expect(try JSONDecoder().decode(SiriDiagnosticReply.self, from: JSONEncoder().encode(reply)) == reply)
        let fallback = Data(#"{"error":"invalidRequest"}"#.utf8)
        #expect(try JSONDecoder().decode(SiriDiagnosticReply.self, from: fallback).error == .invalidRequest)
        #expect(throws: (any Error).self) {
            try JSONDecoder().decode(SiriDiagnosticOptions.self,
                                     from: Data(#"{"level":"active","sound":true,"delay":999,"foreground":"normal"}"#.utf8))
        }
    }
}

// MARK: - Service Integration

@Suite("SiriDiagnosticNotificationService")
@MainActor
struct SiriDiagnosticNotificationServiceTests {
    @Test("Unavailable installations never touch notification APIs")
    func unavailable() async {
        let center = DiagnosticCenterStub()
        let service = SiriDiagnosticNotificationService(center: center, gate: { false })
        #expect(await service.handle(.clear).error == .unavailable)
        #expect(center.events.isEmpty)
    }

    @Test("Permission failures do not schedule a notification")
    func permissionDenied() async {
        let center = DiagnosticCenterStub()
        let service = SiriDiagnosticNotificationService(center: center, gate: { true })
        center.current.authorization = .disabled
        let denied = await service.handle(.schedule(id: UUID(), options: .init()))
        #expect(denied.error == .authorizationDenied)
        #expect(denied.settings?.authorization == .disabled)
        center.current.authorization = .notDetermined
        #expect(await service.handle(.schedule(id: UUID(), options: .init())).error == .authorizationRequired)
        #expect(center.added.isEmpty)
    }

    @Test("Time Sensitive setting is required only for the elevated level")
    func timeSensitiveDenied() async {
        let center = DiagnosticCenterStub()
        center.current.timeSensitive = .disabled
        let service = SiriDiagnosticNotificationService(center: center, gate: { true })
        let denied = await service.handle(.schedule(id: UUID(), options: .init(level: .timeSensitive)))
        #expect(denied.error == .timeSensitiveDisabled)
        #expect(center.added.isEmpty)
        #expect(await service.handle(.schedule(id: UUID(), options: .init())).scheduledAt != nil)
    }

    @Test("Pending tests and repeated IDs are rejected without affecting normal notifications")
    func pendingAndDuplicate() async {
        let center = DiagnosticCenterStub()
        let service = SiriDiagnosticNotificationService(center: center, gate: { true })
        let id = UUID()
        center.pending = [SiriDiagnosticNotification.identifier(for: UUID())]
        #expect(await service.handle(.schedule(id: id, options: .init())).error == .busy)
        #expect(center.added.isEmpty)
        center.pending = ["ordinary-notification"]
        #expect(await service.handle(.schedule(id: id, options: .init())).scheduledAt != nil)
        center.pending = [] // The immediate notification may already have disappeared.
        #expect(await service.handle(.schedule(id: id, options: .init())).error == .busy)
        #expect(center.added.count == 1)
        let deliveredID = UUID()
        center.delivered = [SiriDiagnosticNotification.identifier(for: deliveredID)]
        #expect(await service.handle(.schedule(id: deliveredID, options: .init())).error == .busy)
    }

    @Test("Reentrant calls return busy while the original command completes")
    func concurrentCommand() async {
        let center = DiagnosticCenterStub()
        let service = SiriDiagnosticNotificationService(center: center, gate: { true })
        center.onSettings = {
            #expect(await service.handle(.clear).error == .busy)
        }
        let result = await service.handle(.settings)
        #expect(result.error == nil)
        #expect(result.settings != nil)
        #expect(!center.events.contains("removePending"))
    }

    @Test("Add failures return no scheduled time and allow retrying the same ID")
    func addFailure() async {
        let center = DiagnosticCenterStub()
        let service = SiriDiagnosticNotificationService(center: center, gate: { true })
        let id = UUID()
        center.failAdd = true
        let failed = await service.handle(.schedule(id: id, options: .init()))
        #expect(failed.error == .schedulingFailed)
        #expect(failed.scheduledAt == nil)
        center.failAdd = false
        #expect(await service.handle(.schedule(id: id, options: .init())).scheduledAt != nil)
    }

    @Test("Cancel removes only the named pending request")
    func scopedCancel() async {
        let center = DiagnosticCenterStub()
        let id = UUID()
        let identifier = SiriDiagnosticNotification.identifier(for: id)
        let other = SiriDiagnosticNotification.identifier(for: UUID())
        center.pending = [identifier, other, "ordinary"]
        center.delivered = [identifier, "ordinary"]
        let service = SiriDiagnosticNotificationService(center: center, gate: { true })
        #expect(await service.handle(.cancel(id: id)).error == nil)
        #expect(center.pending == [other, "ordinary"])
        #expect(center.delivered == [identifier, "ordinary"])
    }

    @Test("Clear preserves normal alerts and covers delivery racing cancellation")
    func clearRace() async {
        let center = DiagnosticCenterStub()
        let pending = SiriDiagnosticNotification.identifier(for: UUID())
        let delivered = SiriDiagnosticNotification.identifier(for: UUID())
        center.pending = [pending, "ordinary-pending"]
        center.delivered = [delivered, "ordinary-delivered"]
        // Simulate delivery immediately after the delivered snapshot was returned.
        center.deliverAfterSnapshot = pending
        let service = SiriDiagnosticNotificationService(center: center, gate: { true })
        #expect(await service.handle(.clear).error == nil)
        #expect(center.pending == ["ordinary-pending"])
        #expect(center.delivered == ["ordinary-delivered"])
        #expect(Set(center.removedDelivered) == Set([pending, delivered]))
        #expect(center.events == ["pending", "removePending", "delivered", "removeDelivered", "settings"])
    }
}

@MainActor
private final class DiagnosticCenterStub: SiriDiagnosticNotificationCenter {
    enum Failure: Error { case expected }
    var current = SiriDiagnosticSettings(authorization: .enabled, announcement: .enabled,
                                        lockScreen: .enabled, notificationCenter: .enabled,
                                        alert: .enabled, sound: .enabled, timeSensitive: .enabled)
    var pending: [String] = []
    var delivered: [String] = []
    var added: [UNNotificationRequest] = []
    var events: [String] = []
    var removedDelivered: [String] = []
    var failAdd = false
    var deliverAfterSnapshot: String?
    var onSettings: (@MainActor () async -> Void)?

    func settings() async -> SiriDiagnosticSettings {
        events.append("settings")
        if let action = onSettings {
            onSettings = nil
            await action()
        }
        return current
    }
    func pendingIdentifiers() async -> [String] {
        events.append("pending")
        return pending
    }
    func deliveredIdentifiers() async -> [String] {
        events.append("delivered")
        let snapshot = delivered
        if let identifier = deliverAfterSnapshot {
            delivered.append(identifier)
            deliverAfterSnapshot = nil
        }
        return snapshot
    }
    func requestAuthorization() async throws -> Bool { current.authorization == .enabled }
    func add(_ request: UNNotificationRequest) async throws {
        if failAdd { throw Failure.expected }
        added.append(request)
        pending.append(request.identifier)
    }
    func removePending(_ identifiers: [String]) {
        events.append("removePending")
        pending.removeAll { identifiers.contains($0) }
    }
    func removeDelivered(_ identifiers: [String]) {
        events.append("removeDelivered")
        removedDelivered = identifiers
        delivered.removeAll { identifiers.contains($0) }
    }
}
