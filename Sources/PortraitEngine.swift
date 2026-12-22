import CoreImage
import Foundation
import ImageIO
import Vision

enum BokehStyle: String, CaseIterable, Codable, Sendable {
    // Saved styles use the original French labels as identifiers.
    case natural = "Naturel"
    case soft = "Velours"
    case ring = "Anneau"

    var name: String {
        switch self {
        case .natural: "Natural"
        case .soft: "Velvet"
        case .ring: "Ring"
        }
    }
}

struct Adjustments: Codable, Equatable, Sendable {
    var aperture = 2.8
    var softness = 3.0
    var edge = 0.0
    var highlights = 25.0
    var bokeh: BokehStyle = .natural
    var warmth = 0.0
    var saturation = 100.0
    var exposure = 0.0
    var vignette = 0.0
    var center = CGPoint(x: 0.5, y: 0.5)
    var radius = 32.0
    var radial = false
    var foreground = 0.0
    var subjectID: Int?
    var strokes: [MaskStroke] = []
    var depthEnabled = true
    var progression = 75.0
    var focusPoint: CGPoint?
    var portraitEnabled = true
    var flashUsesDepth = true
    var development = Development()
    var framing = Framing()

    var hasBackgroundEdits: Bool { warmth != 0 || saturation != 100 || exposure != 0 || vignette != 0 }
    var usesDepth: Bool { portraitEnabled && depthEnabled && progression > 0 }
    var needsFocus: Bool { portraitEnabled || hasBackgroundEdits || development.needsFlash }
}

private enum PhotoError: String, LocalizedError {
    case open = "Couldn’t open this photo. Try a JPEG, HEIC, or PNG file."
    case select = "No subject here. Click a subject or use radial focus."
    case render = "Couldn’t render this photo."
    case source = "Choose a different name to preserve the original photo."
    case write = "Couldn’t save the photo. Check the folder and available disk space."
    var errorDescription: String? { rawValue }
}

@globalActor
actor PhotoProcessing {
    static let shared = PhotoProcessing()
}

@PhotoProcessing
final class PortraitEngine {
    nonisolated let original: CGImage
    nonisolated let size: CGSize
    var hasSubject: Bool { defaultID != nil }
    var depthMap: DepthMap? {
        didSet {
            depth = depthMap.flatMap(ProgressiveBlur.init)
            distanceImage = nil
            for recipe in PhotoRecipe.all where recipe.camera.optics.flash > 0 {
                thumbnails.removeValue(forKey: recipe.id)
            }
        }
    }
    private var distanceImage: CIImage?

    private var depth: ProgressiveBlur?
    private let url: URL
    private let source: CGImageSource
    private let handler: VNImageRequestHandler
    private var observation: VNInstanceMaskObservation?
    private var subject: CIImage?
    private var defaultID: Int?
    private var activeID: Int?
    private static let context = CIContext(options: [.cacheIntermediates: false, .memoryTarget: 512])
    private static let recoveryContext = CIContext(options: [.cacheIntermediates: false, .useSoftwareRenderer: true])
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!

    init(url: URL, onDecoded: (@Sendable (CGImage) -> Void)? = nil) throws {
        guard url.isFileURL,
            let source = CGImageSourceCreateWithURL(url as CFURL, nil), CGImageSourceGetCount(source) > 0,
            let info = CGImageSourceCopyPropertiesAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), nil)
                as? [CFString: Any],
            let width = info[kCGImagePropertyPixelWidth] as? Int, width > 0,
            let height = info[kCGImagePropertyPixelHeight] as? Int, height > 0
        else { throw PhotoError.open }
        self.url = url.resolvingSymlinksInPath()
        self.source = source
        let rotated = (5...8).contains(info[kCGImagePropertyOrientation] as? Int ?? 1)
        size = rotated ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
        original = try Self.decode(source, limit: 1500)
        onDecoded?(original)
        _ = FilterPreset.warmUp
        handler = VNImageRequestHandler(cgImage: original)
        let request = VNGenerateForegroundInstanceMaskRequest()
        try? handler.perform([request])
        observation = request.results?.first
        if let index = instance(at: nil) { try? focus(on: index) }
        defaultID = activeID
    }

    private static func decode(_ source: CGImageSource, limit: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: limit,
        ]
        let index = CGImageSourceGetPrimaryImageIndex(source)
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary),
            CGImageSourceGetStatusAtIndex(source, index) == .statusComplete
        else { throw PhotoError.open }
        return image
    }

    private func instance(at point: CGPoint?) -> Int? {
        guard let observation, !observation.allInstances.isEmpty else { return nil }
        let mask = observation.instanceMask
        guard CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent8,
            CVPixelBufferLockBaseAddress(mask, .readOnly) == kCVReturnSuccess
        else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let pixels = CVPixelBufferGetBaseAddress(mask)?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let w = CVPixelBufferGetWidth(mask)
        let h = CVPixelBufferGetHeight(mask)
        let stride = CVPixelBufferGetBytesPerRow(mask)
        if let point {
            guard (0...1).contains(point.x), (0...1).contains(point.y) else { return nil }
            let x = min(w - 1, Int(point.x * CGFloat(w)))
            let y = min(h - 1, Int(point.y * CGFloat(h)))
            let index = Int(pixels[y * stride + x])
            return index == 0 ? nil : index
        }
        if observation.allInstances.count == 1 { return observation.allInstances.first }
        var counts = [Int](repeating: 0, count: 256)
        for y in 0..<h {
            for x in 0..<w { counts[Int(pixels[y * stride + x])] += 1 }
        }
        return observation.allInstances.max { counts[$0] < counts[$1] }
    }

    private func focus(on index: Int) throws {
        guard activeID != index else { return }
        guard
            let buffer = try? observation?.generateScaledMaskForImage(
                forInstances: IndexSet(integer: index), from: handler)
        else { throw PhotoError.select }
        subject = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
        activeID = index
    }

    func select(at point: CGPoint) throws -> Int? {
        guard let index = instance(at: point) else { throw PhotoError.select }
        try focus(on: index)
        return index == defaultID ? nil : index
    }

    private func mask(_ a: Adjustments, in rect: CGRect) throws -> CIImage {
        let scale = max(rect.width, rect.height) / 1500
        var mask: CIImage
        if !a.radial, let chosen = a.subjectID ?? defaultID {
            try focus(on: chosen)
            guard let subject else { throw PhotoError.select }
            mask = subject.transformed(
                by: CGAffineTransform(scaleX: rect.width / subject.extent.width, y: rect.height / subject.extent.height)
            )
            if a.edge != 0 {
                let effect = a.edge > 0 ? "CIMorphologyMaximum" : "CIMorphologyMinimum"
                mask = mask.clampedToExtent().applyingFilter(
                    effect, parameters: [kCIInputRadiusKey: abs(a.edge) * scale]
                ).cropped(to: rect)
            }
            if a.softness > 0 {
                mask = mask.clampedToExtent().applyingGaussianBlur(sigma: a.softness * scale * 0.48).cropped(to: rect)
            }
        } else {
            let radius = a.radius / 100
            let feather = 0.02 + a.softness * 0.012
            guard
                let gradient = CIFilter(
                    name: "CIRadialGradient",
                    parameters: [
                        kCIInputCenterKey: CIVector(x: a.center.x, y: 1 - a.center.y),
                        "inputRadius0": max(0, radius - feather), "inputRadius1": radius + feather,
                        "inputColor0": CIColor.white, "inputColor1": CIColor.black,
                    ])?.outputImage
            else { throw PhotoError.render }
            mask = gradient.transformed(by: CGAffineTransform(scaleX: rect.width, y: rect.height))
        }
        if a.foreground > 0 {
            let y = rect.height * a.foreground / 100
            let fade = min(y, rect.height * 0.045)
            guard
                let floor = CIFilter(
                    name: "CISmoothLinearGradient",
                    parameters: [
                        "inputPoint0": CIVector(x: 0, y: y - fade), "inputPoint1": CIVector(x: 0, y: y + fade),
                        "inputColor0": CIColor.white, "inputColor1": CIColor.black,
                    ])?.outputImage
            else { throw PhotoError.render }
            mask = mask.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: floor])
        }
        return try MaskStroke.applying(a.strokes, to: mask.cropped(to: rect), in: rect)
    }

    // Near objects have disparity 1. Lighting expects values that increase with distance.
    private func distance(in rect: CGRect) -> CIImage? {
        guard let map = depthMap, depth != nil else { return nil }
        if distanceImage == nil {
            let values = map.values.map { 1 - $0 }
            distanceImage = CIImage(
                bitmapData: values.withUnsafeBytes { Data($0) },
                bytesPerRow: map.width * MemoryLayout<Float>.size,
                size: CGSize(width: map.width, height: map.height), format: .Lf, colorSpace: nil)
        }
        return distanceImage?.clampedToExtent()
            .transformed(
                by: CGAffineTransform(
                    scaleX: rect.width / Double(map.width),
                    y: rect.height / Double(map.height))
            )
            .cropped(to: rect)
    }

    private func composite(_ photo: CGImage, _ a: Adjustments, showMask: Bool, showBlur: Bool = false) throws -> CIImage
    {
        var image = CIImage(cgImage: photo)
        let rect = image.extent
        if !showMask && !showBlur {
            image = a.development.denoise(image)
            if !a.needsFocus { return image }
        }
        let focus = try mask(a, in: rect)
        func mix(_ front: CIImage, over back: CIImage) -> CIImage {
            front.applyingFilter(
                "CIBlendWithMask", parameters: [kCIInputMaskImageKey: focus, kCIInputBackgroundImageKey: back]
            ).cropped(to: rect)
        }
        if showMask && !showBlur {
            let tint = CIImage(color: CIColor(red: 0, green: 0.49, blue: 1, alpha: 0.48))
            return mix(tint.composited(over: image), over: image)
        }
        if !showMask && !showBlur && a.development.needsFlash {
            image = a.development.illuminate(image, focus: focus, depth: a.flashUsesDepth ? distance(in: rect) : nil)
        }
        guard a.portraitEnabled else {
            if showBlur { return CIImage(color: .black).cropped(to: rect) }
            guard a.hasBackgroundEdits else { return image }
            let opaque = image.unpremultiplyingAlpha().settingAlphaOne(in: rect)
            let background = adjustBackground(opaque, a).applyingFilter(
                "CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: image])
            return mix(image, over: background)
        }
        let field =
            a.usesDepth
            ? try depth?.field(for: a, in: rect, subjectID: activeID, instances: observation?.instanceMask)
            : nil
        if showBlur {
            let intensity = field?.intensity ?? CIImage(color: .white)
            return mix(CIImage(color: .black), over: intensity).applyingFilter("CISRGBToneCurveToLinear")
        }
        let strength = a.highlights / 100
        let power = 1 + strength * 1.25
        let radius = max(rect.width, rect.height) * 0.032 / a.aperture
        let (amount, size, softness) =
            switch a.bokeh {
            case .natural: (strength * 0.7, 0.1, 0.35)
            case .soft: (0.0, 0.1, 1.0)
            case .ring: (0.85 + strength * 0.15, 0.19, 0.12)
            }
        func defocus(_ source: CIImage, radius: Double) -> CIImage {
            var result = source.applyingFilter(
                "CIBokehBlur",
                parameters: [
                    kCIInputRadiusKey: radius, "inputRingAmount": amount,
                    "inputRingSize": size, "inputSoftness": softness,
                ]
            )
            if a.bokeh == .soft { result = result.applyingGaussianBlur(sigma: radius * 0.25) }
            return result.cropped(to: source.extent).unpremultiplyingAlpha().settingAlphaOne(in: source.extent)
        }
        // Exclude the subject from the blur and normalize the remaining samples to prevent a halo.
        let input = mix(.clear, over: image).applyingFilter("CIGammaAdjust", parameters: ["inputPower": power])
        let blurred = try (field?.apply(to: input, radius: radius, blur: defocus) ?? defocus(input, radius: radius))
            .applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1 / power])
        var background = adjustBackground(blurred, a)
        // The bokeh normalization temporarily makes the background opaque.
        if [.premultipliedFirst, .premultipliedLast, .first, .last].contains(photo.alphaInfo) {
            background = background.applyingFilter(
                "CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: image])
        }
        return mix(image, over: background)
    }

    private func adjustBackground(_ image: CIImage, _ a: Adjustments) -> CIImage {
        var background = image
        if a.warmth != 0 {
            background = background.applyingFilter(
                "CITemperatureAndTint",
                parameters: [
                    "inputTargetNeutral": CIVector(x: 6500 / (1 + a.warmth * 0.0035), y: 0)
                ])
        }
        if a.saturation != 100 {
            background = background.applyingFilter(
                "CIColorControls", parameters: [kCIInputSaturationKey: a.saturation / 100])
        }
        if a.exposure != 0 {
            background = background.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: a.exposure])
        }
        if a.vignette > 0 {
            background = background.applyingFilter(
                "CIVignette", parameters: [kCIInputIntensityKey: a.vignette / 50, kCIInputRadiusKey: 1])
        }
        return background
    }

    // A transient Core Image failure can leave the preview or encoder without an image.
    private static func renderWithRetry<Value>(_ draw: (CIContext) -> Value?) throws -> Value {
        try Task.checkCancellation()
        if let result = draw(context) { return result }
        try Task.checkCancellation()
        guard let result = draw(recoveryContext) else { throw PhotoError.render }
        return result
    }

    // Keep all five blur radii during gestures and lower only the working resolution.
    private lazy var interactiveOriginal: CGImage = {
        guard max(original.width, original.height) > 1080 else { return original }
        return (try? Self.decode(source, limit: 1080)) ?? original
    }()

    private static func raster(_ image: CIImage, rect: CGRect? = nil) throws -> CGImage {
        try renderWithRetry {
            $0.createCGImage(image, from: rect ?? image.extent, format: .RGBA8, colorSpace: colorSpace)
        }
    }

    // Clipping warnings affect only the preview. The histogram and export keep the actual colors.
    func clipped(_ frame: CGImage) throws -> CGImage {
        let photo = CIImage(cgImage: frame)
        // Measure unpremultiplied colors and restore alpha once after adding the overlay.
        let opaque = photo.unpremultiplyingAlpha().settingAlphaOne(in: photo.extent)
        let luma = opaque.applyingFilter("CILinearToSRGBToneCurve")
            .applyingFilter(
                "CIColorMatrix",
                parameters: [
                    "inputRVector": CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0),
                    "inputGVector": CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0),
                    "inputBVector": CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0),
                ])
        let lows = luma.applyingFilter("CIColorThreshold", parameters: ["inputThreshold": 2.5 / 255])
        let highs = luma.applyingFilter("CIColorThreshold", parameters: ["inputThreshold": 252.5 / 255])
        let shadows = opaque.applyingFilter(
            "CIBlendWithMask",
            parameters: [
                kCIInputMaskImageKey: lows, kCIInputBackgroundImageKey: CIImage(color: .blue),
            ])
        let result = CIImage(color: .red).applyingFilter(
            "CIBlendWithMask",
            parameters: [
                kCIInputMaskImageKey: highs, kCIInputBackgroundImageKey: shadows,
            ])
        return try Self.raster(
            result.applyingFilter(
                "CISourceInCompositing",
                parameters: [kCIInputBackgroundImageKey: photo]
            ).cropped(to: photo.extent))
    }

    private var reference: (framing: Framing, photo: CGImage)?
    func originalView(_ framing: Framing) throws -> CGImage {
        if framing == Framing() { return original }
        if let reference, reference.framing == framing { return reference.photo }
        let source = CIImage(cgImage: original)
        let result = try Self.raster(framing.layout(for: source.extent.size).apply(source))
        reference = (framing, result)
        return result
    }

    private lazy var smallOriginal = try? Self.decode(source, limit: 240)
    private var thumbnails: [String: CGImage] = [:]
    func thumbnail(for edits: Adjustments) throws -> CGImage {
        try Task.checkCancellation()
        guard let smallOriginal else { throw PhotoError.open }
        let input = try composite(smallOriginal, edits, showMask: false)
        let cropped = edits.framing.layout(for: input.extent.size).apply(input)
        return try Self.raster(edits.development.finish(cropped))
    }

    func thumbnail(for look: PrintLook) throws -> CGImage {
        try Task.checkCancellation()
        if let result = thumbnails[look.id] { return result }
        guard let smallOriginal else { throw PhotoError.open }
        let image = Development(printing: look.settings).finish(CIImage(cgImage: smallOriginal))
        let result = try Self.raster(image)
        thumbnails[look.id] = result
        return result
    }

    func thumbnail(for recipe: PhotoRecipe) throws -> CGImage {
        try Task.checkCancellation()
        if let result = thumbnails[recipe.id] { return result }
        guard let smallOriginal else { throw PhotoError.open }
        // Use the same source without local edits to compare recipes.
        var settings = Adjustments(radial: !hasSubject, portraitEnabled: false)
        settings.development = Development().applying(recipe)
        let input = try composite(smallOriginal, settings, showMask: false)
        let result = try Self.raster(settings.development.finish(input))
        thumbnails[recipe.id] = result
        return result
    }

    func render(
        _ settings: Adjustments, showMask: Bool = false, showBlur: Bool = false,
        interactive: Bool = false
    ) throws -> CGImage {
        try Task.checkCancellation()
        let input = try composite(
            interactive ? interactiveOriginal : original, settings,
            showMask: showMask, showBlur: showBlur)
        let cropped = settings.framing.layout(for: input.extent.size).apply(input)
        let image = showMask || showBlur ? cropped : settings.development.finish(cropped)
        return try Self.raster(image)
    }

    private func fullSource() throws -> CGImage {
        let photo = try Self.decode(source, limit: Int(max(size.width, size.height)))
        guard CGSize(width: photo.width, height: photo.height) == size else { throw PhotoError.open }
        return photo
    }

    private func output(_ settings: Adjustments, options: ExportOptions, photo: CGImage, sourceSize: CGSize? = nil)
        throws -> CIImage
    {
        let base = try composite(photo, settings, showMask: false)
        // Image I/O may round the short edge differently from the export size shown in the editor.
        let input = sourceSize ?? size
        let framed = settings.framing.layout(for: input).apply(ExportOptions.lanczos(base, to: input))
        let scaled = try options.resize(framed, context: Self.context)
        try Task.checkCancellation()
        return settings.development.finish(scaled)
    }

    @PhotoProcessing
    final class Inspection {
        let before: CIImage
        let after: CIImage
        let compareAI: Bool

        init(before: CIImage, after: CIImage, compareAI: Bool) {
            self.before = before
            self.after = after
            self.compareAI = compareAI
        }

        func detail(at point: CGPoint, pixels: CGSize) throws -> (CGImage, CGImage, Bool) {
            let size = after.extent.size
            let width = min(pixels.width, size.width)
            let height = min(pixels.height, size.height)
            let x = min(size.width - width, max(0, (point.x * size.width - width / 2).rounded()))
            let y = min(size.height - height, max(0, ((1 - point.y) * size.height - height / 2).rounded()))
            let region = CGRect(x: x, y: y, width: width, height: height)
            return try (
                PortraitEngine.raster(before, rect: region), PortraitEngine.raster(after, rect: region), compareAI
            )
        }
    }

    func inspect(_ settings: Adjustments, options: ExportOptions) throws -> Inspection {
        let frame = settings.framing.layout(for: size)
        let target = try options.target(for: frame.size)
        let photo = try fullSource()
        let result = try output(settings, options: options, photo: photo)
        let ai = options.ai && max(target.width, target.height) > max(frame.size.width, frame.size.height)
        let reference: CIImage
        if ai {
            var faithful = options
            faithful.ai = false
            reference = try output(settings, options: faithful, photo: photo)
        } else {
            reference = ExportOptions.lanczos(frame.apply(CIImage(cgImage: photo)), to: target)
        }
        return Inspection(before: reference, after: result, compareAI: ai)
    }

    func export(_ settings: Adjustments, to destination: URL, jpeg: Bool) throws {
        try export(settings, to: destination, options: ExportOptions(jpeg: jpeg))
    }

    // A single export must also protect every other original in the batch.
    func protectOriginals(at destination: URL, batch: [URL]) throws {
        try Self.protectFiles([url] + batch, at: destination)
    }

    nonisolated static func protectFiles(_ originals: [URL], at destination: URL) throws {
        guard destination.isFileURL else { throw PhotoError.source }
        let target = destination.resolvingSymlinksInPath()
        let outputID = try? target.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
        for file in originals {
            try Task.checkCancellation()
            let original = file.resolvingSymlinksInPath()
            guard target != original else { throw PhotoError.source }
            if let outputID,
                let sourceID = try? original.resourceValues(forKeys: [.fileResourceIdentifierKey])
                    .fileResourceIdentifier,
                sourceID.isEqual(outputID)
            {
                throw PhotoError.source
            }
        }
    }

    func export(
        _ settings: Adjustments, to destination: URL, options: ExportOptions, protecting batch: [URL] = [],
        sourceSize: CGSize? = nil
    ) throws {
        try protectOriginals(at: destination, batch: batch)
        let input = sourceSize ?? size
        guard (1...size.width).contains(input.width), (1...size.height).contains(input.height) else {
            throw ExportOptions.SizeError.invalid
        }
        _ = try options.target(for: settings.framing.size(for: input))
        let photo = try input == size ? fullSource() : Self.decode(source, limit: Int(max(input.width, input.height)))
        let image = try output(settings, options: options, photo: photo, sourceSize: input)
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        let data = try Self.renderWithRetry { context in
            options.jpeg
                ? context.jpegRepresentation(
                    of: image, colorSpace: Self.colorSpace,
                    options: [quality: min(1, max(0.01, options.quality / 100))])
                : context.pngRepresentation(of: image, format: .RGBA8, colorSpace: Self.colorSpace)
        }
        try Task.checkCancellation()
        // AI upscaling can take several seconds. Recheck links before writing.
        try protectOriginals(at: destination, batch: batch)
        do { try data.write(to: destination, options: .atomic) } catch { throw PhotoError.write }
    }
}

extension PortraitEngine {
    struct FilterMatch: Sendable {
        let selection: FilterSelection
        let reference: CGImage
        let preview: CGImage
    }

    enum MatchError: String, LocalizedError {
        case size = "Choose a copy with the same proportions and orientation as the original."
        case weak = "No close match. Try the same photo with only the filter applied, without a crop or frame."
        var errorDescription: String? { rawValue }
    }

    /// Approximate the color difference on an aligned pair. Compare to the original, never the active edits.
    func matchFilter(at url: URL) async throws -> FilterMatch {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard url.isFileURL, let target = CGImageSourceCreateWithURL(url as CFURL, nil),
            CGImageSourceGetCount(target) > 0,
            let info = CGImageSourceCopyPropertiesAtIndex(target, CGImageSourceGetPrimaryImageIndex(target), nil)
                as? [CFString: Any],
            let w = info[kCGImagePropertyPixelWidth] as? Int, let h = info[kCGImagePropertyPixelHeight] as? Int
        else { throw PhotoError.open }
        let rotated = (5...8).contains(info[kCGImagePropertyOrientation] as? Int ?? 1)
        let copy = CGSize(width: rotated ? h : w, height: rotated ? w : h)
        let scale = max(copy.width, copy.height) / max(size.width, size.height)
        guard scale > 0, abs(copy.width - size.width * scale) <= 0.5,
            abs(copy.height - size.height * scale) <= 0.5
        else { throw MatchError.size }
        let before = try Self.decode(source, limit: 192)
        let reference = try Self.decode(target, limit: 192)
        let input = CIImage(cgImage: before)
        let linear = CGColorSpace(name: CGColorSpace.linearSRGB)!
        func pixels(_ image: CIImage) -> [SIMD4<Float>] {
            var samples = [SIMD4<Float>](repeating: .zero, count: before.width * before.height)
            Self.context.render(
                image, toBitmap: &samples, rowBytes: before.width * 16, bounds: input.extent,
                format: .RGBAf, colorSpace: linear)
            return samples
        }
        let original = pixels(input)
        let edited = pixels(ExportOptions.lanczos(CIImage(cgImage: reference), to: input.extent.size))
        let usable = original.indices.filter { original[$0].w > 0.99 && edited[$0].w > 0.99 }
        var baseline = 0.0
        for index in usable {
            let diff = edited[index] - original[index]
            baseline += Double((diff * diff).sum())
        }
        guard usable.count >= 256, baseline > 0.00001 * Double(usable.count) else { throw MatchError.weak }

        // Intensity mixes linear RGB. Fit the bounded least-squares coefficient for each preset.
        var best: FilterSelection?
        var bestError = baseline
        for preset in FilterPreset.all {
            try Task.checkCancellation()
            let candidate = autoreleasepool {
                pixels(FilterSelection(id: preset.id, intensity: 100).apply(to: input))
            }
            var projection = 0.0, energy = 0.0
            for index in usable {
                let delta = candidate[index] - original[index]
                projection += Double((delta * (edited[index] - original[index])).sum())
                energy += Double((delta * delta).sum())
            }
            guard energy > 0, projection > 0 else { continue }
            let mix = (min(1, projection / energy) * 100).rounded() / 100
            let error = baseline - 2 * mix * projection + mix * mix * energy
            if error < bestError {
                bestError = error
                best = FilterSelection(id: preset.id, intensity: (mix * 100).rounded())
            }
            await Task.yield()
        }
        // A weak improvement or a large absolute residual is more likely a mismatched scene.
        guard let best, bestError < 0.65 * baseline, bestError < 0.025 * Double(usable.count) else {
            throw MatchError.weak
        }
        let preview = try Self.raster(best.apply(to: input))
        return FilterMatch(selection: best, reference: reference, preview: preview)
    }
}
