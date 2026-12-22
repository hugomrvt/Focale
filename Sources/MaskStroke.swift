import CoreGraphics
import CoreImage

struct MaskStroke: Codable, Equatable, Sendable {
    let sharp: Bool
    let diameter: Double
    var points: [CGPoint]

    static func applying(_ strokes: [MaskStroke], to mask: CIImage, in rect: CGRect) throws -> CIImage {
        guard !strokes.isEmpty else { return mask }
        // Cap only the correction layer at 2,048 px to keep brush strokes responsive.
        let scale = min(1, 2048 / max(rect.width, rect.height))
        let width = (rect.width * scale).rounded(.up)
        let height = (rect.height * scale).rounded(.up)
        guard
            let canvas = CGContext(
                data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else { throw BrushError() }
        canvas.setLineCap(.round)
        canvas.setLineJoin(.round)
        let transform = CGAffineTransform(a: width, b: 0, c: 0, d: -height, tx: 0, ty: height)
        for stroke in strokes where !stroke.points.isEmpty {
            try Task.checkCancellation()
            let path = CGMutablePath()
            path.addLines(between: stroke.points, transform: transform)
            let color: CGFloat = stroke.sharp ? 1 : 0
            let diameter = stroke.diameter * min(width, height)
            for (factor, opacity) in [(1.12, 0.12), (1.04, 0.3), (0.96, 0.6), (0.88, 1.0)] {
                let size = diameter * factor
                if stroke.points.count == 1 {
                    let p = path.currentPoint
                    canvas.setFillColor(gray: color, alpha: opacity)
                    canvas.fillEllipse(in: CGRect(x: p.x - size / 2, y: p.y - size / 2, width: size, height: size))
                } else {
                    canvas.setStrokeColor(gray: color, alpha: opacity)
                    canvas.setLineWidth(size)
                    canvas.addPath(path)
                    canvas.strokePath()
                }
            }
        }
        guard let image = canvas.makeImage() else { throw BrushError() }
        return CIImage(cgImage: image, options: [.colorSpace: NSNull()])
            .transformed(
                by: CGAffineTransform(
                    a: rect.width / width, b: 0, c: 0, d: rect.height / height,
                    tx: rect.minX, ty: rect.minY)
            )
            .composited(over: mask).cropped(to: rect)
    }

    private struct BrushError: LocalizedError {
        var errorDescription: String? { "Couldn’t apply the brush stroke to this photo." }
    }
}
