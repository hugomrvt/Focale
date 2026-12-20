import CoreImage
import CoreML
import Foundation

/// The 34 convolutions with 3×3 kernels need 34 pixels of context on each side.
/// Allow two extra pixels for downsampling.
@PhotoProcessing
enum SuperResolution {
    private static let tile = 256
    private static let margin = 36
    private static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private static var loadedModel: MLModel?

    private enum Failure: String, LocalizedError {
        case model = "The AI model is unavailable on this Mac. Switch to Faithful."
        case size = "AI upscaling supports 1× to 4×, up to 64 megapixels and 16,384 pixels per side."
        case render = "AI upscaling failed. Choose a smaller size or switch to Faithful."
        var errorDescription: String? { rawValue }
    }

    private static func model() throws -> MLModel {
        if let loadedModel { return loadedModel }
        guard let url = Bundle.main.url(forResource: "SuperResolution", withExtension: "mlmodelc"),
            let model = try? MLModel(contentsOf: url, configuration: MLModelConfiguration()),
            let input = model.modelDescription.inputDescriptionsByName["image"]?.imageConstraint,
            input.pixelsWide == tile, input.pixelsHigh == tile
        else { throw Failure.model }
        loadedModel = model
        return model
    }

    /// Assemble the tiles at the final output size, even for intermediate scales.
    /// Keep the alpha channel separate from the network input.
    static func upscale(_ input: CIImage, to size: CGSize, context: CIContext) throws -> CIImage {
        try Task.checkCancellation()
        let frame = input.extent
        guard size.width <= 16_384, size.height <= 16_384, size.width * size.height <= 64_000_000,
            size.width.rounded() == size.width, size.height.rounded() == size.height,
            frame.width >= 1, frame.height >= 1, frame == frame.integral,
            (frame.width...frame.width * 4).contains(size.width),
            (frame.height...frame.height * 4).contains(size.height)
        else { throw Failure.size }
        let model = try model()
        guard
            let flat = context.createCGImage(input, from: frame, format: .RGBA8, colorSpace: colorSpace),
            let canvas = CGContext(
                data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                space: colorSpace, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failure.render }
        canvas.interpolationQuality = .none
        let photo = CIImage(cgImage: flat)
        let rgb = photo.unpremultiplyingAlpha().settingAlphaOne(in: photo.extent).clampedToExtent()
        let sx = size.width / frame.width
        let sy = size.height / frame.height
        let step = tile - 2 * margin
        for y in stride(from: 0, to: flat.height, by: step) {
            for x in stride(from: 0, to: flat.width, by: step) {
                try Task.checkCancellation()
                try autoreleasepool {
                    let region = CGRect(x: x - margin, y: y - margin, width: tile, height: tile)
                    let source = try predict(rgb, region: region, context: context, model: model)
                    // Round the tile boundaries so adjacent tiles meet at the same pixel,
                    // even for custom sizes and odd aspect ratios.
                    let x0 = (CGFloat(x) * sx).rounded()
                    let y0 = (CGFloat(y) * sy).rounded()
                    let x1 = min(size.width, (CGFloat(x + step) * sx).rounded())
                    let y1 = min(size.height, (CGFloat(y + step) * sy).rounded())
                    let output = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
                    let scaled = resize(source, sx: sx / 4, sy: sy / 4)
                    guard let part = context.createCGImage(scaled, from: output, format: .RGBA8, colorSpace: colorSpace)
                    else { throw Failure.render }
                    canvas.draw(part, in: output)
                }
            }
        }
        try Task.checkCancellation()
        guard let mosaic = canvas.makeImage() else { throw Failure.render }
        let alpha = resize(photo.clampedToExtent(), sx: sx, sy: sy).cropped(to: CGRect(origin: .zero, size: size))
        return CIImage(cgImage: mosaic).applyingFilter(
            "CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: alpha])
    }

    private static func resize(_ image: CIImage, sx: CGFloat, sy: CGFloat) -> CIImage {
        if sx == 1, sy == 1 { return image }
        return image.applyingFilter(
            "CILanczosScaleTransform", parameters: [kCIInputScaleKey: sy, kCIInputAspectRatioKey: sx / sy])
    }

    private static func predict(_ rgb: CIImage, region: CGRect, context: CIContext, model: MLModel) throws -> CIImage {
        guard let patch = context.createCGImage(rgb, from: region, format: .RGBA8, colorSpace: colorSpace),
            let constraint = model.modelDescription.inputDescriptionsByName["image"]?.imageConstraint,
            let value = try? MLFeatureValue(cgImage: patch, constraint: constraint, options: [:]),
            let features = try? MLDictionaryFeatureProvider(dictionary: ["image": value]),
            let prediction = try? model.prediction(from: features),
            let buffer = prediction.featureValue(for: "enhanced")?.imageBufferValue,
            CVPixelBufferGetWidth(buffer) == tile * 4, CVPixelBufferGetHeight(buffer) == tile * 4
        else { throw Failure.render }
        return CIImage(cvPixelBuffer: buffer, options: [.colorSpace: colorSpace])
            .transformed(by: CGAffineTransform(translationX: region.minX * 4, y: region.minY * 4))
    }
}
