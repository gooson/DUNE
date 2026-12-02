import Foundation
import Testing
@testable import DUNE

@Suite("Workout template plan linkage")
struct WorkoutTemplatePlanLinkTests {
    @Test("An unplanned template cannot complete a previous planned template")
    func templateConfigOwnsItsPlanLink() {
        var links = WorkoutTemplatePlanLink()
        let plannedConfig = UUID()
        let unplannedConfig = UUID()
        let planEntry = UUID()
        let firstRecord = UUID()
        let lastRecord = UUID()
        links.register(configID: plannedConfig, entryID: planEntry)

        #expect(links.saved(configID: unplannedConfig, recordID: UUID(), isLast: true) == nil)
        #expect(links.saved(configID: plannedConfig, recordID: firstRecord, isLast: false) == nil)
        #expect(links.saved(configID: plannedConfig, recordID: lastRecord, isLast: true)
            == .init(entryID: planEntry, recordIDs: [firstRecord, lastRecord]))
        #expect(links.saved(configID: plannedConfig, recordID: UUID(), isLast: true) == nil)
    }
}
