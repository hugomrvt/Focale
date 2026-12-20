import AVFoundation
import Accelerate
import CoreML
import ImageIO

/// Relative disparity from background (0) to foreground (1), in rows from the top of the oriented image.
struct DepthMap: Sendable {
    let width: Int
    let height: Int
    let values: [Float]

    static func normalized(_ raw: [Float], width: Int, height: Int) -> DepthMap? {
        guard width >= 2, height >= 2, width <= Int.max / height, raw.count == width * height else { return nil }
        // Estimate robust bounds without sorting millions of values.
        let stride = max(1, raw.count / 32768)
        var sample: [Float] = []
        for i in Swift.stride(from: 0, to: raw.count, by: stride) where raw[i].isFinite && raw[i] >= 0 {
            sample.append(raw[i])
        }
        guard sample.count * stride >= raw.count * 3 / 4 else { return nil }
        sample.sort()
        let lo = sample[sample.count / 100]
        let hi = sample[sample.count - 1 - sample.count / 100]
        guard hi - lo > max(0.00001, hi * 0.02) else { return nil }
        var values = raw
        var valid = 0
        var foundRow = false
        for y in 0..<height {
            let start = y * width
            var previous: Int?
            for i in start..<(start + width) where raw[i].isFinite && raw[i] >= 0 {
                valid += 1
                values[i] = min(1, max(0, (raw[i] - lo) / (hi - lo)))
                // Fill small gaps in the sensor data from the nearest edge.
                let first = previous.map { $0 + 1 } ?? start
                for gap in first..<i {
                    if let p = previous, gap - p < i - gap { values[gap] = values[p] } else { values[gap] = values[i] }
                }
                previous = i
            }
            if let p = previous {
                for i in (p + 1)..<(start + width) { values[i] = values[p] }
                if !foundRow {
                    for i in 0..<start { values[i] = values[start + i % width] }
                    foundRow = true
                }
            } else if foundRow {
                for i in start..<(start + width) { values[i] = values[i - width] }
            }
        }
        guard valid >= raw.count * 3 / 4 else { return nil }
        return DepthMap(width: width, height: height, values: values)
    }

    private static func read(_ buffer: CVPixelBuffer, crop: CGRect? = nil) -> DepthMap? {
        let w = CVPixelBufferGetWidth(buffer)
        let h = CVPixelBufferGetHeight(buffer)
        let rect = crop ?? CGRect(x: 0, y: 0, width: w, height: h)
        let width = Int(rect.width)
        let height = Int(rect.height)
        let half = CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent16Half
        guard rect.minX >= 0, rect.minY >= 0, Int(rect.maxX) <= w, Int(rect.maxY) <= h,
            width >= 2, height >= 2, width * height <= 16_777_216,
            half || CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_DisparityFloat32,
            CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess
        else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let address = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let row = CVPixelBufferGetBytesPerRow(buffer)
        var source = vImage_Buffer(
            data: address.advanced(by: Int(rect.minY) * row + Int(rect.minX) * (half ? 2 : 4)),
            height: vImagePixelCount(height), width: vImagePixelCount(width), rowBytes: row)
        var raw = [Float](repeating: 0, count: width * height)
        let error = raw.withUnsafeMutableBytes { bytes in
            var dest = vImage_Buffer(
                data: bytes.baseAddress, height: source.height, width: source.width, rowBytes: width * 4)
            return half ? vImageConvert_Planar16FtoPlanarF(&source, &dest, 0) : vImageCopyBuffer(&source, &dest, 4, 0)
        }
        guard error == kvImageNoError else { return nil }
        return normalized(raw, width: width, height: height)
    }

    static func embedded(in url: URL, image: CGImage) -> DepthMap? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let index = CGImageSourceGetPrimaryImageIndex(source)
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let orientation =
            CGImagePropertyOrientation(rawValue: props?[kCGImagePropertyOrientation] as? UInt32 ?? 1) ?? .up
        for key in [kCGImageAuxiliaryDataTypeDisparity, kCGImageAuxiliaryDataTypeDepth] {
            guard let auxiliary = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, index, key) as? [AnyHashable: Any],
                let depth = try? AVDepthData(fromDictionaryRepresentation: auxiliary)
            else { continue }
            let oriented = depth.applyingExifOrientation(orientation)
            let format = kCVPixelFormatType_DisparityFloat32
            guard oriented.depthDataType == format || oriented.availableDepthDataTypes.contains(format) else {
                continue
            }
            let buffer =
                oriented.depthDataType == format
                ? oriented.depthDataMap : oriented.converting(toDepthDataType: format).depthDataMap
            let ratio = Double(CVPixelBufferGetWidth(buffer)) / Double(CVPixelBufferGetHeight(buffer))
            guard abs(ratio * Double(image.height) / Double(image.width) - 1) < 0.04 else { continue }
            if let map = read(buffer) { return map }
        }
        return nil
    }

    static func estimated(using model: MLModel, image: CGImage) throws -> DepthMap? {
        guard let input = model.modelDescription.inputDescriptionsByName["image"]?.imageConstraint else { return nil }
        let w = input.pixelsWide
        let h = input.pixelsHigh
        let scale = min(Double(w) / Double(image.width), Double(h) / Double(image.height))
        let width = Int((Double(image.width) * scale).rounded())
        let height = Int((Double(image.height) * scale).rounded())
        guard width >= 8, height >= 8 else { return nil }
        let rect = CGRect(x: (w - width) / 2, y: (h - height) / 2, width: width, height: height)
        guard
            let canvas = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { return nil }
        canvas.setFillColor(gray: 0.46, alpha: 1)
        canvas.fill(CGRect(x: 0, y: 0, width: w, height: h))
        canvas.interpolationQuality = .high
        canvas.draw(image, in: CGRect(x: rect.minX, y: CGFloat(h) - rect.maxY, width: rect.width, height: rect.height))
        guard let padded = canvas.makeImage() else { return nil }
        let value = try MLFeatureValue(cgImage: padded, constraint: input, options: [:])
        let features = try MLDictionaryFeatureProvider(dictionary: ["image": value])
        let result = try model.prediction(from: features)
        guard let buffer = result.featureValue(for: "depth")?.imageBufferValue,
            CVPixelBufferGetWidth(buffer) == w, CVPixelBufferGetHeight(buffer) == h
        else { return nil }
        return read(buffer, crop: rect)
    }
}

/// Run inference off the preview queue and share a single local model.
actor DepthAnalyzer {
    static let shared = DepthAnalyzer()
    enum Result: Sendable {
        case embedded(DepthMap)
        case estimated(DepthMap)
        case unavailable

        var map: DepthMap? {
            switch self {
            case .embedded(let map), .estimated(let map): return map
            case .unavailable: return nil
            }
        }
    }

    private let modelURL: URL?
    private var model: MLModel?

    init(modelURL: URL? = Bundle.main.url(forResource: "Depth", withExtension: "mlmodelc")) {
        self.modelURL = modelURL
    }

    func analyze(url: URL, image: CGImage) -> Result {
        guard !Task.isCancelled else { return .unavailable }
        return autoreleasepool {
            if let map = DepthMap.embedded(in: url, image: image) { return .embedded(map) }
            guard !Task.isCancelled, let modelURL else { return .unavailable }
            do {
                if model == nil { model = try MLModel(contentsOf: modelURL, configuration: MLModelConfiguration()) }
                guard let model, !Task.isCancelled, let map = try DepthMap.estimated(using: model, image: image)
                else { return .unavailable }
                return .estimated(map)
            } catch {
                model = nil
                return .unavailable
            }
        }
    }
}
