import SwiftUI
import SwiftData
import CloudKit

struct LifeCloudSyncModifier: ViewModifier {
    @Environment(\.scenePhase) private var phase
    @Environment(\.modelContext) private var context
    @AppStorage(CloudSyncPreferenceStore.storageKey) private var cloud = CloudSyncPreferenceStore.defaultEnabled
    @AppStorage(CloudSyncPreferenceStore.consentKey) private var hasShownConsent = false
    @AppStorage(LifeJournalPins.key) private var pins = ""
    @State private var revision = 0

    func body(content: Content) -> some View {
        content
            .task(id: hasShownConsent && cloud && phase == .active) {
                guard hasShownConsent, cloud, phase == .active, LifeCloudSync.isEnabled else {
                    LifeCloudSync.shared.stop()
                    return
                }
                while !Task.isCancelled {
                    await LifeCloudSync.shared.synchronize(in: context)
                    do { try await Task.sleep(for: .seconds(120)) } catch { return }
                }
            }
            .onReceive(NotificationCenter.default.mainThreadPublisher(for: .CKAccountChanged)) { _ in
                LifeCloudSync.shared.stop()
                revision += 1
            }
            .onReceive(NotificationCenter.default.mainThreadPublisher(for: LifeCloudSync.recordsChanged)) { _ in
                revision += 1
            }
            .onReceive(NotificationCenter.default.mainThreadPublisher(for: ModelContext.didSave)) { event in
                guard cloud else { return }
                let names = Set([Schema.entityName(for: HabitDefinition.self), Schema.entityName(for: HabitLog.self),
                                 Schema.entityName(for: MealRecordEntity.self)])
                let keys: [ModelContext.NotificationKey] = [.insertedIdentifiers, .updatedIdentifiers, .deletedIdentifiers]
                if keys.contains(where: { key in
                    let ids = event.userInfo?[key.rawValue] as? Set<PersistentIdentifier>
                    return ids?.contains(where: { names.contains($0.entityName) }) == true
                }) { revision += 1 }
            }
            .onChange(of: pins) { revision += 1 }
            .task(id: revision) {
                guard revision > 0, hasShownConsent, phase == .active, LifeCloudSync.isEnabled else { return }
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                await LifeCloudSync.shared.synchronize(in: context)
            }
    }
}
