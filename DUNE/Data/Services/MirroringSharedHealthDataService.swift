import Foundation

/// Decorates SharedHealthDataService to persist fetched snapshots into
/// a CloudKit-synced mirror store.
actor MirroringSharedHealthDataService: SharedHealthDataService {
    private let baseService: SharedHealthDataService
    private let mirrorStore: HealthSnapshotMirroring

    init(
        baseService: SharedHealthDataService,
        mirrorStore: HealthSnapshotMirroring
    ) {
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
        let mirrorWrite = Task(priority: .utility) { [mirrorStore] in
            await mirrorStore.persist(snapshot: snapshot)
        }
        return (snapshot, mirrorWrite)
    }

    func invalidateCache() async {
        await baseService.invalidateCache()
    }
}
