import CoreImage
import Foundation

enum ExportScale: String, Codable, CaseIterable, Sendable {
    case original = "Original"
    case double = "×2"
    case quadruple = "×4"
    case custom = "Custom"
}

struct ExportOptions: Codable, Equatable, Sendable {
    var jpeg = true
    var quality = 96.0
    var scale: ExportScale = .original
    var longEdge = 3000
    var ai = false
    var sharpness = 0.0

    enum SizeError: String, LocalizedError {
        case invalid = "Set the long edge to a value between 1 and 16,384 pixels."
        case tooLarge =
            "Upscaling supports up to 64 megapixels and 16,384 pixels per side. Choose a smaller size."
        case aiLimit = "AI upscaling is limited to 4×. Choose a smaller size or switch to Faithful."
        var errorDescription: String? { rawValue }
    }

    // A batch without its reference can only be sized once each source is decoded.
    func plannedSize(for reference: CGSize?) throws -> CGSize? {
        if let reference { return try target(for: reference) }
        try validateLongEdge()
        return nil
    }

    private func validateLongEdge() throws {
        if scale == .custom && !(1...16384).contains(longEdge) { throw SizeError.invalid }
    }

    func target(for cropped: CGSize) throws -> CGSize {
        let edge = max(cropped.width, cropped.height)
        guard cropped.width >= 1, cropped.height >= 1, edge.isFinite else { throw SizeError.invalid }
        let factor: CGFloat
        switch scale {
        case .original: return cropped
        case .double: factor = 2
        case .quadruple: factor = 4
        case .custom:
            try validateLongEdge()
            factor = CGFloat(longEdge) / edge
        }
        let result = CGSize(
            width: max(1, (cropped.width * factor).rounded()),
            height: max(1, (cropped.height * factor).rounded()))
        if factor > 1 {
            guard max(result.width, result.height) <= 16384, result.width * result.height <= 64_000_000
            else { throw SizeError.tooLarge }
            if ai && factor > 4 { throw SizeError.aiLimit }
        }
        return result
    }

    static func lanczos(_ image: CIImage, to size: CGSize) -> CIImage {
        guard size != image.extent.size else { return image }
        let sx = size.width / image.extent.width
        let sy = size.height / image.extent.height
        return image.clampedToExtent()
            .applyingFilter(
                "CILanczosScaleTransform", parameters: [kCIInputScaleKey: sy, kCIInputAspectRatioKey: sx / sy]
            )
            .cropped(to: CGRect(origin: .zero, size: size))
    }

    @PhotoProcessing
    func resize(_ image: CIImage, context: CIContext) throws -> CIImage {
        let size = try target(for: image.extent.size)
        let larger = size.width > image.extent.width || size.height > image.extent.height
        let result: CIImage
        if larger && ai {
            result = try SuperResolution.upscale(image, to: size, context: context)
        } else {
            result = Self.lanczos(image, to: size)
        }
        guard sharpness > 0 else { return result }
        return result.clampedToExtent().applyingFilter(
            "CISharpenLuminance",
            parameters: [kCIInputSharpnessKey: sharpness / 100]
        ).cropped(to: result.extent)
    }
}
