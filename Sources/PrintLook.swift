import CoreImage
import Foundation

/// Prints layer over the current adjustments.
/// Saved styles and favorites rely on stable identifiers.
enum PrintLook: String, Codable, CaseIterable, Identifiable, Sendable {
    case silver, sage, sun, press, twilight, holiday, lantern, marine
    var id: String { "print-" + rawValue }

    var name: String {
        switch self {
        case .silver: "Baryta"
        case .sage: "Sage"
        case .sun: "High Noon"
        case .press: "Reportage"
        case .twilight: "Blue Streak"
        case .holiday: "Sunday"
        case .lantern: "Lantern"
        case .marine: "Open Sea"
        }
    }

    var detail: String {
        switch self {
        case .silver: "Warm grays, velvety blacks, and an ivory border."
        case .sage: "Muted greens, a subtle red halo, and textured paper."
        case .sun: "Golden light, soft skin tones, and creamy highlights."
        case .press: "High-contrast black and white, bold grain, and sprocket holes."
        case .twilight: "Deep blues and horizontal streaks of light."
        case .holiday: "Faded colors and a wide bottom border."
        case .lantern: "Plum shadows, orange highlights, and film edges."
        case .marine: "Clear blues, turquoise shadows, and rounded corners."
        }
    }

    var settings: PrintSettings {
        switch self {
        case .silver:
            PrintSettings(look: self, grain: 19, paper: 24, dust: 12, frame: .gallery, width: 8)
        case .sage:
            PrintSettings(
                look: self, grain: 18, bloom: 24, halation: 38, paper: 74, dust: 30, scratches: 20,
                frame: .negative, width: 22)
        case .sun:
            PrintSettings(look: self, grain: 13, bloom: 44, halation: 17, paper: 16, dust: 8)
        case .press:
            PrintSettings(look: self, grain: 55, paper: 24, dust: 54, scratches: 37, frame: .contact, width: 48)
        case .twilight:
            PrintSettings(look: self, grain: 29, bloom: 52, halation: 21, motion: 32, dust: 22, scratches: 12)
        case .holiday:
            PrintSettings(look: self, grain: 19, bloom: 18, paper: 56, dust: 24, frame: .instant, width: 50)
        case .lantern:
            PrintSettings(
                look: self, grain: 38, bloom: 23, halation: 67, paper: 12, dust: 49, scratches: 42,
                frame: .negative, width: 39)
        case .marine:
            PrintSettings(
                look: self, grain: 15, halation: 13, paper: 10, dust: 35, scratches: 21,
                frame: .slide, width: 52)
        }
    }

    /// Compute the sRGB response once per entry in the color lookup table.
    func tone(_ rgb: SIMD3<Double>) -> SIMD3<Double> {
        let y = min(1, max(0, 0.26 * rgb.x + 0.65 * rgb.y + 0.09 * rgb.z))
        let gray = SIMD3<Double>(repeating: y)
        let chroma = rgb - gray
        let low = (1 - y) * (1 - y)
        let high = y * y
        let mid = 4 * (1 - y) * y
        let contrast = SIMD3<Double>(repeating: (y - 0.5) * mid)
        switch self {
        case .silver:
            return gray + contrast * 0.24 + SIMD3(0.154, 0.128, 0.118) * low
                + SIMD3(0.002, -0.010, -0.020) * mid - SIMD3(0.161, 0.172, 0.184) * high
        case .sage:
            return rgb - chroma * 0.21 + SIMD3(0.018, 0.071, 0.052) * low
                + SIMD3(0.012, 0.042, -0.023) * mid - SIMD3(0.068, 0.061, 0.089) * high
        case .sun:
            return rgb - contrast * 0.20 + SIMD3(0.029, 0.031, 0.014) * low
                + SIMD3(0.065, 0.049, -0.022) * mid - SIMD3(0.014, 0.033, 0.082) * high
        case .press:
            return gray + contrast * 0.51 - SIMD3(repeating: 0.018 * high)
        case .twilight:
            return rgb + contrast * 0.20 + SIMD3(0.008, 0.029, 0.084) * low
                + SIMD3(-0.109, -0.026, 0.080) * mid - SIMD3(0.079, 0.038, 0.015) * high
        case .holiday:
            return rgb - chroma * 0.32 - contrast * 0.16 + SIMD3(0.117, 0.088, 0.103) * low
                + SIMD3(0.069, 0.007, -0.018) * mid - SIMD3(0.066, 0.086, 0.135) * high
        case .lantern:
            return rgb + chroma * 0.10 + contrast * 0.25 + SIMD3(0.075, 0.017, 0.086) * low
                + SIMD3(0.063, -0.018, -0.057) * mid - SIMD3(0.010, 0.055, 0.17) * high
        case .marine:
            return rgb + chroma * 0.16 + contrast * 0.13 + SIMD3(0.003, 0.065, 0.073) * low
                + SIMD3(-0.038, 0.040, 0.064) * mid - SIMD3(0.018, 0.02, 0.042) * high
        }
    }
}

struct PrintSettings: Codable, Equatable, Sendable {
    var look: PrintLook?
    var intensity = 100.0
    var color = 100.0
    var grain = 0.0
    var bloom = 0.0
    var halation = 0.0
    var motion = 0.0
    var angle = 0.0
    var paper = 0.0
    var dust = 0.0
    var scratches = 0.0
    var seed = 0
    var frame = PrintFrame.none
    var width = 35.0

    var strength: Double { min(1, max(0, intensity / 100)) }
    var colorStrength: Double { look == nil ? 0 : strength * min(1, max(0, color / 100)) }
    var needsGrade: Bool { strength > 0 && (colorStrength > 0 || grain > 0 || bloom > 0 || halation > 0 || motion > 0) }

    func finish(_ image: CIImage) -> CIImage {
        guard strength > 0 else { return image }
        let sheet = PrintTextures.apply(
            to: image, paper: paper * strength, dust: dust * strength, scratches: scratches * strength, seed: seed)
        return frame.apply(to: sheet, width: width, intensity: strength)
    }
}
