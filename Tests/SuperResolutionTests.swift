import CoreImage
import Foundation

extension EngineTests {
    @PhotoProcessing
    static func checkMissingUpscaler(_ engine: PortraitEngine, in folder: URL) throws {
        precondition(Bundle.main.url(forResource: "SuperResolution", withExtension: "mlmodelc") == nil)
        let output = folder.appendingPathComponent("copy.png")
        let existing = Data("previous copy".utf8)
        try existing.write(to: output)
        let settings = Adjustments(radial: true, portraitEnabled: false)
        var options = ExportOptions(jpeg: false, scale: .double, ai: true)
        do {
            try engine.export(settings, to: output, options: options)
            preconditionFailure("Missing AI model must trigger an error")
        } catch {
            precondition(error.localizedDescription.contains("Faithful"))
            precondition((try? Data(contentsOf: output)) == existing)
        }
        options.ai = false
        try engine.export(settings, to: output, options: options)
        let restored = CIImage(contentsOf: output)
        precondition(restored?.extent.size == CGSize(width: 1440, height: 3240))
        print("OK • missing AI model, existing copy preserved, and recovery with Faithful")
    }

    @PhotoProcessing
    static func checkUpscaling() throws {
        // Six tiles with a one-pixel column, red and green ramps, a blue step,
        // and a translucent corner. RGBA data is premultiplied.
        let w = 369
        let h = 235
        var rgba = Data()
        for y in 0..<h {
            for x in 0..<w {
                let alpha = x > 215 && y > 168 ? 128 : 255
                rgba.append(UInt8(x * alpha / w))
                rgba.append(UInt8(y * alpha / h))
                rgba.append(UInt8(y < 90 ? 210 : 10))
                rgba.append(UInt8(alpha))
            }
        }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let source = CIImage(
            bitmapData: rgba, bytesPerRow: w * 4, size: CGSize(width: w, height: h), format: .RGBA8, colorSpace: space)
        let context = CIContext(options: [.cacheIntermediates: false])
        let cases: [(ExportScale, Int, Int)] = [(.double, 738, 470), (.quadruple, 1476, 940), (.custom, 1097, 699)]
        for (scale, width, height) in cases {
            let options = ExportOptions(scale: scale, longEdge: width, ai: true)
            let result = try options.resize(source, context: context)
            precondition(result.extent == CGRect(x: 0, y: 0, width: width, height: height))
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            context.render(
                result, toBitmap: &bytes, rowBytes: width * 4, bounds: result.extent, format: .RGBA8, colorSpace: space)
            func value(_ x: Int, _ y: Int, _ channel: Int) -> Int {
                Int(bytes[(y * width + x) * 4 + channel])
            }
            precondition(value(0, 0, 3) == 255 && abs(value(width - 1, height - 1, 3) - 128) <= 1)
            precondition(value(0, 0, 2) > 180 && value(0, height - 1, 2) < 40)
            // Core Image counts rows from the bottom. The byte buffer starts at the top.
            let seamX = Int((Double(width) * 184 / Double(w)).rounded())
            let seamY = height - Int((Double(height) * 184 / Double(h)).rounded())
            precondition(abs(value(seamX, height / 2, 0) - value(seamX - 1, height / 2, 0)) <= 6)
            precondition(abs(value(width / 2, seamY, 1) - value(width / 2, seamY - 1, 1)) <= 6)
            var error = 0
            for y in 0..<height {
                for x in 0..<width {
                    let alpha = value(x, y, 3)
                    error += abs(value(x, y, 0) - x * alpha / width)
                    error += abs(value(x, y, 1) - y * alpha / height)
                }
            }
            precondition(error < 6 * width * height)
        }
        let excess = ExportOptions(scale: .custom, longEdge: 4 * w + 1, ai: true)
        precondition((try? excess.resize(source, context: context)) == nil)
        print("OK • on-device AI at 2× and 4×, odd dimensions, transparency, tile seams, and orientation")
    }
}
