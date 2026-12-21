import CoreImage
import Foundation
import ImageIO

extension EngineTests {
    @PhotoProcessing
    static func checkPrints(in folder: URL) async throws {
        let source = folder.appendingPathComponent("print.png")
        let rect = CGRect(x: 0, y: 0, width: 384, height: 256)
        let ground = CIImage(color: CIColor(red: 0.1, green: 0.4, blue: 0.7, alpha: 0.5))
            .cropped(to: rect.insetBy(dx: 20, dy: 20))
        let patch = CIImage(color: CIColor(red: 0.8, green: 0.5, blue: 0.2))
            .cropped(to: rect.insetBy(dx: 110, dy: 60))
        let chart = patch.composited(over: ground).composited(over: .clear).cropped(to: rect)
        try CIContext().writePNGRepresentation(
            of: chart, to: source, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)
        let engine = try PortraitEngine(url: source)
        var a = Adjustments(radial: true, portraitEnabled: false)
        func bytes(_ image: CGImage) -> Data { image.dataProvider!.data! as Data }
        let raw = try engine.render(a)
        let mask = try engine.render(a, showMask: true)
        var renders = Set<Data>()
        var thumbnails = Set<Data>()
        for look in PrintLook.allCases {
            a.development.printSettings = look.settings
            let first = try engine.render(a)
            let second = try engine.render(a)
            let overlay = try engine.render(a, showMask: true)
            precondition(bytes(first) == bytes(second) && bytes(mask) == bytes(overlay))
            renders.insert(bytes(first))
            thumbnails.insert(bytes(try engine.thumbnail(for: look)))
            a.development.printSettings.intensity = 0
            let disabled = try engine.render(a)
            precondition(bytes(disabled) == bytes(raw))
        }
        precondition(renders.count == 8 && thumbnails.count == 8)

        a.development = Development(temperature: 100, tint: 75, shadowTone: 40, printing: PrintLook.press.settings)
        let mono = pixel(try engine.render(a), 0.5, 0.5).prefix(3)
        precondition(mono.max()! - mono.min()! <= 1)
        a.development.printSettings.color = 0
        let color = pixel(try engine.render(a), 0.5, 0.5).prefix(3)
        precondition(color.max()! - color.min()! > 20)
        a.development = Development()

        var effects: Set<Data> = [bytes(raw)]
        for effect in [PrintSettings(grain: 60), .init(paper: 60), .init(dust: 60), .init(scratches: 60)] {
            a.development.printSettings = effect
            let textured = try engine.render(a)
            precondition(pixel(textured, 0.01, 0.01)[3] == 0)
            precondition(abs(Int(pixel(textured, 0.2, 0.5)[3]) - 128) <= 1)
            precondition(effects.insert(bytes(textured)).inserted)
            if effect.grain == 0 {
                a.development.printSettings.seed = 7
                let shifted = try engine.render(a)
                precondition(bytes(shifted) != bytes(textured))
            }
        }
        for frame in PrintFrame.allCases where frame != .none {
            a.development.printSettings = PrintSettings(intensity: 60, frame: frame)
            let framed = try engine.render(a)
            precondition(framed.width == raw.width && framed.height == raw.height)
            precondition(abs(Int(pixel(framed, 0.01, 0.01)[3]) - 153) <= 1)
            precondition(pixel(framed, 0.5, 0.5) == pixel(raw, 0.5, 0.5))
            a.development.printSettings.width = 0
            let unframed = try engine.render(a)
            precondition(bytes(unframed) == bytes(raw))
        }

        a.development = Development(camera: .leicaM6, film: .portra, exposure: 0.3)
        let legacy = try JSONEncoder().encode(SavedStyle("Before", from: a))
        let old = try JSONDecoder().decode(SavedStyle.self, from: legacy)
        precondition(old.development == a.development && old.development?.printing == nil)
        a.development.printSettings = PrintLook.sage.settings
        a.development.printSettings.seed = 42
        let data = try JSONEncoder().encode(SavedStyle("Paper", from: a))
        let restored = try JSONDecoder().decode(SavedStyle.self, from: data).applying(to: Adjustments())
        precondition(restored.development == a.development && old.applying(to: restored).development.printing == nil)

        let options = ExportOptions(jpeg: false, scale: .double)
        let result = await BatchExport.run(files: [source], directory: folder, settings: restored, options: options) {
            _, _, _ in
        }
        precondition(result.exported == 1 && result.failures.isEmpty)
        let file = folder.appendingPathComponent("print - Portrait.png")
        let output = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL, nil)!, 0, nil)!
        precondition(output.width == 768 && output.height == 512 && pixel(output, 0.005, 0.005)[3] == 255)
        let inspection = try engine.inspect(restored, options: options)
        let crop = try inspection.detail(at: .init(x: 0.5, y: 0.5), pixels: .init(width: 80, height: 80))
        let pair = zip(pixel(output, 0.5, 0.5), pixel(crop.1, 0.5, 0.5))
        precondition(pair.allSatisfy { abs(Int($0) - Int($1)) <= 2 })
        print("OK • 8 prints, thumbnails, textures, frames, transparency, masks, styles, batch export, and loupe")
    }
}
