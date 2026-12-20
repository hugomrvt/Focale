import CoreImage
import Foundation

enum PrintFrame: String, Codable, CaseIterable, Sendable {
    case none, gallery, instant, negative, contact, slide

    var name: String {
        switch self {
        case .none: "No Frame"
        case .gallery: "Gallery"
        case .instant: "Instant"
        case .negative: "Negative"
        case .contact: "Contact Sheet"
        case .slide: "Slide"
        }
    }

    func apply(to image: CIImage, width: Double, intensity: Double) -> CIImage {
        let rect = image.extent
        guard self != .none, width > 0, intensity > 0, !rect.isInfinite, !rect.isEmpty else { return image }
        // Limit rasterization to the frame so the photo retains its full resolution.
        let scale = min(1, 2688 / max(rect.width, rect.height))
        let w = ceil(rect.width * scale)
        let h = ceil(rect.height * scale)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let canvas = CGContext(
                data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
                space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return image }
        let band = min(rect.width, rect.height) * min(100, max(0.1, width)) * 0.00115
        let bounds = CGRect(x: 0, y: 0, width: rect.width / band, height: rect.height / band)
        canvas.scaleBy(x: w / bounds.width, y: h / bounds.height)
        draw(on: canvas, in: bounds)
        guard let layer = canvas.makeImage() else { return image }
        var overlay = CIImage(cgImage: layer)
        if intensity < 1 {
            overlay = overlay.applyingFilter(
                "CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: intensity)])
        }
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / w, y: rect.height / h)
        return overlay.clampedToExtent().transformed(by: transform).cropped(to: rect).composited(over: image)
    }

    // One unit equals the frame width at any resolution.
    private func draw(on canvas: CGContext, in bounds: CGRect) {
        var opening = bounds.insetBy(dx: 1, dy: 1)
        var radius = 0.0
        switch self {
        case .none: return
        case .gallery:
            canvas.setFillColor(red: 0.979, green: 0.967, blue: 0.938, alpha: 1)
            canvas.fill(bounds)
        case .instant:
            canvas.setFillColor(red: 0.958, green: 0.932, blue: 0.883, alpha: 1)
            canvas.fill(bounds)
            opening.origin.y += 1.8
            opening.size.height -= 1.8
            radius = 0.12
        case .negative:
            canvas.setFillColor(red: 0.083, green: 0.060, blue: 0.047, alpha: 1)
            canvas.fill(bounds)
            canvas.setFillColor(red: 0.94, green: 0.53, blue: 0.16, alpha: 1)
            for x in [1.0, bounds.width - 3.2] {
                canvas.fill(CGRect(x: x, y: 0.32, width: 1.4, height: 0.28))
                canvas.fill(CGRect(x: x + 1.56, y: 0.32, width: 0.16, height: 0.28))
                canvas.fill(CGRect(x: x + 1.88, y: 0.32, width: 0.32, height: 0.28))
            }
            canvas.setBlendMode(.clear)
            cutFilm(on: canvas, in: opening)
            return
        case .contact:
            canvas.setFillColor(red: 0.075, green: 0.074, blue: 0.071, alpha: 1)
            canvas.fill(bounds)
            let vertical = bounds.height >= bounds.width
            opening = bounds.insetBy(dx: vertical ? 1.45 : 0.65, dy: vertical ? 0.65 : 1.45)
            radius = 0.18
            let length = max(bounds.width, bounds.height)
            let count = min(64, (length / min(bounds.width, bounds.height) * 9).rounded())
            let pitch = length / count
            let hole = min(0.94, pitch * 0.61)
            canvas.setFillColor(red: 0.943, green: 0.923, blue: 0.884, alpha: 1)
            for index in 0..<Int(count) {
                let center = pitch * (CGFloat(index) + 0.5)
                for side in [0.72, min(bounds.width, bounds.height) - 0.72] {
                    let slot =
                        vertical
                        ? CGRect(x: side - 0.27, y: center - hole / 2, width: 0.54, height: hole)
                        : CGRect(x: center - hole / 2, y: side - 0.27, width: hole, height: 0.54)
                    canvas.addPath(CGPath(roundedRect: slot, cornerWidth: 0.12, cornerHeight: 0.12, transform: nil))
                }
            }
            canvas.fillPath()
        case .slide:
            canvas.setFillColor(red: 0.925, green: 0.916, blue: 0.884, alpha: 1)
            canvas.fill(bounds)
            opening = bounds.insetBy(dx: 1.5, dy: 1.5)
            radius = 1.12
            canvas.setFillColor(red: 0.84, green: 0.20, blue: 0.095, alpha: 1)
            canvas.fill(CGRect(x: 1.5, y: bounds.maxY - 0.85, width: 2.45, height: 0.24))
        }
        let aperture = CGPath(roundedRect: opening, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if self == .slide || self == .instant {
            canvas.setStrokeColor(gray: self == .slide ? 0.18 : 0.72, alpha: 1)
            canvas.setLineWidth(self == .slide ? 0.24 : 0.055)
            canvas.addPath(aperture)
            canvas.strokePath()
        }
        canvas.setBlendMode(.clear)
        canvas.addPath(aperture)
        canvas.fillPath()
    }

    private func cutFilm(on canvas: CGContext, in rect: CGRect) {
        // Keep the uneven edge identical in the preview and the export.
        canvas.move(to: rect.origin)
        for side in 0..<4 {
            for i in 1...384 {
                let t = CGFloat(i) / 384
                let p = CGFloat(i + side * 384)
                let offset = 0.024 * sin(p * 0.21) + 0.016 * sin(p * 7.3) + 0.012 * cos(p * 2.9)
                let point: CGPoint =
                    switch side {
                    case 0: CGPoint(x: rect.minX + t * rect.width, y: rect.minY + offset)
                    case 1: CGPoint(x: rect.maxX + offset, y: rect.minY + t * rect.height)
                    case 2: CGPoint(x: rect.maxX - t * rect.width, y: rect.maxY + offset)
                    default: CGPoint(x: rect.minX + offset, y: rect.maxY - t * rect.height)
                    }
                canvas.addLine(to: point)
            }
        }
        canvas.fillPath()
    }
}
