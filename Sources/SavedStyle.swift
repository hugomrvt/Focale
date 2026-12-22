import Foundation

// Focus and masks are specific to each photo.
struct SavedStyle: Codable, Equatable {
    let name: String
    let aperture: Double
    let highlights: Double
    let exposure: Double
    let saturation: Double
    let warmth: Double
    let vignette: Double
    let bokeh: BokehStyle
    // Keep uniform blur for 1.0.2 styles that lack depth settings.
    let depthEnabled: Bool?
    let progression: Double?
    let portraitEnabled: Bool?
    let development: Development?

    static func library(from data: Data) -> [SavedStyle]? {
        // An unreadable library must never be treated as a new, empty library.
        if data.isEmpty { return [] }
        guard let styles = try? JSONDecoder().decode([SavedStyle].self, from: data),
            styles.allSatisfy({ $0.development?.filter?.isValid != false })
        else { return nil }
        return styles
    }

    init(_ name: String, from settings: Adjustments) {
        self.name = name
        aperture = settings.aperture
        highlights = settings.highlights
        exposure = settings.exposure
        saturation = settings.saturation
        warmth = settings.warmth
        vignette = settings.vignette
        bokeh = settings.bokeh
        depthEnabled = settings.depthEnabled
        progression = settings.progression
        portraitEnabled = settings.portraitEnabled
        development = settings.development
    }

    func applying(to settings: Adjustments) -> Adjustments {
        var result = settings
        result.aperture = min(16, max(1.4, aperture))
        result.highlights = min(100, max(0, highlights))
        result.exposure = min(2, max(-2, exposure))
        result.saturation = min(160, max(0, saturation))
        result.warmth = min(100, max(-100, warmth))
        result.vignette = min(100, max(0, vignette))
        result.bokeh = bokeh
        result.depthEnabled = depthEnabled ?? false
        result.progression = min(100, max(0, progression ?? 75))
        result.portraitEnabled = portraitEnabled ?? true
        // Aperture presets preserve the active film.
        if !Self.presets.contains(self) {
            result.development = development ?? Development()
        }
        return result
    }

    static let presets = [
        SavedStyle("Soft", from: Adjustments(aperture: 5.6, highlights: 12)),
        SavedStyle("Portrait", from: Adjustments()),
        SavedStyle("Studio", from: Adjustments(aperture: 1.8, highlights: 35, vignette: 32)),
    ]
}
