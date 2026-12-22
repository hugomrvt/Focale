import CoreGraphics
import CoreText
import Foundation
import ImageIO

enum ContactSheet {
    // One screen proof for four looks. Originals and project metadata never enter the PNG.
    static func png(_ panels: [(String, CGImage)]) throws -> Data {
        guard panels.count == 4, let photo = panels.first?.1 else { throw CocoaError(.fileWriteUnknown) }
        let ratio = CGFloat(photo.width) / CGFloat(photo.height)
        let w = min(960, max(360, (780 * ratio).rounded()))
        let h = min(780, max(260, (960 / ratio).rounded()))
        let width = w * 2 + 96
        let height = (h + 64) * 2 + 72
        guard
            let context = CGContext(
                data: nil, width: Int(width), height: Int(height), bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw CocoaError(.fileWriteUnknown) }
        context.setFillColor(red: 0.965, green: 0.96, blue: 0.94, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.interpolationQuality = .high
        let font = CTFontCreateWithName("HelveticaNeue-Medium" as CFString, 24, nil)
        for (i, panel) in panels.enumerated() {
            let x = 36 + CGFloat(i % 2) * (w + 24)
            let y = height - 36 - h - CGFloat(i / 2) * (h + 64)
            let image = panel.1
            let scale = min(w / CGFloat(image.width), h / CGFloat(image.height))
            let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            context.draw(
                image,
                in: CGRect(
                    x: x + (w - size.width) / 2, y: y + (h - size.height) / 2,
                    width: size.width, height: size.height))
            let label = NSAttributedString(
                string: "0\(i + 1)    \(panel.0)",
                attributes: [
                    NSAttributedString.Key(kCTFontAttributeName as String): font
                ])
            let line = CTLineCreateWithAttributedString(label)
            context.saveGState()
            context.translateBy(x: x, y: y - 34)
            let factor = min(1, w / max(1, CTLineGetTypographicBounds(line, nil, nil, nil)))
            context.scaleBy(x: factor, y: factor)
            context.textPosition = .zero
            CTLineDraw(line, context)
            context.restoreGState()
        }
        let data = NSMutableData()
        guard let result = context.makeImage(),
            let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, result, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
        return data as Data
    }
}

extension PortraitEngine {
    func contactSheet(_ recipes: [PortableRecipe], for settings: Adjustments) throws -> Data {
        let panels = try recipes.map { recipe in
            (recipe.style.name, try render(recipe.applying(to: settings), interactive: true))
        }
        return try ContactSheet.png(panels)
    }
}
