import CoreImage
import Foundation
import os

/// Global adjustments. Background edits and masks are handled separately.
struct Development: Codable, Equatable, Sendable {
    var camera: CameraProfile = .neutral
    var film: FilmProfile = .neutral
    var intensity = 100.0

    var exposure = 0.0, contrast = 0.0, highlights = 0.0, shadows = 0.0, whites = 0.0, blacks = 0.0
    var temperature = 0.0, tint = 0.0, saturation = 0.0, vibrance = 0.0, shadowTone = 0.0, highlightTone = 0.0
    var curve: [Double] = [0, 25, 50, 75, 100]
    var sharpen = 0.0, texture = 0.0, clarity = 0.0, noiseReduction = 0.0
    var vignette = 0.0, edgeSoftness = 0.0, aberration = 0.0
    var grain = 0.0, grainSize = 50.0, grainStructure = 50.0
    var bloom = 0.0, halation = 0.0, glare = 0.0, leak = 0.0
    var flash = 0.0, flashDistance = 50.0, flashFalloff = 50.0
    // Build 5 styles omit this field and retain their original rendering.
    var filter: FilterSelection?
    var printing: PrintSettings?
    var printSettings: PrintSettings {
        get { printing ?? PrintSettings() }
        set { printing = newValue == PrintSettings() ? nil : newValue }
    }

    func applying(_ recipe: PhotoRecipe) -> Self {
        if recipe == .afterglow {
            // This full look also supplies manual adjustments, as in the web demo.
            return Self(
                camera: recipe.camera, film: recipe.film, intensity: 85, contrast: 18, highlights: -22, shadows: 12,
                temperature: 28, tint: 12, vignette: 24, grain: 17, halation: 54)
        }
        var next = self
        next.camera = recipe.camera
        next.film = recipe.film
        return next
    }

    var withoutProfile: Self {
        var next = withoutCamera
        next.printing = nil
        return next
    }

    var withoutCamera: Self {
        var next = self
        next.camera = .neutral
        next.film = .neutral
        return next
    }

    private var amount: Double { clamp(intensity / 100) }
    // Store the relative flash adjustment in styles and show the actual power in the editor.
    var cameraFlash: Double { amount * camera.optics.flash }
    var flashIntensity: Double {
        get { min(100, max(0, flash + cameraFlash)) }
        set { flash = newValue - cameraFlash }
    }
    private var flashPower: Double { flashIntensity / 100 }
    var needsFlash: Bool { flashPower > 0 }

    func denoise(_ image: CIImage) -> CIImage {
        guard noiseReduction > 0 else { return image }
        let strength = clamp(noiseReduction / 100)
        let filtered = image.opaqueRGB.clampedToExtent().applyingFilter(
            "CINoiseReduction", parameters: ["inputNoiseLevel": 0.09 * strength, "inputSharpness": 0.12]
        )
        return filtered.withAlpha(from: image)
    }

    /// The depth map is normalized with black near the camera. The subject mask
    /// keeps the selected face lit even when its depth estimate is uncertain.
    func illuminate(_ image: CIImage, focus: CIImage, depth: CIImage?) -> CIImage {
        let power = flashPower
        guard power > 0 else { return image }
        let distance = clamp(flashDistance / 100)
        let falloff = clamp(flashFalloff / 100)
        var mask = focus
        if let depth {
            let proximity = depth.adjustRGB(-1, bias: 1).applyingFilter(
                "CIGammaAdjust", parameters: ["inputPower": 0.7 + 3.2 * falloff])
            mask = focus.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: proximity])
        }
        let bright = image.applyingFilter(
            "CIExposureAdjust", parameters: [kCIInputEVKey: power * (1.95 - 1.7 * distance)])
        let dark = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: -power * (0.2 + 1.7 * falloff)])
        return bright.blended(over: dark, mask: mask, in: image.extent)
    }

    /// Run once at the final render dimensions, including the grain.
    func finish(_ image: CIImage) -> CIImage {
        let sheet = printSettings
        return sheet.finish(grade(image, sheet: sheet))
    }

    private func grade(_ image: CIImage, sheet: PrintSettings) -> CIImage {
        let weight = amount
        let isProfile = weight > 0 && (camera != .neutral || film != .neutral)
        // Flash and noise reduction run earlier, so changing only those settings
        // can skip the color lookup table.
        if !isProfile && !sheet.needsGrade && (filter?.intensity ?? 0) == 0
            && withoutProfile
                == Self(
                    intensity: intensity, noiseReduction: noiseReduction, grainSize: grainSize,
                    grainStructure: grainStructure, flash: flash, flashDistance: flashDistance,
                    flashFalloff: flashFalloff, filter: filter)
        {
            return image
        }

        let lens = camera.optics
        let rect = image.extent
        let unit = max(rect.width, rect.height) / 1500
        let radius = radialMask(in: rect, start: 0.23, end: 0.70)
        var result = image.opaqueRGB
        if exposure != 0 {
            result = result.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: min(3, max(-3, exposure))])
        }
        if let filter { result = filter.apply(to: result) }
        result = result.details(texture, radius: 2 * unit)
        result = result.details(clarity + lens.clarity * weight, radius: 11 * unit)
        if lens.sharpness * weight > 0 {
            // Light falloff in resolving power, independent from the vignette.
            let center = result.details(lens.sharpness * weight, radius: 1.55 * unit)
            result = result.blended(over: center, mask: radius, in: rect)
        }
        result = result.details(sharpen, radius: max(0.7, 0.9 * unit))
        let soft = clamp((edgeSoftness + weight * lens.edge) / 100)
        if soft > 0 {
            result = result.blur(soft * 7 * unit).blended(over: result, mask: radius, in: rect)
        }
        let shift = clamp((aberration + weight * lens.fringe) / 100)
        if shift > 0 { result = result.fringes(amount: shift) }

        let motion = clamp(sheet.motion / 100) * sheet.strength
        if motion > 0 {
            let streak = result.clampedToExtent().applyingFilter(
                "CIMotionBlur",
                parameters: [kCIInputRadiusKey: motion * 46 * unit, kCIInputAngleKey: sheet.angle * .pi / 180]
            ).cropped(to: rect)
            let mix = CIImage(color: .white).adjustRGB(motion)
            result = streak.blended(over: result, mask: mix, in: rect)
        }
        let diffusion = clamp((bloom + weight * lens.bloom + sheet.strength * sheet.bloom) / 100)
        let halo = clamp((halation + weight * lens.halation + sheet.strength * sheet.halation) / 100)
        let veil = clamp((glare + weight * lens.glare) / 100)
        if diffusion + halo + veil > 0 {
            result = result.diffused(bloom: diffusion, halo: halo, veil: veil, scale: unit)
        }
        let lightLeak = clamp((leak + weight * lens.leak) / 100)
        if lightLeak > 0 {
            let right = camera == .lca ? weight : 0
            if right > 0 { result = result.edgeLight(lightLeak * right, right: true) }
            if right < 1 { result = result.edgeLight(lightLeak * (1 - right), right: false) }
        }
        let vignettePower = clamp((vignette + weight * lens.vignette) / 100)
        if vignettePower > 0 {
            let edge = radius.applyingFilter("CIGammaAdjust", parameters: ["inputPower": 1.45])
            result = result.adjustRGB(1 - 0.97 * vignettePower).blended(over: result, mask: edge, in: rect)
        }

        // Work in display-referred values for the print response and the grain.
        result = result.applyingFilter("CILinearToSRGBToneCurve")
        let cube = ColorResponse(self, optics: lens, weight: weight)
        result = result.applyingFilter(
            "CIColorCube", parameters: ["inputCubeDimension": ColorResponse.side, "inputCubeData": cube.table()])
        let filmGrain = film.grain * weight * (1 - 0.82 * lens.pastel * weight)
        let noise = clamp((grain + filmGrain + sheet.strength * sheet.grain) / 100)
        if noise > 0 {
            result = result.grained(
                noise, cellSize: max(0.65, unit) * (0.32 + clamp(grainSize / 100) * 1.55),
                structure: clamp(grainStructure / 100))
        }
        return result.applyingFilter("CISRGBToneCurveToLinear").withAlpha(from: image)
    }
}

private func clamp(_ value: Double) -> Double { max(0, min(1, value)) }

private func radialMask(in rect: CGRect, start: Double, end: Double) -> CIImage {
    let gradient =
        CIFilter(
            name: "CIRadialGradient",
            parameters: [
                kCIInputCenterKey: CIVector(x: 0.5, y: 0.5), "inputRadius0": start, "inputRadius1": end,
                "inputColor0": CIColor.black, "inputColor1": CIColor.white,
            ])?.outputImage ?? CIImage(color: .black)
    return gradient.transformed(
        by: CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: rect.width, y: rect.height)
    ).cropped(to: rect)
}

extension CIImage {
    fileprivate var opaqueRGB: CIImage { unpremultiplyingAlpha().settingAlphaOne(in: extent) }

    fileprivate func withAlpha(from input: CIImage) -> CIImage {
        cropped(to: input.extent).applyingFilter(
            "CISourceInCompositing", parameters: [kCIInputBackgroundImageKey: input])
    }

    func blended(over image: CIImage, mask: CIImage, in rect: CGRect) -> CIImage {
        applyingFilter(
            "CIBlendWithMask", parameters: [kCIInputMaskImageKey: mask, kCIInputBackgroundImageKey: image]
        ).cropped(to: rect)
    }

    func adjustRGB(_ gain: Double, bias: Double = 0) -> CIImage {
        applyingFilter(
            "CIColorMatrix",
            parameters: [
                "inputRVector": CIVector(x: gain, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: gain, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: gain, w: 0),
                "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0),
            ])
    }

    fileprivate func blur(_ sigma: Double) -> CIImage {
        clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: extent)
    }

    fileprivate func details(_ amount: Double, radius: Double) -> CIImage {
        if amount == 0 { return self }
        if amount < 0 { return blur(radius * clamp(-amount / 100) * 0.6) }
        return clampedToExtent().applyingFilter(
            "CIUnsharpMask", parameters: [kCIInputRadiusKey: radius, kCIInputIntensityKey: min(amount / 65, 1.5)]
        ).cropped(to: extent)
    }

    func fringes(amount: Double) -> CIImage {
        let zoom = 1 + 0.0048 * amount
        let transform = CGAffineTransform(translationX: extent.midX, y: extent.midY)
            .scaledBy(x: zoom, y: zoom).translatedBy(x: -extent.midX, y: -extent.midY)
        let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
        let green = transformed(by: transform).applyingFilter(
            "CIColorMatrix", parameters: ["inputRVector": zero, "inputBVector": zero])
        let magenta = applyingFilter("CIColorMatrix", parameters: ["inputGVector": zero])
        return green.added(to: magenta)
    }

    fileprivate func added(to image: CIImage) -> CIImage {
        applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: image]).cropped(
            to: image.extent
        ).settingAlphaOne(in: image.extent)
    }

    fileprivate func screened(over image: CIImage) -> CIImage {
        applyingFilter("CIScreenBlendMode", parameters: [kCIInputBackgroundImageKey: image]).cropped(to: image.extent)
    }

    /// Build a mask of light sources in linear space. A dark scene never gets a uniform haze.
    func diffused(bloom: Double, halo: Double, veil: Double, scale: Double) -> CIImage {
        let sources = adjustRGB(2.5, bias: -1.5).applyingFilter("CIColorClamp")
        var result = self
        if bloom > 0 {
            result = sources.blur(scale * (4 + 19 * bloom)).adjustRGB(bloom * 0.62).screened(over: result)
        }
        if halo > 0 {
            // Light scattered from the backing reaches the red emulsion layer first.
            let red = sources.applyingFilter(
                "CIColorMatrix",
                parameters: [
                    "inputRVector": CIVector(x: 0.55, y: 0.34, z: 0.11, w: 0),
                    "inputGVector": CIVector(x: 0.07, y: 0.045, z: 0.025, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                ])
            result = red.blur(scale * 6).adjustRGB(halo).screened(over: result)
        }
        if veil > 0 {
            let glow = sources.applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 0.15])
            result = glow.blur(85 * scale).adjustRGB(0.55 * veil).screened(over: result)
        }
        return result
    }

    func edgeLight(_ strength: Double, right: Bool) -> CIImage {
        let rect = extent
        let color = CIColor(red: 1, green: 0.37, blue: 0.07)
        let center = CIVector(x: right ? 1.02 : -0.02, y: right ? 0.73 : 0.34)
        let gradient =
            CIFilter(
                name: "CIRadialGradient",
                parameters: [
                    kCIInputCenterKey: center, "inputRadius0": 0.03, "inputRadius1": 0.32,
                    "inputColor0": color, "inputColor1": CIColor.black,
                ])?.outputImage ?? CIImage(color: .black)
        let transform = CGAffineTransform(translationX: rect.minX, y: rect.minY - center.y * rect.height)
            .scaledBy(x: rect.width, y: 2 * rect.height)
        return gradient.transformed(by: transform).adjustRGB(0.6 * strength).screened(over: self)
    }

    /// A fixed, tileable noise source avoids a different texture on every redraw.
    private static let silver: CIImage = {
        let side = 768
        var state: UInt32 = 0xC6BC_2797
        var values = Data(count: side * side)
        for i in values.indices {
            state ^= state << 13
            state ^= state >> 17
            state ^= state << 5
            values[i] = UInt8(truncatingIfNeeded: state >> 24)
        }
        return CIImage(
            bitmapData: values, bytesPerRow: side, size: CGSize(width: side, height: side), format: .L8, colorSpace: nil
        ).applyingFilter("CIAffineTile")
    }()

    func grained(_ strength: Double, cellSize: Double, structure: Double) -> CIImage {
        let cell = max(0.4, cellSize)
        // Mix two spatial frequencies before an overlay, which naturally fades
        // in the darkest and lightest zones of a print.
        let fine = Self.silver.transformed(by: CGAffineTransform(scaleX: cell, y: cell)).cropped(to: extent)
        let coarse = Self.silver.transformed(
            by: CGAffineTransform(translationX: 193 * cell, y: 71 * cell).scaledBy(x: cell * 2.4, y: cell * 2.4)
        ).cropped(to: extent)
        let a = strength * (1 - 0.68 * structure) * 0.31
        let b = strength * structure * 0.27
        let grain = fine.adjustRGB(a, bias: 0.5 - (a + b) / 2).added(to: coarse.adjustRGB(b))
        return grain.applyingFilter("CIOverlayBlendMode", parameters: [kCIInputBackgroundImageKey: self])
    }
}

/// Sample a small 3-D table once per edit. Core Image interpolates the table on
/// the GPU, so the cost of the film equations does not scale with the output size.
private struct ColorResponse {
    static let side = 25
    let edit: Development
    let lens: Optics
    let weight: Double
    let curve: [Double]

    init(_ edit: Development, optics: Optics, weight: Double) {
        self.edit = edit
        lens = optics
        self.weight = weight
        curve = edit.curve.count == 5 ? edit.curve.map { clamp($0 / 100) } : [0, 0.25, 0.5, 0.75, 1]
    }

    // A strength drag alternates between the preset grade and the user's grade.
    private static let recent = OSAllocatedUnfairLock(initialState: [(Development, Data)]())

    func table() -> Data {
        var key = edit
        key.filter = nil
        if let hit = Self.recent.withLock({ [key] in $0.first { $0.0 == key }?.1 }) { return hit }
        let data = makeTable()
        Self.recent.withLock { [key] in
            if $0.count == 4 { $0.removeFirst() }
            $0.append((key, data))
        }
        return data
    }

    private func makeTable() -> Data {
        let n = Self.side
        let unit = 1.0 / Double(n - 1)
        var samples = [SIMD4<Float>]()
        samples.reserveCapacity(n * n * n)
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    let rgb = color(Double(r) * unit, Double(g) * unit, Double(b) * unit)
                    samples.append(SIMD4<Float>(Float(clamp(rgb.x)), Float(clamp(rgb.y)), Float(clamp(rgb.z)), 1))
                }
            }
        }
        return samples.withUnsafeBytes { Data($0) }
    }

    private func mappedLuma(_ y: Double) -> Double {
        let x = clamp(y) * 4
        let i = min(Int(x), 3)
        let f = x - Double(i)
        return curve[i] * (1 - f) + curve[i + 1] * f
    }

    private func color(_ r: Double, _ g: Double, _ b: Double) -> SIMD3<Double> {
        let y = 0.23 * r + 0.69 * g + 0.08 * b
        let low = (1 - y) * (1 - y)
        let high = y * y
        let mid = 4 * (1 - y) * y
        let c = y - 0.5
        let rgb = SIMD3(r, g, b)
        let neutral = SIMD3<Double>(repeating: y)
        let chroma = rgb - neutral
        let skin = clamp((r - b) * 7) * clamp((g - b) * 8) * clamp((r - g + 0.03) * 8) * mid
        var target = rgb
        if weight > 0 {
            // Independent film stock and lens responses. Luminance shifts are
            // common to all channels to preserve hue in the shoulder.
            switch edit.film {
            case .neutral: break
            case .triX:
                let value = 0.31 * r + 0.60 * g + 0.09 * b + 0.36 * c * mid - 0.054 * high
                // Preserve chroma here. Its attenuation is applied once, after
                // split toning, so a half-strength monochrome keeps half the color.
                target = SIMD3(repeating: value) + chroma
            case .hp5:
                let value = 0.25 * r + 0.62 * g + 0.13 * b + 0.23 * c * mid + 0.012 * low - 0.034 * high
                target = SIMD3(repeating: value) + chroma
            case .portra:
                target -= chroma * 0.08
                target += SIMD3(0.021, 0.013, -0.01) * mid + SIMD3(0.027, 0.011, 0.003) * skin
                target += SIMD3(repeating: 0.012 * low - 0.025 * high)
            case .ektar:
                target += chroma * (0.17 - 0.11 * skin)
                target += SIMD3(repeating: 0.115 * c * mid)
                target += SIMD3(0.018, 0.004, -0.004) * skin
            case .gold:
                target += SIMD3(0.048, 0.024, -0.034) * (mid + 0.54 * high)
                target += SIMD3(0.028, 0.018, 0.008) * low
            case .cross:
                target += chroma * 0.2
                target += SIMD3(-0.02, 0.06, 0.042) * low + SIMD3(0.03, 0.014, -0.07) * high
                target += SIMD3(repeating: 0.20 * c * mid)
            }
            let coolColor = clamp((max(g, b) - r + 0.05) * 5)
            let softened = lens.pastel * (0.16 * coolColor + 0.03)
            target -= chroma * softened
            target += SIMD3(1, 0.58, -0.48) * (lens.gold * (high + 0.48 * mid))
            target += SIMD3(-0.13, 0.71, 1) * (lens.cool * low)
            target += SIMD3(-0.01, 0.064, 0.012) * (lens.plastic * low)
            let shoulder = lens.rollOff * high * (0.07 + 0.055 * y)
            let lift = lens.lift * low + lens.pastel * (0.03 * low + 0.045 * skin - 0.10 * c * mid)
            target += SIMD3(repeating: lift - shoulder + 0.065 * lens.plastic * high)
            target = rgb + (target - rgb) * weight
        }

        let vivid = edit.vibrance / 100 * (1 - min(1, max(r, g, b) - min(r, g, b)))
        let sat = max(0, 1 + edit.saturation / 100 + vivid * (1 - 0.57 * skin))
        let warmth = (edit.temperature + edit.shadowTone * low + edit.highlightTone * high) * 0.0014
        target += SIMD3(1, 0.24, -1) * warmth + SIMD3(0.55, -0.72, 0.55) * (edit.tint / 1000)
        if let sheet = edit.printing, let look = sheet.look, sheet.colorStrength > 0 {
            target += (look.tone(target) - target) * sheet.colorStrength
        }
        let brightness = target.x * 0.23 + target.y * 0.69 + target.z * 0.08
        let lum = SIMD3<Double>(repeating: brightness)
        let zones = edit.shadows * (1 - y) * mid + edit.highlights * y * mid
        let endpoints = edit.blacks * low * low + edit.whites * high * high
        var value = mappedLuma(brightness)
        value += edit.contrast * 0.0065 * c * (0.35 + mid) + 0.0036 * zones + 0.0025 * endpoints
        let colorWeight = edit.film.monochrome ? 1 - weight : 1
        return SIMD3(repeating: value) + (target - lum) * (sat * colorWeight)
    }
}
