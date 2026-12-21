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
}
#endif
