import Foundation

/// Persists alert history and read state in UserDefaults.
/// Serializes in-memory updates separately from persistence to avoid calling
/// UserDefaults observers while holding the queue used by UI reads.
final class NotificationInboxStore: @unchecked Sendable {
    static let shared = NotificationInboxStore()

    private enum Keys {
        static let inbox = (Bundle.main.bundleIdentifier ?? "com.dailve") + ".notificationInbox.items"
        static let deletedDigests = inbox + ".deletedDigests"
        static let clearedAt = inbox + ".clearedAt"
    }

    private let defaults: UserDefaults
    private let queue: DispatchQueue
    private let encoder = JSONEncoder()
    private let persistenceQueue: DispatchQueue
    private var cachedItems: [NotificationInboxItem]
    private var deletedDigests: [String]
    private var clearedAt: Date

    init(
        defaults: UserDefaults = .standard,
        queue: DispatchQueue = DispatchQueue(label: "com.dune.notification-inbox-store"),
        persistenceQueue: DispatchQueue = DispatchQueue(label: "com.dune.notification-inbox-persistence")
    ) {
        self.defaults = defaults
        self.queue = queue
        self.persistenceQueue = persistenceQueue
        deletedDigests = defaults.stringArray(forKey: Keys.deletedDigests) ?? []
        clearedAt = defaults.object(forKey: Keys.clearedAt) as? Date ?? .distantPast
        if let data = defaults.data(forKey: Keys.inbox),
           let items = try? JSONDecoder().decode([NotificationInboxItem].self, from: data) {
            cachedItems = items
        } else {
            cachedItems = []
        }
    }

    func items() -> [NotificationInboxItem] {
        queue.sync {
            loadItemsLocked().sorted { $0.createdAt > $1.createdAt }
        }
    }

    func unreadCount() -> Int {
        queue.sync {
            loadItemsLocked().filter { !$0.isRead }.count
        }
    }

    @discardableResult
    func append(
        insight: HealthInsight,
        source: NotificationInboxItem.Source = .localNotification
    ) -> NotificationInboxItem {
        queue.sync {
            var items = loadItemsLocked()
            let item = NotificationInboxItem(
                id: UUID().uuidString,
                insightType: insight.type,
                title: insight.title,
                body: insight.body,
                createdAt: insight.date,
                isRead: false,
                openedAt: nil,
                route: insight.route,
                source: source,
                celebration: insight.celebration,
                previewMetric: insight.previewMetric
            )
            items.append(item)
            saveItemsLocked(items)
            return item
        }
    }

    func item(withID id: String) -> NotificationInboxItem? {
        queue.sync {
            loadItemsLocked().first { $0.id == id }
        }
    }

    /// Foreground delivery, startup reconciliation and a tap may race. Preserve the
    /// first delivered snapshot as well as the user's subsequent read/delete actions.
    func insertDeliveredDigest(_ item: NotificationInboxItem) -> Bool {
        queue.sync {
            guard item.insightType == .dailyDigest, item.createdAt > clearedAt,
                  !deletedDigests.contains(item.id),
                  !cachedItems.contains(where: { $0.id == item.id }) else { return false }
            saveItemsLocked(cachedItems + [item])
            return true
        }
    }

    @discardableResult
    func markRead(id: String, openedAt: Date = Date()) -> NotificationInboxItem? {
        queue.sync {
            var items = loadItemsLocked()
            guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
            guard !items[index].isRead else { return items[index] }
            items[index].isRead = true
            items[index].openedAt = openedAt
            let updated = items[index]
            saveItemsLocked(items)
            return updated
        }
    }

    @discardableResult
    func markUnread(id: String) -> NotificationInboxItem? {
        queue.sync {
            var items = loadItemsLocked()
            guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
            guard items[index].isRead else { return items[index] }
            items[index].isRead = false
            items[index].openedAt = nil
            let updated = items[index]
            saveItemsLocked(items)
            return updated
        }
    }

    func markAllRead(openedAt: Date = Date()) {
        queue.sync {
            var items = loadItemsLocked()
            var didChange = false
            for index in items.indices where !items[index].isRead {
                items[index].isRead = true
                items[index].openedAt = openedAt
                didChange = true
            }
            if didChange {
                saveItemsLocked(items)
            }
        }
    }

    @discardableResult
    func delete(id: String) -> NotificationInboxItem? {
        queue.sync {
            var items = loadItemsLocked()
            guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
            let removed = items.remove(at: index)
            if removed.insightType == .dailyDigest {
                // Keep only identifiers, never deleted titles, health values or images.
                deletedDigests = Array((deletedDigests + [id]).suffix(128))
                let deleted = deletedDigests
                persistenceQueue.async { [self] in
                    defaults.set(deleted, forKey: Keys.deletedDigests)
                }
            }
            saveItemsLocked(items)
            return removed
        }
    }

    func deleteAll() {
        queue.sync {
            let now = Date()
            clearedAt = now
            deletedDigests = []
            cachedItems = []
            persistenceQueue.async { [self] in
                defaults.set(now, forKey: Keys.clearedAt)
                defaults.removeObject(forKey: Keys.deletedDigests)
                defaults.removeObject(forKey: Keys.inbox)
            }
        }
    }

    private func loadItemsLocked() -> [NotificationInboxItem] {
        cachedItems
    }

    private func saveItemsLocked(_ items: [NotificationInboxItem]) {
        guard let data = try? encoder.encode(items) else { return }
        cachedItems = items
        // Enqueue while serialized to preserve mutation order, but never wait here.
        // UserDefaults synchronously notifies SwiftUI observers on the writing thread.
        persistenceQueue.async { [self] in
            defaults.set(data, forKey: Keys.inbox)
        }
    }
}
