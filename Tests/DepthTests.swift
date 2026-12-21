import AVFoundation
import CoreImage
import Foundation
import ImageIO

extension EngineTests {
    @PhotoProcessing
    static func checkDepth(_ engine: PortraitEngine, in directory: URL) async throws {
        let w = 80
        let h = 100
        var raw = (0..<(w * h)).map { Float($0 / w) / Float(h) }
        raw[420] = .infinity
        raw[777] = .nan
        for i in 0..<w { raw[i] = .nan }
        let map = DepthMap.normalized(raw, width: w, height: h)!
        precondition(map.values.prefix(w) == map.values[w..<(2 * w)])
        precondition(map.values.allSatisfy { $0.isFinite && (0...1).contains($0) })
        precondition(DepthMap.normalized([Float](repeating: 1, count: 100), width: 10, height: 10) == nil)
        precondition(DepthMap.normalized([Float](repeating: .nan, count: 100), width: 10, height: 10) == nil)
        var a = Adjustments(center: CGPoint(x: 0.25, y: 0.25), radius: 8, radial: true, progression: 100)
        let baseline = try engine.render(a)
        engine.depthMap = map
        defer { engine.depthMap = nil }
        var zero = a
        zero.progression = 0
        var uniform = a
        uniform.depthEnabled = false
        let noProgression = try engine.render(zero)
        let standard = try engine.render(uniform)
        precondition(noProgression.dataProvider?.data == baseline.dataProvider?.data)
        precondition(standard.dataProvider?.data == baseline.dataProvider?.data)
        let result = try engine.render(a)
        precondition(result.dataProvider?.data != baseline.dataProvider?.data)
        let intensity = try engine.render(a, showBlur: true)
        var radialAfterClick = a
        radialAfterClick.focusPoint = CGPoint(x: 0.91, y: 0.82)
        let radial = try engine.render(radialAfterClick, showBlur: true)
        precondition(radial.dataProvider?.data == intensity.dataProvider?.data)
        let levels = [0.25, 0.42, 0.58, 0.75, 0.90].map { Int(pixel(intensity, 0.70, $0)[0]) }
        precondition(zip(levels, levels.dropFirst()).allSatisfy { $1 > $0 + 10 })
        precondition(pixel(intensity, 0.25, 0.25)[0] < 4)
        a.strokes = [
            MaskStroke(sharp: true, diameter: 0.1, points: [CGPoint(x: 0.7, y: 0.9)]),
            MaskStroke(sharp: false, diameter: 0.1, points: [CGPoint(x: 0.25, y: 0.25)]),
        ]
        let corrected = try engine.render(a, showBlur: true)
        precondition(pixel(corrected, 0.7, 0.9)[0] < 4 && pixel(corrected, 0.25, 0.25)[0] > 245)
        let legacy = Data(
            #"{"name":"Before","aperture":4,"highlights":5,"exposure":0,"saturation":100,"warmth":0,"vignette":0,"bokeh":"Naturel"}"#
                .utf8)
        let restored = try JSONDecoder().decode(SavedStyle.self, from: legacy).applying(to: a)
        precondition(!restored.depthEnabled && restored.strokes == a.strokes && restored.bokeh == .natural)
        precondition(SavedStyle.library(from: Data()) == [])
        precondition(SavedStyle.library(from: Data("[]".utf8)) == [])
        precondition(SavedStyle.library(from: Data("[".utf8) + legacy + Data("]".utf8))?.first?.name == "Before")
        precondition(SavedStyle.library(from: Data("[".utf8) + legacy + Data(",{}]".utf8)) == nil)
        precondition(SavedStyle.library(from: Data("invalid".utf8)) == nil)
        precondition(BokehStyle.allCases.map(\.rawValue) == ["Naturel", "Velours", "Anneau"])
        precondition(BokehStyle.allCases.map(\.name) == ["Natural", "Velvet", "Ring"])
        print("OK • progression, orientation, blur map, brush, and legacy styles", levels)

        let missing = DepthAnalyzer(modelURL: nil)
        let file = directory.appendingPathComponent("rotation.tiff")
        let fallback = await missing.analyze(url: file, image: engine.original)
        precondition(fallback.map == nil)
        guard let modelURL = Bundle.main.url(forResource: "Depth", withExtension: "mlmodelc") else {
            preconditionFailure("Missing model in test bundle")
        }
        let analyzer = DepthAnalyzer(modelURL: modelURL)
        let estimated = await analyzer.analyze(url: file, image: engine.original)
        guard case .estimated(let estimatedMap) = estimated else { preconditionFailure("Depth estimation failed") }
        precondition(estimatedMap.width < estimatedMap.height && estimatedMap.height == 392)
        try await checkEmbedded(directory, analyzer: missing)
        print("OK • local depth estimation, missing model fallback, and JPEG and HEIC with embedded depth")
    }

    @PhotoProcessing
    private static func checkEmbedded(_ folder: URL, analyzer: DepthAnalyzer) async throws {
        let w = 512
        let h = 384
        let values = (0..<(w * h)).map { Float($0 % w) / Float(w) + 0.1 }
        let info: [CFString: Any] = [
            kCGImagePropertyWidth: w, kCGImagePropertyHeight: h, kCGImagePropertyBytesPerRow: w * 4,
            kCGImagePropertyPixelFormat: kCVPixelFormatType_DisparityFloat32,
        ]
        let depth = try AVDepthData(fromDictionaryRepresentation: [
            kCGImageAuxiliaryDataInfoData: values.withUnsafeBytes { Data($0) },
            kCGImageAuxiliaryDataInfoDataDescription: info,
        ])
        var key: NSString?
        let auxiliary = depth.dictionaryRepresentation(forAuxiliaryDataType: &key)!
        let image = CIImage(color: .gray).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
        let cg = CIContext().createCGImage(image, from: image.extent)!
        for (kind, orientation) in [("jpeg", 6), ("jpeg", 2), ("heic", 1)] {
            let url = folder.appendingPathComponent("native-\(orientation).\(kind)")
            let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.\(kind)" as CFString, 1, nil)!
            CGImageDestinationAddImage(dest, cg, [kCGImagePropertyOrientation: orientation] as CFDictionary)
            CGImageDestinationAddAuxiliaryDataInfo(dest, key! as CFString, auxiliary as CFDictionary)
            precondition(CGImageDestinationFinalize(dest))
            let photo = try PortraitEngine(url: url)
            let result = await analyzer.analyze(url: url, image: photo.original)
            guard case .embedded(let map) = result else { preconditionFailure("Missing embedded depth") }
            precondition(map.width == photo.original.width && map.height == photo.original.height)
            let left = map.values[map.width * map.height / 2]
            let right = map.values[map.width * map.height / 2 + map.width - 1]
            switch orientation {
            case 6: precondition(map.values[map.width / 2] < 0.1 && map.values.last! > 0.9)
            case 2: precondition(left > 0.9 && right < 0.1)
            default: precondition(left < 0.1 && right > 0.9)
            }
        }
    }
}
