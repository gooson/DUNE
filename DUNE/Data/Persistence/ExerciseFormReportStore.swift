import Foundation

/// A device-local report package. The record and set IDs are links, never ownership of SwiftData records.
struct SavedExerciseFormReport: Identifiable, Sendable {
    let id: UUID
    let report: FormVideoReport
    let recordID: UUID?
    let setID: UUID?
    let hasVideo: Bool
}

@MainActor
final class ExerciseFormReportStore {
    static let shared = ExerciseFormReportStore()
    private let io: IO

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "ExerciseFormReports", directoryHint: .isDirectory),
         fileManager: FileManager = .default) {
        io = IO(directory: directory, fileManager: fileManager)
    }

    func save(report: FormVideoReport, videoURL: URL?, recordID: UUID?, setID: UUID?) throws -> SavedExerciseFormReport {
        try io.save(report: report, videoURL: videoURL, recordID: recordID, setID: setID)
    }

    func saveAsync(report: FormVideoReport, videoURL: URL?, recordID: UUID?, setID: UUID?) async throws -> SavedExerciseFormReport {
        let io = self.io
        return try await Task.detached(priority: .utility) {
            try io.save(report: report, videoURL: videoURL, recordID: recordID, setID: setID)
        }.value
    }

    func list() -> [SavedExerciseFormReport] { io.list() }
    func listAsync() async -> [SavedExerciseFormReport] {
        let io = self.io
        return await Task.detached(priority: .utility) { io.list() }.value
    }
    func report(id: UUID) -> SavedExerciseFormReport? { io.report(id: id) }
    func videoURL(for saved: SavedExerciseFormReport) -> URL? { io.videoURL(for: saved) }
    func replaceAnalysis(_ report: FormVideoReport) throws -> SavedExerciseFormReport { try io.replaceAnalysis(report) }
    func replaceAnalysisAsync(_ report: FormVideoReport) async throws -> SavedExerciseFormReport {
        let io = self.io
        return try await Task.detached(priority: .utility) { try io.replaceAnalysis(report) }.value
    }
    func previous(exerciseID: String, excluding id: UUID) -> SavedExerciseFormReport? {
        io.previous(exerciseID: exerciseID, excluding: id)
    }
    func previousAsync(exerciseID: String, excluding id: UUID) async -> SavedExerciseFormReport? {
        let io = self.io
        return await Task.detached(priority: .utility) { io.previous(exerciseID: exerciseID, excluding: id) }.value
    }
    func delete(id: UUID) throws { try io.delete(id: id) }

    enum StoreError: Error, Equatable {
        case setRequiresRecord, alreadyExists, invalidVideo, missingReport
    }

    /// Serializes sync and async callers, including staging cleanup and package replacement.
    private final class IO: @unchecked Sendable {
        private struct Manifest: Codable {
            let report: FormVideoReport
            let recordID: UUID?
            let setID: UUID?
            let hasVideo: Bool
        }

        private let directory: URL
        private let fileManager: FileManager
        private let lock = NSRecursiveLock()

        init(directory: URL, fileManager: FileManager) {
            self.directory = directory
            self.fileManager = fileManager
        }

        func save(report: FormVideoReport, videoURL: URL?, recordID: UUID?, setID: UUID?) throws -> SavedExerciseFormReport {
            try lock.withLock {
                guard setID == nil || recordID != nil else { throw StoreError.setRequiresRecord }
                try prepareDirectory()
                let destination = packageURL(report.id)
                guard !fileManager.fileExists(atPath: destination.path) else { throw StoreError.alreadyExists }
                let staging = directory.appending(path: ".staging-\(UUID().uuidString)", directoryHint: .isDirectory)
                try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
                do {
                    if let videoURL {
                        let values = try videoURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                        guard values.isRegularFile == true, let size = values.fileSize,
                              size > 0, Int64(size) <= PostureCaptureService.maxSetRecordingBytes else {
                            throw StoreError.invalidVideo
                        }
                        try fileManager.copyItem(at: videoURL, to: staging.appending(path: "video.mov"))
                    }
                    let manifest = Manifest(report: report, recordID: recordID, setID: setID, hasVideo: videoURL != nil)
                    try JSONEncoder().encode(manifest).write(to: staging.appending(path: "report.json"), options: .atomic)
                    try fileManager.moveItem(at: staging, to: destination)
                    return SavedExerciseFormReport(id: report.id, report: report, recordID: recordID,
                                                   setID: setID, hasVideo: videoURL != nil)
                } catch {
                    try? fileManager.removeItem(at: staging)
                    throw error
                }
            }
        }

        func list() -> [SavedExerciseFormReport] { lock.withLock { listUnlocked() } }
        private func listUnlocked() -> [SavedExerciseFormReport] {
            guard let urls = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) else { return [] }
            return urls.compactMap { UUID(uuidString: $0.lastPathComponent).flatMap(reportUnlocked(id:)) }
                .sorted { $0.report.createdAt > $1.report.createdAt }
        }
        func report(id: UUID) -> SavedExerciseFormReport? { lock.withLock { reportUnlocked(id: id) } }
        private func reportUnlocked(id: UUID) -> SavedExerciseFormReport? {
            let package = packageURL(id)
            guard let data = try? Data(contentsOf: package.appending(path: "report.json")),
                  let manifest = try? JSONDecoder().decode(Manifest.self, from: data),
                  manifest.report.id == id else { return nil }
            let videoExists = manifest.hasVideo && fileManager.fileExists(atPath: package.appending(path: "video.mov").path)
            return SavedExerciseFormReport(id: id, report: manifest.report, recordID: manifest.recordID,
                                           setID: manifest.setID, hasVideo: videoExists)
        }
        func videoURL(for saved: SavedExerciseFormReport) -> URL? { lock.withLock {
            guard saved.hasVideo else { return nil }
            let url = packageURL(saved.id).appending(path: "video.mov")
            return fileManager.fileExists(atPath: url.path) ? url : nil
        } }
        func replaceAnalysis(_ report: FormVideoReport) throws -> SavedExerciseFormReport { try lock.withLock {
            guard let current = reportUnlocked(id: report.id) else { throw StoreError.missingReport }
            let manifest = Manifest(report: report, recordID: current.recordID, setID: current.setID, hasVideo: current.hasVideo)
            try JSONEncoder().encode(manifest).write(to: packageURL(report.id).appending(path: "report.json"), options: .atomic)
            return SavedExerciseFormReport(id: report.id, report: report, recordID: current.recordID,
                                           setID: current.setID, hasVideo: current.hasVideo)
        } }
        func previous(exerciseID: String, excluding id: UUID) -> SavedExerciseFormReport? { lock.withLock {
            let currentDate = reportUnlocked(id: id)?.report.createdAt ?? .distantFuture
            return listUnlocked().first {
                $0.id != id && $0.report.exerciseID == exerciseID && $0.report.createdAt < currentDate
            }
        } }
        func delete(id: UUID) throws { try lock.withLock {
            let package = packageURL(id)
            guard fileManager.fileExists(atPath: package.path) else { return }
            try fileManager.removeItem(at: package)
        } }
        private func packageURL(_ id: UUID) -> URL {
            directory.appending(path: id.uuidString, directoryHint: .isDirectory)
        }
        private func prepareDirectory() throws {
            #if os(iOS)
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true,
                                            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
            #else
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            #endif
            if let entries = try? fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey]) {
                for entry in entries where entry.lastPathComponent.hasPrefix(".staging-") {
                    if (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                        try? fileManager.removeItem(at: entry)
                    }
                }
            }
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutableDirectory = directory
            try mutableDirectory.setResourceValues(values)
        }
    }
}
