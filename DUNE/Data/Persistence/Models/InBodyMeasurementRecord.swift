import Foundation
import SwiftData

enum InBodySyncState: String, Codable, Sendable {
    case notRequested, pending, synced, failed
}

enum InBodyImportError: Error {
    case invalidMeasurement
    case missingLinkedRecord
    case conflictingRecord
}

@Model
final class InBodyMeasurementRecord {
    var id: UUID = UUID()
    var bodyRecordID: UUID = UUID()
    var date: Date = Date()
    var sourceRawValue: String = InBodyImportSource.manual.rawValue
    var syncStateRawValue: String = InBodySyncState.notRequested.rawValue
    var payload: Data = Data()
    var ownsBodyRecord: Bool = false

    var source: InBodyImportSource {
        get { InBodyImportSource(rawValue: sourceRawValue) ?? .manual }
        set { sourceRawValue = newValue.rawValue }
    }

    var syncState: InBodySyncState {
        get { InBodySyncState(rawValue: syncStateRawValue) ?? .notRequested }
        set { syncStateRawValue = newValue.rawValue }
    }

    var measurement: InBodyMeasurement? { try? JSONDecoder().decode(InBodyMeasurement.self, from: payload) }

    static func emptyForRestore() -> InBodyMeasurementRecord {
        // Restore validates and replaces every field before insertion.
        let record = InBodyMeasurementRecord()
        return record
    }

    private init() {}

    init(id: UUID = UUID(), bodyRecordID: UUID, measurement: InBodyMeasurement,
         source: InBodyImportSource, syncState: InBodySyncState = .notRequested,
         ownsBodyRecord: Bool = false) throws {
        guard let date = measurement.date else { throw InBodyImportError.invalidMeasurement }
        self.id = id
        self.bodyRecordID = bodyRecordID
        self.date = date
        self.sourceRawValue = source.rawValue
        self.syncStateRawValue = syncState.rawValue
        self.payload = try JSONEncoder().encode(measurement)
        self.ownsBodyRecord = ownsBodyRecord
    }
}
