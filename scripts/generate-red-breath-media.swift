// Rebuild the Red Breath posters and silent H.264 loops on macOS:
// swift scripts/generate-red-breath-media.swift SOURCE_ARTWORK_DIR OUTPUT_DIR [SCENE_NAME]
import AppKit
import AVFoundation
import ImageIO

private let width = 1000
private let height = 400
private let fps: Int32 = 24

struct Scene {
    let name: String
    let source: String
    let frames: Int
}

private let scenes = [
    Scene(name: "redBreath", source: "finish-line", frames: 104),
    Scene(name: "redBreath-activity", source: "lift", frames: 65),
    Scene(name: "redBreath-wellness", source: "rest", frames: 134),
    Scene(name: "redBreath-life", source: "next-step", frames: 91),
]

private func clamp(_ x: Double, _ low: Double = 0, _ high: Double = 1) -> Double {
    min(high, max(low, x))
}

private func sourcePixels(_ url: URL) throws -> [UInt8] {
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw NSError(domain: "RedBreath", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot read \(url.path)"])
    }
    let bytesPerRow = width * 4
    var bytes = [UInt8](repeating: 0, count: bytesPerRow * height)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    bytes.withUnsafeMutableBytes { buffer in
        let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                                space: colorSpace,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return bytes
}

private func layers(_ original: [UInt8], dark: Bool) -> (base: [UInt8], red: [UInt8], strength: [Double]) {
    var base = original
    var red = original
    var strength = [Double](repeating: 0, count: width * height)
    for p in 0..<(width * height) {
        let i = p * 4
        let b = Double(original[i]), g = Double(original[i + 1]), r = Double(original[i + 2])
        let redAmount = clamp((r - max(g * 1.23, b * 1.3) - 4) / 44)
            * clamp((r - 70) / 55)
        strength[p] = redAmount
        let luma = (0.2126 * r + 0.7152 * g + 0.0722 * b)
        if dark {
            let ink = clamp((188 - luma) / 158)
            let texture = clamp((215 - luma) / 150)
            base[i] = UInt8(33 + 177 * ink)
            base[i + 1] = UInt8(35 + 177 * ink)
            base[i + 2] = UInt8(37 + 177 * ink)
            // Red paint keeps the original mural texture, remapped to luminous coral.
            red[i] = UInt8(48 + 59 * texture)
            red[i + 1] = UInt8(61 + 63 * texture)
            red[i + 2] = UInt8(191 + 64 * texture)
        } else {
            // This is the fixed ink/plaster layer from the prototype's grayscale image.
            let neutral = UInt8(clamp(luma * 0.95 + 9, 0, 255))
            base[i] = UInt8(clamp(Double(neutral) * 0.94, 0, 255))
            base[i + 1] = neutral
            base[i + 2] = UInt8(clamp(Double(neutral) * 1.025, 0, 255))
            // Bring generated vermilion into the approved accent family.
            red[i] = UInt8(clamp(b * 0.85, 0, 255))
            red[i + 1] = UInt8(clamp(g * 0.90, 0, 255))
            red[i + 2] = UInt8(clamp(r * 0.86, 0, 255))
        }
        base[i + 3] = 255
        red[i + 3] = 255
    }
    return (base, red, strength)
}

private func visibility(_ scene: String, x: Double, y: Double, progress: Double) -> Double {
    switch scene {
    case "redBreath":
        // Diagonal ribbon reveal, from the runner's trailing foot to the finish tape.
        let edge = 0.27 + 0.28 * y + progress * (0.73 - 0.15 * y)
        return clamp((edge - x) * 48 + 0.5)
    case "redBreath-activity":
        // The red barbell plate is centered at approximately 49% x, 29% y.
        let radius = 0.07 + progress * 0.39
        let distance = hypot(x - 0.49, (y - 0.29) * 0.4)
        return clamp((radius - distance) * 48 + 0.5)
    case "redBreath-wellness":
        return 0.27 + progress * 0.73
    default:
        // The roller paints across the upper stair, from left to right.
        return clamp((0.73 + 0.27 * progress - x) * 48 + 0.5)
    }
}

private func compose(_ layers: (base: [UInt8], red: [UInt8], strength: [Double]), scene: String, progress: Double) -> [UInt8] {
    var result = layers.base
    for p in 0..<(width * height) {
        let amount = layers.strength[p]
        if amount < 0.005 { continue }
        let x = Double(p % width) / Double(width)
        let y = Double(p / width) / Double(height)
        let alpha = amount * visibility(scene, x: x, y: y, progress: progress)
        if alpha < 0.005 { continue }
        let i = p * 4
        for channel in 0..<3 {
            result[i + channel] = UInt8(clamp(Double(layers.base[i + channel]) * (1 - alpha) + Double(layers.red[i + channel]) * alpha, 0, 255))
        }
    }
    return result
}

private func writeJPEG(_ pixels: [UInt8], to url: URL) throws {
    let data = Data(pixels)
    let provider = CGDataProvider(data: data as CFData)!
    let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                        provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    guard let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.jpeg" as CFString, 1, nil) else { fatalError("JPEG destination") }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { fatalError("JPEG write") }
}

private func writeVideo(_ scene: Scene, _ layers: (base: [UInt8], red: [UInt8], strength: [Double]), to url: URL) throws {
    let staging = url.deletingLastPathComponent().appendingPathComponent(".\(url.deletingPathExtension().lastPathComponent)-partial.mp4")
    try? FileManager.default.removeItem(at: staging)
    let writer = try AVAssetWriter(outputURL: staging, fileType: .mp4)
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.h264,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
        AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 1_500_000, AVVideoMaxKeyFrameIntervalKey: 24]
    ])
    input.expectsMediaDataInRealTime = false
    let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        kCVPixelBufferWidthKey as String: width,
        kCVPixelBufferHeightKey as String: height,
        kCVPixelBufferIOSurfacePropertiesKey as String: [:]
    ])
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? NSError(domain: "RedBreath", code: 4) }
    writer.startSession(atSourceTime: .zero)
    for frame in 0..<scene.frames {
        let deadline = Date().addingTimeInterval(15)
        while !input.isReadyForMoreMediaData {
            if writer.status == .failed || Date() >= deadline {
                throw writer.error ?? NSError(domain: "RedBreath", code: 5,
                                              userInfo: [NSLocalizedDescriptionKey: "Encoder timed out waiting for input"])
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
        let phase = Double(frame) / Double(scene.frames)
        let swing = (1 - cos(2 * .pi * phase)) / 2
        let progress = swing * swing * (3 - 2 * swing)
        let pixels = compose(layers, scene: scene.name, progress: progress)
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(kCFAllocatorDefault, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
        guard let buffer else { fatalError("Pixel buffer") }
        CVPixelBufferLockBaseAddress(buffer, [])
        pixels.withUnsafeBytes { source in
            let destination = CVPixelBufferGetBaseAddress(buffer)!
            let stride = CVPixelBufferGetBytesPerRow(buffer)
            if stride == width * 4 {
                destination.copyMemory(from: source.baseAddress!, byteCount: pixels.count)
            } else {
                for row in 0..<height {
                    destination.advanced(by: row * stride).copyMemory(from: source.baseAddress!.advanced(by: row * width * 4), byteCount: width * 4)
                }
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])
        guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: fps)) else {
            throw writer.error ?? NSError(domain: "RedBreath", code: 2)
        }
    }
    input.markAsFinished()
    let semaphore = DispatchSemaphore(value: 0)
    writer.finishWriting { semaphore.signal() }
    guard semaphore.wait(timeout: .now() + 120) == .success else {
        throw NSError(domain: "RedBreath", code: 6,
                      userInfo: [NSLocalizedDescriptionKey: "Encoder timed out finishing movie"])
    }
    if writer.status != .completed { throw writer.error ?? NSError(domain: "RedBreath", code: 3) }
    try? FileManager.default.removeItem(at: url)
    try FileManager.default.moveItem(at: staging, to: url)
}

guard (3...4).contains(CommandLine.arguments.count) else {
    fatalError("Usage: swift generate-red-breath-media.swift SOURCE_ARTWORK_DIR OUTPUT_DIR [SCENE_NAME]")
}
let source = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let selected = CommandLine.arguments.count == 4 ? scenes.filter { $0.name == CommandLine.arguments[3] } : scenes
guard !selected.isEmpty else { fatalError("Unknown scene name") }
for scene in selected {
    let original = try sourcePixels(source.appendingPathComponent(scene.source + ".jpg"))
    for dark in [false, true] {
        let suffix = dark ? "-dark" : ""
        let name = scene.name + suffix
        let split = layers(original, dark: dark)
        try writeJPEG(compose(split, scene: scene.name, progress: 1), to: output.appendingPathComponent(name + ".jpg"))
        try writeVideo(scene, split, to: output.appendingPathComponent(name + ".mp4"))
        print("Created \(name): \(scene.frames) frames at 24 fps")
    }
}
