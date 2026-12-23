import Foundation
import UserNotifications

struct NotificationNavigationRequest: Sendable, Equatable {
    let itemID: String
    let route: NotificationRoute
}

/// Shared facade for notification history persistence + app navigation requests.
final class NotificationInboxManager: @unchecked Sendable {
    static let shared = NotificationInboxManager()

    static let inboxDidChangeNotification = Notification.Name("NotificationInboxManager.inboxDidChange")
    static let routeRequestedNotification = Notification.Name("NotificationInboxManager.routeRequested")

    private enum UserInfoKeys {
        static let itemID = "notificationItemID"
        static let routeKind = "notificationRouteKind"
        static let workoutID = "notificationWorkoutID"
        static let trendMetric = "notificationTrendMetric"
        static let trendDate = "notificationTrendDate"
        static let insightType = "notificationInsightType"
    }

    private let store: NotificationInboxStore
    private let badgeUpdater: @Sendable (Int) -> Void // Set once at init, never mutated
    private let queue = DispatchQueue(label: "com.dune.notification-inbox-manager")
    private var pendingNavigationRequest: NotificationNavigationRequest?

    init(
        store: NotificationInboxStore = .shared,
        badgeUpdater: @escaping @Sendable (Int) -> Void = { count in
            UNUserNotificationCenter.current().setBadgeCount(count) { error in
                if let error {
                    AppLogger.notification.error("[NotificationInboxManager] Failed to sync badge count: \(error.localizedDescription)")
                }
            }
        }
    ) {
        self.store = store
        self.badgeUpdater = badgeUpdater
    }

    func items() -> [NotificationInboxItem] {
        store.items()
    }

    func item(withID id: String) -> NotificationInboxItem? {
        store.item(withID: id)
    }

    func unreadCount() -> Int {
        store.unreadCount()
    }

    /// The app may become active before the delivered list has been reconciled.
    /// Do not clear the system list here or we could lose an unopened digest.
    func syncBadge() {
        badgeUpdater(store.unreadCount())
    }

    @MainActor
    func reconcileDeliveredDigests() async {
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications()
        for notification in delivered where DailyDigestScheduler.owns(notification.request.identifier) {
            _ = payloadForDelivery(notification)
        }
        if store.unreadCount() == 0, !delivered.isEmpty {
            // An alert arriving while the snapshot was being fetched is not part of this cleanup.
            center.removeDeliveredNotifications(withIdentifiers: delivered.map { $0.request.identifier })
        }
    }

    func payloadForDelivery(_ notification: UNNotification) -> NotificationResponsePayload {
        let request = notification.request
        return retainDeliveredDigest(
            requestIdentifier: request.identifier,
            payload: NotificationResponsePayload(userInfo: request.content.userInfo, title: request.content.title,
                                                 body: request.content.body, date: notification.date)
        )
    }

    func retainDeliveredDigest(
        requestIdentifier: String, payload: NotificationResponsePayload
    ) -> NotificationResponsePayload {
        guard DailyDigestScheduler.owns(requestIdentifier), payload.itemID == nil,
              payload.insightType == HealthInsight.InsightType.dailyDigest.rawValue,
              let date = payload.date, (0...32_503_680_000).contains(date.timeIntervalSince1970),
              let title = payload.title, let body = payload.body else { return payload }
        // Repeating requests reuse their identifier. The actual delivery instant
        // distinguishes occurrences and remains stable after time zone changes.
        let id = "\(requestIdentifier).delivered.\(Int64(date.timeIntervalSince1970))"
        let item = NotificationInboxItem(
            id: id, insightType: .dailyDigest, title: title, body: body, createdAt: date,
            isRead: false, openedAt: nil, route: .dailyDigest, source: .localNotification,
            previewMetric: payload.previewMetric
        )
        if store.insertDeliveredDigest(item) {
            postInboxDidChange()
        }
        // Deleted items still route on tap without recreating history.
        return payload.referencingInboxItem(id)
    }

    @discardableResult
    func recordSentInsight(_ insight: HealthInsight) -> NotificationInboxItem {
        let item = store.append(insight: insight)
        postInboxDidChange()
        return item
    }

    func markRead(id: String) {
        _ = store.markRead(id: id)
        postInboxDidChange()
    }

    func markUnread(id: String) {
        _ = store.markUnread(id: id)
        postInboxDidChange()
    }

    func markAllRead() {
        store.markAllRead()
        postInboxDidChange()
    }

    @discardableResult
    func delete(id: String) -> NotificationInboxItem? {
        let removed = store.delete(id: id)
        if removed != nil {
            postInboxDidChange()
        }
        return removed
    }

    func deleteAll() {
        store.deleteAll()
        postInboxDidChange()
    }

    @discardableResult
    func open(itemID: String) -> NotificationInboxItem? {
        guard let existing = store.item(withID: itemID) else { return nil }
        _ = store.markRead(id: itemID)
        postInboxDidChange()

        guard let route = resolvedRoute(for: existing) else { return existing }
        emitNavigationRequest(.init(itemID: itemID, route: route))
        return existing
    }

    /// Marks the item as read and returns it without emitting a navigation request.
    /// Use this when the caller handles navigation locally (e.g., NotificationHubView push).
    @discardableResult
    func openLocally(itemID: String) -> NotificationInboxItem? {
        guard let existing = store.item(withID: itemID) else { return nil }
        _ = store.markRead(id: itemID)
        postInboxDidChange()
        return existing
    }

    func handleNotificationResponse(
        userInfo: [AnyHashable: Any],
        fallbackTitle: String? = nil,
        fallbackBody: String? = nil,
        fallbackDate: Date = Date()
    ) {
        let itemID = userInfo[UserInfoKeys.itemID] as? String
        let routeKind = userInfo[UserInfoKeys.routeKind] as? String
        let insightTypeRaw = userInfo[UserInfoKeys.insightType] as? String
        AppLogger.notification.info("[InboxManager] handleNotificationResponse: itemID=\(itemID ?? "nil"), routeKind=\(routeKind ?? "nil"), insightType=\(insightTypeRaw ?? "nil"), hasFallbackTitle=\(fallbackTitle != nil)")

        if let itemID {
            let openedItem = open(itemID: itemID)
            if let openedItem, resolvedRoute(for: openedItem) != nil {
                AppLogger.notification.debug("[InboxManager] Routed via resolvedRoute for itemID=\(itemID)")
                return
            }
            if let route = responseRoute(userInfo: userInfo) {
                AppLogger.notification.debug("[InboxManager] Routing via parseRoute: \(route.destination.rawValue)")
                emitNavigationRequest(.init(itemID: itemID, route: route))
                return
            }
            // Non-routed notification (sleep, HRV, etc.) — navigate to hub
            AppLogger.notification.debug("[InboxManager] No route found, falling back to notificationHub")
            emitNavigationRequest(.init(itemID: itemID, route: .notificationHub))
            return
        }

        if let route = responseRoute(userInfo: userInfo), route.destination == .competition {
            emitNavigationRequest(.init(itemID: UUID().uuidString, route: route))
            return
        }

        if let fallbackTitle,
           let fallbackBody,
           let insightTypeRaw,
           let insightType = HealthInsight.InsightType(rawValue: insightTypeRaw) {
            let route = responseRoute(userInfo: userInfo)
            AppLogger.notification.debug("[InboxManager] Fallback path: creating insight type=\(insightType.rawValue), route=\(route?.destination.rawValue ?? "nil")")
            let insight = HealthInsight(
                type: insightType,
                title: fallbackTitle,
                body: fallbackBody,
                severity: .informational,
                date: fallbackDate,
                route: route,
                celebration: CelebrationSnapshot.decode(userInfo: userInfo),
                previewMetric: NotificationPreviewMetric.decode(userInfo)
            )
            let item = recordSentInsight(insight)
            _ = open(itemID: item.id)
            if resolvedRoute(for: item) == nil {
                emitNavigationRequest(.init(itemID: item.id, route: .notificationHub))
            }
            return
        }

        guard let route = responseRoute(userInfo: userInfo) else {
            AppLogger.notification.warning("[InboxManager] No itemID, no fallback, no route — notification dropped")
            return
        }
        AppLogger.notification.debug("[InboxManager] Route-only path: \(route.destination.rawValue)")
        let request = NotificationNavigationRequest(
            itemID: UUID().uuidString,
            route: route
        )
        emitNavigationRequest(request)
    }

    func notificationUserInfo(for item: NotificationInboxItem) -> [AnyHashable: Any] {
        var userInfo: [AnyHashable: Any] = [
            UserInfoKeys.itemID: item.id,
            UserInfoKeys.insightType: item.insightType.rawValue
        ]
        if let data = item.celebration?.encoded() {
            userInfo[CelebrationSnapshot.userInfoKey] = data.base64EncodedString()
        }
        if let metric = item.previewMetric?.encoded() {
            userInfo[NotificationPreviewMetric.userInfoKey] = metric
        }
        guard let route = item.route else { return userInfo }

        switch route.destination {
        case .workoutDetail:
            userInfo[UserInfoKeys.routeKind] = route.destination.rawValue
            if let workoutID = route.workoutID, !workoutID.isEmpty {
                userInfo[UserInfoKeys.workoutID] = workoutID
            }
        case .activityPersonalRecords:
            userInfo[UserInfoKeys.routeKind] = route.destination.rawValue
        case .competition:
            userInfo[UserInfoKeys.routeKind] = route.destination.rawValue
        case .notificationHub:
            break // Hub route is resolved at navigation time; no payload needed in userInfo
        case .sleepDetail:
            userInfo[UserInfoKeys.routeKind] = route.destination.rawValue
        case .postureAssessment:
            userInfo[UserInfoKeys.routeKind] = route.destination.rawValue
        case .healthTrend:
            userInfo[UserInfoKeys.routeKind] = route.destination.rawValue
            userInfo[UserInfoKeys.trendMetric] = route.trendMetric?.rawValue
            userInfo[UserInfoKeys.trendDate] = route.trendReferenceDate?.timeIntervalSince1970
        case .dailyDigest, .lifeChecklist, .checkIn:
            userInfo[UserInfoKeys.routeKind] = route.destination.rawValue
        }
        return userInfo
    }

    func requestNavigation(itemID: String, route: NotificationRoute) {
        emitNavigationRequest(.init(itemID: itemID, route: route))
    }

    func consumePendingNavigationRequest() -> NotificationNavigationRequest? {
        queue.sync {
            defer { pendingNavigationRequest = nil }
            return pendingNavigationRequest
        }
    }

    @discardableResult
    func consumePendingNavigationRequest(ifMatching request: NotificationNavigationRequest) -> Bool {
        queue.sync {
            guard pendingNavigationRequest == request else { return false }
            pendingNavigationRequest = nil
            return true
        }
    }

    static func navigationRequest(from notification: Notification) -> NotificationNavigationRequest? {
        notification.object as? NotificationNavigationRequest
    }

    private func emitNavigationRequest(_ request: NotificationNavigationRequest) {
        AppLogger.notification.info("[InboxManager] emitNavigationRequest: itemID=\(request.itemID), route=\(request.route.destination.rawValue)")
        queue.sync {
            pendingNavigationRequest = request
        }
        // Use DispatchQueue.main.async instead of Task { @MainActor in } to ensure
        // deterministic delivery via the run loop. Swift concurrency Task scheduling
        // introduced non-deterministic delays that caused .onReceive to miss notifications.
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.routeRequestedNotification, object: request)
        }
    }

    private func postInboxDidChange() {
        let unreadCount = store.unreadCount()
        let badgeUpdater = self.badgeUpdater
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: Self.inboxDidChangeNotification, object: nil)
            badgeUpdater(unreadCount)
        }
    }

    private func parseRoute(userInfo: [AnyHashable: Any]) -> NotificationRoute? {
        guard let rawKind = userInfo[UserInfoKeys.routeKind] as? String,
              let destination = NotificationRoute.Destination(rawValue: rawKind) else {
            return nil
        }

        switch destination {
        case .workoutDetail:
            guard let workoutID = userInfo[UserInfoKeys.workoutID] as? String,
                  !workoutID.isEmpty else {
                return nil
            }
            return .workoutDetail(workoutID: workoutID)
        case .activityPersonalRecords:
            return .activityPersonalRecords
        case .competition:
            return .competition
        case .notificationHub:
            return .notificationHub
        case .sleepDetail:
            return .sleepDetail
        case .postureAssessment:
            return .postureAssessment
        case .dailyDigest:
            return .dailyDigest
        case .healthTrend:
            guard let raw = userInfo[UserInfoKeys.trendMetric] as? String,
                  let metric = HealthTrendMetric(rawValue: raw),
                  let timestamp = userInfo[UserInfoKeys.trendDate] as? Double, timestamp.isFinite else { return nil }
            return .healthTrend(metric: metric, referenceDate: Date(timeIntervalSince1970: timestamp))
        case .lifeChecklist:
            return .lifeChecklist
        case .checkIn:
            return .checkIn
        }
    }

    private func responseRoute(userInfo: [AnyHashable: Any]) -> NotificationRoute? {
        if let rawType = userInfo[UserInfoKeys.insightType] as? String,
           let type = HealthInsight.InsightType(rawValue: rawType) {
            switch type {
            case .dailyDigest:
                return .dailyDigest
            case .lifeChecklistReminder:
                return .lifeChecklist
            default:
                break
            }
        }
        return parseRoute(userInfo: userInfo)
    }

    func resolvedRoute(for item: NotificationInboxItem) -> NotificationRoute? {
        switch item.insightType {
        case .dailyDigest:
            return .dailyDigest
        case .lifeChecklistReminder:
            return .lifeChecklist
        default:
            break
        }
        guard let route = item.route else {
            if item.insightType == .workoutPR { return .activityPersonalRecords }
            if item.insightType == .postureReminder { return .postureAssessment }
            return nil
        }

        guard item.insightType == .workoutPR else {
            return route
        }

        if route.destination == .workoutDetail, isLikelyLevelUpNotification(item.title) {
            return .activityPersonalRecords
        }

        return route
    }

    private func isLikelyLevelUpNotification(_ title: String) -> Bool {
        let normalized = normalizeRouteToken(title)
        return normalized.contains("levelup") || normalized.contains("레벨업")
    }

    private func normalizeRouteToken(_ value: String) -> String {
        value
            .lowercased()
            .replacingOccurrences(of: #"[[:space:][:punct:]]+"#, with: "", options: .regularExpression)
    }
}
