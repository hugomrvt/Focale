import CoreImage
import Foundation

enum CropRatio: String, Codable, CaseIterable, Sendable {
    case original = "Original"
    case free = "Free"
    case square = "1:1"
    case portrait = "4:5"
    case classic = "3:2"
    case wide = "16:9"

    var aspect: CGFloat? {
        switch self {
        case .original, .free: nil
        case .square: 1
        case .portrait: 4 / 5
        case .classic: 3 / 2
        case .wide: 16 / 9
        }
    }
}

// Each photo has its own crop. Selections use the oriented original’s coordinates.
struct Framing: Codable, Equatable, Sendable {
    var ratio: CropRatio = .original
    var turns = 0
    var straighten = 0.0
    var width = 100.0
    var height = 100.0
    var zoom = 100.0
    var x = 0.0
    var y = 0.0

    func size(for source: CGSize) -> CGSize { layout(for: source).size }

    func layout(for source: CGSize) -> Layout {
        let r = turns % 4
        let w = r.isMultiple(of: 2) ? source.width : source.height
        let h = r.isMultiple(of: 2) ? source.height : source.width
        let tilt = straighten * .pi / 180
        // Keep transparent corners outside the crop after straightening.
        let fit = 1 / (cos(tilt) + abs(sin(tilt)) * max(w / h, h / w))
        let innerW = max(1, floor(w * fit))
        let innerH = max(1, floor(h * fit))
        let aspect = ratio.aspect ?? (innerW / innerH)
        let cropW = ratio == .free ? innerW * width / 100 : min(innerW, innerH * aspect) * 100 / zoom
        let cropH = ratio == .free ? innerH * height / 100 : min(innerH, innerW / aspect) * 100 / zoom
        let size = CGSize(width: max(1, cropW.rounded()), height: max(1, cropH.rounded()))
        let offsetX = ((innerW - size.width) * (1 + x / 100) / 2).rounded()
        let offsetY = ((innerH - size.height) * (1 - y / 100) / 2).rounded()
        let transform = CGAffineTransform(translationX: innerW / 2 - offsetX, y: innerH / 2 - offsetY)
            .rotated(by: -CGFloat(r) * .pi / 2 - tilt)
            .translatedBy(x: -source.width / 2, y: -source.height / 2)
        return Layout(source: source, size: size, transform: transform)
    }

    struct Layout {
        let source: CGSize
        let size: CGSize
        let transform: CGAffineTransform

        func apply(_ image: CIImage) -> CIImage {
            guard !transform.isIdentity || source != size else { return image }
            return image.clampedToExtent().transformed(by: transform).cropped(to: CGRect(origin: .zero, size: size))
        }

        // SwiftUI normalizes points from the top left. Core Image starts at the bottom left.
        func sourcePoint(_ point: CGPoint) -> CGPoint {
            let p = CGPoint(x: point.x * size.width, y: (1 - point.y) * size.height)
                .applying(transform.inverted())
            return CGPoint(x: min(1, max(0, p.x / source.width)), y: min(1, max(0, 1 - p.y / source.height)))
        }

        func displayPoint(_ point: CGPoint) -> CGPoint {
            let p = CGPoint(x: point.x * source.width, y: (1 - point.y) * source.height).applying(transform)
            return CGPoint(x: p.x / size.width, y: 1 - p.y / size.height)
        }
    }
}
