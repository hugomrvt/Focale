import CoreImage
import CoreVideo
import Foundation

@PhotoProcessing
final class ProgressiveBlur {
    private let map: DepthMap
    private var medians: [Int: Float] = [:]
    private var cached: (plane: Float, image: CIImage)?

    init?(_ map: DepthMap) {
        guard map.width > 0, map.height > 0, map.width <= Int.max / map.height,
            map.values.count == map.width * map.height,
            map.values.allSatisfy({ (0...1).contains($0) }),
            let low = map.values.min(), let high = map.values.max(), high - low > 0.02
        else { return nil }
        self.map = map
    }

    private func plane(at point: CGPoint) -> Float {
        let x = Int((min(1, max(0, point.x)) * Double(map.width - 1)).rounded())
        let y = Int((min(1, max(0, point.y)) * Double(map.height - 1)).rounded())
        let side = min(map.width, map.height) / 100
        var samples = [Float]()
        for row in max(0, y - side)...min(map.height - 1, y + side) {
            for col in max(0, x - side)...min(map.width - 1, x + side) {
                samples.append(map.values[row * map.width + col])
            }
        }
        samples.sort()
        return samples[samples.count / 2]
    }

    private func plane(of id: Int, in buffer: CVPixelBuffer) -> Float? {
        if let value = medians[id] { return value }
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_OneComponent8,
            CVPixelBufferLockBaseAddress(buffer, .readOnly) == kCVReturnSuccess
        else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let pixels = CVPixelBufferGetBaseAddress(buffer)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = CVPixelBufferGetWidth(buffer)
        let h = CVPixelBufferGetHeight(buffer)
        let row = CVPixelBufferGetBytesPerRow(buffer)
        let step = max(1, max(w, h) / 180)
        var samples = [Float]()
        // Skip the mixed foreground/background samples along the silhouette.
        for y in stride(from: step, to: h - step, by: step) {
            for x in stride(from: step, to: w - step, by: step) {
                let i = y * row + x
                if pixels[i] == id && pixels[i - step] == id && pixels[i + step] == id
                    && pixels[i - step * row] == id && pixels[i + step * row] == id
                {
                    samples.append(map.values[(y * map.height / h) * map.width + x * map.width / w])
                }
            }
        }
        guard !samples.isEmpty else { return nil }
        samples.sort()
        let value = samples[samples.count / 2]
        medians[id] = value
        return value
    }

    func field(for a: Adjustments, in rect: CGRect, subjectID: Int?, instances: CVPixelBuffer?) throws -> Field {
        let target: Float
        if !a.radial, let point = a.focusPoint {
            target = plane(at: point)
        } else if !a.radial, let id = subjectID, let instances, let depth = plane(of: id, in: instances) {
            target = depth
        } else {
            target = plane(at: a.center)
        }

        // Encode signed defocus as 0 = far, 0.5 = focal plane, 1 = near.
        let tolerance: Float = 0.02
        let span = max(target, 1 - target) - tolerance
        let image: CIImage
        if let cached, cached.plane == target {
            image = cached.image
        } else {
            let positions = map.values.map { value -> Float in
                let delta = value - target
                let amount = max(0, abs(delta) - tolerance) * 0.5 / span
                return delta < 0 ? 0.5 - amount : 0.5 + amount
            }
            image = CIImage(
                bitmapData: positions.withUnsafeBytes { Data($0) },
                bytesPerRow: map.width * MemoryLayout<Float>.size,
                size: CGSize(width: map.width, height: map.height), format: .Lf, colorSpace: nil)
            cached = (target, image)
        }
        let scaled = image.clampedToExtent()
            .transformed(
                by: CGAffineTransform(scaleX: rect.width / Double(map.width), y: rect.height / Double(map.height))
            )
            .cropped(to: rect)
        // The blur brush paints zero, i.e. full defocus. The sharp brush is protected by the final subject mask.
        let position = try MaskStroke.applying(a.strokes, to: scaled, in: rect)
        let far = a.strokes.contains { !$0.sharp } ? 1 : max(0, target - tolerance) / span
        let near = max(0, 1 - target - tolerance) / span
        return Field(position: position, far: Double(far), near: Double(near), progression: a.progression / 100)
    }

    struct Field {
        let position: CIImage
        let far: Double
        let near: Double
        let progression: Double

        // Linear ramps in the working color space, with no transfer curve on the depth values.
        private func ramp(_ slope: Double, _ offset: Double) -> CIImage {
            let vector = CIVector(x: slope, y: 0, z: 0, w: 0)
            return position.applyingFilter(
                "CIColorMatrix",
                parameters: [
                    "inputRVector": vector, "inputGVector": vector, "inputBVector": vector,
                    "inputBiasVector": CIVector(x: offset, y: offset, z: offset, w: 0),
                ]
            ).applyingFilter("CIColorClamp")
        }

        var intensity: CIImage {
            let front = ramp(2 * progression, 1 - 2 * progression)
            return front.applyingFilter(
                "CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: ramp(-2 * progression, 1)])
        }

        func apply(to image: CIImage, radius: Double, blur: (CIImage, Double) -> CIImage) throws -> CIImage {
            let steps = 4
            let first = -Int(ceil(far * Double(steps)))
            let last = Int(ceil(near * Double(steps)))
            let slope = Double(2 * steps)
            var result = CIImage.clear
            for index in first...last {
                try Task.checkCancellation()
                let offset = Double(index + steps)
                let amount = 1 - progression + progression * abs(Double(index)) / Double(steps)
                let layer: CIImage
                if amount == 0 {
                    layer = image.unpremultiplyingAlpha().settingAlphaOne(in: image.extent)
                } else {
                    // Adjacent slices overlap. Hide unrelated planes before convolution, then interpolate in depth order.
                    let lower = ramp(slope, 1.5 - offset)
                    let upper = ramp(-slope, 1.5 + offset)
                    let band = lower.applyingFilter(
                        "CIMinimumCompositing", parameters: [kCIInputBackgroundImageKey: upper])
                    let source = image.applyingFilter(
                        "CIBlendWithMask",
                        parameters: [
                            kCIInputBackgroundImageKey: CIImage.clear, kCIInputMaskImageKey: band,
                        ]
                    ).cropped(to: image.extent)
                    layer = blur(source, radius * amount)
                }
                if index == first {
                    result = layer
                } else {
                    result = layer.applyingFilter(
                        "CIBlendWithMask",
                        parameters: [
                            kCIInputBackgroundImageKey: result, kCIInputMaskImageKey: ramp(slope, 1 - offset),
                        ])
                }
            }
            return result
        }
    }
}
