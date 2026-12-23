import Foundation

/// Immutable display-ready facts for a compact alert thumbnail. The value and
/// label are stored with the notification, not queried again when it is opened.
struct NotificationPreviewMetric: Codable, Equatable, Sendable {
    static let userInfoKey = "notificationPreviewMetric"
    let value: String
    let label: String

    var isValid: Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.count <= 48
            && !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && label.count <= 100
    }

    func encoded() -> String? {
        guard isValid, let data = try? JSONEncoder().encode(self), data.count <= 2_048 else { return nil }
        return data.base64EncodedString()
    }

    static func decode(_ userInfo: [AnyHashable: Any]) -> Self? {
        guard let string = userInfo[userInfoKey] as? String, string.utf8.count <= 2_732,
              let data = Data(base64Encoded: string),
              let metric = try? JSONDecoder().decode(Self.self, from: data), metric.isValid else { return nil }
        return metric
    }
}
