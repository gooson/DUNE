import Foundation

/// Vision coordinates are normalized with a bottom-left origin.
struct FormVideoFrame: Codable, Sendable {
    let time: TimeInterval
    let imageSize: CGSize
    let keypoints: [String: CGPoint]
    var barbellCenter: CGPoint? = nil

    init(time: TimeInterval, imageSize: CGSize, keypoints: [String: CGPoint], barbellCenter: CGPoint? = nil) {
        self.time = time
        self.imageSize = imageSize
        self.keypoints = keypoints
        self.barbellCenter = barbellCenter
    }

    private enum CodingKeys: String, CodingKey { case time, width, height, keypoints, barbellCenter }
    private struct Point: Codable {
        let x: Double
        let y: Double
        init(_ value: CGPoint) { x = value.x; y = value.y }
        var value: CGPoint { CGPoint(x: x, y: y) }
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        time = try container.decode(Double.self, forKey: .time)
        imageSize = CGSize(width: try container.decode(Double.self, forKey: .width), height: try container.decode(Double.self, forKey: .height))
        keypoints = try container.decode([String: Point].self, forKey: .keypoints).mapValues(\.value)
        barbellCenter = try container.decodeIfPresent(Point.self, forKey: .barbellCenter)?.value
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(time, forKey: .time)
        try container.encode(imageSize.width, forKey: .width)
        try container.encode(imageSize.height, forKey: .height)
        try container.encode(keypoints.mapValues(Point.init), forKey: .keypoints)
        try container.encodeIfPresent(barbellCenter.map(Point.init), forKey: .barbellCenter)
    }
}

struct FormBarbellCalibration: Codable, Sendable {
    let region: CGRect
    let diameterMeters: Double

    init(region: CGRect, diameterMeters: Double) {
        self.region = region
        self.diameterMeters = diameterMeters
    }

    private enum CodingKeys: String, CodingKey { case x, y, width, height, diameterMeters }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        region = CGRect(origin: CGPoint(x: try container.decode(Double.self, forKey: .x), y: try container.decode(Double.self, forKey: .y)),
                        size: CGSize(width: try container.decode(Double.self, forKey: .width), height: try container.decode(Double.self, forKey: .height)))
        diameterMeters = try container.decode(Double.self, forKey: .diameterMeters)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(region.origin.x, forKey: .x)
        try container.encode(region.origin.y, forKey: .y)
        try container.encode(region.size.width, forKey: .width)
        try container.encode(region.size.height, forKey: .height)
        try container.encode(diameterMeters, forKey: .diameterMeters)
    }

    /// The user-selected region's horizontal diameter supplies the image-plane scale.
    func metersPerPixel(imageSize: CGSize) -> Double? {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              diameterMeters.isFinite, diameterMeters > 0, diameterMeters <= 2,
              region.origin.x.isFinite, region.origin.y.isFinite,
              region.size.width.isFinite, region.size.height.isFinite,
              region.origin.x >= 0, region.origin.y >= 0,
              (region.origin.x + region.size.width) <= 1, (region.origin.y + region.size.height) <= 1,
              region.size.width > 0, region.size.height > 0 else { return nil }
        return diameterMeters / (region.size.width * imageSize.width)
    }
}

struct FormVideoCheckpoint: Codable, Sendable {
    let name: String
    let minimumDegrees: Double?
    let maximumDegrees: Double?
    let status: PostureStatus
    /// Absent in older reports: nil preserves scored-checkpoint behavior.
    var isScored: Bool? = nil
}

struct FormVideoRep: Codable, Sendable, Identifiable {
    var id: Int { number }
    let number: Int
    let start: TimeInterval
    let bottom: TimeInterval
    let peak: TimeInterval
    let end: TimeInterval
    let score: Int?
    let loweringDuration: TimeInterval?
    let raisingDuration: TimeInterval?
    let holdingDuration: TimeInterval?
    let checkpoints: [FormVideoCheckpoint]
    let meanVelocity: Double?
    let peakVelocity: Double?
    let rangeOfMotionDegrees: Double?
    let coverage: Double
}

struct FormVideoReport: Codable, Sendable, Identifiable {
    let id: UUID
    let createdAt: Date
    let exerciseID: String
    let suggestedExerciseID: String?
    let duration: TimeInterval
    let frames: [FormVideoFrame]
    let repetitions: [FormVideoRep]
    /// Frames containing at least one valid recognized body joint, independent of exercise classification.
    let detectedFrameCount: Int
    let averageScore: Int?
    let meanAscentVelocity: Double?
    let peakVelocityLossPercent: Double?
    let calibration: FormBarbellCalibration?
}
