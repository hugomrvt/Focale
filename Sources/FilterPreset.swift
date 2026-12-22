import CoreImage
import Foundation

// Documents can only address installed presets. They never supply paths or arbitrary Core Image filters.
struct FilterSelection: Codable, Equatable, Sendable {
    let id: String
    var intensity: Double
    var preset: FilterPreset? { FilterPreset.all.first { $0.id == id } }
    var name: String { preset?.name ?? "Unavailable filter" }
    var isValid: Bool { (0...100).contains(intensity) && preset != nil }

    func apply(to image: CIImage) -> CIImage {
        guard intensity > 0, let preset else { return image }
        let result = preset.steps.reduce(image) { $1.apply(to: $0) }
        guard intensity < 100 else { return result }
        let amount = intensity / 100
        return result.blended(over: image, mask: CIImage(color: .white).adjustRGB(amount), in: image.extent)
    }
}

struct FilterPreset: Decodable, Identifiable, Sendable {
    let id: String
    let name: String
    let collection: String
    let version: Int
    let intensity: Double
    let steps: [Step]

    var selection: FilterSelection { FilterSelection(id: id, intensity: intensity) }

    private static let folder = Bundle.main.resourceURL?.appendingPathComponent("Filters", isDirectory: true)
    private static let catalog: [Self] = {
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent("Catalog.json")),
            let entries = try? JSONDecoder().decode([Self].self, from: data),
            Set(entries.map(\.id)).count == entries.count
        else { return [] }
        return entries.filter { entry in
            entry.version == 1 && (0...100).contains(entry.intensity) && !entry.steps.isEmpty
                && entry.steps.allSatisfy(\.valid)
        }
    }()

    static let all = catalog.filter { preset in
        preset.steps.compactMap(\.file).allSatisfy { cubes[$0] != nil }
    }

    // Parse once while the first photo opens, before the gallery requests thumbnails.
    static let warmUp: Void = {
        Task.detached(priority: .utility) { _ = cubes }
    }()

    static let cubes: [String: ColorCube] = {
        guard let folder else { return [:] }
        let files = Set(catalog.flatMap(\.steps).compactMap(\.file))
        var result: [String: ColorCube] = [:]
        for file in files {
            if let data = try? Data(contentsOf: folder.appendingPathComponent(file)) {
                result[file] = ColorCube(data)
            }
        }
        return result
    }()

    struct Step: Decodable, Sendable {
        enum Operation: String, Decodable, Sendable {
            case cube, grade, grain, glow, leak, texture, negative, pixelate, posterize, motion, zoom
            case soft, sepia, thermal, vignette, fringe, edges, noir, hue, invertHighlights, prism, contrast
        }

        let op: Operation
        let file: String?
        let amount: Double?
        let exposure, contrast, saturation, warmth, tint, shadows, highlights, low, high: Double?
        let curve: [Double]?
        let bloom, halation, haze, dust, scratches, paper: Double?

        var valid: Bool {
            if op == .cube {
                return file?.range(of: #"^[a-zA-Z0-9_-]+\.cube$"#, options: .regularExpression) != nil
            }
            return file == nil && (0...100).contains(amount ?? 0)
                && (-3...3).contains(exposure ?? 0)
                && [contrast, saturation, warmth, tint, shadows, highlights, low, high]
                    .allSatisfy { (-100...100).contains($0 ?? 0) }
                && [bloom, halation, haze, dust, scratches, paper].allSatisfy { (0...100).contains($0 ?? 0) }
                && (curve == nil || (curve?.count == 5 && curve?.allSatisfy { (0...100).contains($0) } == true))
        }

        func apply(to image: CIImage) -> CIImage {
            let rect = image.extent
            let scale = max(rect.width, rect.height) / 1500
            let weight = (amount ?? 100) / 100
            let center = CIVector(x: rect.midX, y: rect.midY)
            switch op {
            case .cube:
                guard let file, let cube = FilterPreset.cubes[file] else { return image }
                return cube.apply(to: image)
            case .grade:
                return Development(
                    exposure: exposure ?? 0, contrast: contrast ?? 0, highlights: highlights ?? 0,
                    shadows: shadows ?? 0, temperature: warmth ?? 0, tint: tint ?? 0,
                    saturation: saturation ?? 0, shadowTone: low ?? 0, highlightTone: high ?? 0,
                    curve: curve ?? [0, 25, 50, 75, 100]
                ).finish(image)
            case .glow:
                return image.diffused(
                    bloom: (bloom ?? 0) / 100, halo: (halation ?? 0) / 100, veil: (haze ?? 0) / 100, scale: scale)
            case .grain:
                return image.applyingFilter("CILinearToSRGBToneCurve")
                    .grained(weight, cellSize: max(0.65, scale), structure: 0.6)
                    .applyingFilter("CISRGBToneCurveToLinear")
            case .texture:
                return PrintTextures.apply(
                    to: image, paper: paper ?? 0, dust: dust ?? 0, scratches: scratches ?? 0, seed: 35)
            case .leak: return image.edgeLight(weight, right: false)
            case .fringe: return image.fringes(amount: weight)
            case .vignette:
                return image.applyingFilter(
                    "CIVignette",
                    parameters: [
                        kCIInputIntensityKey: 2 * weight, kCIInputRadiusKey: min(rect.width, rect.height) * 0.43,
                    ])
            case .motion:
                return image.clampedToExtent().applyingFilter(
                    "CIMotionBlur",
                    parameters: [
                        kCIInputRadiusKey: 48 * scale * weight, kCIInputAngleKey: -0.15,
                    ]
                ).cropped(to: rect)
            case .zoom:
                return image.clampedToExtent().applyingFilter(
                    "CIZoomBlur", parameters: [kCIInputCenterKey: center, "inputAmount": 35 * weight]
                ).cropped(to: rect)
            case .soft:
                return image.clampedToExtent().applyingGaussianBlur(sigma: 5 * weight * scale).cropped(to: rect)
            case .pixelate:
                return image.clampedToExtent().applyingFilter(
                    "CIPixellate",
                    parameters: [kCIInputScaleKey: max(2, 40 * weight * scale), kCIInputCenterKey: center]
                ).cropped(to: rect)
            case .prism:
                let echo = image.clampedToExtent().transformed(
                    by: CGAffineTransform(translationX: rect.width * 0.09, y: rect.height * 0.02))
                return echo.blended(over: image, mask: CIImage(color: .white).adjustRGB(0.55 * weight), in: rect)
            case .sepia: return image.applyingFilter("CISepiaTone", parameters: [kCIInputIntensityKey: weight])
            case .noir: return image.applyingFilter("CIPhotoEffectNoir")
            case .thermal: return image.applyingFilter("CIThermal")
            case .edges: return image.applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 8 * weight])
            case .hue: return image.applyingFilter("CIHueAdjust", parameters: [kCIInputAngleKey: weight * .pi * 2])
            case .contrast:
                return image.clampedToExtent().applyingFilter(
                    "CIUnsharpMask",
                    parameters: [
                        kCIInputRadiusKey: 18 * scale, kCIInputIntensityKey: weight,
                    ]
                ).cropped(to: rect)
            case .negative, .posterize, .invertHighlights:
                let rgb = image.applyingFilter("CILinearToSRGBToneCurve")
                let output: CIImage
                switch op {
                case .posterize:
                    output = rgb.applyingFilter("CIColorPosterize", parameters: ["inputLevels": 2 + 16 * weight])
                case .invertHighlights:
                    output = rgb.applyingFilter(
                        "CIMinimumCompositing",
                        parameters: [
                            kCIInputBackgroundImageKey: rgb.applyingFilter("CIColorInvert")
                        ]
                    ).applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: 1])
                default: output = rgb.applyingFilter("CIColorInvert")
                }
                return output.applyingFilter("CISRGBToneCurveToLinear")
            }
        }
    }
}

/// Display-referred sRGB, unit domain, red varying fastest. Rows become premultiplied RGBA floats.
struct ColorCube: Sendable {
    let size: Int
    let rgba: Data

    init?(_ data: Data) {
        guard data.count <= 16 * 1024 * 1024, let text = String(data: data, encoding: .utf8) else { return nil }
        var n = 0
        var rows: [SIMD4<Float>] = []
        for line in text.split(whereSeparator: \.isNewline) {
            let values = line.prefix { $0 != "#" }.split(whereSeparator: \.isWhitespace)
            guard let first = values.first else { continue }
            switch first {
            case "TITLE": continue
            case "LUT_3D_SIZE":
                guard n == 0, values.count == 2, let side = Int(values[1]), side == 33 || side == 65 else { return nil }
                n = side
                rows.reserveCapacity(n * n * n)
            case "DOMAIN_MIN", "DOMAIN_MAX":
                let endpoint: Float = first == "DOMAIN_MIN" ? 0 : 1
                guard values.count == 4, values.dropFirst().allSatisfy({ Float($0) == endpoint }) else { return nil }
            default:
                guard rows.count < n * n * n, values.count == 3, let r = Float(first),
                    let g = Float(values[1]), let b = Float(values[2]),
                    (0...1).contains(r), (0...1).contains(g), (0...1).contains(b)
                else { return nil }
                rows.append(SIMD4(r, g, b, 1))
            }
        }
        guard n > 0, rows.count == n * n * n else { return nil }
        size = n
        rgba = rows.withUnsafeBytes { Data($0) }
    }

    func apply(to linear: CIImage) -> CIImage {
        linear.applyingFilter("CILinearToSRGBToneCurve").applyingFilter(
            "CIColorCube", parameters: ["inputCubeDimension": size, "inputCubeData": rgba]
        ).applyingFilter("CISRGBToneCurveToLinear")
    }
}
