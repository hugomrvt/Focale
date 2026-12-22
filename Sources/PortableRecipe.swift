import Foundation

/// A recipe carries the look only. The photo, crop, subject, brush strokes and output location stay local.
struct PortableRecipe: Equatable, Sendable {
    private struct File: Codable {
        let version: Int
        let style: SavedStyle
    }

    enum RecipeError: String, LocalizedError {
        case invalid = "Choose a valid Focale recipe smaller than 64 KB."
        case version = "This recipe needs a different version of Focale."
        case values = "This file contains unsupported editing settings."
        case name = "Use a recipe name of 1–40 characters without slashes or line breaks."
        var errorDescription: String? { rawValue }
    }

    let style: SavedStyle
    static let byteLimit = 64 * 1024

    init(name: String, settings: Adjustments) throws {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 40, clean.utf8.count <= 240, clean != ".", clean != "..",
            clean.rangeOfCharacter(from: .controlCharacters.union(.newlines).union(.init(charactersIn: "/:\\"))) == nil
        else { throw RecipeError.name }
        try Self.validate(settings)
        style = SavedStyle(clean, from: settings)
    }

    func applying(to settings: Adjustments) -> Adjustments {
        var result = style.applying(to: settings)
        // The three legacy aperture presets only change portrait settings. A shared recipe is a full look.
        result.development = style.development ?? Development()
        return result
    }

    func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(File(version: style.development?.filter == nil ? 1 : 2, style: style))
    }

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= byteLimit, let file = try? JSONDecoder().decode(File.self, from: data) else {
            throw RecipeError.invalid
        }
        guard file.version == (file.style.development?.filter == nil ? 1 : 2) else { throw RecipeError.version }
        let style = file.style
        guard let development = style.development, style.depthEnabled != nil, style.progression != nil,
            style.portraitEnabled != nil
        else { throw RecipeError.invalid }
        var values = style.applying(to: Adjustments())
        values.development = development
        let clean = try Self(name: style.name, settings: values)
        // Legacy local styles clamp older settings. Reject out-of-range input at the file boundary.
        guard clean.style == style else { throw RecipeError.values }
        return clean
    }

    static func read(from url: URL) throws -> Self {
        guard url.isFileURL else { throw RecipeError.invalid }
        let info = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
        guard info.isRegularFile == true, let size = info.fileSize, size <= byteLimit else { throw RecipeError.invalid }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try decode(handle.read(upToCount: byteLimit + 1) ?? Data())
    }

    static func validate(_ settings: Adjustments) throws {
        let d = settings.development
        if let filter = d.filter, !filter.isValid { throw RecipeError.values }
        let p = d.printSettings
        let signed = [
            d.contrast, d.highlights, d.shadows, d.whites, d.blacks, d.temperature, d.tint,
            d.saturation, d.vibrance, d.shadowTone, d.highlightTone, d.texture, d.clarity, d.flash, settings.warmth,
        ]
        let positive = [
            settings.highlights, settings.vignette, settings.progression, d.intensity, d.sharpen,
            d.noiseReduction, d.vignette, d.edgeSoftness, d.aberration, d.grain, d.grainSize, d.grainStructure,
            d.bloom, d.halation, d.glare, d.leak, d.flashDistance, d.flashFalloff, p.intensity, p.color,
            p.grain, p.bloom, p.halation, p.motion, p.paper, p.dust, p.scratches, p.width,
        ]
        guard (1.4...16).contains(settings.aperture), (-2...2).contains(settings.exposure),
            (0...160).contains(settings.saturation), (-3...3).contains(d.exposure), d.curve.count == 5,
            (-90...90).contains(p.angle), (0...32767).contains(p.seed),
            signed.allSatisfy({ (-100...100).contains($0) }),
            (positive + d.curve).allSatisfy({ (0...100).contains($0) })
        else { throw RecipeError.values }
    }

    private init(_ name: String, _ aperture: Double, _ bokeh: BokehStyle, _ development: Development) {
        style = SavedStyle(name, from: Adjustments(aperture: aperture, bokeh: bokeh, development: development))
    }

    static let collection: [Self] = [
        Self(
            "Mediterranean 94", 2.8, .soft,
            Development(
                camera: .canonAE1, film: .gold, intensity: 83, highlights: -24, shadows: 9,
                temperature: 12, grain: 32, printing: PrintLook.sage.settings)),
        Self(
            "Tokyo After Dark", 2, .ring,
            Development(
                camera: .olympusMju, film: .ektar, intensity: 85, contrast: 21, temperature: -16,
                tint: 12, bloom: 23, halation: 34, printing: PrintLook.twilight.settings)),
        Self(
            "Paris in November", 4, .natural,
            Development(
                camera: .leicaM6, film: .hp5, contrast: 8, highlights: -18, grain: 18,
                printing: PrintLook.silver.settings)),
        Self(
            "Family Album 1998", 5.6, .soft,
            Development(
                camera: .yashicaT4, film: .gold, intensity: 72, shadows: 19, temperature: 7,
                grain: 12, flash: -36, printing: PrintLook.holiday.settings)),
        Self(
            "Flash Party 2005", 3.5, .natural,
            Development(
                camera: .contaxT2, film: .cross, intensity: 72, contrast: 15, highlights: -32,
                vignette: 28, flash: 44, printing: PrintSettings(frame: .contact, width: 34))),
        Self(
            "Summer in Sicily", 4, .soft,
            Development(
                camera: .pentax67, film: .portra, exposure: 0.2, highlights: -14, temperature: 18,
                vibrance: 12, bloom: 14, printing: PrintLook.sun.settings)),
        Self(
            "Nordic Silence", 8, .natural,
            Development(
                camera: .hasselblad500, film: .portra, intensity: 90, contrast: -9, highlights: -22,
                temperature: -18, saturation: -26, shadowTone: -12,
                printing: PrintSettings(paper: 18, frame: .gallery, width: 14))),
        Self(
            "French Riviera", 5.6, .natural,
            Development(
                camera: .mamiya7, film: .ektar, intensity: 75, exposure: 0.1, contrast: 10,
                temperature: 6, vibrance: 14, printing: PrintLook.marine.settings)),
        Self(
            "Disposable Memories", 8, .ring,
            Development(
                camera: .funSaver, film: .gold, intensity: 82, grain: 26, leak: 17,
                printing: PrintLook.lantern.settings)),
        Self(
            "Sunday Morning", 2.8, .soft,
            Development(
                camera: .leicaM3, film: .triX, intensity: 88, shadows: 15, temperature: 6,
                bloom: 28, printing: PrintSettings(paper: 26, dust: 8, frame: .instant, width: 42))),
    ]
}
