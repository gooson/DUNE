#if !os(visionOS)
import Foundation
import Testing
@testable import DUNE

@Suite("Exercise form video media")
struct ExerciseFormVideoServiceTests {
    @Test func importedDestinationsAreUnique() {
        let first = FormVideoImport.ownedTemporaryURL()
        let second = FormVideoImport.ownedTemporaryURL()
        #expect(first != second)
        #expect(first.isFileURL)
        #expect(first.pathExtension == "mov")
    }

    @Test func rejectsInvalidCalibrationBeforeDecoding() async {
        let invalid = FormBarbellCalibration(
            region: CGRect(x: -0.1, y: 0, width: 0.2, height: 0.2),
            diameterMeters: 0.45
        )
        do {
            _ = try await ExerciseFormVideoService().sample(
                url: FormVideoImport.ownedTemporaryURL(), calibration: invalid
            )
            Issue.record("Expected invalid calibration")
        } catch ExerciseFormVideoError.invalidCalibration {
            // Expected before opening the video.
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
    private func sampleURL() throws -> URL {
        try #require(Bundle.main.url(forResource: "patisserie", withExtension: "mp4", subdirectory: "ArtistEditions"))
    }

    @Test func samplesBundledVideoWithRealTimelineAndNoUncalibratedBarPath() async throws {
        let sample = try await ExerciseFormVideoService(poseDetector: { _ in [:] }).sample(url: sampleURL())
        #expect(sample.duration > 0)
        #expect(!sample.frames.isEmpty)
        #expect(sample.frames.allSatisfy { $0.time.isFinite && $0.time >= 0 && $0.time <= sample.duration + 0.1 })
        #expect(zip(sample.frames, sample.frames.dropFirst()).allSatisfy { $0.0.time < $0.1.time })
        #expect(sample.frames.allSatisfy { $0.imageSize.width > 0 && $0.imageSize.height > 0 })
        #expect(sample.frames.allSatisfy { $0.barbellCenter == nil })
        #expect(sample.frames.allSatisfy { $0.keypoints.isEmpty })
    }

    @Test func cancellationStopsOfflineSampling() async throws {
        let url = try sampleURL()
        let task = Task { try await ExerciseFormVideoService().sample(url: url) }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("Cancelled extraction unexpectedly finished")
        } catch is CancellationError {
            // Expected.
        }
    }
}
#endif
