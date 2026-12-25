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
                let text = page.string ?? ""
                let embedded = parser.parse(text: text)
                if let current = embedded.first, current.date != nil,
                   InBodyMeasurement.historyMetrics.isSubset(of: current.values.keys) {
                    if !parser.hasAssessmentSections(text: text) { return embedded }
                    // The PDF text layer does not preserve the diagram positions
                    // or visually selected checkboxes. Keep exact text metrics
                    // and supplement the assessments from the rendered page.
                    var combined = embedded
                    if let scanned = try? recognizePage(render(page)).first, !scanned.isHistorical {
                        combined[0].muscleGrades.merge(scanned.muscleGrades) { _, new in new }
                        combined[0].fatGrades.merge(scanned.fatGrades) { _, new in new }
                        combined[0].bmiGrade = scanned.bmiGrade ?? current.bmiGrade
                        combined[0].bodyFatGrade = scanned.bodyFatGrade ?? current.bodyFatGrade
                    }
                    try Task.checkCancellation()
                    return combined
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
        let boxes = try readBoxes(image)
        var records = parser.parse(boxes: boxes)
        if let current = records.first, !current.isHistorical,
           current[.protein] == nil || current[.bodyFatMass] == nil,
           let bounds = parser.compositionBounds(boxes: boxes),
           let region = magnifiedRegion(image, bounds: bounds, maximumScale: 4),
           let enhanced = try? readBoxes(region.image) {
            parser.applyCompositionReadings(boxes: enhanced, to: &records[0])
        }
        if let current = records.first, !current.isHistorical,
           (current.muscleGrades.count < InBodyRegion.allCases.count ||
            current.fatGrades.count < InBodyRegion.allCases.count),
           let bounds = parser.diagramBounds(boxes: boxes),
           let region = magnifiedRegion(image, bounds: bounds),
           let enhanced = try? readBoxes(region.image, in: region.bounds) {
            parser.applyDiagramGrades(boxes: boxes, enhanced: enhanced, to: &records[0])
        }
        if let current = records.first, !current.isHistorical,
           let assessment = parser.obesityAssessment(boxes: boxes),
           let region = magnifiedRegion(image, bounds: assessment.bounds, maximumScale: 4) {
            var grades = (try? obesityGrades(in: region.image, region: region.bounds, assessment: assessment)) ?? [:]
            // A checked option can disappear when Vision groups the two
            // evaluation rows. Retry only a row whose selection is missing.
            for (metric, row) in [(InBodyMetric.bodyMassIndex, assessment.bmi),
                                  (.bodyFatPercentage, assessment.bodyFat)] where grades[metric] == nil {
                let rowBounds = CGRect(x: assessment.bounds.minX, y: row.midY - 0.024,
                                       width: assessment.bounds.width, height: 0.044)
                    .intersection(assessment.bounds)
                if let focused = magnifiedRegion(image, bounds: rowBounds, maximumScale: 4),
                   let recovered = try? obesityGrades(in: focused.image, region: focused.bounds, assessment: assessment) {
                    grades[metric] = recovered[metric]
                }
            }
            records[0].bmiGrade = grades[.bodyMassIndex] ?? current.bmiGrade
            records[0].bodyFatGrade = grades[.bodyFatPercentage] ?? current.bodyFatGrade
        }
        try Task.checkCancellation()
        guard let first = records.first, !first.isHistorical else { return records }
        let expected = first.graphChecks
        let retry = expected.keys.filter { metric in
            guard let value = first[metric], let check = expected[metric] else { return true }
            return abs(value - check) > 0.3
        }
        // Use consistency to select printed candidates, never to fill in a calculated value.
        for metric in retry where first[metric] != nil { records[0].uncertainMetrics.insert(metric) }
        if !retry.isEmpty, image.width < image.height, image.height <= 1800,
           let graph = magnifiedGraph(image), let second = try? read(graph).first, !second.isHistorical {
            for metric in retry {
                guard let candidate = second[metric], let check = expected[metric],
                      abs(candidate - check) <= 0.3 else { continue }
                records[0][metric] = candidate
                records[0].uncertainMetrics.insert(metric)
            }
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
        parser.parse(boxes: try readBoxes(image))
    }

    private func magnifiedRegion(_ image: CGImage, bounds: CGRect, maximumScale: CGFloat = 3) -> (image: CGImage, bounds: CGRect)? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        let rect = CGRect(x: bounds.minX * width, y: (1 - bounds.maxY) * height,
                          width: bounds.width * width, height: bounds.height * height)
            .integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !rect.isEmpty, let crop = image.cropping(to: rect) else { return nil }
        let scale = min(maximumScale, CGFloat(Self.maxEdge) / max(rect.width, rect.height))
        guard let context = CGContext(data: nil, width: max(1, Int(rect.width * scale)),
                                      height: max(1, Int(rect.height * scale)), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        context.draw(crop, in: CGRect(x: 0, y: 0, width: context.width, height: context.height))
        guard let magnified = context.makeImage() else { return nil }
        return (magnified, CGRect(x: rect.minX / width, y: 1 - rect.maxY / height,
                                 width: rect.width / width, height: rect.height / height))
    }

    private func readBoxes(
        _ image: CGImage,
        in region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    ) throws -> [InBodyReportParser.Box] {
        try observations(image).prefix(1200).compactMap { observation -> InBodyReportParser.Box? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let box = observation.boundingBox
            let bounds = CGRect(x: region.minX + box.minX * region.width,
                                y: region.minY + box.minY * region.height,
                                width: box.width * region.width, height: box.height * region.height)
            return .init(text: candidate.string, bounds: bounds, confidence: candidate.confidence)
        }
    }

    private func observations(_ image: CGImage, prefersKorean: Bool = false) throws -> [VNRecognizedTextObservation] {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = !prefersKorean
        request.usesLanguageCorrection = false
        request.recognitionLanguages = prefersKorean ? ["ko-KR", "en-US"] : try request.supportedRecognitionLanguages()
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        try Task.checkCancellation()
        return request.results ?? []
    }

    private func obesityGrades(
        in image: CGImage, region: CGRect, assessment: InBodyReportParser.ObesityAssessment
    ) throws -> [InBodyMetric: InBodyGrade] {
        guard let raster = CheckboxRaster(image: image) else { return [:] }
        var checked: [InBodyMetric: Set<InBodyGrade>] = [:]
        for observation in try observations(image, prefersKorean: assessment.prefersKorean) {
            guard let candidate = observation.topCandidates(1).first else { continue }
            for (range, grade) in InBodyReportParser.obesityOptions(in: candidate.string) {
                guard let option = try? candidate.boundingBox(for: range) else { continue }
                let box = option.boundingBox
                let y = region.minY + box.midY * region.height
                let metric: InBodyMetric
                let row: CGRect
                if abs(y - assessment.bmi.midY) < abs(y - assessment.bodyFat.midY) {
                    metric = .bodyMassIndex
                    row = assessment.bmi
                } else {
                    metric = .bodyFatPercentage
                    row = assessment.bodyFat
                }
                guard abs(y - row.midY) <= max(0.022, row.height * 1.4),
                      region.minX + box.minX * region.width > row.minX + 0.065,
                      raster.isChecked(
                        wordLeft: box.minX * CGFloat(image.width),
                        centerY: (1 - box.midY) * CGFloat(image.height),
                        lineHeight: row.height / region.height * CGFloat(image.height)
                      ) else { continue }
                checked[metric, default: []].insert(grade)
            }
        }
        return checked.compactMapValues { $0.count == 1 ? $0.first : nil }
    }

    /// A checkmark is an image feature, and Vision may read it as a letter or
    /// omit it. A summed-area table measures the square's border and interior.
    struct CheckboxRaster {
        let width: Int
        let height: Int
        private let ink: [Int32]

        init?(image: CGImage) {
            width = image.width
            height = image.height
            guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue),
                  let data = context.data else { return nil }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            let pixels = data.assumingMemoryBound(to: UInt8.self)
            let stride = width + 1
            var table = [Int32](repeating: 0, count: stride * (height + 1))
            for y in 0..<height {
                var sum: Int32 = 0
                for x in 0..<width {
                    if pixels[y * context.bytesPerRow + x] < 140 { sum += 1 }
                    table[(y + 1) * stride + x + 1] = table[y * stride + x + 1] + sum
                }
            }
            ink = table
        }

        private func density(x: Int, y: Int, w: Int, h: Int) -> Double {
            let stride = width + 1
            let endX = x + w
            let endY = y + h
            let count = ink[endY * stride + endX] - ink[y * stride + endX]
                - ink[endY * stride + x] + ink[y * stride + x]
            return Double(count) / Double(w * h)
        }

        func isChecked(wordLeft: CGFloat, centerY: CGFloat, lineHeight: CGFloat) -> Bool {
            let line = max(8, Int(lineHeight.rounded()))
            let step = max(1, line / 24)
            var bestScore = 0.0
            var bestInterior = 0.0
            for size in stride(from: max(7, Int(CGFloat(line) * 0.45)), through: line, by: step) {
                let border = max(1, size / 7)
                let inner = max(border + 1, size / 5)
                let minX = max(0, Int(wordLeft) - line * 3 / 2)
                let maxX = min(width - size, Int(wordLeft) + line / 5 - size / 2)
                let minY = max(0, Int(centerY) - size / 2 - line / 4)
                let maxY = min(height - size, Int(centerY) - size / 2 + line / 4)
                guard minX <= maxX, minY <= maxY, size > inner * 2 else { continue }
                for y in stride(from: minY, through: maxY, by: step) {
                    for x in stride(from: minX, through: maxX, by: step) {
                        let top = density(x: x, y: y, w: size, h: border)
                        let bottom = density(x: x, y: y + size - border, w: size, h: border)
                        guard top > 0.35, bottom > 0.35 else { continue }
                        let left = density(x: x, y: y, w: border, h: size)
                        let right = density(x: x + size - border, y: y, w: border, h: size)
                        guard max(left, right) > 0.35 else { continue }
                        let score = top + bottom + max(left, right) + min(left, right) * 0.35
                        if score > bestScore {
                            bestScore = score
                            bestInterior = density(x: x + inner, y: y + inner, w: size - 2 * inner, h: size - 2 * inner)
                        }
                    }
                }
            }
            return bestScore > 1.5 && bestInterior > 0.18
        }
    }
}

private extension InBodyMeasurement {
    var graphChecks: [InBodyMetric: Double] {
        guard let weight = self[.weight], weight > 0 else { return [:] }
        var checks: [InBodyMetric: Double] = [:]
        if let height = self[.height], height > 0 {
            let meters = height / 100
            checks[.bodyMassIndex] = weight / (meters * meters)
        }
        if let fat = self[.bodyFatMass] {
            checks[.bodyFatPercentage] = fat / weight * 100
        }
        return checks
    }
}
#endif
