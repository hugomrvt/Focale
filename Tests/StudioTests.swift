import CoreImage
import Foundation
import ImageIO
import SwiftUI

extension EngineTests {
    @MainActor
    private static func checkSecretRoll() {
        let keys: [KeyEquivalent] = [
            .upArrow, .upArrow, .downArrow, .downArrow, .leftArrow, .rightArrow, .leftArrow, .rightArrow, "b", "a",
        ]
        var code = SecretCode()
        for key in keys.dropLast() { precondition(!code.accept(key, at: 1)) }
        precondition(!code.accept("a", at: 5))
        for key in keys.dropLast() { precondition(!code.accept(key, at: 6)) }
        precondition(!code.accept("x", at: 6))
        for key in keys.dropLast() { precondition(!code.accept(key, at: 7)) }
        precondition(code.accept("a", at: 7))
        precondition(!code.accept("a", at: 7))

        precondition(PhotoRecipe.collection(unlocked: false) == PhotoRecipe.all)
        let unlocked = PhotoRecipe.collection(unlocked: true)
        precondition(unlocked.last == .afterglow && Set(unlocked.map(\.id)).count == 17)
        let editor = Editor()
        editor.adjustments = Adjustments(
            aperture: 6.3, radial: true, strokes: [MaskStroke(sharp: true, diameter: 0.1, points: [.zero])],
            portraitEnabled: false, development: Development(exposure: 1, printing: PrintLook.holiday.settings),
            framing: Framing(ratio: .square, turns: 1))
        let before = editor.adjustments
        editor.adjustments.development = before.development.applying(.afterglow)
        var expected = before
        expected.development = Development(
            camera: .mamiya7, film: .gold, intensity: 85, contrast: 18, highlights: -22, shadows: 12,
            temperature: 28, tint: 12, vignette: 24, grain: 17, halation: 54)
        precondition(editor.adjustments == expected)
        editor.undo()
        precondition(editor.adjustments == before)
        editor.redo()
        precondition(editor.adjustments == expected)
    }

    @PhotoProcessing
    static func checkStudio(in folder: URL) async throws {
        let size = CGSize(width: 1321, height: 2347)
        let enlarged = try ExportOptions(scale: .quadruple).target(for: size)
        precondition(enlarged == CGSize(width: 5284, height: 9388))
        let huge = CGSize(width: 8000, height: 6000)
        precondition((try? ExportOptions(scale: .double).target(for: huge)) == nil)
        precondition((try? ExportOptions(scale: .custom, longEdge: 0).target(for: size)) == nil)
        precondition((try? ExportOptions().target(for: enlarged)) == enlarged)

        for ratio in CropRatio.allCases {
            for turn in 0...3 {
                let framing = Framing(
                    ratio: ratio, turns: turn, straighten: -8.5, width: 65, height: 52,
                    zoom: 150, x: -45, y: 92)
                let layout = framing.layout(for: size)
                for x in [0.0, 0.3, 0.5, 1.0] {
                    for y in [0.0, 0.5, 1.0] {
                        let p = layout.displayPoint(layout.sourcePoint(CGPoint(x: x, y: y)))
                        precondition(hypot(p.x - x, p.y - y) < 0.00001)
                    }
                }
            }
        }
        let source = folder.appendingPathComponent("chart.png")
        let chart = CGContext(
            data: nil, width: 320, height: 200, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for x in 0..<320 {
            let v = min(1, max(0, Double(x - 20) / 280))
            chart.setFillColor(red: v, green: v, blue: v, alpha: 1)
            chart.fill(CGRect(x: x, y: 0, width: 1, height: 200))
        }
        chart.setFillColor(red: 0.68, green: 0.41, blue: 0.35, alpha: 1)
        chart.fill(CGRect(x: 80, y: 20, width: 160, height: 160))
        chart.clear(CGRect(x: 0, y: 0, width: 30, height: 30))
        let image = chart.makeImage()!
        let destination = CGImageDestinationCreateWithURL(source as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, image, nil)
        precondition(CGImageDestinationFinalize(destination))
        let engine = try PortraitEngine(url: source)
        let clipped = try engine.clipped(image)
        let blue = pixel(clipped, 0.02, 0.5)
        let red = pixel(clipped, 0.98, 0.5)
        precondition(blue[2] > 245 && blue[0] < 5 && red[0] > 245 && red[2] < 5)
        precondition(pixel(clipped, 0.02, 0.98)[3] == 0)
        chart.setBlendMode(.copy)
        for (index, level) in [0.0, 0.5, 1.0].enumerated() {
            chart.setFillColor(red: level, green: level, blue: level, alpha: 0.5)
            chart.fill(CGRect(x: index * 100, y: 0, width: 100, height: 200))
        }
        let translucent = chart.makeImage()!
        let warnings = try engine.clipped(translucent)
        let mid = pixel(warnings, 0.5, 0.5)
        precondition(zip(mid, pixel(translucent, 0.5, 0.5)).allSatisfy { abs(Int($0) - Int($1)) <= 1 })
        let dark = pixel(warnings, 0.2, 0.5)
        let light = pixel(warnings, 0.8, 0.5)
        precondition(dark[0] == 0 && dark[2] == dark[3] && abs(Int(dark[3]) - 128) <= 1)
        precondition(light[2] == 0 && light[0] == light[3] && abs(Int(light[3]) - 128) <= 1)
        var a = Adjustments(radial: true, portraitEnabled: false)
        let raw = try engine.render(a)
        // The top of the chart has a smooth gradient from black to white.
        var testPrint = a
        testPrint.development.grain = 85
        let silver = try engine.render(testPrint)
        func variation(_ x: CGFloat) -> Int {
            var delta = 0
            for row in 1...16 {
                let y = CGFloat(row) / 200
                delta += abs(Int(pixel(silver, x, y)[0]) - Int(pixel(raw, x, y)[0]))
            }
            return delta
        }
        precondition(variation(0.5) > max(variation(0.02), variation(0.98)) + 30)
        testPrint.development = Development(film: .portra)
        let printImage = try engine.render(testPrint)
        let skin = pixel(printImage, 0.5, 0.5)
        precondition(skin[0] > skin[1] && skin[1] > skin[2] && skin[0] < 240)
        let ramp = (1...9).map { pixel(printImage, CGFloat($0) / 10, 0.05)[1] }
        precondition(zip(ramp, ramp.dropFirst()).allSatisfy { $0 < $1 })
        let initialMask = try engine.render(a, showMask: true)
        precondition(PhotoRecipe.all.count == 16 && Set(PhotoRecipe.all.map(\.id)).count == 16)
        precondition(Set(PhotoRecipe.all.map(\.family)).count == 5 && FilmProfile.allCases.count == 7)
        var distinct = Set<Data>()
        for recipe in PhotoRecipe.all {
            a.development = Development().applying(recipe)
            let first = try engine.render(a)
            let second = try engine.render(a)
            let bytes = first.dataProvider!.data! as Data
            precondition(bytes == second.dataProvider!.data! as Data)
            distinct.insert(bytes)
            precondition(pixel(first, 0.02, 0.98)[3] == 0 && pixel(first, 0.5, 0.5)[3] == 255)
            if recipe.film.monochrome {
                for x in [0.03, 0.5, 0.84] {
                    let p = pixel(first, x, 0.5)
                    precondition(abs(Int(p[0]) - Int(p[2])) <= 1 && abs(Int(p[1]) - Int(p[2])) <= 1)
                }
            }
            let mask = try engine.render(a, showMask: true)
            precondition(initialMask.dataProvider?.data == mask.dataProvider?.data)
            a.development.intensity = 0
            let neutral = try engine.render(a)
            precondition(raw.dataProvider?.data == neutral.dataProvider?.data)
        }
        precondition(distinct.count == 16)
        await checkSecretRoll()
        a.development = Development().applying(.afterglow)
        let afterglow = try engine.render(a)
        precondition(!distinct.contains(afterglow.dataProvider!.data! as Data))
        precondition(pixel(afterglow, 0.02, 0.98)[3] == 0)
        print("OK • secret roll, Afterglow 400, transparency, and undo")
        a.development = Development(camera: .lca, film: .cross, intensity: 0, leak: 32)
        let zero = try engine.render(a)
        a.development = a.development.withoutProfile
        let ungraded = try engine.render(a)
        precondition(zero.dataProvider?.data == ungraded.dataProvider?.data)
        var compact = Development(camera: .yashicaT4, intensity: 50)
        precondition(compact.flashIntensity == 43)
        compact.flashIntensity = 0
        precondition(!compact.needsFlash)
        a.development = compact.withoutProfile
        let stripped = try engine.render(a)
        precondition(stripped.dataProvider?.data == raw.dataProvider?.data)
        compact.flashIntensity = compact.cameraFlash
        precondition(compact.needsFlash && compact.flash == 0)
        a.development = Development(flash: 90)
        let flash = try engine.render(a)
        precondition(pixel(flash, 0.5, 0.5)[0] > pixel(raw, 0.5, 0.5)[0])
        precondition(pixel(flash, 0.9, 0.5)[0] < pixel(raw, 0.9, 0.5)[0])
        let near = [Float](repeating: 1, count: 100)
        engine.depthMap = DepthMap(width: 10, height: 20, values: near + [Float](repeating: 0, count: 100))
        let distance = try engine.render(a)
        precondition(pixel(distance, 0.9, 0.15)[0] > pixel(distance, 0.9, 0.85)[0])
        a.development = Development(camera: .leicaM6, film: .portra, exposure: 0.35, grain: 15)
        a.development.curve = [0, 19, 53, 78, 100]
        let recipe = SavedStyle("Fine Grain", from: a)
        let decoded = try JSONDecoder().decode(SavedStyle.self, from: JSONEncoder().encode(recipe))
        let frame = Framing(ratio: .square, turns: 1)
        var restored = decoded.applying(to: Adjustments(radial: true, framing: frame))
        precondition(restored.development == a.development && !restored.portraitEnabled && restored.framing == frame)
        restored.radius = 5
        let target = CGPoint(x: 0.26, y: 0.35)
        restored.center = frame.layout(for: engine.size).sourcePoint(target)
        let mask = try engine.render(restored, showMask: true)
        let reference = try engine.originalView(frame)
        precondition(mask.width == 200 && mask.height == 200 && reference.width == mask.width)
        precondition(pixel(mask, target.x, target.y)[2] > pixel(reference, target.x, target.y)[2])
        let options = ExportOptions(jpeg: false, scale: .double, sharpness: 12)
        let file = folder.appendingPathComponent("upscaled.png")
        try engine.export(restored, to: file, options: options)
        let output = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL, nil)!, 0, nil)!
        precondition(output.width == 400 && output.height == 400)
        let detail = try engine.inspect(restored, options: options)
        let region = try detail.detail(at: .init(x: 0.5, y: 0.5), pixels: .init(width: 90, height: 90))
        precondition(region.0.width == 90 && region.1.height == 90 && !region.2)
        let sample = pixel(region.1, 0.5, 0.5)
        let actual = pixel(output, 0.5, 0.5)
        precondition(zip(sample, actual).allSatisfy { abs(Int($0) - Int($1)) <= 2 })
        let copy = folder.appendingPathComponent("other.png")
        try FileManager.default.copyItem(at: source, to: copy)
        let result = await BatchExport.run(
            files: [source, copy], directory: folder, settings: restored, options: options,
            reference: source, referenceEngine: engine
        ) { _, _, _ in }
        precondition(result.exported == 2 && result.failures.isEmpty)
        let url = folder.appendingPathComponent("other - Portrait.png")
        let other = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL, nil)!, 0, nil)!
        precondition(other.width == 640 && other.height == 400)
        print("OK • 16 profiles, monochrome, transparency, flash and depth, crop, loupe, and batch export")
    }
}
