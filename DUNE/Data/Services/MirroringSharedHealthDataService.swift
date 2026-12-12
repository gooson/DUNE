import Foundation

/// Decorates SharedHealthDataService to persist fetched snapshots into
/// a CloudKit-synced mirror store.
actor MirroringSharedHealthDataService: SharedHealthDataService {
    private let baseService: SharedHealthDataService
    private let mirrorStore: HealthSnapshotMirroring

    private let enrich: @Sendable (SharedHealthSnapshot) async -> SharedHealthSnapshot

    init(
        baseService: SharedHealthDataService,
        mirrorStore: HealthSnapshotMirroring,
        enrich: @escaping @Sendable (SharedHealthSnapshot) async -> SharedHealthSnapshot = { $0 }
    ) {
        self.enrich = enrich
        self.baseService = baseService
        self.mirrorStore = mirrorStore
    }

    func fetchSnapshot() async -> SharedHealthSnapshot {
        await fetchSnapshotWithMirrorWrite().snapshot
    }

    /// Returns the scheduled write so callers that need persistence can await it.
    func fetchSnapshotWithMirrorWrite() async -> (snapshot: SharedHealthSnapshot, mirrorWrite: Task<Void, Never>?) {
        // Read the current choice on every fetch, including toggles in an active scene.
        guard mirrorStore.isEnabled else { return (await baseService.fetchSnapshot(), nil) }
        let snapshot = await baseService.fetchSnapshot()
        let mirrorWrite = Task(priority: .utility) { [mirrorStore, enrich] in
            guard mirrorStore.isEnabled else { return }
            let enriched = await enrich(snapshot)
            guard mirrorStore.isEnabled else { return }
            await mirrorStore.persist(snapshot: enriched)
        }
        return (snapshot, mirrorWrite)
    }

    func invalidateCache() async {
        await baseService.invalidateCache()
    }
}
