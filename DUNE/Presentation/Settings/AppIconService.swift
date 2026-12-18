import Observation
import UIKit

/// Serializes system icon requests while retaining the latest selected style.
@MainActor
@Observable
final class AppIconService {
    static let shared = AppIconService()

    private(set) var isUpdating = false
    private(set) var lastError: String?
    private(set) var appliedStyle: AppIconStyle?
    private var pendingStyle: AppIconStyle?

    func synchronize(_ style: AppIconStyle) async {
        pendingStyle = style
        guard !isUpdating else { return }
        let application = UIApplication.shared
        guard application.supportsAlternateIcons else {
            lastError = String(localized: "App icon changes are unavailable on this device.")
            return
        }
        guard application.applicationState == .active else { return }

        isUpdating = true
        defer { isUpdating = false }
        while let next = pendingStyle {
            guard application.applicationState == .active else { return }
            pendingStyle = nil
            let name = next.alternateIconName
            if application.alternateIconName == name {
                appliedStyle = next
                lastError = nil
                continue
            }
            do {
                try await application.setAlternateIconName(name)
                appliedStyle = next
                lastError = nil
            } catch {
                lastError = String(localized: "Couldn't update the Home Screen icon. Try again.")
                AppLogger.ui.error("App icon update failed: \(error.localizedDescription)")
            }
        }
    }
}
