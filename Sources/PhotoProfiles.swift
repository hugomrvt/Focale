import Foundation

// Stable identifiers are stored in saved styles. The display names can change independently.
enum CameraProfile: String, Codable, CaseIterable, Sendable {
    case neutral, leicaM3, leicaM6, leicaQ, contaxT2, yashicaT4, olympusMju, canonAE1, nikonFM2, pentaxK1000
    case hasselblad500, mamiya7, pentax67, funSaver, holga, lca
    case pocketCCD, nightCompact, studioDigital

    var name: String {
        switch self {
        case .neutral: "Neutral"
        case .leicaM3: "Leica M3"
        case .leicaM6: "Leica M6"
        case .leicaQ: "Leica Q"
        case .contaxT2: "Contax T2"
        case .yashicaT4: "Yashica T4"
        case .olympusMju: "Olympus Mju II"
        case .canonAE1: "Canon AE-1"
        case .nikonFM2: "Nikon FM2"
        case .pentaxK1000: "Pentax K1000"
        case .hasselblad500: "Hasselblad 500C/M"
        case .mamiya7: "Mamiya 7"
        case .pentax67: "Pentax 67"
        case .funSaver: "Kodak FunSaver"
        case .holga: "Holga"
        case .lca: "Lomo LC-A"
        case .pocketCCD: "Pocket CCD"
        case .nightCompact: "Night Compact"
        case .studioDigital: "Studio Digital"
        }
    }

    var optics: Optics {
        switch self {
        case .neutral:
            Optics()
        case .leicaM3:
            Optics(clarity: 15, sharpness: 16, vignette: 30, bloom: 15, rollOff: 0.26)
        case .leicaM6:
            Optics(clarity: 13, sharpness: 20, vignette: 23, bloom: 8, rollOff: 0.20)
        case .leicaQ:
            Optics(clarity: 10, sharpness: 25, vignette: 12, rollOff: 0.14)
        case .contaxT2:
            Optics(sharpness: 15, vignette: 44, halation: 20, flash: 64, lift: 0.035, cool: 0.03)
        case .yashicaT4:
            Optics(vignette: 56, edge: 12, halation: 28, flash: 86, lift: 0.055, cool: 0.06)
        case .olympusMju:
            Optics(clarity: 8, vignette: 50, bloom: 9, halation: 16, flash: 76, lift: 0.04, cool: 0.045)
        case .canonAE1:
            Optics(vignette: 22, fringe: 32, bloom: 50, glare: 56, lift: 0.041, gold: 0.062)
        case .nikonFM2:
            Optics(clarity: 6, sharpness: 8, vignette: 18, fringe: 17, bloom: 35, glare: 36, lift: 0.028, gold: 0.038)
        case .pentaxK1000:
            Optics(vignette: 26, edge: 10, fringe: 24, bloom: 47, glare: 49, lift: 0.048, gold: 0.074)
        case .hasselblad500:
            Optics(sharpness: 10, vignette: 3, rollOff: 0.82, pastel: 0.89)
        case .mamiya7:
            Optics(clarity: 4, sharpness: 9, vignette: 6, rollOff: 0.70, pastel: 0.74)
        case .pentax67:
            Optics(vignette: 8, bloom: 7, rollOff: 0.78, gold: 0.022, pastel: 0.96)
        case .funSaver:
            Optics(vignette: 70, edge: 37, halation: 10, leak: 51, flash: 48, plastic: 0.75)
        case .holga:
            Optics(clarity: -12, vignette: 96, edge: 90, fringe: 32, bloom: 23, leak: 82, plastic: 1)
        case .pocketCCD:
            Optics(clarity: 17, sharpness: 42, vignette: 17, fringe: 15, flash: 22, cool: 0.075)
        case .nightCompact:
            Optics(sharpness: 18, vignette: 38, edge: 24, bloom: 27, glare: 16, flash: 82, lift: 0.03, cool: 0.08)
        case .studioDigital:
            Optics(clarity: 12, sharpness: 28, vignette: 4, rollOff: 0.50, gold: 0.032, pastel: 0.32)
        case .lca:
            Optics(vignette: 87, edge: 55, fringe: 21, leak: 65, plastic: 0.82)
        }
    }
}

struct Optics {
    // Slider units
    var clarity = 0.0, sharpness = 0.0, vignette = 0.0, edge = 0.0, fringe = 0.0
    var bloom = 0.0, glare = 0.0, halation = 0.0, leak = 0.0, flash = 0.0
    // Normalized response coefficients
    var rollOff = 0.0, lift = 0.0, cool = 0.0, gold = 0.0, pastel = 0.0, plastic = 0.0
}

enum FilmProfile: String, Codable, CaseIterable, Sendable {
    case neutral, portra, ektar, gold, triX, hp5, cross

    var name: String {
        switch self {
        case .neutral: "Neutral"
        case .portra: "Kodak Portra 400"
        case .ektar: "Kodak Ektar 100"
        case .gold: "Kodak Gold 200"
        case .triX: "Kodak Tri-X 400"
        case .hp5: "Ilford HP5"
        case .cross: "Cross Process"
        }
    }

    var monochrome: Bool { self == .triX || self == .hp5 }
    var grain: Double {
        switch self {
        case .neutral: 0
        case .portra: 19
        case .ektar: 10
        case .gold: 25
        case .triX: 44
        case .hp5: 37
        case .cross: 34
        }
    }
}

struct PhotoRecipe: Identifiable, Equatable, Sendable {
    let name: String
    let family: String
    let camera: CameraProfile
    let film: FilmProfile
    let detail: String
    var id: String { camera.rawValue + "-" + film.rawValue }

    static let afterglow = PhotoRecipe(
        "Afterglow 400", "Secret Roll", .mamiya7, .gold,
        "Soft amber light, warm halos, and fine grain. Replaces the current look and print.")

    static func collection(unlocked: Bool) -> [PhotoRecipe] {
        unlocked ? all + [afterglow] : all
    }

    private init(_ name: String, _ family: String, _ camera: CameraProfile, _ film: FilmProfile, _ detail: String) {
        self.name = name
        self.family = family
        self.camera = camera
        self.film = film
        self.detail = detail
    }

    static let all: [PhotoRecipe] = [
        .init("Ink 400", "Rangefinder", .leicaM3, .triX, "Deep blacks and film grain in the midtones."),
        .init("Graphite", "Rangefinder", .leicaM6, .hp5, "Detailed grays and softly diffused highlights."),
        .init("Velvet 400", "Rangefinder", .leicaM6, .portra, "Warm skin tones and crisp edges."),
        .init("Radiance 100", "Rangefinder", .leicaQ, .ektar, "Bold colors and a sharp center."),

        .init("Soft Flash", "’90s Compact", .contaxT2, .portra, "Direct flash and cool shadows."),
        .init("Snapshot", "’90s Compact", .yashicaT4, .gold, "Strong flash and dark corners with a green cast."),
        .init("Neon", "’90s Compact", .olympusMju, .ektar, "Vivid colors and warm halos around lights."),

        .init("Solar 200", "Vintage SLR", .canonAE1, .gold, "Golden light and a soft haze in backlit scenes."),
        .init("Silver", "Vintage SLR", .nikonFM2, .hp5, "Soft monochrome and slightly lifted blacks."),
        .init("Amber", "Vintage SLR", .pentaxK1000, .portra, "Soft edges, amber highlights, and luminous skin tones."),

        .init("Ivory", "Medium Format", .hasselblad500, .portra, "Pastel tones and creamy highlights."),
        .init("Horizon", "Medium Format", .mamiya7, .ektar, "Muted blues and smooth gradients."),
        .init("Powder", "Medium Format", .pentax67, .gold, "Fine grain and a warm glow."),

        .init("Keepsake", "Experimental", .funSaver, .gold, "Flash, orange light leaks, and green shadows."),
        .init("Darkroom", "Experimental", .holga, .cross, "Red halos, soft corners, and a deep vignette."),
        .init("Chroma", "Experimental", .lca, .cross, "Cross processing and strong contrast."),
    ]
}
