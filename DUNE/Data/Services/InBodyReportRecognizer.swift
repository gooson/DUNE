#if os(iOS)
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Vision

/// All image decoding, PDF rendering and recognition happen off the UI actor on this device.
struct InBodyReportRecognizer: Sendable {
    static let maxBytes = 25 * 1024 * 1024
    static let maxPages = 6
    static let maxBatchBytes = 60 * 1024 * 1024
    private static let maxEdge = 2800
    private let parser = InBodyReportParser()

    enum RecognitionError: Error {
        case invalidDocument, exceedsLimit
    }

    /// Decode only the requested display size, without caching the full-resolution photo.
    static func thumbnail(from data: Data, maxEdge: Int) -> CGImage? {
        guard data.count <= maxBytes, maxEdge > 0,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary)
        else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxEdge,
            kCGImageSourceShouldCacheImmediately: true
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    @concurrent
    func recognize(images: [Data]) async throws -> [InBodyMeasurement] {
        guard !images.isEmpty else { throw RecognitionError.invalidDocument }
        guard images.count <= Self.maxPages, images.allSatisfy({ $0.count <= Self.maxBytes }),
              images.reduce(0, { $0 + $1.count }) <= Self.maxBatchBytes else {
            throw RecognitionError.exceedsLimit
        }
        var results: [InBodyMeasurement] = []
        for data in images {
            try Task.checkCancellation()
            let page = try autoreleasepool {
                guard let image = Self.thumbnail(from: data, maxEdge: Self.maxEdge)
                else { throw RecognitionError.invalidDocument }
                return try recognizePage(image)
            }
            results.append(contentsOf: page)
        }
        return results
    }

    @concurrent
    func recognizePDF(data: Data) async throws -> [InBodyMeasurement] {
        guard data.count <= Self.maxBytes else { throw RecognitionError.exceedsLimit }
        guard let document = PDFDocument(data: data), !document.isLocked, document.pageCount > 0 else {
            throw RecognitionError.invalidDocument
        }
        guard document.pageCount <= Self.maxPages else { throw RecognitionError.exceedsLimit }
        var results: [InBodyMeasurement] = []
        for index in 0..<document.pageCount {
            try Task.checkCancellation()
            let records = try autoreleasepool {
                guard let page = document.page(at: index) else { throw RecognitionError.invalidDocument }
                // Text PDFs preserve exact digits. For scans or fragmented text layers, use the visible page.
                let embedded = parser.parse(text: page.string ?? "")
                if let current = embedded.first, current.date != nil,
                   InBodyMeasurement.historyMetrics.isSubset(of: current.values.keys) {
                    return embedded
                }
                let scanned = try recognizePage(render(page))
                return (scanned.first?.values.count ?? 0) > (embedded.first?.values.count ?? 0) ? scanned : embedded
            }
            results.append(contentsOf: records)
        }
        return results
    }

    private func render(_ page: PDFPage) throws -> CGImage {
        guard let source = page.pageRef else { throw RecognitionError.invalidDocument }
        let bounds = page.bounds(for: .cropBox)
        guard bounds.width.isFinite, bounds.height.isFinite, bounds.width >= 1, bounds.height >= 1 else {
            throw RecognitionError.invalidDocument
        }
        let edge = max(bounds.width, bounds.height)
        let width = Int((bounds.width / edge * CGFloat(Self.maxEdge)).rounded())
        let height = Int((bounds.height / edge * CGFloat(Self.maxEdge)).rounded())
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw RecognitionError.invalidDocument }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(rect)
        context.concatenate(source.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
        context.drawPDFPage(source)
        guard let image = context.makeImage() else { throw RecognitionError.invalidDocument }
        return image
    }

    private func recognizePage(_ image: CGImage) throws -> [InBodyMeasurement] {
        var records = try read(image)
        guard let first = records.first, !first.isHistorical,
              let weight = first[.weight], weight > 0, let fat = first[.bodyFatMass],
              let percentage = first[.bodyFatPercentage], abs(fat / weight * 100 - percentage) > 0.3
        else { return records }

        // A chart tick can be read as the percentage. Re-read the central graph
        // on small portrait sheets, retaining only explicitly recognized digits.
        // Mass consistency selects a candidate, never a calculated replacement.
        records[0].uncertainMetrics.insert(.bodyFatPercentage)
        if image.width < image.height, image.height <= 1800,
           let graph = magnifiedGraph(image),
           let second = try? read(graph).first, !second.isHistorical,
           let candidate = second[.bodyFatPercentage],
           abs(fat / weight * 100 - candidate) <= 0.3 {
            records[0][.bodyFatPercentage] = candidate
        }
        try Task.checkCancellation()
        return records
    }

    private func magnifiedGraph(_ image: CGImage) -> CGImage? {
        // InBody270-style muscle/fat and obesity graphs share the middle-left panel.
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let bounds = CGRect(x: 0, y: height * 0.29, width: width * 0.62, height: height * 0.27)
        guard let region = image.cropping(to: bounds),
              let context = CGContext(data: nil, width: region.width * 3, height: region.height * 3,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(region, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
        return context.makeImage()
    }

    private func read(_ image: CGImage) throws -> [InBodyMeasurement] {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = false
        request.recognitionLanguages = try request.supportedRecognitionLanguages()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        try Task.checkCancellation()
        let boxes = (request.results ?? []).prefix(1200).compactMap { observation -> InBodyReportParser.Box? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            return .init(text: candidate.string, bounds: observation.boundingBox, confidence: candidate.confidence)
        }
        return parser.parse(boxes: boxes)
    }
}
#endif
