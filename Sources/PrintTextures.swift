import CoreImage
import Foundation

enum PrintTextures {
    static func apply(to image: CIImage, paper: Double, dust: Double, scratches: Double, seed: Int) -> CIImage {
        let rect = image.extent
        guard paper > 0 || dust > 0 || scratches > 0, !rect.isEmpty, !rect.isInfinite else { return image }
        var result = image.applyingFilter("CILinearToSRGBToneCurve")
        var random = Noise(state: UInt64(truncatingIfNeeded: seed))
        // Sample one region per sheet to avoid seams and keep the pattern consistent across resolutions.
        func layer(_ sheet: CIImage?, _ opacity: Double) {
            let x = random.next()
            let y = random.next()
            guard let sheet, opacity > 0 else { return }
            let scale = max(rect.width, rect.height) / (sheet.extent.width * 0.75)
            let side = sheet.extent.width * scale
            let transform = CGAffineTransform(
                translationX: rect.minX - (side - rect.width) * x, y: rect.minY - (side - rect.height) * y
            ).scaledBy(x: scale, y: scale)
            let marks = sheet.transformed(by: transform, highQualityDownsample: true).cropped(to: rect)
                .applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)])
            result = marks.applyingFilter("CISourceAtopCompositing", parameters: [kCIInputBackgroundImageKey: result])
        }
        layer(paper > 0 ? fibres : nil, min(paper, 100) * 0.0016)
        layer(dust > 0 ? flecks : nil, min(dust, 100) / 100)
        layer(scratches > 0 ? lines : nil, min(scratches, 100) / 100)
        return result.applyingFilter("CISRGBToneCurveToLinear").cropped(to: rect)
    }

    // SplitMix64 keeps neighboring seeds from producing similar patterns.
    private struct Noise {
        var state: UInt64
        mutating func next() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var x = state
            x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
            x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((x ^ (x >> 31)) >> 32) / 4_294_967_296
        }
    }

    private static let fibres = sheet(side: 1280, seed: 1) { canvas, noise, side in
        guard let data = canvas.data?.assumingMemoryBound(to: UInt8.self) else { return }
        for row in 0..<side {
            let pixels = data.advanced(by: row * canvas.bytesPerRow)
            for col in 0..<side {
                pixels[col * 2] = UInt8(noise.next() * 256)
                pixels[col * 2 + 1] = 255
            }
        }
        for _ in 0..<12_000 {
            let x = noise.next() * Double(side)
            let y = noise.next() * Double(side)
            let dx = 2 + noise.next() * 11
            let dy = noise.next() * 10 - 5
            canvas.setLineWidth(0.5 + noise.next() * 1.1)
            canvas.setStrokeColor(gray: noise.next() > 0.5 ? 1 : 0, alpha: 0.75)
            canvas.move(to: CGPoint(x: x, y: y))
            canvas.addQuadCurve(
                to: CGPoint(x: x + dx, y: y + dy), control: CGPoint(x: x + dx * 0.5, y: y + noise.next() * 3 - 1.5))
            canvas.strokePath()
        }
    }

    private static let flecks = sheet(side: 2048, seed: 2) { canvas, noise, side in
        for _ in 0..<2_900 {
            let x = noise.next() * Double(side)
            let y = noise.next() * Double(side)
            let r = noise.next()
            let size = 0.6 + 2.8 * r * r * r
            canvas.setFillColor(gray: noise.next() > 0.35 ? 1 : 0, alpha: 0.28 + noise.next() * 0.72)
            canvas.fillEllipse(in: CGRect(x: x, y: y, width: size, height: size * (0.5 + noise.next())))
            if r > 0.93 {
                canvas.fillEllipse(in: CGRect(x: x + 1, y: y + 2, width: size * 0.5, height: size))
            }
        }
    }

    private static let lines = sheet(side: 2048, seed: 3) { canvas, noise, side in
        for i in 0..<90 {
            let x = noise.next() * Double(side)
            let y = noise.next() * Double(side)
            let length = i < 10 ? 160 + noise.next() * 740 : 7 + noise.next() * 80
            let drift = (noise.next() - 0.5) * (i < 10 ? 10 : length * 0.78)
            let shade = noise.next() > 0.3 ? 1.0 : 0.0
            let width = 0.48 + noise.next() * 0.95
            let pieces = Int(length / 16) + 2
            var previous = CGPoint(x: x, y: y)
            for j in 1...pieces {
                let t = Double(j) / Double(pieces)
                let point = CGPoint(x: x + drift * t + noise.next() * 0.65, y: y + length * t)
                canvas.setLineWidth(width)
                canvas.setStrokeColor(
                    gray: shade, alpha: sin(.pi * (t - 0.5 / Double(pieces))) * (0.16 + noise.next() * 0.66))
                canvas.move(to: previous)
                canvas.addLine(to: point)
                canvas.strokePath()
                previous = point
            }
        }
    }

    private static func sheet(side: Int, seed: UInt64, draw: (CGContext, inout Noise, Int) -> Void) -> CIImage? {
        guard
            let canvas = CGContext(
                data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        var noise = Noise(state: seed)
        canvas.setLineCap(.round)
        draw(canvas, &noise, side)
        guard let image = canvas.makeImage() else { return nil }
        return CIImage(cgImage: image, options: [.colorSpace: NSNull()])
    }
}
