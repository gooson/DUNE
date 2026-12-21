#if !os(visionOS)
@preconcurrency import AVFoundation
import CoreTransferable
import CoreGraphics
import CoreML
import Foundation
import UniformTypeIdentifiers
@preconcurrency import Vision

struct FormVideoSample: Sendable {
    let frames: [FormVideoFrame]
    let duration: TimeInterval
}

enum ExerciseFormVideoError: Error {
    case invalidVideo
    case invalidCalibration
    case noFrames
}

/// Copies an imported movie into an app-owned temporary file before Photos releases its lease.
struct FormVideoImport: Transferable, Sendable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { item in
            SentTransferredFile(item.url)
        } importing: { received in
            let size = try FileManager.default.attributesOfItem(atPath: received.file.path)[.size] as? NSNumber
            guard let size, size.int64Value <= PostureCaptureService.maxSetRecordingBytes else {
                throw ExerciseFormVideoError.invalidVideo
            }
            let destination = ownedTemporaryURL(extension: received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)
            try FileManager.default.copyItem(at: received.file, to: destination)
            return Self(url: destination)
        }
    }

    static func ownedTemporaryURL(extension fileExtension: String = "mov") -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("form-video-\(UUID().uuidString)")
            .appendingPathExtension(fileExtension)
    }
}

/// Serial, bounded offline pose extraction. The caller owns and cleans up the source URL.
struct ExerciseFormVideoService: Sendable {
    typealias PoseDetector = @Sendable (CGImage) throws -> [String: CGPoint]
    private let poseDetector: PoseDetector

    init(poseDetector: PoseDetector? = nil) {
        self.poseDetector = poseDetector ?? { image in try Self.detectPose(image) }
    }

    func sample(
        url: URL,
        calibration: FormBarbellCalibration? = nil,
        progress: @escaping @Sendable (Double) -> Void = { _ in }
    ) async throws -> FormVideoSample {
        try Task.checkCancellation()
        if let calibration, calibration.metersPerPixel(imageSize: CGSize(width: 100, height: 100)) == nil {
            throw ExerciseFormVideoError.invalidCalibration
        }
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber
        guard let size, size.int64Value <= PostureCaptureService.maxSetRecordingBytes else {
            throw ExerciseFormVideoError.invalidVideo
        }
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        try Task.checkCancellation()
        guard duration.isFinite, duration > 0, duration <= 300 else { throw ExerciseFormVideoError.invalidVideo }
        let detectPose = poseDetector
        let worker = Task.detached(priority: .userInitiated) {
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 1920, height: 1920)
            generator.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
            generator.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)
            var frames: [FormVideoFrame] = []
            let step = 0.1
            let frameCount = min(3000, Int(ceil(duration / step)))
            var tracker: VNTrackObjectRequest?
            var trackingLost = false
            let sequence = VNSequenceRequestHandler()
            var lastTimestamp = -Double.infinity
            for index in 0..<frameCount {
                try Task.checkCancellation()
                let generated = try await generator.image(at: CMTime(seconds: Double(index) * step, preferredTimescale: 600))
                let image = generated.image
                let actual = generated.actualTime
                guard actual.seconds.isFinite, actual.seconds > lastTimestamp else {
                    progress(Double(index + 1) / Double(frameCount))
                    continue
                }
                lastTimestamp = actual.seconds
                let imageSize = CGSize(width: image.width, height: image.height)
                let points = try detectPose(image)
                var barbellCenter: CGPoint?
                if let calibration, !trackingLost {
                    if tracker == nil {
                        tracker = VNTrackObjectRequest(detectedObjectObservation: VNDetectedObjectObservation(boundingBox: calibration.region))
                        tracker?.trackingLevel = .accurate
                    }
                    if let tracker {
                        try? sequence.perform([tracker], on: image, orientation: .up)
                        if let result = tracker.results?.first as? VNDetectedObjectObservation,
                           result.confidence >= 0.5, !tracker.isLastFrame {
                            barbellCenter = CGPoint(x: result.boundingBox.midX, y: result.boundingBox.midY)
                            tracker.inputObservation = result
                        } else {
                            // A lost target is never silently re-acquired as a metric.
                            trackingLost = true
                            barbellCenter = nil
                        }
                    }
                }
                frames.append(FormVideoFrame(time: actual.seconds, imageSize: imageSize,
                                             keypoints: points, barbellCenter: barbellCenter))
                progress(Double(index + 1) / Double(frameCount))
            }
            guard !frames.isEmpty else { throw ExerciseFormVideoError.noFrames }
            return FormVideoSample(frames: frames, duration: duration)
        }
        return try await withTaskCancellationHandler {
            try await worker.value
        } onCancel: {
            worker.cancel()
        }
    }

    private static func detectPose(_ image: CGImage) throws -> [String: CGPoint] {
        let handler = VNImageRequestHandler(cgImage: image, orientation: .up, options: [:])
        let request = VNDetectHumanBodyPoseRequest()
        #if targetEnvironment(simulator)
        // The simulator may expose only CPU compute. Select it only when Vision reports support.
        if let stages = try? request.supportedComputeStageDevices {
            for (stage, devices) in stages {
                if let cpu = devices.first(where: { if case .cpu = $0 { return true }; return false }) {
                    request.setComputeDevice(cpu, for: stage)
                }
            }
        }
        #endif
        try handler.perform([request])
        guard let observation = request.results?.first else { return [:] }
        var points: [String: CGPoint] = [:]
        for (joint, name) in Self.joints {
            if let point = try? observation.recognizedPoint(joint), point.confidence >= 0.3 {
                points[name] = point.location
            }
        }
        return points
    }

    private static let joints: [(VNHumanBodyPoseObservation.JointName, String)] = [
        (.nose, "nose"),
        (.leftShoulder, "leftShoulder"), (.rightShoulder, "rightShoulder"),
        (.leftElbow, "leftElbow"), (.rightElbow, "rightElbow"),
        (.leftWrist, "leftWrist"), (.rightWrist, "rightWrist"),
        (.leftHip, "leftHip"), (.rightHip, "rightHip"),
        (.leftKnee, "leftKnee"), (.rightKnee, "rightKnee"),
        (.leftAnkle, "leftAnkle"), (.rightAnkle, "rightAnkle")
    ]
}
#endif
