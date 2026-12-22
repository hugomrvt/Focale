import CoreImage
import Foundation
import ImageIO

@PhotoProcessing
func testFilters(_ engine: PortraitEngine, in directory: URL) throws {
    let catalog = FilterPreset.all
    precondition(catalog.count == 63)
    let names = ["Ambre", "Neon", "Brume", "Encre", "Argent", "Cacao"]
    precondition(catalog.prefix(6).map(\.name) == names)
    precondition(Set(FilterPreset.cubes.keys) == Set(names.map { $0 + ".cube" }))
    let files = try FileManager.default.contentsOfDirectory(
        atPath: Bundle.main.resourceURL!.appendingPathComponent("Filters").path)
    precondition(Set(files) == Set(FilterPreset.cubes.keys).union(["Catalog.json"]))
    precondition(FilterPreset.cubes.values.allSatisfy { $0.size == 33 && $0.rgba.count == 33 * 33 * 33 * 16 })

    // Check axis order, sRGB conversion, neutral grays and interpolation against supplied sRGB nodes.
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CIContext(options: [.cacheIntermediates: false])
    let nodes = [0, 1, 32, 33 * 32, 33 * 33 * 32, 17968, 35936]
    let input = nodes.map { i in
        SIMD4<Float>(
            Float(i % 33) / 32, Float(i / 33 % 33) / 32, Float(i / 1089) / 32, 1)
    }
    let strip = CIImage(
        bitmapData: input.withUnsafeBytes { Data($0) }, bytesPerRow: nodes.count * 16,
        size: CGSize(width: nodes.count, height: 1), format: .RGBAf, colorSpace: space)
    for cube in FilterPreset.cubes.values {
        var pixels = [SIMD4<Float>](repeating: .zero, count: nodes.count)
        context.render(
            cube.apply(to: strip), toBitmap: &pixels, rowBytes: nodes.count * 16, bounds: strip.extent,
            format: .RGBAf, colorSpace: space)
        for (index, node) in nodes.enumerated() {
            let expected = cube.rgba.withUnsafeBytes {
                $0.loadUnaligned(fromByteOffset: node * 16, as: SIMD4<Float>.self)
            }
            for channel in 0...3 { precondition(abs(pixels[index][channel] - expected[channel]) < 0.008) }
        }
    }
    for bad in ["LUT_3D_SIZE 33\n0 0 0\n", "LUT_3D_SIZE 1\n1 0 0", "LUT_3D_SIZE 65\nnan 0 1"] {
        precondition(ColorCube(Data(bad.utf8)) == nil)
    }

    var edits = Adjustments(radial: true, portraitEnabled: false)
    let original = try engine.render(edits)
    for preset in catalog {
        edits.development.filter = preset.selection
        let image = try engine.thumbnail(for: edits)
        precondition(image.width > 0 && image.height > 0 && EngineTests.pixel(image, 0.01, 0.01)[3] == 0)
        let file = try PortableRecipe(name: preset.name, settings: edits).encoded()
        let recipe = try PortableRecipe.decode(file)
        precondition(recipe.applying(to: Adjustments()).development == edits.development)
    }
    edits.development.filter = catalog[0].selection
    edits.development.filter?.intensity = 0
    let zero = try engine.render(edits)
    precondition(original.dataProvider?.data == zero.dataProvider?.data)
    edits.development.filter?.intensity = 72
    precondition(edits.development.withoutProfile.filter == edits.development.filter)
    var corrupt = edits
    corrupt.development.filter?.intensity = 1e100
    let badLibrary = try JSONEncoder().encode([SavedStyle("Invalid", from: corrupt)])
    precondition(SavedStyle.library(from: badLibrary) == nil)
    let filtered = try engine.render(edits)
    precondition(original.dataProvider?.data != filtered.dataProvider?.data)
    let destination = directory.appendingPathComponent("filter.png")
    try engine.export(edits, to: destination, jpeg: false)
    let source = CGImageSourceCreateWithURL(destination as CFURL, nil)!
    let exported = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    precondition(EngineTests.pixel(exported, 0.01, 0.01)[3] == 0)
    precondition(exported.width == Int(engine.size.width) && exported.height == Int(engine.size.height))
    let file = try PortableRecipe(name: "Example", settings: edits).encoded()
    let text = String(decoding: file, as: UTF8.self)
    precondition(text.contains("\"version\" : 2"))
    for (field, invalid) in [("ambre", "../abc"), ("72", "101"), ("\"version\" : 2", "\"version\" : 1")] {
        let data = Data(text.replacingOccurrences(of: field, with: invalid).utf8)
        precondition((try? PortableRecipe.decode(data)) == nil)
    }
    print(
        "OK • \(catalog.count) filters, six reference cubes, sRGB nodes, alpha, recipe versions, intensity and PNG export"
    )
}

@PhotoProcessing
func testFilterMatch(in directory: URL) async throws {
    let source = Bundle.main.url(forResource: "original", withExtension: "jpg")!
    let engine = try PortraitEngine(url: source)
    let target = directory.appendingPathComponent("matched.png")
    let identical = try? await engine.matchFilter(at: source)
    precondition(identical == nil)
    let badSize = try? await engine.matchFilter(at: directory.appendingPathComponent("filter.png"))
    precondition(badSize == nil)
    for name in ["ambre", "neon", "brume", "cacao", "argent", "encre"] {
        let selection = FilterSelection(id: name, intensity: 70)
        let edits = Adjustments(portraitEnabled: false, development: Development(filter: selection))
        try engine.export(edits, to: target, jpeg: false)
        let match = try await engine.matchFilter(at: target)
        print("Match • \(name) 70% → \(match.selection.id) \(match.selection.intensity)%")
        precondition(match.selection.id == name && abs(match.selection.intensity - 70) <= 5, name)
        if name == "ambre" {
            let reduced = try ExportOptions(scale: .custom, longEdge: 421).target(for: engine.size)
            try engine.export(edits, to: target, options: ExportOptions(jpeg: false), sourceSize: reduced)
            let scaled = try await engine.matchFilter(at: target)
            precondition(scaled.selection.id == name && abs(scaled.selection.intensity - 70) <= 5)
            print("OK • Match accepts a reduced export with rounded dimensions")
        }
    }
}
